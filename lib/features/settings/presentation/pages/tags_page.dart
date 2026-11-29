import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/data/category_repository.dart';

class TagsPage extends ConsumerWidget {
  const TagsPage({super.key});

  Future<void> _rename(BuildContext context, WidgetRef ref, Tag tag) async {
    final name = await promptText(context, title: 'Rename tag', initial: tag.name, label: 'Tag name');
    if (name == null || name == tag.name || !context.mounted) return;
    await runGuarded(context, () => ref.read(categoryRepositoryProvider).renameTag(tag.id, name), success: 'Tag renamed');
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Tag tag, int count) async {
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Delete “${tag.name}”?',
      message: count == 0 ? 'No items use this tag.' : 'It will be removed from ${Fmt.plural(count, 'item')}. The items are kept.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok && context.mounted) {
      await runGuarded(context, () => ref.read(categoryRepositoryProvider).deleteTag(tag.id), success: 'Tag deleted');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final catalog = ref.watch(catalogValueProvider);
    final counts = <String, int>{};
    for (final v in catalog.active) {
      for (final t in v.tags) {
        counts[t.id] = (counts[t.id] ?? 0) + 1;
      }
    }
    return PageScaffold(
      title: 'Tags',
      subtitle: 'Tags are created when you add them to an item',
      body: catalog.tags.isEmpty
          ? const EmptyStateWidget(
              icon: Icons.sell_rounded,
              title: 'No tags yet',
              message: 'Add tags like “winter”, “travel” or “important” while editing an item to find things faster.',
            )
          : ListView(
              padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xxl),
              children: [
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (final t in catalog.tags)
                      ListTile(
                        leading: IconTile.tinted(Icons.sell_rounded, c.primary, size: 36),
                        title: Text(t.name, style: context.text.titleSmall),
                        subtitle: Text(Fmt.plural(counts[t.id] ?? 0, 'item')),
                        onTap: () => _rename(context, ref, t),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Tag actions',
                          onSelected: (a) => a == 'rename' ? _rename(context, ref, t) : _delete(context, ref, t, counts[t.id] ?? 0),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'rename', child: Text('Rename')),
                            PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      ),
                  ]),
                ),
              ],
            ),
    );
  }
}
