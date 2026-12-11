import 'package:photo_manager/photo_manager.dart';

class MediaService {
  Future<bool> ensurePermission() async {
    final state = await PhotoManager.requestPermissionExtend();
    return state.hasAccess;
  }

  /// Every image and video (internal storage and SD card, via MediaStore).
  Future<List<AssetEntity>> loadAllMedia() async {
    final paths = await PhotoManager.getAssetPathList(
      type: RequestType.common,
      onlyAll: true,
      filterOption: FilterOptionGroup(
        orders: const [
          OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );
    if (paths.isEmpty) return [];
    final all = paths.first;
    final count = await all.assetCountAsync;
    if (count == 0) return [];
    return all.getAssetListRange(start: 0, end: count);
  }

  /// All images on the device, newest first.
  Future<List<AssetEntity>> loadImages() async {
    final paths = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      onlyAll: true,
      filterOption: FilterOptionGroup(
        orders: const [
          OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );
    if (paths.isEmpty) return [];
    final all = paths.first;
    final count = await all.assetCountAsync;
    if (count == 0) return [];
    return all.getAssetListRange(start: 0, end: count);
  }
}
