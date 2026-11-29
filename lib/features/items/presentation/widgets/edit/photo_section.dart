import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/database/app_database.dart';
import '../../../../../core/services/image_service.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../domain/item_draft.dart';
import '../item_widgets.dart';

/// Horizontal strip of photos (existing + newly added) with add/remove/cover.
class PhotoStrip extends ConsumerStatefulWidget {
  const PhotoStrip({
    super.key,
    required this.kind,
    required this.existing,
    required this.added,
    required this.onAdd,
    required this.onRemoveExisting,
    required this.onRemoveAdded,
    this.onMakeCoverExisting,
    this.onMakeCoverAdded,
    this.large = false,
  });

  /// photo | receipt | warranty
  final String kind;
  final List<ItemImage> existing;
  final List<NewImage> added;
  final ValueChanged<List<NewImage>> onAdd;
  final ValueChanged<String> onRemoveExisting;
  final ValueChanged<int> onRemoveAdded;
  final ValueChanged<String>? onMakeCoverExisting;
  final ValueChanged<int>? onMakeCoverAdded;
  final bool large;

  @override
  ConsumerState<PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends ConsumerState<PhotoStrip> {
  bool _busy = false;

  Future<void> _pick(ImageSource? source) async {
    setState(() => _busy = true);
    try {
      final svc = ref.read(imageServiceProvider);
      final picked = source == null ? await svc.pickMultiple() : [?(await svc.pick(source))];
      if (picked.isNotEmpty) {
        widget.onAdd([
          for (final p in picked) NewImage(localPath: p.path, kind: widget.kind, bytes: p.bytes, width: p.width, height: p.height),
        ]);
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _chooseSource() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('Take a photo'), onTap: () {
            Navigator.pop(ctx);
            _pick(ImageSource.camera);
          }),
          ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('Choose from gallery'), onTap: () {
            Navigator.pop(ctx);
            _pick(null);
          }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = widget.large ? 120.0 : 92.0;
    final tiles = <Widget>[
      for (var i = 0; i < widget.existing.length; i++)
        _Tile(
          size: size,
          isCover: widget.onMakeCoverExisting != null && i == 0,
          image: StoredImage(
            localPath: widget.existing[i].localPath,
            storagePath: widget.existing[i].storagePath,
            cacheWidth: 360,
            placeholder: Container(color: c.surfaceMuted),
          ),
          onRemove: () => widget.onRemoveExisting(widget.existing[i].id),
          onMakeCover: widget.onMakeCoverExisting == null || i == 0 ? null : () => widget.onMakeCoverExisting!(widget.existing[i].id),
        ),
      for (var i = 0; i < widget.added.length; i++)
        _Tile(
          size: size,
          isCover: widget.onMakeCoverAdded != null && widget.existing.isEmpty && i == 0,
          image: Image.file(File(widget.added[i].localPath), fit: BoxFit.cover, cacheWidth: 360),
          onRemove: () => widget.onRemoveAdded(i),
          onMakeCover: widget.onMakeCoverAdded == null || (widget.existing.isEmpty && i == 0) ? null : () => widget.onMakeCoverAdded!(i),
        ),
    ];
    return SizedBox(
      height: size,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Semantics(
            button: true,
            label: widget.kind == 'photo' ? 'Add photos' : 'Add ${widget.kind} photo',
            child: InkWell(
              onTap: _busy ? null : _chooseSource,
              borderRadius: AppRadius.mdAll,
              child: Container(
                width: size,
                decoration: BoxDecoration(
                  color: c.secondary.withValues(alpha: 0.5),
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(color: c.primary.withValues(alpha: 0.35), width: 1.5),
                ),
                child: _busy
                    ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(widget.kind == 'photo' ? Icons.add_a_photo_rounded : Icons.receipt_long_rounded, color: c.primary),
                        const SizedBox(height: 6),
                        Text(widget.kind == 'photo' ? 'Add photo' : 'Add', style: context.text.labelMedium?.copyWith(color: c.primary)),
                      ]),
              ),
            ),
          ),
          for (final t in tiles) Padding(padding: const EdgeInsets.only(left: AppSpacing.xs), child: t),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.size, required this.image, required this.onRemove, this.onMakeCover, this.isCover = false});
  final double size;
  final Widget image;
  final VoidCallback onRemove;
  final VoidCallback? onMakeCover;
  final bool isCover;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(fit: StackFit.expand, children: [
        ClipRRect(borderRadius: AppRadius.mdAll, child: image),
        if (isCover)
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: c.primary, borderRadius: AppRadius.pillAll),
              child: Text('Cover', style: context.text.labelSmall?.copyWith(color: c.onPrimary)),
            ),
          ),
        Positioned(
          top: 2,
          right: 2,
          child: _MiniButton(icon: Icons.close_rounded, tooltip: 'Remove photo', onTap: onRemove),
        ),
        if (onMakeCover != null)
          Positioned(
            bottom: 2,
            right: 2,
            child: _MiniButton(icon: Icons.star_rounded, tooltip: 'Use as cover photo', onTap: onMakeCover!),
          ),
      ]),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.black.withValues(alpha: 0.55),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(6), child: Icon(icon, size: 16, color: Colors.white)),
          ),
        ),
      );
}
