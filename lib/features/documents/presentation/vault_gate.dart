import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/security/app_lock.dart';
import '../../../core/services/app_settings.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';

/// Unlocked for the rest of the app session once the user authenticates.
class VaultUnlocked extends Notifier<bool> {
  @override
  bool build() => false;
  void unlock() => state = true;
}

final vaultUnlockedProvider = NotifierProvider<VaultUnlocked, bool>(VaultUnlocked.new);

/// Requires biometric / device-PIN authentication before showing [child] when
/// the vault lock is enabled. Devices without biometrics/PIN get access with a
/// notice (there is nothing to authenticate against).
class VaultGate extends ConsumerStatefulWidget {
  const VaultGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends ConsumerState<VaultGate> {
  bool _checking = false;
  bool _unsupported = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (!ref.read(vaultLockEnabledProvider) || ref.read(vaultUnlockedProvider) || _checking) return;
    setState(() {
      _checking = true;
      _failed = false;
    });
    final bio = ref.read(biometricServiceProvider);
    if (!await bio.isAvailable()) {
      if (!mounted) return;
      setState(() {
        _unsupported = true;
        _checking = false;
      });
      ref.read(vaultUnlockedProvider.notifier).unlock();
      return;
    }
    final ok = await bio.authenticate('Unlock your document vault');
    if (!mounted) return;
    if (ok) ref.read(vaultUnlockedProvider.notifier).unlock();
    setState(() {
      _checking = false;
      _failed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(vaultLockEnabledProvider);
    final unlocked = ref.watch(vaultUnlockedProvider);
    if (!enabled || unlocked) {
      return Column(children: [
        if (_unsupported)
          Padding(
            padding: EdgeInsets.fromLTRB(AppSpacing.screen(context), 0, AppSpacing.screen(context), AppSpacing.sm),
            child: AppCard(
              color: context.colors.infoContainer,
              child: Text('This device has no fingerprint, face or screen lock, so the vault can’t be locked. Set a screen lock to protect it.',
                  style: context.text.bodySmall?.copyWith(color: context.colors.info)),
            ),
          ),
        Expanded(child: widget.child),
      ]);
    }
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SvgPicture.asset('assets/illustrations/empty_documents.svg', height: 150, excludeFromSemantics: true),
          const SizedBox(height: AppSpacing.lg),
          Text('Your vault is locked', style: context.text.titleLarge),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _failed ? 'Authentication didn’t succeed. Try again.' : 'Passports, certificates and receipts are protected with your fingerprint, face or device PIN.',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong),
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(label: 'Unlock vault', icon: Icons.fingerprint_rounded, isLoading: _checking, expanded: false, onPressed: _unlock),
        ]),
      ),
    );
  }
}
