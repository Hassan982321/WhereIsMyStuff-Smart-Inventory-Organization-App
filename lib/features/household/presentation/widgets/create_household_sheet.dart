import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../subscription/domain/subscription_models.dart';
import '../../data/household_repository.dart';

/// Opens the "Create household" sheet. Returns true when a household was created.
Future<bool> showCreateHouseholdSheet(BuildContext context) async {
  final created = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _CreateHouseholdSheet(),
  );
  return created ?? false;
}

class _CreateHouseholdSheet extends ConsumerStatefulWidget {
  const _CreateHouseholdSheet();

  @override
  ConsumerState<_CreateHouseholdSheet> createState() => _CreateHouseholdSheetState();
}

class _CreateHouseholdSheetState extends ConsumerState<_CreateHouseholdSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  static const _suggestions = ['My Family', 'Home', 'Flatmates', 'Office'];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? _validate(String? v) {
    final n = (v ?? '').trim();
    if (n.isEmpty) return 'Please give your household a name.';
    if (n.length > 60) return 'Use 60 characters or fewer.';
    return null;
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(householdRepositoryProvider).create(_name.text.trim());
      ref.invalidate(householdProvider);
      ref.read(syncProvider.notifier).fullResync().ignore();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      AppFeedback.success(context, 'Household “${_name.text.trim()}” created');
    } catch (e) {
      if (!mounted) return;
      if (isPremiumRequired(e)) {
        // Subscription ran out since the screen opened: explain what Premium unlocks.
        Navigator.of(context).pop(false);
        context.push(Routes.premiumFor(PremiumFeature.familySharing));
        return;
      }
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = AppSpacing.screen(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.lg + MediaQuery.viewPaddingOf(context).bottom),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                IconTile.tinted(Icons.family_restroom_rounded, c.primary, size: 52),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Create a household', style: context.text.titleLarge),
                    const SizedBox(height: 2),
                    Text('Share homes and belongings with people you live with.', style: context.text.bodySmall),
                  ]),
                ),
              ]),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Household name',
                controller: _name,
                hint: 'e.g. The Khan Family',
                requiredField: true,
                autofocus: true,
                maxLength: 60,
                prefixIcon: Icons.home_work_outlined,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                validator: _validate,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
                for (final s in _suggestions)
                  ActionChip(
                    label: Text(s),
                    onPressed: _busy
                        ? null
                        : () {
                            _name.text = s;
                            _name.selection = TextSelection.collapsed(offset: s.length);
                            _form.currentState?.validate();
                          },
                  ),
              ]),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(color: c.secondary, borderRadius: AppRadius.mdAll),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (icon, text) in const [
                    (Icons.star_rounded, 'You become the owner and can invite admins, members and viewers by email.'),
                    (Icons.lock_outline_rounded, 'Nothing is shared until you choose which homes to share.'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(icon, size: 18, color: c.onSecondary),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(child: Text(text, style: context.text.bodySmall?.copyWith(color: c.onSecondary))),
                      ]),
                    ),
                ]),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(color: c.errorContainer, borderRadius: AppRadius.mdAll),
                  child: Row(children: [
                    Icon(Icons.error_outline_rounded, size: 20, color: c.errorStrong),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(child: Text(_error!, style: context.text.bodySmall?.copyWith(color: c.textPrimary))),
                  ]),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(label: 'Create household', icon: Icons.add_home_rounded, isLoading: _busy, onPressed: _submit),
              const SizedBox(height: AppSpacing.xs),
              TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            ],
          ),
        ),
      ),
    );
  }
}
