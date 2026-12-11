import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../core/app_services.dart';
import '../../core/index/media_index_models.dart';
import '../../core/power/power_policy.dart';

class ExactGroup {
  ExactGroup(this.hash, this.items);
  final String hash;

  /// Oldest first: `items.first` is kept (most likely the original).
  final List<MediaIndexEntry> items;
  int get reclaimable => items.skip(1).fold(0, (s, e) => s + e.sizeBytes);
}

/// Groups files by SHA-256, hashing only files that share a byte size, in batches
/// sized for available memory and battery.
class ExactDuplicateService {
  ExactDuplicateService(this._s);
  final AppServices _s;

  Future<(List<ExactGroup>, Map<String, AssetEntity>)> scan(
      void Function(double, String) onProgress) async {
    final sync = await _s.indexer.sync(onProgress: (p, m) => onProgress(p * 0.4, m));
    final candidates = await _s.indexer.sizeCollisions();
    final todo = candidates.where((e) => e.sha256 == null).toList();

    var done = 0;
    while (done < todo.length) {
      if (!await _s.power.pace()) throw PowerLowException();
      final n = await _s.power.currentBatchSize();
      final batch = todo.skip(done).take(n).toList();
      await Future.wait(batch.map((e) async {
        final asset = sync.assets[e.assetId];
        final file = asset == null ? null : await asset.originFile;
        if (file == null) return;
        final h = await _hash(file);
        e.sha256 = h;
        await _s.indexer.saveHash(e.assetId, h);
      }));
      done += batch.length;
      onProgress(0.4 + 0.6 * done / todo.length, 'Hashing $done of ${todo.length}');
    }

    final byHash = <String, List<MediaIndexEntry>>{};
    for (final e in candidates) {
      if (e.sha256 != null && sync.assets.containsKey(e.assetId)) {
        byHash.putIfAbsent(e.sha256!, () => []).add(e);
      }
    }
    final groups = byHash.entries
        .where((g) => g.value.length > 1)
        .map((g) => ExactGroup(g.key, g.value..sort((a, b) => a.created.compareTo(b.created))))
        .toList()
      ..sort((a, b) => b.reclaimable.compareTo(a.reclaimable));
    return (groups, sync.assets);
  }

  /// Streamed, so large videos never load fully into memory.
  static Future<String> _hash(File f) async =>
      (await sha256.bind(f.openRead()).first).toString();
}

enum ExactStatus { idle, scanning, done, error, permissionDenied }

class ExactDuplicateController extends ChangeNotifier {
  ExactDuplicateController(this._s) : _service = ExactDuplicateService(_s);
  final AppServices _s;
  final ExactDuplicateService _service;

  ExactStatus status = ExactStatus.idle;
  double progress = 0;
  String message = '';
  String? error;
  List<ExactGroup> groups = [];
  Map<String, AssetEntity> assets = {};
  final Set<String> selected = {};

  int get selectedBytes => groups
      .expand((g) => g.items)
      .where((e) => selected.contains(e.assetId))
      .fold(0, (s, e) => s + e.sizeBytes);

  Future<void> scan() async {
    if (!await _s.media.ensurePermission()) {
      status = ExactStatus.permissionDenied;
      notifyListeners();
      return;
    }
    status = ExactStatus.scanning;
    progress = 0;
    error = null;
    notifyListeners();
    try {
      final (g, a) = await _service.scan((p, m) {
        progress = p;
        message = m;
        notifyListeners();
      });
      groups = g;
      assets = a;
      selected
        ..clear()
        ..addAll(groups.expand((g) => g.items.skip(1).map((e) => e.assetId)));
      status = ExactStatus.done;
    } catch (e) {
      error = e.toString();
      status = ExactStatus.error;
    }
    notifyListeners();
  }

  /// A group's keeper can never be selected.
  bool toggle(ExactGroup g, String id) {
    if (selected.contains(id)) {
      selected.remove(id);
    } else {
      final othersAll =
          g.items.where((e) => e.assetId != id).every((e) => selected.contains(e.assetId));
      if (othersAll) return false;
      selected.add(id);
    }
    notifyListeners();
    return true;
  }

  Future<int> deleteSelected() async {
    final deleted = await PhotoManager.editor.deleteWithIds(selected.toList());
    final gone = deleted.toSet();
    await _s.indexer.remove(gone);
    for (final g in groups) {
      g.items.removeWhere((e) => gone.contains(e.assetId));
    }
    groups.removeWhere((g) => g.items.length < 2);
    selected.removeAll(gone);
    notifyListeners();
    return deleted.length;
  }
}
