import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../data/history_providers.dart';
import '../../domain/history_format.dart';

/// Chronological activity timeline of one item.
class ItemHistoryPage extends ConsumerWidget {
  const ItemHistoryPage({super.key, required this.itemId});
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(itemViewProvider(itemId));
    final history = ref.watch(itemHistoryProvider(itemId));
    return Scaffold(
      appBar: AppTopBar(title: 'History', subtitle: view?.name),
      body: AsyncView<List<HistoryEntry>>(
        value: history,
        data: (entries) {
          if (entries.isEmpty) {
            return const EmptyStateWidget(icon: Icons.history_rounded, title: 'No history yet', message: 'Changes to this item will appear here.');
          }
          final days = groupBy(entries, (HistoryEntry e) {
            final l = e.occurredAt.toLocal();
            return DateTime(l.year, l.month, l.day);
          });
          return ListView(
            padding: EdgeInsets.fromLTRB(AppSpacing.screen(context), AppSpacing.xs, AppSpacing.screen(context), AppSpacing.xxl),
            children: [
              for (final day in days.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
                  child: Text(_dayLabel(day.key), style: context.text.labelSmall?.copyWith(letterSpacing: 0.6)),
                ),
                for (var i = 0; i < day.value.length; i++)
                  HistoryTimelineTile(entry: day.value[i], isLast: i == day.value.length - 1),
              ],
            ],
          );
        },
      ),
    );
  }

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'TODAY';
    if (diff == 1) return 'YESTERDAY';
    return Fmt.date(d).toUpperCase();
  }
}

/// One entry with dot + connector line.
class HistoryTimelineTile extends StatelessWidget {
  const HistoryTimelineTile({super.key, required this.entry, this.isLast = false});
  final HistoryEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = HistoryFormat.style(entry.event);
    final (fg, bg) = switch (style.tone) {
      1 => (c.success, c.successContainer),
      2 => (c.onWarningContainer, c.warningContainer),
      3 => (c.errorStrong, c.errorContainer),
      4 => (c.info, c.infoContainer),
      _ => (c.onSecondary, c.secondary),
    };
    final changes = HistoryFormat.changes(entry);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                  child: Icon(style.icon, size: 18, color: fg),
                ),
                if (!isLast) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 4), color: c.border)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md, top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(HistoryFormat.title(entry), style: context.text.titleSmall),
                  for (final ch in changes) Padding(padding: const EdgeInsets.only(top: 2), child: Text(ch, style: context.text.bodySmall)),
                  const SizedBox(height: 4),
                  Tooltip(
                    message: Fmt.dateTime(entry.occurredAt),
                    child: Text(
                      '${entry.actorName ?? 'Someone'} · ${Fmt.time(entry.occurredAt)}',
                      style: context.text.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
