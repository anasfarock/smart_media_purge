import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class BlurResult {
  const BlurResult(this.sharpness, this.motionRatio);

  /// Variance of the Laplacian. Higher = sharper.
  final double sharpness;

  /// >1 means detail is lost along one axis far more than the other, which is the
  /// signature of camera shake. 1 = isotropic (defocus or sharp).
  final double motionRatio;

  bool isBlurry(double threshold) => sharpness < threshold;
  bool get isMotionBlur => motionRatio >= 2.5;
}

class BlurDetector {
  static const _side = 256;

  static BlurResult analyse(img.Image src) {
    final scaled = math.max(src.width, src.height) > _side
        ? img.copyResize(src,
            width: src.width >= src.height ? _side : null,
            height: src.height > src.width ? _side : null,
            interpolation: img.Interpolation.average)
        : src;
    final w = scaled.width, h = scaled.height;
    final gray = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        gray[y * w + x] = img.getLuminance(scaled.getPixel(x, y)).toDouble();
      }
    }
    return fromGray(gray, w, h);
  }

  /// Pure function on a grayscale buffer (testable without decoding images).
  static BlurResult fromGray(Float32List g, int w, int h) {
    if (w < 3 || h < 3) return const BlurResult(0, 1);
    var n = 0;
    var sum = 0.0, sumSq = 0.0;
    var gx = 0.0, gy = 0.0; // energy of horizontal / vertical gradients
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final c = g[i];
        final lap = g[i - 1] + g[i + 1] + g[i - w] + g[i + w] - 4 * c;
        sum += lap;
        sumSq += lap * lap;
        final dx = g[i + 1] - g[i - 1];
        final dy = g[i + w] - g[i - w];
        gx += dx * dx;
        gy += dy * dy;
        n++;
      }
    }
    final mean = sum / n;
    final variance = sumSq / n - mean * mean;
    final hi = math.max(gx, gy), lo = math.min(gx, gy);
    final ratio = hi <= 1e-9 ? 1.0 : hi / (lo + 1e-3 * hi + 1e-9);
    return BlurResult(variance, ratio);
  }
}
