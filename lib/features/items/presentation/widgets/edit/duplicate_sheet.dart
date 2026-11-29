import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/widgets/app_buttons.dart';
import '../../../../../core/widgets/location_path_text.dart';
import '../../../domain/catalog.dart';
import '../item_widgets.dart';

enum DuplicateChoice { saveAnyway, viewExisting }

/// Warns about possible duplicates. Returns the choice (and the item to view).
Future<(DuplicateChoice, ItemView?)?> showDuplicateSheet(BuildContext context, List<ItemView> matches) {
  return showModalBottomSheet<(DuplicateChoice, ItemView?)>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final c = ctx.colors;
      final h = AppSpacing.screen(ctx);
      return Padding(
        padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.lg + MediaQuery.paddingOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c.warningContainer, shape: BoxShape.circle),
              child: Icon(Icons.content_copy_rounded, color: c.onWarningContainer),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text('You may already have this', style: ctx.text.titleLarge)),
          ]),
          const SizedBox(height: AppSpacing.xs),
          Text(
            matches.length == 1 ? 'A similar item is already saved. Is this the same thing?' : '${matches.length} similar items are already saved.',
            style: ctx.text.bodyMedium?.copyWith(color: c.textSecondaryStrong),
          ),
          const SizedBox(height: AppSpacing.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView(shrinkWrap: true, children: [
              for (final m in matches.take(5))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: ItemThumb(view: m, size: 48),
                  title: Text(m.name, style: ctx.text.titleSmall),
                  subtitle: LocationPathText(segments: m.path),
                  trailing: TextButton(onPressed: () => Navigator.pop(ctx, (DuplicateChoice.viewExisting, m)), child: const Text('View')),
                ),
            ]),
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(label: 'It’s different — save anyway', onPressed: () => Navigator.pop(ctx, (DuplicateChoice.saveAnyway, null))),
          const SizedBox(height: AppSpacing.xs),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Go back and edit')),
        ]),
      );
    },
  );
}
