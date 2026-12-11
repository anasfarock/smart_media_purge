import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/index/media_index_models.dart';
import 'junk_controller.dart';

class JunkScreen extends StatelessWidget {
  const JunkScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<JunkController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Screenshot & video junk')),
      body: _body(context, c),
      bottomNavigationBar: c.status == JunkStatus.done && c.items.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: c.selected.isEmpty ? null : () => _confirm(context, c),
                  label: Text(
                      'Delete ${c.selected.length} selected - free ${formatBytes(c.selectedBytes)}'),
                ),
              ),
            )
          : null,
    );
  }

  Widget _body(BuildContext context, JunkController c) {
    switch (c.status) {
      case JunkStatus.idle:
        return _msg(Icons.screenshot_rounded, 'Find screenshot junk',
            'Detects old payment/order confirmations, temporary QR codes, big screen recordings and cached clips - all on device.',
            FilledButton(onPressed: c.scan, child: const Text('Scan storage')));
      case JunkStatus.scanning:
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
      case JunkStatus.permissionDenied:
        return _msg(Icons.lock_outline, 'Permission needed',
            'Allow access to photos and videos to scan.',
            FilledButton(onPressed: PhotoManager.openSetting, child: const Text('Open settings')));
      case JunkStatus.error:
        return _msg(Icons.error_outline, 'Scan stopped', c.error ?? '',
            FilledButton(onPressed: c.scan, child: const Text('Retry')));
      case JunkStatus.done:
        return Column(children: [
          _summary(context, c),
          _filters(c),
          Expanded(
            child: c.visible.isEmpty
                ? const Center(child: Text('No junk found here'))
                : GridView.builder(
                    padding: const EdgeInsets.all(8),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
                    itemCount: c.visible.length,
                    itemBuilder: (_, i) => _tile(context, c, c.visible[i]),
                  ),
          ),
        ]);
    }
  }

  Widget _summary(BuildContext context, JunkController c) {
    final d = c.delta;
    final junk = c.items.fold<int>(0, (s, e) => s + e.sizeBytes);
    String change(int? v) => v == null
        ? 'first scan'
        : v == 0
            ? 'no change'
            : '${v > 0 ? '+' : '-'}${formatBytes(v.abs())} since last scan';
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${formatBytes(junk)} of junk',
              style: Theme.of(context).textTheme.titleLarge),
          if (d != null) ...[
            Text('Library ${formatBytes(d.totalBytes)} (${change(d.totalChange)})'),
            Text('Junk ${change(d.junkChange)}'),
          ],
        ]),
      ),
    );
  }

  Widget _filters(JunkController c) => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                  label: const Text('All'),
                  selected: c.filter == null,
                  onSelected: (_) => c.setFilter(null)),
            ),
            for (final k in JunkKind.values.skip(1))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                    label: Text('${k.label} ${formatBytes(c.bytesOf(k))}'),
                    selected: c.filter == k,
                    onSelected: (_) => c.setFilter(k)),
              ),
            TextButton(onPressed: c.selectAllVisible, child: const Text('Select all')),
          ],
        ),
      );

  Widget _tile(BuildContext context, JunkController c, MediaIndexEntry e) {
    final asset = c.assets[e.assetId];
    final marked = c.selected.contains(e.assetId);
    return GestureDetector(
      onTap: () => c.toggle(e.assetId),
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
        Positioned(
          left: 4,
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            color: Colors.black54,
            child: Text('${e.junk.label} - ${formatBytes(e.sizeBytes)}',
                style: const TextStyle(color: Colors.white, fontSize: 10)),
          ),
        ),
        if (marked)
          Container(
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.black.withValues(alpha: 0.45)),
            child: const Icon(Icons.check_circle, color: Colors.white),
          ),
      ]),
    );
  }

  Future<void> _confirm(BuildContext context, JunkController c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete selected files?'),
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
