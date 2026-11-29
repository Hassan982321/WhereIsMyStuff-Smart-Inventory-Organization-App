import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/data/history_writer.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../profile/presentation/widgets/user_avatar.dart';
import '../../data/activity_feed.dart';

class ActivityFeedPage extends ConsumerStatefulWidget {
  const ActivityFeedPage({super.key});

  @override
  ConsumerState<ActivityFeedPage> createState() => _ActivityFeedPageState();
}

class _ActivityFeedPageState extends ConsumerState<ActivityFeedPage> {
  String? _actor;
  bool _sharedOnly = false;

  static IconData _icon(String event) => switch (event) {
        HistoryEvents.created => Icons.add_circle_rounded,
        HistoryEvents.moved => Icons.move_down_rounded,
        HistoryEvents.updated => Icons.edit_rounded,
        HistoryEvents.favorited || HistoryEvents.unfavorited => Icons.favorite_rounded,
        HistoryEvents.markedMissing => Icons.help_rounded,
        HistoryEvents.found => Icons.check_circle_rounded,
        HistoryEvents.deleted => Icons.delete_rounded,
        HistoryEvents.archived => Icons.archive_rounded,
        HistoryEvents.lent || HistoryEvents.returned => Icons.handshake_rounded,
        HistoryEvents.photoAdded => Icons.photo_camera_rounded,
        _ => Icons.history_rounded,
      };

  String _dayLabel(DateTime d) {
    final l = d.toLocal();
    final now = DateTime.now();
    final day = DateTime(l.year, l.month, l.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return DateFormat.EEEE().format(l);
    return Fmt.date(l);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final me = ref.watch(sessionProvider).userId;
    final actors = ref.watch(activityActorsProvider).value ?? const [];
    final entries = ref.watch(activityProvider(ActivityFilter(actorId: _actor, sharedHomesOnly: _sharedOnly)));

    return PageScaffold(
      title: 'Family activity',
      subtitle: 'Only changes you’re allowed to see',
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            FilterChip(
              label: const Text('Shared homes'),
              selected: _sharedOnly,
              avatar: Icon(Icons.group_rounded, size: 16, color: _sharedOnly ? c.onPrimary : c.textSecondary),
              labelStyle: context.text.labelMedium?.copyWith(color: _sharedOnly ? c.onPrimary : c.textPrimary),
              onSelected: (v) => setState(() => _sharedOnly = v),
            ),
            const SizedBox(width: AppSpacing.xs),
            ChoiceChip(
              label: const Text('Everyone'),
              selected: _actor == null,
              labelStyle: context.text.labelMedium?.copyWith(color: _actor == null ? c.onPrimary : c.textPrimary),
              onSelected: (_) => setState(() => _actor = null),
            ),
            for (final (id, name) in actors) ...[
              const SizedBox(width: AppSpacing.xs),
              ChoiceChip(
                label: Text(id == me ? 'You' : name),
                selected: _actor == id,
                labelStyle: context.text.labelMedium?.copyWith(color: _actor == id ? c.onPrimary : c.textPrimary),
                onSelected: (_) => setState(() => _actor = id),
              ),
            ],
          ]),
        ),
        Expanded(
          child: AsyncView<List<HistoryEntry>>(
            value: entries,
            data: (list) {
              if (list.isEmpty) {
                return const EmptyStateWidget(
                  icon: Icons.timeline_rounded,
                  title: 'No activity yet',
                  message: 'When you or your household add, edit or move belongings, it shows up here.',
                );
              }
              final groups = groupBy(list, (HistoryEntry e) => _dayLabel(e.occurredAt));
              return ListView(
                padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                children: [
                  for (final g in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs, left: 4),
                      child: Text(g.key.toUpperCase(), style: context.text.labelSmall?.copyWith(letterSpacing: 0.8)),
                    ),
                    AppCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(children: [
                        for (final e in g.value)
                          ListTile(
                            onTap: e.event == HistoryEvents.deleted ? null : () => context.push(Routes.item(e.itemId)),
                            leading: Stack(clipBehavior: Clip.none, children: [
                              UserAvatar(radius: 20, name: e.actorId == me ? 'You' : (e.actorName ?? 'Someone')),
                              Positioned(
                                right: -4,
                                bottom: -4,
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                                  child: Icon(_icon(e.event), size: 14, color: c.primary),
                                ),
                              ),
                            ]),
                            title: Text.rich(TextSpan(children: [
                              TextSpan(text: e.actorId == me ? 'You' : (e.actorName ?? 'Someone'), style: context.text.titleSmall),
                              TextSpan(text: ' ${activitySentence(e)}', style: context.text.bodyMedium),
                            ])),
                            subtitle: Text(
                              [
                                if (e.event == HistoryEvents.moved && e.toPath != null) '→ ${e.toPath}',
                                Fmt.time(e.occurredAt),
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ]),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ]),
    );
  }
}
