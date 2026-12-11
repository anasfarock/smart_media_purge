import 'dart:io';
import 'dart:math' as math;

import 'package:battery_plus/battery_plus.dart';

import '../settings/app_settings.dart';

class PowerLowException implements Exception {
  @override
  String toString() => 'Scan paused: battery is critically low. Charge the phone and run it again.';
}

/// Keeps heavy background work (hashing, OCR, embeddings) inside battery and
/// memory limits.
class PowerPolicy {
  PowerPolicy(this._settings, {Battery? battery}) : _battery = battery ?? Battery();

  final AppSettings _settings;
  final Battery _battery;

  /// Below this level (and not charging) scanning stops entirely.
  static const criticalPercent = 5;

  /// Pause inserted between work items while restricted.
  static const restrictedDelay = Duration(milliseconds: 300);

  static const minBatch = 1;
  static const maxBatch = 32;

  Future<({int level, bool charging})> _read() async {
    try {
      final level = await _battery.batteryLevel;
      final st = await _battery.batteryState;
      return (
        level: level,
        charging: st == BatteryState.charging || st == BatteryState.full,
      );
    } catch (_) {
      // No battery info (emulator / desktop): never restrict.
      return (level: 100, charging: true);
    }
  }

  Future<bool> isRestricted() async {
    final s = await _read();
    return decide(level: s.level, charging: s.charging, minPercent: _settings.minBatteryPercent) !=
        PowerMode.full;
  }

  /// Call between work items. Returns false when the job should stop.
  /// While restricted it sleeps so the CPU stays mostly idle.
  Future<bool> pace() async {
    final s = await _read();
    switch (decide(level: s.level, charging: s.charging, minPercent: _settings.minBatteryPercent)) {
      case PowerMode.full:
        await Future<void>.delayed(Duration.zero);
        return true;
      case PowerMode.restricted:
        await Future<void>.delayed(restrictedDelay);
        return true;
      case PowerMode.stop:
        return false;
    }
  }

  /// Batch size for the current process memory and battery state.
  Future<int> currentBatchSize() async {
    final restricted = await isRestricted();
    return batchSize(
      rssBytes: ProcessInfo.currentRss,
      budgetBytes: _settings.memoryBudgetMb * 1024 * 1024,
      restricted: restricted,
    );
  }

  // ---- pure logic (unit tested) --------------------------------------------

  static PowerMode decide({required int level, required bool charging, required int minPercent}) {
    if (charging) return PowerMode.full;
    if (level <= criticalPercent) return PowerMode.stop;
    if (level < minPercent) return PowerMode.restricted;
    return PowerMode.full;
  }

  /// Scales the batch with remaining memory headroom; halves it while restricted.
  static int batchSize({
    required int rssBytes,
    required int budgetBytes,
    bool restricted = false,
  }) {
    if (budgetBytes <= 0) return minBatch;
    final headroom = (budgetBytes - rssBytes) / budgetBytes;
    var n = (maxBatch * headroom).floor();
    if (restricted) n ~/= 2;
    return math.max(minBatch, math.min(maxBatch, n));
  }
}

enum PowerMode { full, restricted, stop }
