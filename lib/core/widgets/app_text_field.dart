import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import '../utils/formatters.dart';

/// Labelled text field used by every form.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.helperText,
    this.prefixIcon,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.onFieldSubmitted,
    this.onChanged,
    this.autofillHints,
    this.isPassword = false,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.focusNode,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.readOnly = false,
    this.onTap,
    this.suffix,
    this.requiredField = false,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helperText;
  final IconData? prefixIcon;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofillHints;
  final bool isPassword;
  final bool enabled;
  final bool autofocus;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final FocusNode? focusNode;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final bool readOnly;
  final VoidCallback? onTap;
  final Widget? suffix;
  final bool requiredField;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget? suffix = widget.suffix;
    if (widget.isPassword) {
      suffix = IconButton(
        tooltip: _obscured ? 'Show password' : 'Hide password',
        icon: Icon(_obscured ? Icons.visibility_rounded : Icons.visibility_off_rounded),
        onPressed: () => setState(() => _obscured = !_obscured),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: widget.label),
            if (widget.requiredField) TextSpan(text: ' *', style: TextStyle(color: c.errorStrong)),
          ]), style: context.text.labelMedium),
        ),
        TextFormField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          validator: widget.validator,
          keyboardType: widget.isPassword ? TextInputType.visiblePassword : widget.keyboardType,
          textInputAction: widget.textInputAction,
          onFieldSubmitted: widget.onFieldSubmitted,
          onChanged: widget.onChanged,
          autofillHints: widget.autofillHints,
          obscureText: widget.isPassword && _obscured,
          enableSuggestions: !widget.isPassword,
          autocorrect: !widget.isPassword,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          maxLines: widget.isPassword ? 1 : widget.maxLines,
          minLines: widget.minLines,
          maxLength: widget.maxLength,
          textCapitalization: widget.textCapitalization,
          inputFormatters: widget.inputFormatters,
          readOnly: widget.readOnly,
          onTap: widget.onTap,
          style: context.text.bodyLarge,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            hintText: widget.hint,
            helperText: widget.helperText,
            helperMaxLines: 2,
            errorMaxLines: 3,
            counterText: '',
            prefixIcon: widget.prefixIcon == null ? null : Icon(widget.prefixIcon, size: 20),
            suffixIcon: suffix,
          ),
        ),
      ],
    );
  }
}

/// Tappable field that opens a date picker. Shows a clear button when set.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon = Icons.event_rounded,
    this.firstDate,
    this.lastDate,
    this.hint = 'Not set',
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final IconData icon;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: AppSpacing.xs), child: Text(label, style: context.text.labelMedium)),
        Material(
          color: c.surface,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll, side: BorderSide(color: c.border)),
          child: InkWell(
            borderRadius: AppRadius.mdAll,
            onTap: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: value?.toLocal() ?? now,
                firstDate: firstDate ?? DateTime(1950),
                lastDate: lastDate ?? DateTime(now.year + 50),
              );
              if (picked != null) onChanged(DateTime.utc(picked.year, picked.month, picked.day, 12));
            },
            child: SizedBox(
              height: AppSizes.inputHeight,
              child: Row(
                children: [
                  const SizedBox(width: AppSpacing.md),
                  Icon(icon, size: 20, color: c.textSecondary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      value == null ? hint : Fmt.date(value),
                      style: context.text.bodyLarge?.copyWith(color: value == null ? c.textSecondary : null),
                    ),
                  ),
                  if (value != null)
                    IconButton(
                      tooltip: 'Clear $label',
                      icon: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
                      onPressed: () => onChanged(null),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dropdown styled like the text fields.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({super.key, required this.label, required this.value, required this.items, required this.onChanged, this.icon});

  final String label;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: AppSpacing.xs), child: Text(label, style: context.text.labelMedium)),
        DropdownButtonFormField<T>(
          initialValue: value,
          isExpanded: true,
          borderRadius: AppRadius.mdAll,
          decoration: InputDecoration(prefixIcon: icon == null ? null : Icon(icon, size: 20)),
          items: [for (final (v, l) in items) DropdownMenuItem(value: v, child: Text(l))],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }
}
