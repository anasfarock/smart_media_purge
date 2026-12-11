import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../core/app_services.dart';
import '../../core/index/media_index_models.dart';
import '../../core/index/media_indexer.dart';

enum JunkStatus { idle, scanning, done, error, permissionDenied }

class JunkController extends ChangeNotifier {
  JunkController(this._s);
  final AppServices _s;

  JunkStatus status = JunkStatus.idle;
  double progress = 0;
  String message = '';
  String? error;
  StorageDelta? delta;
  List<MediaIndexEntry> items = [];
  Map<String, AssetEntity> assets = {};
  final Set<String> selected = {};
  JunkKind? filter; // null = all

  List<MediaIndexEntry> get visible =>
      filter == null ? items : items.where((e) => e.junk == filter).toList();

  int bytesOf(JunkKind k) =>
      items.where((e) => e.junk == k).fold(0, (s, e) => s + e.sizeBytes);

  int get selectedBytes => items
      .where((e) => selected.contains(e.assetId))
      .fold(0, (s, e) => s + e.sizeBytes);

  void setFilter(JunkKind? k) {
    filter = k;
    notifyListeners();
  }

  void toggle(String id) {
    selected.contains(id) ? selected.remove(id) : selected.add(id);
    notifyListeners();
  }

  void selectAllVisible() {
    selected.addAll(visible.map((e) => e.assetId));
    notifyListeners();
  }

  Future<void> scan() async {
    if (!await _s.media.ensurePermission()) {
      status = JunkStatus.permissionDenied;
      notifyListeners();
      return;
    }
    status = JunkStatus.scanning;
    progress = 0;
    error = null;
    notifyListeners();
    try {
      final r = await _s.indexer.sync(
        classify: true,
        onProgress: (p, m) {
          progress = p;
          message = m;
          notifyListeners();
        },
      );
      assets = r.assets;
      delta = r.delta;
      items = (await _s.indexer.junkEntries())
          .where((e) => assets.containsKey(e.assetId))
          .toList();
      selected.clear();
      status = JunkStatus.done;
    } catch (e) {
      error = e.toString();
      status = JunkStatus.error;
    }
    notifyListeners();
  }

  Future<int> deleteSelected() async {
    final deleted = await PhotoManager.editor.deleteWithIds(selected.toList());
    final gone = deleted.toSet();
    await _s.indexer.remove(gone);
    items.removeWhere((e) => gone.contains(e.assetId));
    selected.removeAll(gone);
    notifyListeners();
    return deleted.length;
  }
}
