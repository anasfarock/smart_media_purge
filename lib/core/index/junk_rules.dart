import 'media_index_models.dart';

/// Pure rules for deciding what is junk. No plugins -> unit testable.
class JunkRules {
  static const _txnPhrases = [
    'payment successful', 'payment received', 'payment confirmed',
    'transaction successful', 'transaction id', 'transaction complete',
    'order confirmed', 'order placed', 'order id', 'booking confirmed',
    'booking id', 'your otp', 'one time password', 'verification code',
    'is your code', 'thank you for your order', 'amount paid', 'paid to',
    'money sent', 'transfer successful', 'reference number', 'ref no',
    'utr', 'upi ref', 'receipt', 'invoice', 'delivered',
  ];

  static const _recordingMarkers = [
    'screenrecord', 'screen_record', 'screen-record', 'screen record',
    'screen recording', 'screencast',
  ];

  static const _tempPathMarkers = [
    '/cache', '/temp', '/tmp', '.trashed', '.pending', '.thumbnails',
    'whatsapp/.shared', '/.tmp',
  ];

  static bool looksLikeScreenshot({String? title, String? path}) {
    final t = (title ?? '').toLowerCase();
    final p = (path ?? '').toLowerCase();
    return t.startsWith('screenshot') || t.contains('screenshot_') || p.contains('screenshot');
  }

  static bool looksLikeScreenRecording({String? title, String? path}) {
    final s = '${title ?? ''} ${path ?? ''}'.toLowerCase();
    return _recordingMarkers.any(s.contains);
  }

  static bool looksLikeTempClip({String? title, String? path}) {
    final p = '/${(path ?? '').toLowerCase().replaceAll('\\', '/')}';
    final t = (title ?? '').toLowerCase();
    return _tempPathMarkers.any(p.contains) || t.startsWith('.') || t.endsWith('.tmp');
  }

  /// OCR text of a screenshot -> does it read like an expired confirmation?
  static bool isTransactional(String text) {
    final t = text.toLowerCase();
    var hits = 0;
    for (final k in _txnPhrases) {
      if (t.contains(k)) hits++;
    }
    return hits >= 2 || (hits >= 1 && RegExp(r'\b\d{4,8}\b').hasMatch(t) && t.length < 400);
  }

  static JunkKind classifyScreenshot({required String ocrText, required bool hasQr}) {
    if (hasQr) return JunkKind.qr;
    if (isTransactional(ocrText)) return JunkKind.transaction;
    return JunkKind.none;
  }

  static JunkKind classifyVideo({
    String? title,
    String? path,
    required int sizeBytes,
    required int minRecordingBytes,
  }) {
    if (looksLikeTempClip(title: title, path: path)) return JunkKind.tempClip;
    if (looksLikeScreenRecording(title: title, path: path) &&
        sizeBytes >= minRecordingBytes) {
      return JunkKind.bigRecording;
    }
    return JunkKind.none;
  }
}
