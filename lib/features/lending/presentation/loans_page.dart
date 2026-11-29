import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_widgets.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/loan_repository.dart';

enum _Tab { active, overdue, returned }

class LoansPage extends ConsumerStatefulWidget {
  const LoansPage({super.key});

  @override
  ConsumerState<LoansPage> createState() => _LoansPageState();
}

class _LoansPageState extends ConsumerState<LoansPage> {
  _Tab _tab = _Tab.active;

  @override
  Widget build(BuildContext context) {
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: const AppTopBar(title: 'Lending tracker'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.loanEdit),
        icon: const Icon(Icons.handshake_rounded),
        label: const Text('Lend an item'),
      ),
      body: AsyncView(
        value: ref.watch(loansProvider),
        data: (all) {
          final overdue = all.where((l) => isLoanOverdue(l)).toList();
          final active = all.where((l) => l.returnedOn == null).toList();
          final returned = all.where((l) => l.returnedOn != null).toList()..sort((a, b) => b.returnedOn!.compareTo(a.returnedOn!));
          final list = switch (_tab) { _Tab.active => active, _Tab.overdue => overdue, _Tab.returned => returned };
          return ListView(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, 120),
            children: [
              FilterSegments<_Tab>(
                segments: [(_Tab.active, 'Active', active.length), (_Tab.overdue, 'Overdue', overdue.length), (_Tab.returned, 'Returned', returned.length)],
                value: _tab,
                onChanged: (t) => setState(() => _tab = t),
              ),
              const SizedBox(height: AppSpacing.md),
              if (list.isEmpty)
                EmptyStateWidget(
                  compact: true,
                  icon: Icons.handshake_outlined,
                  title: switch (_tab) {
                    _Tab.active => 'Nothing is lent out',
                    _Tab.overdue => 'No overdue items',
                    _Tab.returned => 'No returned items yet',
                  },
                  message: 'Keep track of what friends and family borrowed and get reminded when it’s due back.',
                  actionLabel: _tab == _Tab.active ? 'Lend an item' : null,
                  onAction: _tab == _Tab.active ? () => context.push(Routes.loanEdit) : null,
                )
              else
                for (final l in list) Padding(padding: const EdgeInsets.only(bottom: AppSpacing.sm), child: _LoanCard(loan: l)),
            ],
          );
        },
      ),
    );
  }
}

class _LoanCard extends ConsumerWidget {
  const _LoanCard({required this.loan});
  final Loan loan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final item = ref.watch(itemViewProvider(loan.itemId));
    final repo = ref.read(loanRepositoryProvider);
    final returned = loan.returnedOn != null;
    return AppCard(
      onTap: () => context.push('${Routes.loanEdit}?id=${loan.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          item != null ? ItemThumb(view: item, size: 52) : const IconTile(icon: Icons.inventory_2_rounded, size: 52),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item?.name ?? 'Deleted item', style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Row(children: [
                Icon(Icons.person_rounded, size: 14, color: c.textSecondary),
                const SizedBox(width: 4),
                Flexible(child: Text(loan.borrowerName, style: context.text.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) async {
              if (v == 'item' && item != null) context.push(Routes.item(item.id));
              if (v == 'delete') {
                final ok = await ConfirmationDialog.show(context,
                    title: 'Delete this record?', message: 'The lending record will be removed.', confirmLabel: 'Delete', destructive: true);
                if (ok && context.mounted) await runGuarded(context, () => repo.delete(loan.id), success: 'Record deleted');
              }
            },
            itemBuilder: (_) => [
              if (item != null) const PopupMenuItem(value: 'item', child: Text('Open item')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          StatusPill(label: 'Lent ${Fmt.date(loan.lentOn)}', icon: Icons.outbox_rounded, dense: true),
          if (returned)
            StatusPill.success(context, 'Returned ${Fmt.date(loan.returnedOn)}', icon: Icons.check_rounded)
          else if (loan.dueOn != null)
            DuePill(due: loan.dueOn!, soonDays: 3, prefix: 'Due')
          else
            StatusPill(label: 'No return date', dense: true, background: c.surfaceMuted, color: c.textSecondaryStrong),
        ]),
        if (!returned) ...[
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => runGuarded(context, () => repo.markReturned(loan.id), success: 'Marked as returned'),
              icon: const Icon(Icons.assignment_return_rounded),
              label: const Text('Mark returned'),
            ),
          ),
        ],
      ]),
    );
  }
}
