import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import 'exact_duplicate_controller.dart';

class ExactDuplicatesScreen extends StatelessWidget {
  const ExactDuplicatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ExactDuplicateController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Exact file copies')),
      body: _body(context, c),
      bottomNavigationBar: c.status == ExactStatus.done && c.groups.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: c.selected.isEmpty ? null : () => _confirm(context, c),
                  label: Text(
                      'Delete ${c.selected.length} copies - free ${formatBytes(c.selectedBytes)}'),
                ),
              ),
            )
          : null,
    );
  }

  Widget _body(BuildContext context, ExactDuplicateController c) {
    switch (c.status) {
      case ExactStatus.idle:
        return _msg(Icons.fingerprint, 'Byte-for-byte duplicates',
            'SHA-256 matching across photos and videos. Slows down automatically on low battery.',
            FilledButton(onPressed: c.scan, child: const Text('Start scan')));
      case ExactStatus.scanning:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: c.progress),
              const SizedBox(height: 12),
              Text(c.message),
            ]),
          ),
        );
      case ExactStatus.permissionDenied:
        return _msg(Icons.lock_outline, 'Permission needed',
            'Allow access to photos and videos.',
            FilledButton(onPressed: PhotoManager.openSetting, child: const Text('Open settings')));
      case ExactStatus.error:
        return _msg(Icons.error_outline, 'Scan stopped', c.error ?? '',
            FilledButton(onPressed: c.scan, child: const Text('Retry')));
      case ExactStatus.done:
        if (c.groups.isEmpty) return const Center(child: Text('No exact duplicates'));
        return ListView.builder(
          itemCount: c.groups.length,
          itemBuilder: (_, i) {
            final g = c.groups[i];
            return Card(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('${g.items.length} identical files - free ${formatBytes(g.reclaimable)}'),
                  ),
                  SizedBox(
                    height: 130,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.all(8),
                      children: [
                        for (var k = 0; k < g.items.length; k++) _tile(context, c, g, k),
                      ],
                    ),
                  ),
                ]),
              ),
            );
          },
        );
    }
  }

  Widget _tile(BuildContext context, ExactDuplicateController c, ExactGroup g, int k) {
    final e = g.items[k];
    final asset = c.assets[e.assetId];
    final marked = c.selected.contains(e.assetId);
    return GestureDetector(
      onTap: () {
        if (!c.toggle(g, e.assetId)) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Keep at least one copy')));
        }
      },
      child: Container(
        width: 110,
        margin: const EdgeInsets.only(right: 8),
        child: Stack(fit: StackFit.expand, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: asset == null
                ? const ColoredBox(color: Colors.black12)
                : AssetEntityImage(asset,
                    isOriginal: false,
                    thumbnailSize: const ThumbnailSize.square(250),
                    fit: BoxFit.cover),
          ),
          if (k == 0)
            const Positioned(left: 4, top: 4, child: Chip(label: Text('KEEP'), visualDensity: VisualDensity.compact)),
          if (e.kind == 'video')
            const Positioned(right: 4, top: 4, child: Icon(Icons.videocam, color: Colors.white)),
          if (marked)
            Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: Colors.black.withValues(alpha: 0.45)),
              child: const Icon(Icons.delete, color: Colors.white),
            ),
        ]),
      ),
    );
  }

  Future<void> _confirm(BuildContext context, ExactDuplicateController c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete duplicate copies?'),
        content: Text('${c.selected.length} files (${formatBytes(c.selectedBytes)}).'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await c.deleteSelected();
  }

  Widget _msg(IconData icon, String title, String text, Widget action) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            action,
          ]),
        ),
      );
}
