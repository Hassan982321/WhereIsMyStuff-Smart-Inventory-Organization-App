import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/favorite_button.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../data/catalog_provider.dart';
import '../../data/item_repository.dart';
import '../../domain/catalog.dart';
import '../widgets/details/detail_sections.dart';
import '../widgets/details/missing_panel.dart';
import '../widgets/details/photo_header.dart';
import '../widgets/item_actions.dart';

enum _Menu { edit, move, duplicate, share, qr, history, missing, lend, reminder, archive, delete }

class ItemDetailsPage extends ConsumerStatefulWidget {
  const ItemDetailsPage({super.key, required this.itemId});
  final String itemId;

  @override
  ConsumerState<ItemDetailsPage> createState() => _ItemDetailsPageState();
}

class _ItemDetailsPageState extends ConsumerState<ItemDetailsPage> {
  bool _viewRecorded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_viewRecorded) return;
      _viewRecorded = true;
      ref.read(itemRepositoryProvider).recordView(widget.itemId).ignore();
    });
  }

  Future<void> _onMenu(_Menu m, ItemView v) async {
    final repo = ref.read(itemRepositoryProvider);
    switch (m) {
      case _Menu.edit:
        context.push(Routes.editItem(v.id));
      case _Menu.move:
        await ItemActions.move(context, ref, [v.id], title: 'Move ${v.name} to…');
      case _Menu.duplicate:
        final ok = await runGuarded(context, () async {
          final id = await repo.duplicate(v);
          if (mounted) context.push(Routes.editItem(id));
        });
        if (ok && mounted) AppFeedback.success(context, 'Copy created');
      case _Menu.share:
        final lines = [
          v.name,
          if (v.category != null) 'Category: ${v.category!.name}',
          'Location: ${v.pathText}',
          if (v.item.description != null) v.item.description!,
          '— shared from WhereIsMyStuff',
        ];
        await SharePlus.instance.share(ShareParams(text: lines.join('\n'), subject: v.name));
      case _Menu.qr:
        context.push(Routes.qrCode('item', v.id));
      case _Menu.history:
        context.push(Routes.itemHistory(v.id));
      case _Menu.missing:
        if (v.isMissing) {
          await runGuarded(context, () => repo.markFound(v.id), success: 'Marked as found');
        } else {
          final ok = await ConfirmationDialog.show(
            context,
            title: 'Mark as missing?',
            message: 'We’ll keep its last known location and help you look for it.',
            confirmLabel: 'Mark missing',
            icon: Icons.help_outline_rounded,
          );
          if (ok && mounted) await runGuarded(context, () => repo.markMissing(v.id), success: 'Marked as missing');
        }
      case _Menu.lend:
        context.push('${Routes.loanEdit}?item=${v.id}');
      case _Menu.reminder:
        context.push('${Routes.reminderEdit}?item=${v.id}');
      case _Menu.archive:
        await ItemActions.archive(context, ref, [v.id], !v.isArchived);
      case _Menu.delete:
        final deleted = await ItemActions.delete(context, ref, [v.id]);
        if (deleted && mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(catalogProvider);
    final view = ref.watch(itemViewProvider(widget.itemId));
    final c = context.colors;
    final h = AppSpacing.screen(context);

    if (view == null) {
      return Scaffold(
        appBar: AppBar(),
        body: async.isLoading
            ? const LoadingWidget()
            : EmptyStateWidget(
                icon: Icons.search_off_rounded,
                title: 'Item not found',
                message: 'This item may have been deleted permanently.',
                actionLabel: 'Back to My Items',
                onAction: () => context.go(Routes.items),
              ),
      );
    }

    if (view.isDeleted) {
      return Scaffold(
        appBar: AppBar(title: Text(view.name)),
        body: EmptyStateWidget(
          icon: Icons.delete_outline_rounded,
          title: 'This item is in Recently deleted',
          message: 'Restore it to see and edit it again.',
          actionLabel: 'Restore',
          onAction: () => runGuarded(context, () => ref.read(itemRepositoryProvider).restore([view.id]), success: 'Item restored'),
        ),
      );
    }

    final i = view.item;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            stretch: true,
            expandedHeight: 340,
            backgroundColor: c.background,
            foregroundColor: c.textPrimary,
            leading: Padding(
              padding: const EdgeInsets.all(6),
              child: _GlassButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => context.pop()),
            ),
            actions: [
              FavoriteButton(
                isFavorite: view.isFavorite,
                filledBackground: true,
                onChanged: (v) => ref.read(itemRepositoryProvider).setFavorite(view.id, v),
              ),
              PopupMenuButton<_Menu>(
                tooltip: 'More actions',
                icon: const _GlassButton(icon: Icons.more_vert_rounded, tooltip: 'More actions'),
                onSelected: (m) => _onMenu(m, view),
                itemBuilder: (_) => [
                  _item(_Menu.edit, Icons.edit_rounded, 'Edit'),
                  _item(_Menu.move, Icons.drive_file_move_rounded, 'Move'),
                  _item(_Menu.duplicate, Icons.copy_all_rounded, 'Duplicate'),
                  _item(_Menu.share, Icons.share_rounded, 'Share'),
                  _item(_Menu.qr, Icons.qr_code_rounded, 'QR code'),
                  _item(_Menu.history, Icons.history_rounded, 'History'),
                  _item(_Menu.missing, view.isMissing ? Icons.check_circle_rounded : Icons.help_outline_rounded, view.isMissing ? 'I found it' : 'Mark as missing'),
                  if (view.activeLoan == null) _item(_Menu.lend, Icons.handshake_rounded, 'Lend to someone'),
                  _item(_Menu.reminder, Icons.notifications_active_rounded, 'Add reminder'),
                  _item(_Menu.archive, view.isArchived ? Icons.unarchive_rounded : Icons.archive_rounded, view.isArchived ? 'Unarchive' : 'Archive'),
                  _item(_Menu.delete, Icons.delete_rounded, 'Delete', destructive: true),
                ],
              ),
              const SizedBox(width: 4),
            ],
            flexibleSpace: FlexibleSpaceBar(
              stretchModes: const [StretchMode.zoomBackground],
              background: ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadius.xl)),
                child: PhotoHeader(view: view),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.lg, h, AppSpacing.lg),
            sliver: SliverList.list(children: [
              Text(view.name, style: context.text.headlineSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (view.category != null) StatusPill(label: view.category!.name, background: Color(view.category!.color).withValues(alpha: 0.14), color: Color(view.category!.color)),
                if (i.quantity > 1) StatusPill(label: '×${i.quantity}'),
                if (view.isMissing) StatusPill.error(context, 'Missing', icon: Icons.help_rounded),
                if (view.isArchived) const StatusPill(label: 'Archived', icon: Icons.archive_rounded),
              ]),
              const SizedBox(height: AppSpacing.md),
              if (view.isMissing) MissingPanel(view: view),
              LocationCard(view: view),
              if (view.activeLoan != null) ...[
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  color: c.infoContainer,
                  onTap: () => context.push(Routes.loans),
                  child: Row(children: [
                    Icon(Icons.handshake_rounded, color: c.info),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text('Lent to ${view.activeLoan!.borrowerName}', style: context.text.titleSmall?.copyWith(color: c.info))),
                    Icon(Icons.chevron_right_rounded, color: c.info),
                  ]),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              ItemInfoSections(view: view),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.sm),
          child: Row(children: [
            Expanded(
              child: TonalButton(label: 'Move', icon: Icons.drive_file_move_rounded, onPressed: () => ItemActions.move(context, ref, [view.id], title: 'Move ${view.name} to…')),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: PrimaryButton(label: 'Edit', icon: Icons.edit_rounded, onPressed: () => context.push(Routes.editItem(view.id)))),
          ]),
        ),
      ),
    );
  }

  PopupMenuItem<_Menu> _item(_Menu v, IconData icon, String label, {bool destructive = false}) {
    final c = context.colors;
    return PopupMenuItem(
      value: v,
      child: Row(children: [
        Icon(icon, size: 20, color: destructive ? c.errorStrong : c.textSecondary),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: destructive ? c.errorStrong : null)),
      ]),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.tooltip, this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.94), shape: BoxShape.circle),
      child: Icon(icon, size: 20, color: const Color(0xFF202923)),
    );
    if (onTap == null) return child;
    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: GestureDetector(onTap: onTap, child: Center(child: child)),
    );
  }
}
