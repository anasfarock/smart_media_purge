import 'dart:io';

import 'package:photo_manager/photo_manager.dart';
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../power/power_policy.dart';
import '../services/media_service.dart';
import '../settings/app_settings.dart';
import 'junk_rules.dart';
import 'media_index_models.dart';
import 'screenshot_analyzer.dart';

typedef IndexProgress = void Function(double progress, String message);

class StorageDelta {
  const StorageDelta({required this.totalBytes, required this.junkBytes, this.previousTotal, this.previousJunk});
  final int totalBytes;
  final int junkBytes;
  final int? previousTotal;
  final int? previousJunk;

  int? get totalChange => previousTotal == null ? null : totalBytes - previousTotal!;
  int? get junkChange => previousJunk == null ? null : junkBytes - previousJunk!;
}

class SyncResult {
  SyncResult(this.assets, this.delta);
  final Map<String, AssetEntity> assets;
  final StorageDelta delta;
}

/// Inventories all media into the local `media_index` table. Only new or modified
/// files are re-read, so repeat scans are cheap.
class MediaIndexer {
  MediaIndexer(this._db, this._media, this._settings, this._power);

  final AppDatabase _db;
  final MediaService _media;
  final AppSettings _settings;
  final PowerPolicy _power;

  /// [classify] also runs OCR/QR on screenshots (slower, battery heavy).
  Future<SyncResult> sync({bool classify = false, IndexProgress? onProgress}) async {
    final assets = await _media.loadAllMedia();
    final rows = await _db.db.query('media_index');
    final existing = {
      for (final r in rows) r['asset_id'] as String: MediaIndexEntry.fromMap(r)
    };
    final analyzer = classify ? ScreenshotAnalyzer() : null;
    final minRecording = _settings.junkVideoMinMb * 1024 * 1024;
    final byId = <String, AssetEntity>{};

    try {
      for (var i = 0; i < assets.length; i++) {
        final a = assets[i];
        byId[a.id] = a;
        final modified = a.modifiedDateSecond ?? 0;
        final old = existing[a.id];
        final fresh = old != null && old.modified == modified;
        final needsClassify = classify && fresh && !old.classified;
        if (fresh && !needsClassify) continue;

        if (i % 8 == 0) {
          onProgress?.call(0.9 * i / assets.length, 'Indexing ${i + 1} of ${assets.length}');
          if (!await _power.pace()) throw PowerLowException();
        }

        final file = await a.originFile;
        if (file == null) continue;
        final isVideo = a.type == AssetType.video;
        final path = a.relativePath;
        final isShot = !isVideo && JunkRules.looksLikeScreenshot(title: a.title, path: path);
        final size = await file.length();

        var junk = JunkKind.none;
        var classified = !classify ? (old?.classified ?? false) : true;
        if (isVideo) {
          junk = JunkRules.classifyVideo(
              title: a.title, path: path, sizeBytes: size, minRecordingBytes: minRecording);
          classified = true; // rules-based, no OCR needed
        } else if (isShot && classify) {
          junk = await analyzer!.classify(file);
        } else if (old != null && fresh) {
          junk = old.junk;
        }

        final entry = MediaIndexEntry(
          assetId: a.id,
          kind: isVideo ? 'video' : 'image',
          title: a.title,
          path: path,
          sizeBytes: size,
          modified: modified,
          created: a.createDateTime.millisecondsSinceEpoch,
          duration: a.duration,
          isScreenshot: isShot,
          junk: junk,
          classified: classified || (!isShot && !isVideo),
          sha256: fresh ? old.sha256 : null, // content changed -> hash is stale
        );
        await _db.db.insert('media_index', entry.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    } finally {
      await analyzer?.dispose();
    }

    // Drop rows for files that no longer exist.
    final gone = existing.keys.where((id) => !byId.containsKey(id)).toList();
    for (final id in gone) {
      await _db.db.delete('media_index', where: 'asset_id = ?', whereArgs: [id]);
    }

    onProgress?.call(0.95, 'Saving storage snapshot');
    final delta = await _snapshot();
    onProgress?.call(1, 'Done');
    return SyncResult(byId, delta);
  }

  Future<StorageDelta> _snapshot() async {
    final prev = await _db.db.query('storage_snapshots', orderBy: 'ts DESC', limit: 1);
    final r = (await _db.db.rawQuery(
            "SELECT COALESCE(SUM(size_bytes),0) AS t, "
            "COALESCE(SUM(CASE WHEN junk != 'none' THEN size_bytes ELSE 0 END),0) AS j, "
            "COUNT(*) AS c FROM media_index"))
        .first;
    final total = r['t'] as int, junk = r['j'] as int, count = r['c'] as int;
    await _db.db.insert('storage_snapshots', {
      'ts': DateTime.now().millisecondsSinceEpoch,
      'total_bytes': total,
      'junk_bytes': junk,
      'item_count': count,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return StorageDelta(
      totalBytes: total,
      junkBytes: junk,
      previousTotal: prev.isEmpty ? null : prev.first['total_bytes'] as int,
      previousJunk: prev.isEmpty ? null : prev.first['junk_bytes'] as int,
    );
  }

  Future<List<MediaIndexEntry>> junkEntries() async {
    final rows = await _db.db.query('media_index',
        where: "junk != 'none'", orderBy: 'size_bytes DESC');
    return rows.map(MediaIndexEntry.fromMap).toList();
  }

  /// Files that share a byte size with at least one other file (hash candidates).
  Future<List<MediaIndexEntry>> sizeCollisions() async {
    final rows = await _db.db.rawQuery(
        'SELECT * FROM media_index WHERE size_bytes > 0 AND size_bytes IN '
        '(SELECT size_bytes FROM media_index GROUP BY size_bytes HAVING COUNT(*) > 1)');
    return rows.map(MediaIndexEntry.fromMap).toList();
  }

  Future<void> saveHash(String assetId, String hash) => _db.db.update(
      'media_index', {'sha256': hash},
      where: 'asset_id = ?', whereArgs: [assetId]);

  Future<void> remove(Iterable<String> ids) async {
    for (final id in ids) {
      await _db.db.delete('media_index', where: 'asset_id = ?', whereArgs: [id]);
    }
  }

  static Future<File?> fileOf(AssetEntity a) => a.originFile;
}
