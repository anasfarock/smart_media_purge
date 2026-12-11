/// Why a file was flagged as junk.
enum JunkKind {
  none,
  transaction, // obsolete payment / order / OTP confirmation screenshot
  qr, // temporary QR code screenshot (tickets, pickup, login)
  bigRecording, // oversized screen recording
  tempClip; // cached / temporary video clip

  String get label => switch (this) {
        JunkKind.none => 'Other',
        JunkKind.transaction => 'Confirmations',
        JunkKind.qr => 'QR codes',
        JunkKind.bigRecording => 'Screen recordings',
        JunkKind.tempClip => 'Temp clips',
      };

  static JunkKind parse(String? s) =>
      JunkKind.values.firstWhere((k) => k.name == s, orElse: () => JunkKind.none);
}

class MediaIndexEntry {
  MediaIndexEntry({
    required this.assetId,
    required this.kind,
    required this.title,
    required this.path,
    required this.sizeBytes,
    required this.modified,
    required this.created,
    this.duration = 0,
    this.isScreenshot = false,
    this.junk = JunkKind.none,
    this.classified = false,
    this.sha256,
  });

  final String assetId;
  final String kind; // 'image' | 'video'
  final String? title;
  final String? path;
  final int sizeBytes;
  final int modified;
  final int created;
  final int duration;
  final bool isScreenshot;
  JunkKind junk;
  bool classified;
  String? sha256;

  Map<String, Object?> toMap() => {
        'asset_id': assetId,
        'kind': kind,
        'title': title,
        'path': path,
        'size_bytes': sizeBytes,
        'modified': modified,
        'created': created,
        'duration': duration,
        'is_screenshot': isScreenshot ? 1 : 0,
        'junk': junk.name,
        'classified': classified ? 1 : 0,
        'sha256': sha256,
      };

  factory MediaIndexEntry.fromMap(Map<String, Object?> m) => MediaIndexEntry(
        assetId: m['asset_id'] as String,
        kind: m['kind'] as String,
        title: m['title'] as String?,
        path: m['path'] as String?,
        sizeBytes: m['size_bytes'] as int,
        modified: m['modified'] as int,
        created: m['created'] as int,
        duration: m['duration'] as int,
        isScreenshot: (m['is_screenshot'] as int) == 1,
        junk: JunkKind.parse(m['junk'] as String?),
        classified: (m['classified'] as int) == 1,
        sha256: m['sha256'] as String?,
      );
}
