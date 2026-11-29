import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/preferences.dart';

@immutable
class AppLaunchState {
  const AppLaunchState({required this.splashFinished, required this.onboardingDone});
  final bool splashFinished;
  final bool onboardingDone;

  AppLaunchState copyWith({bool? splashFinished, bool? onboardingDone}) => AppLaunchState(
        splashFinished: splashFinished ?? this.splashFinished,
        onboardingDone: onboardingDone ?? this.onboardingDone,
      );

  @override
  bool operator ==(Object other) => other is AppLaunchState && other.splashFinished == splashFinished && other.onboardingDone == onboardingDone;

  @override
  int get hashCode => Object.hash(splashFinished, onboardingDone);
}

class AppLaunchController extends Notifier<AppLaunchState> {
  @override
  AppLaunchState build() => AppLaunchState(
        splashFinished: false,
        onboardingDone: ref.read(sharedPreferencesProvider).getBool(PrefKeys.onboardingDone) ?? false,
      );

  void finishSplash() => state = state.copyWith(splashFinished: true);

  Future<void> completeOnboarding() async {
    await ref.read(sharedPreferencesProvider).setBool(PrefKeys.onboardingDone, true);
    state = state.copyWith(onboardingDone: true);
  }
}

final appLaunchProvider = NotifierProvider<AppLaunchController, AppLaunchState>(AppLaunchController.new);
