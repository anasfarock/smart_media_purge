import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'junk_rules.dart';
import 'media_index_models.dart';

/// On-device OCR + QR detection for screenshots.
class ScreenshotAnalyzer {
  final _text = TextRecognizer(script: TextRecognitionScript.latin);
  final _barcodes = BarcodeScanner(formats: [BarcodeFormat.qrCode]);

  Future<JunkKind> classify(File image) async {
    try {
      final input = InputImage.fromFile(image);
      final codes = await _barcodes.processImage(input);
      final text = (await _text.processImage(input)).text;
      return JunkRules.classifyScreenshot(ocrText: text, hasQr: codes.isNotEmpty);
    } catch (_) {
      return JunkKind.none;
    }
  }

  Future<void> dispose() async {
    await _text.close();
    await _barcodes.close();
  }
}
