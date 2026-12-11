import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_media_purge/core/index/junk_rules.dart';
import 'package:smart_media_purge/core/index/media_index_models.dart';
import 'package:smart_media_purge/core/power/power_policy.dart';
import 'package:smart_media_purge/core/utils/blur_detector.dart';

Float32List _checker(int n, {bool blur = false, bool horizontalSmear = false}) {
  final g = Float32List(n * n);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      var v = ((x ~/ 4 + y ~/ 4) % 2 == 0) ? 0.0 : 255.0;
      if (blur) v = 128;
      if (horizontalSmear) v = ((y ~/ 4) % 2 == 0) ? 0.0 : 255.0; // detail only along y
      g[y * n + x] = v;
    }
  }
  return g;
}

void main() {
  group('blur', () {
    test('sharp scores far above flat', () {
      final sharp = BlurDetector.fromGray(_checker(64), 64, 64);
      final flat = BlurDetector.fromGray(_checker(64, blur: true), 64, 64);
      expect(sharp.sharpness, greaterThan(100));
      expect(flat.sharpness, 0);
      expect(flat.isBlurry(80), isTrue);
      expect(sharp.isBlurry(80), isFalse);
    });

    test('one-axis detail loss looks like motion blur', () {
      final r = BlurDetector.fromGray(_checker(64, horizontalSmear: true), 64, 64);
      expect(r.motionRatio, greaterThan(2.5));
    });
  });

  group('junk rules', () {
    test('screenshots', () {
      expect(JunkRules.looksLikeScreenshot(title: 'Screenshot_2026.png'), isTrue);
      expect(JunkRules.looksLikeScreenshot(title: 'IMG_1.jpg', path: 'Pictures/Screenshots/'), isTrue);
      expect(JunkRules.looksLikeScreenshot(title: 'IMG_1.jpg', path: 'DCIM/Camera/'), isFalse);
    });

    test('transaction text', () {
      expect(JunkRules.isTransactional('Payment successful\nTransaction ID 123456789'), isTrue);
      expect(JunkRules.isTransactional('Your OTP is 482913'), isTrue);
      expect(JunkRules.isTransactional('Meeting notes about the roadmap'), isFalse);
    });

    test('qr wins over text', () {
      expect(JunkRules.classifyScreenshot(ocrText: 'hello', hasQr: true), JunkKind.qr);
    });

    test('videos', () {
      const mb = 1024 * 1024;
      expect(
          JunkRules.classifyVideo(
              title: 'Screen_Recording_1.mp4', path: 'Movies/', sizeBytes: 200 * mb, minRecordingBytes: 100 * mb),
          JunkKind.bigRecording);
      expect(
          JunkRules.classifyVideo(
              title: 'Screen_Recording_1.mp4', path: 'Movies/', sizeBytes: 5 * mb, minRecordingBytes: 100 * mb),
          JunkKind.none);
      expect(
          JunkRules.classifyVideo(
              title: 'a.mp4', path: 'Android/data/app/cache/', sizeBytes: 1, minRecordingBytes: 100 * mb),
          JunkKind.tempClip);
    });
  });

  group('power policy', () {
    test('modes', () {
      expect(PowerPolicy.decide(level: 50, charging: false, minPercent: 20), PowerMode.full);
      expect(PowerPolicy.decide(level: 15, charging: false, minPercent: 20), PowerMode.restricted);
      expect(PowerPolicy.decide(level: 15, charging: true, minPercent: 20), PowerMode.full);
      expect(PowerPolicy.decide(level: 4, charging: false, minPercent: 20), PowerMode.stop);
    });

    test('batch size follows memory headroom', () {
      const mb = 1024 * 1024;
      expect(PowerPolicy.batchSize(rssBytes: 0, budgetBytes: 300 * mb), PowerPolicy.maxBatch);
      expect(PowerPolicy.batchSize(rssBytes: 150 * mb, budgetBytes: 300 * mb), 16);
      expect(PowerPolicy.batchSize(rssBytes: 400 * mb, budgetBytes: 300 * mb), PowerPolicy.minBatch);
      expect(PowerPolicy.batchSize(rssBytes: 150 * mb, budgetBytes: 300 * mb, restricted: true), 8);
    });
  });
}
