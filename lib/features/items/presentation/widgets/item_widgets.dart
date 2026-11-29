import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/services/remote_files.dart';
import '../../../../core/sync/sync_tables.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/favorite_button.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/widgets/pressable_scale.dart';
import '../../data/item_repository.dart';
import '../../domain/catalog.dart';

/// Shows a stored image: the local file when present, otherwise a signed URL
/// from private cloud storage, otherwise [placeholder].
class StoredImage extends ConsumerWidget {
  const StoredImage({
    super.key,
    required this.localPath,
    required this.storagePath,
    required this.placeholder,
    this.bucket = StorageBuckets.itemImages,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final String? localPath;
  final String? storagePath;
  final String bucket;
  final Widget placeholder;
  final BoxFit fit;

  /// Decode width in physical pixels (keeps memory low for thumbnails).
  final int? cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (localPath != null && File(localPath!).existsSync()) {
      return Image.file(
        File(localPath!),
        fit: fit,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    if (storagePath == null) return placeholder;
    return FutureBuilder<String?>(
      future: ref.read(remoteFilesProvider).signedUrl(bucket, storagePath!),
      builder: (context, snap) {
        final url = snap.data;
        if (url == null) return placeholder;
        return CachedNetworkImage(
          imageUrl: url,
          cacheKey: '$bucket/$storagePath',
          fit: fit,
          memCacheWidth: cacheWidth,
          placeholder: (_, _) => placeholder,
          errorWidget: (_, _, _) => placeholder,
        );
      },
    );
  }
}

/// Placeholder for items without photos: category icon on a tinted tile.
class CategoryPlaceholder extends StatelessWidget {
  const CategoryPlaceholder({super.key, this.category, this.iconSize = 32});
  final Category? category;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final accent = Color(category?.color ?? 0xFF778078);
    return Container(
      color: accent.withValues(alpha: context.isDark ? 0.22 : 0.12),
      alignment: Alignment.center,
      child: Icon(AppIcons.of(category?.icon), size: iconSize, color: accent),
    );
  }
}

/// Square item thumbnail (cover photo or category placeholder).
class ItemThumb extends StatelessWidget {
  const ItemThumb({super.key, required this.view, this.size = 56, this.radius = AppRadius.sm});
  final ItemView view;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cover = view.cover;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: StoredImage(
          localPath: cover?.localPath,
          storagePath: cover?.storagePath,
          cacheWidth: (size * dpr).round(),
          placeholder: CategoryPlaceholder(category: view.category, iconSize: size * 0.42),
        ),
      ),
    );
  }
}

/// Image-first grid card used in My Items, favorites, search and dashboards.
class ItemGridCard extends ConsumerWidget {
  const ItemGridCard({super.key, required this.view, required this.onTap, this.onLongPress, this.selected = false, this.selectionMode = false});

  final ItemView view;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool selectionMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final b = Theme.of(context).brightness;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cover = view.cover;
    return Semantics(
      button: true,
      selected: selected,
      label: '${view.name}, ${view.pathText}${view.isFavorite ? ', favorite' : ''}',
      child: PressableScale(
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: AppRadius.lgAll,
            border: Border.all(
              color: selected ? c.primary : (b == Brightness.dark ? c.border : Colors.transparent),
              width: selected ? 2 : 1,
            ),
            boxShadow: AppShadows.sm(b),
          ),
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: AppRadius.mdAll,
                      child: StoredImage(
                        localPath: cover?.localPath,
                        storagePath: cover?.storagePath,
                        cacheWidth: (220 * dpr).round(),
                        placeholder: CategoryPlaceholder(category: view.category, iconSize: 40),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: selectionMode
                          ? Padding(
                              padding: const EdgeInsets.all(8),
                              child: _SelectDot(selected: selected),
                            )
                          : FavoriteButton(
                              isFavorite: view.isFavorite,
                              filledBackground: true,
                              size: 18,
                              onChanged: (v) => ref.read(itemRepositoryProvider).setFavorite(view.id, v),
                            ),
                    ),
                    if (view.isMissing || view.activeLoan != null || view.item.quantity > 1)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: Wrap(spacing: 4, children: [
                          if (view.isMissing) StatusPill.error(context, 'Missing', icon: Icons.help_rounded),
                          if (view.activeLoan != null) StatusPill.info(context, 'Lent', icon: Icons.handshake_rounded),
                          if (view.item.quantity > 1)
                            StatusPill(label: '×${view.item.quantity}', dense: true, background: c.surface.withValues(alpha: 0.92)),
                        ]),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(view.name, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    LocationPathText(segments: view.path.length > 2 ? view.path.sublist(view.path.length - 2) : view.path),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectDot extends StatelessWidget {
  const _SelectDot({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? c.primary : Colors.white.withValues(alpha: 0.9),
        border: Border.all(color: selected ? c.primary : c.border, width: 2),
      ),
      child: selected ? Icon(Icons.check_rounded, size: 16, color: c.onPrimary) : null,
    );
  }
}

/// Compact list row for an item.
class ItemListTile extends ConsumerWidget {
  const ItemListTile({
    super.key,
    required this.view,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
    this.selectionMode = false,
    this.trailing,
    this.subtitle,
  });

  final ItemView view;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool selectionMode;
  final Widget? trailing;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: '${view.name}, ${view.pathText}',
      excludeSemantics: true,
      child: Material(
        color: selected ? c.secondary : Colors.transparent,
        borderRadius: AppRadius.mdAll,
        child: InkWell(
          borderRadius: AppRadius.mdAll,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Row(
              children: [
                if (selectionMode) ...[_SelectDot(selected: selected), const SizedBox(width: AppSpacing.sm)],
                ItemThumb(view: view),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Flexible(child: Text(view.name, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        if (view.isMissing) ...[const SizedBox(width: 6), StatusPill.error(context, 'Missing')],
                        if (view.activeLoan != null) ...[const SizedBox(width: 6), StatusPill.info(context, 'Lent')],
                      ]),
                      const SizedBox(height: 4),
                      subtitle ?? LocationPathText(segments: view.path),
                    ],
                  ),
                ),
                trailing ??
                    (selectionMode
                        ? const SizedBox.shrink()
                        : FavoriteButton(
                            isFavorite: view.isFavorite,
                            onChanged: (v) => ref.read(itemRepositoryProvider).setFavorite(view.id, v),
                          )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal carousel card (dashboard rows).
class ItemCarouselCard extends StatelessWidget {
  const ItemCarouselCard({super.key, required this.view, required this.onTap, this.width = 150});
  final ItemView view;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cover = view.cover;
    return SizedBox(
      width: width,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(6),
        semanticLabel: '${view.name}, ${view.pathText}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1.15,
              child: ClipRRect(
                borderRadius: AppRadius.mdAll,
                child: StoredImage(
                  localPath: cover?.localPath,
                  storagePath: cover?.storagePath,
                  cacheWidth: (width * dpr).round(),
                  placeholder: CategoryPlaceholder(category: view.category, iconSize: 34),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(view.name, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    view.path.isEmpty ? 'No location' : view.path.last,
                    style: context.text.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aspect ratio for grids of [ItemGridCard]: a square photo plus a text block
/// that grows with the user's font size, so cards never clip at large text.
double itemGridCardAspect(BuildContext context, {double spacing = AppSpacing.sm}) {
  final cols = gridColumns(context);
  final width = MediaQuery.sizeOf(context).width.clamp(0, 840) - 2 * AppSpacing.screen(context);
  final cell = (width - spacing * (cols - 1)) / cols;
  final text = MediaQuery.textScalerOf(context).scale(1);
  return cell / (cell + 6 + 60 * text);
}
