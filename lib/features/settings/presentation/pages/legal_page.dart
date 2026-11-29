import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../domain/legal_texts.dart';

/// Privacy policy (`doc == 'privacy'`) or terms (anything else).
class LegalPage extends StatelessWidget {
  const LegalPage({super.key, required this.doc});
  final String doc;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = doc == 'privacy' ? privacyPolicy : termsOfService;
    return PageScaffold(
      title: d.title,
      body: ListView(
        padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xxl),
        children: [
          AppCard(
            color: c.warningContainer,
            child: Row(children: [
              Icon(Icons.edit_note_rounded, color: c.onWarningContainer),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text('Template — review before publishing.',
                    style: context.text.labelMedium?.copyWith(color: c.onWarningContainer)),
              ),
            ]),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Last updated ${d.updated}', style: context.text.bodySmall),
          for (final (title, body) in d.sections) ...[
            const SizedBox(height: AppSpacing.lg),
            Semantics(header: true, child: Text(title, style: context.text.titleMedium)),
            const SizedBox(height: AppSpacing.xs),
            Text(body, style: context.text.bodyMedium?.copyWith(height: 1.55, color: c.textSecondaryStrong)),
          ],
        ],
      ),
    );
  }
}
