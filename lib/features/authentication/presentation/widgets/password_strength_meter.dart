import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../domain/auth_validators.dart';

/// Four-segment live password strength indicator.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = AuthValidators.strength(password);
    final color = switch (s) {
      1 => c.error,
      2 => c.warning,
      3 => c.success,
      _ => c.primary,
    };
    return Semantics(
      label: password.isEmpty ? 'Password strength' : 'Password strength: ${AuthValidators.strengthLabel(s)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Row(children: [
          for (var i = 1; i <= 4; i++) ...[
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 4,
                decoration: BoxDecoration(
                  color: i <= s ? color : c.border,
                  borderRadius: AppRadius.pillAll,
                ),
              ),
            ),
            if (i < 4) const SizedBox(width: 4),
          ],
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 52,
            child: Text(AuthValidators.strengthLabel(s), style: context.text.labelSmall?.copyWith(color: s == 0 ? c.textSecondary : color)),
          ),
        ]),
      ),
    );
  }
}
