import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../data/subscription_repository.dart';
import '../../domain/subscription_models.dart';
import 'subscription_page.dart';

final _adminListProvider = FutureProvider.autoDispose.family<List<PaymentRequest>, PaymentStatus?>(
  (ref, status) => ref.watch(subscriptionRepositoryProvider).adminRequests(status),
);

/// Admin-only payment verification. The server refuses every call from
/// non-admins (private.app_admins), so this screen grants nothing by itself.
class AdminPaymentsPage extends ConsumerWidget {
  const AdminPaymentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(isAppAdminProvider);
    return admin.when(
      loading: () => const PageScaffold(title: 'Payment verification', body: LoadingWidget()),
      error: (e, _) => PageScaffold(
        title: 'Payment verification',
        body: ErrorStateWidget(
          message: 'Couldn’t check admin access: ${friendlyError(e)}',
          onRetry: () => refreshAdminStatus(ref),
        ),
      ),
      data: (isAdmin) => !isAdmin
          ? const PageScaffold(
              title: 'Payment verification',
              body: EmptyStateWidget(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Admins only',
                message: 'This account is not a payment admin.',
              ),
            )
          : DefaultTabController(
              length: 3,
              child: PageScaffold(
                title: 'Payment verification',
                body: Column(
                  children: [
                    const TabBar(
                      tabs: [
                        Tab(text: 'Pending'),
                        Tab(text: 'Approved'),
                        Tab(text: 'Rejected'),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Expanded(
                      child: TabBarView(children: [for (final s in PaymentStatus.values) _RequestList(status: s)]),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _RequestList extends ConsumerWidget {
  const _RequestList({required this.status});
  final PaymentStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(_adminListProvider(status));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(_adminListProvider(status).future),
      child: list.when(
        loading: () => const SkeletonList(itemCount: 3),
        error: (e, _) => ListView(
          children: [
            ErrorStateWidget(message: friendlyError(e), onRetry: () => ref.invalidate(_adminListProvider(status))),
          ],
        ),
        data: (items) => items.isEmpty
            ? ListView(
                children: [
                  EmptyStateWidget(
                    icon: Icons.inbox_rounded,
                    title: status == PaymentStatus.pending
                        ? 'Nothing to verify'
                        : 'No ${status.label.toLowerCase()} payments',
                    message: status == PaymentStatus.pending
                        ? 'New payment requests appear here. Pull down to refresh.'
                        : '',
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (_, i) => _RequestCard(request: items[i]),
              ),
      ),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.request});
  final PaymentRequest request;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _busy = false;
  late final Future<String?> _url = ref
      .read(subscriptionRepositoryProvider)
      .screenshotUrl(widget.request.screenshotPath);

  void _refreshLists() {
    for (final s in PaymentStatus.values) {
      ref.invalidate(_adminListProvider(s));
    }
  }

  Future<void> _approve() async {
    final p = widget.request;
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Approve Rs. ${p.amount} from ${p.userEmail ?? 'this user'}?',
      message:
          'Only approve after you found transaction ${p.reference} for Rs. ${p.amount} in the ${p.method?.label ?? ''} account. '
          'Premium will be active for 30 days (added to any remaining time).',
      confirmLabel: 'Approve',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final until = await ref.read(subscriptionRepositoryProvider).review(p.id, approve: true);
      _refreshLists();
      if (mounted) AppFeedback.success(context, 'Approved — Premium until ${Fmt.date(until)}');
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final reason = await showDialog<String>(context: context, builder: (_) => const _RejectDialog());
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionRepositoryProvider).review(widget.request.id, approve: false, note: reason);
      _refreshLists();
      if (mounted) AppFeedback.success(context, 'Payment rejected');
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _zoom(String url) => showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: InteractiveViewer(
        child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.request;
    final c = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.userName?.isNotEmpty ?? false ? p.userName! : (p.userEmail ?? 'Deleted account'),
                      style: context.text.titleMedium,
                    ),
                    if (p.userEmail != null) Text(p.userEmail!, style: context.text.bodySmall),
                  ],
                ),
              ),
              paymentStatusPill(context, p.status),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          InfoRow(icon: Icons.account_balance_wallet_rounded, label: 'Method', value: p.method?.label ?? '—'),
          InfoRow(icon: Icons.payments_rounded, label: 'Amount', value: 'Rs. ${p.amount}'),
          InfoRow(icon: Icons.tag_rounded, label: 'Transaction ID', value: p.reference),
          InfoRow(icon: Icons.schedule_rounded, label: 'Submitted', value: Fmt.dateTime(p.createdAt)),
          if (p.currentExpiresAt != null)
            InfoRow(
              icon: Icons.event_available_rounded,
              label: 'Current Premium until',
              value: Fmt.date(p.currentExpiresAt),
            ),
          if (p.reviewedAt != null)
            InfoRow(icon: Icons.verified_rounded, label: 'Reviewed', value: Fmt.dateTime(p.reviewedAt)),
          if (p.note != null && p.note!.isNotEmpty) InfoRow(icon: Icons.notes_rounded, label: 'Note', value: p.note!),
          const SizedBox(height: AppSpacing.sm),
          FutureBuilder<String?>(
            future: _url,
            builder: (_, snap) {
              if (snap.connectionState != ConnectionState.done) return const SkeletonBox(height: 160);
              final url = snap.data;
              if (url == null) {
                return Text(
                  'No screenshot (removed or account deleted).',
                  style: context.text.bodySmall?.copyWith(color: c.errorStrong),
                );
              }
              return GestureDetector(
                onTap: () => _zoom(url),
                child: ClipRRect(
                  borderRadius: AppRadius.mdAll,
                  child: CachedNetworkImage(
                    imageUrl: url,
                    height: 200,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) =>
                        const SizedBox(height: 60, child: Center(child: Text('Screenshot unavailable'))),
                  ),
                ),
              );
            },
          ),
          if (p.status == PaymentStatus.pending) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(label: 'Reject', icon: Icons.close_rounded, onPressed: _busy ? null : _reject),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: PrimaryButton(
                    label: 'Approve',
                    icon: Icons.check_rounded,
                    isLoading: _busy,
                    onPressed: _approve,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _c = TextEditingController();
  static const _reasons = [
    'Transaction ID not found',
    'Amount is not Rs. 100',
    'Screenshot is unclear or does not match',
    'Payment sent to a different account',
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject payment'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('The user sees this reason and can submit again.'),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in _reasons) ActionChip(label: Text(r), onPressed: () => setState(() => _c.text = r)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _c,
            maxLength: 300,
            maxLines: 2,
            decoration: const InputDecoration(hintText: 'Reason'),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _c.text.trim().isEmpty ? null : () => Navigator.pop(context, _c.text.trim()),
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
