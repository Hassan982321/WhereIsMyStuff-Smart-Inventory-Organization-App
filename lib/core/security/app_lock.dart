import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:local_auth/local_auth.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import '../services/app_settings.dart';
import '../widgets/app_buttons.dart';
import '../widgets/system_bars.dart';

/// Device biometrics / device credential (PIN, pattern) via local_auth.
class BiometricService {
  final _auth = LocalAuthentication();

  Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } on PlatformException {
      return false;
    }
  }

  /// Returns true when the user authenticated (biometric or device PIN).
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    }
  }
}

final biometricServiceProvider = Provider<BiometricService>((ref) => BiometricService());

/// Locked state for the optional app lock. Locks on start and after the app
/// has been in the background for more than 30 seconds.
class AppLockController extends Notifier<bool> with WidgetsBindingObserver {
  DateTime? _pausedAt;

  @override
  bool build() {
    final enabled = ref.watch(appLockEnabledProvider);
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    return enabled;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!ref.read(appLockEnabledProvider)) return;
    if (state == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (state == AppLifecycleState.resumed &&
        _pausedAt != null &&
        DateTime.now().difference(_pausedAt!).inSeconds > 30) {
      this.state = true;
    }
  }

  Future<void> unlock() async {
    final ok = await ref.read(biometricServiceProvider).authenticate('Unlock WhereIsMyStuff');
    if (ok) state = false;
  }
}

final appLockProvider = NotifierProvider<AppLockController, bool>(AppLockController.new);

/// Covers the app with a lock screen while locked.
class AppLockGate extends ConsumerWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = ref.watch(appLockProvider);
    return Stack(
      children: [
        child,
        if (locked) const Positioned.fill(child: _LockScreen()),
      ],
    );
  }
}

class _LockScreen extends ConsumerStatefulWidget {
  const _LockScreen();

  @override
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(appLockProvider.notifier).unlock());
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.light;
    return SystemBarsStyle.lightIcons(
      navBackground: Brightness.dark,
      child: Material(
        color: c.primaryDark,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: [
                const Spacer(),
                SvgPicture.asset('assets/icons/logo_mark.svg', width: 72, height: 72),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'WhereIsMyStuff is locked',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Use your fingerprint, face or device PIN to continue.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                ),
                const Spacer(),
                PrimaryButton(
                  label: 'Unlock',
                  icon: Icons.fingerprint_rounded,
                  onPressed: () => ref.read(appLockProvider.notifier).unlock(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
