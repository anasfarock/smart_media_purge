import 'db/app_database.dart';
import 'index/media_indexer.dart';
import 'power/power_policy.dart';
import 'services/media_service.dart';
import 'services/tflite_embedder.dart';
import 'settings/app_settings.dart';
import '../features/faces/privacy_vault.dart';

/// Tiny service container created once at start-up.
class AppServices {
  AppServices({
    required this.db,
    required this.media,
    required this.imageEmbedder,
    required this.faceEmbedder,
    required this.vault,
    required this.settings,
    required this.power,
    required this.indexer,
  });

  final AppDatabase db;
  final MediaService media;
  final TfliteEmbedder imageEmbedder;
  final TfliteEmbedder faceEmbedder;
  final PrivacyVault vault;
  final AppSettings settings;
  final PowerPolicy power;
  final MediaIndexer indexer;

  static Future<AppServices> create() async {
    final db = await AppDatabase.open();
    final imageEmbedder = TfliteEmbedder(
      assetPath: 'assets/models/image_embedder.tflite',
      inputSize: 224,
      normalization: EmbedNorm.zeroToOne,
    );
    final faceEmbedder = TfliteEmbedder(
      assetPath: 'assets/models/mobilefacenet.tflite',
      inputSize: 112,
      normalization: EmbedNorm.signed128,
    );
    await Future.wait([imageEmbedder.load(), faceEmbedder.load()]);
    final settings = AppSettings(db);
    await settings.load();
    final media = MediaService();
    final power = PowerPolicy(settings);
    return AppServices(
      db: db,
      media: media,
      imageEmbedder: imageEmbedder,
      faceEmbedder: faceEmbedder,
      vault: PrivacyVault(),
      settings: settings,
      power: power,
      indexer: MediaIndexer(db, media, settings, power),
    );
  }
}
