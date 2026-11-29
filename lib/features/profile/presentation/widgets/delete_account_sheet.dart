import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router/navigator_keys.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../data/profile_repository.dart';

/// Irreversible deletion: requires typing DELETE.
class DeleteAccountSheet extends ConsumerStatefulWidget {
  const DeleteAccountSheet({super.key});

  @override
  ConsumerState<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<DeleteAccountSheet> {
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final run = ref.read(accountDeletionProvider);
      final nav = Navigator.of(context);
      final guest = ref.read(sessionProvider).isGuest;
      await run();
      if (nav.mounted) nav.pop();
      // The app has moved to the sign-in screen; confirm with an app-wide message.
      rootMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(guest
              ? 'All data on this device was erased.'
              : 'Your account and personal data were deleted. Thank you for using WhereIsMyStuff.'),
        ));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final guest = ref.watch(sessionProvider).isGuest;
    final points = guest
        ? const [
            'Every item, room, container and photo on this device',
            'Reminders, loans, documents, shopping list and history',
            'This cannot be undone — export a backup first if needed',
          ]
        : const [
            'Your account and sign-in',
            'All homes, items, photos and documents you own (cloud and this device)',
            'Your household membership. If you own a household, ownership passes to the longest-standing admin (or member); a household with no one else is deleted.',
            'Items other members keep in your homes stay with them (unassigned)',
            'This cannot be undone — export a backup first if needed',
          ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: c.errorContainer, shape: BoxShape.circle),
            child: Icon(Icons.delete_forever_rounded, color: c.errorStrong, size: 32),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(guest ? 'Erase all data?' : 'Delete your account?', style: context.text.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.md),
        Text('This permanently deletes:', style: context.text.titleSmall),
        const SizedBox(height: AppSpacing.xs),
        for (final p in points)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.remove_circle_outline_rounded, size: 18, color: c.errorStrong),
              const SizedBox(width: AppSpacing.xs),
              Expanded(child: Text(p, style: context.text.bodyMedium)),
            ]),
          ),
        const SizedBox(height: AppSpacing.md),
        Text('Type DELETE to confirm', style: context.text.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        TextField(
          controller: _confirm,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'DELETE'),
          onChanged: (_) => setState(() {}),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(_error!, style: context.text.bodySmall?.copyWith(color: c.errorStrong)),
        ],
        const SizedBox(height: AppSpacing.lg),
        DestructiveButton(
          label: guest ? 'Erase everything' : 'Delete account permanently',
          isLoading: _busy,
          onPressed: _confirm.text.trim() == 'DELETE' ? _delete : null,
        ),
        const SizedBox(height: AppSpacing.xs),
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
      ],
    );
  }
}
