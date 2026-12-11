import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';

/// User-tunable thresholds, persisted in the local `settings` table.
/// The settings screen itself sits behind the biometric/passcode gate.
class AppSettings extends ChangeNotifier {
  AppSettings(this._db);
  final AppDatabase _db;

  /// Laplacian-variance score below which a photo counts as blurry.
  double blurThreshold = 80;

  /// Background work is throttled below this battery level (unless charging).
  int minBatteryPercent = 20;

  /// Screen recordings at or above this size are flagged as junk.
  int junkVideoMinMb = 100;

  /// Soft memory budget used to size ML / hashing batches.
  int memoryBudgetMb = 300;

  Future<void> load() async {
    final rows = await _db.db.query('settings');
    final m = {for (final r in rows) r['key'] as String: r['value'] as String};
    blurThreshold = double.tryParse(m['blur'] ?? '') ?? blurThreshold;
    minBatteryPercent = int.tryParse(m['min_battery'] ?? '') ?? minBatteryPercent;
    junkVideoMinMb = int.tryParse(m['junk_video_mb'] ?? '') ?? junkVideoMinMb;
    memoryBudgetMb = int.tryParse(m['memory_mb'] ?? '') ?? memoryBudgetMb;
  }

  Future<void> update({
    double? blurThreshold,
    int? minBatteryPercent,
    int? junkVideoMinMb,
    int? memoryBudgetMb,
  }) async {
    this.blurThreshold = blurThreshold ?? this.blurThreshold;
    this.minBatteryPercent = minBatteryPercent ?? this.minBatteryPercent;
    this.junkVideoMinMb = junkVideoMinMb ?? this.junkVideoMinMb;
    this.memoryBudgetMb = memoryBudgetMb ?? this.memoryBudgetMb;
    notifyListeners();
    final b = _db.db.batch();
    void put(String k, Object v) => b.insert(
        'settings', {'key': k, 'value': v.toString()},
        conflictAlgorithm: ConflictAlgorithm.replace);
    put('blur', this.blurThreshold);
    put('min_battery', this.minBatteryPercent);
    put('junk_video_mb', this.junkVideoMinMb);
    put('memory_mb', this.memoryBudgetMb);
    await b.commit(noResult: true);
  }
}
