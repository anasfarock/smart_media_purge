import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Single local SQLite database shared by all modules. Nothing leaves the device.
class AppDatabase {
  AppDatabase._(this.db);
  final Database db;

  static Future<AppDatabase> open() async {
    final path = p.join(await getDatabasesPath(), 'smart_media_purge.db');
    final db = await openDatabase(path,
        version: 2, onCreate: _create, onUpgrade: _upgrade);
    return AppDatabase._(db);
  }

  static Future<void> _upgrade(Database db, int from, int to) async {
    if (from < 2) {
      final b = db.batch();
      b.execute('ALTER TABLE fingerprints ADD COLUMN sharpness REAL');
      b.execute('ALTER TABLE fingerprints ADD COLUMN motion REAL');
      _createV2Tables(b);
      await b.commit(noResult: true);
    }
  }

  /// Tables added in schema v2 (blur filter, media index, settings).
  static void _createV2Tables(Batch b) {
    b.execute('''
      CREATE TABLE media_index (
        asset_id   TEXT PRIMARY KEY,
        kind       TEXT NOT NULL,
        title      TEXT,
        path       TEXT,
        size_bytes INTEGER NOT NULL,
        modified   INTEGER NOT NULL,
        created    INTEGER NOT NULL,
        duration   INTEGER NOT NULL DEFAULT 0,
        is_screenshot INTEGER NOT NULL DEFAULT 0,
        junk       TEXT NOT NULL DEFAULT 'none',
        classified INTEGER NOT NULL DEFAULT 0,
        sha256     TEXT
      )''');
    b.execute('CREATE INDEX idx_mi_size ON media_index(size_bytes)');
    b.execute('CREATE INDEX idx_mi_junk ON media_index(junk)');
    b.execute('''
      CREATE TABLE storage_snapshots (
        ts          INTEGER PRIMARY KEY,
        total_bytes INTEGER NOT NULL,
        junk_bytes  INTEGER NOT NULL,
        item_count  INTEGER NOT NULL
      )''');
    b.execute(
        'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
  }

  static Future<void> _create(Database db, int version) async {
    final b = db.batch();

    // Module 1 - duplicates
    b.execute('''
      CREATE TABLE fingerprints (
        asset_id   TEXT PRIMARY KEY,
        modified   INTEGER NOT NULL,
        size_bytes INTEGER NOT NULL,
        width      INTEGER NOT NULL,
        height     INTEGER NOT NULL,
        ext        TEXT NOT NULL,
        sha256     TEXT,
        dhash      INTEGER NOT NULL,
        embedding  BLOB,
        sharpness  REAL,
        motion     REAL
      )''');
    b.execute('CREATE INDEX idx_fp_size ON fingerprints(size_bytes)');

    // Module 2 - OCR documents (+ FTS4 index for offline keyword search)
    b.execute('''
      CREATE TABLE documents (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        asset_id        TEXT NOT NULL UNIQUE,
        modified        INTEGER NOT NULL,
        doc_type        TEXT NOT NULL,
        body            TEXT NOT NULL,
        merchant        TEXT,
        amount          REAL,
        doc_date        INTEGER,
        sensitive_count INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('CREATE INDEX idx_doc_type ON documents(doc_type)');
    b.execute(
        'CREATE VIRTUAL TABLE doc_fts USING fts4(body, tokenize=unicode61)');

    // Module 3 - faces
    b.execute('''
      CREATE TABLE face_clusters (
        id     INTEGER PRIMARY KEY AUTOINCREMENT,
        name   TEXT,
        hidden INTEGER NOT NULL DEFAULT 0,
        locked INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('''
      CREATE TABLE faces (
        id         INTEGER PRIMARY KEY AUTOINCREMENT,
        asset_id   TEXT NOT NULL,
        album      TEXT NOT NULL,
        area       REAL NOT NULL,
        embedding  BLOB NOT NULL,
        thumb      BLOB NOT NULL,
        cluster_id INTEGER
      )''');
    b.execute('CREATE INDEX idx_faces_cluster ON faces(cluster_id)');
    b.execute('CREATE INDEX idx_faces_asset ON faces(asset_id)');
    b.execute('CREATE TABLE face_scanned (asset_id TEXT PRIMARY KEY)');

    _createV2Tables(b);
    await b.commit(noResult: true);
  }
}
