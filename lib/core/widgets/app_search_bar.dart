import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import '../../app/theme/app_effects.dart';

/// Search field. Entry-point mode (read-only, Hero) when [controller] is null.
class AppSearchBar extends StatelessWidget {
  const AppSearchBar({
    super.key,
    this.controller,
    this.onTap,
    this.onChanged,
    this.onSubmitted,
    this.hint = 'Search your belongings…',
    this.autofocus = false,
    this.trailing,
    this.heroTag = 'search-bar',
    this.focusNode,
  });

  final TextEditingController? controller;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hint;
  final bool autofocus;
  final Widget? trailing;
  final Object? heroTag;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final readOnly = controller == null;
    final field = Container(
      height: AppSizes.searchHeight,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: c.border),
        boxShadow: AppShadows.md(Theme.of(context).brightness),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AppRadius.mdAll,
          onTap: readOnly ? onTap : null,
          child: Row(
            children: [
              const SizedBox(width: AppSpacing.md),
              Icon(Icons.search_rounded, color: c.textSecondary, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: readOnly
                    ? Text(hint, style: context.text.bodyLarge?.copyWith(color: c.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis)
                    : TextField(
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: autofocus,
                        onChanged: onChanged,
                        onSubmitted: onSubmitted,
                        textInputAction: TextInputAction.search,
                        style: context.text.bodyLarge,
                        decoration: InputDecoration(
                          hintText: hint,
                          filled: false,
                          isCollapsed: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
              ),
              if (!readOnly)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller!,
                  builder: (context, v, _) => v.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: Icon(Icons.close_rounded, color: c.textSecondary, size: 20),
                          onPressed: () {
                            controller!.clear();
                            onChanged?.call('');
                          },
                        ),
                ),
              trailing ?? const SizedBox(width: AppSpacing.xs),
            ],
          ),
        ),
      ),
    );
    final s = Semantics(button: readOnly, textField: !readOnly, label: readOnly ? 'Search' : null, child: field);
    return heroTag == null ? s : Hero(tag: heroTag!, child: s);
  }
}
