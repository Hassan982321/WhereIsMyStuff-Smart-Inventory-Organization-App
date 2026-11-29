import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import '../errors/failure.dart';
import 'app_buttons.dart';

/// Snackbar helpers with consistent styling.
abstract final class AppFeedback {
  static void success(BuildContext context, String message, {String? actionLabel, VoidCallback? onAction}) =>
      _show(context, message, Icons.check_circle_rounded, false, actionLabel, onAction);

  static void error(BuildContext context, Object errorOrMessage) => _show(
        context,
        errorOrMessage is String ? errorOrMessage : friendlyError(errorOrMessage),
        Icons.error_rounded,
        true,
        null,
        null,
      );

  static void info(BuildContext context, String message) =>
      _show(context, message, Icons.info_rounded, false, null, null);

  static void _show(BuildContext context, String message, IconData icon, bool isError, String? actionLabel, VoidCallback? onAction) {
    final c = context.colors;
    final m = ScaffoldMessenger.maybeOf(context);
    if (m == null) return;
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Row(children: [
          Icon(icon, size: 20, color: isError ? c.error : c.success),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(message)),
        ]),
        action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
      ));
  }
}

/// Runs [action], showing a friendly error snackbar on failure.
/// Returns true on success.
Future<bool> runGuarded(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) AppFeedback.success(context, success);
    return true;
  } catch (e) {
    if (context.mounted) AppFeedback.error(context, e);
    return false;
  }
}

/// Keyboard-aware, scrollable modal bottom sheet in the app style.
///
/// * Opens on the ROOT navigator, above the floating bottom navigation bar.
///   (Sheets opened from a tab used to open inside that tab, under the
///   bottom bar, which hid the sheet's main button, e.g. "Create room".)
/// * Leaves room for the Android navigation bar / gesture area (edge-to-edge)
///   and for the keyboard, and never grows taller than the free space, so the
///   last button can always be scrolled to and tapped.
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder, String? title}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (ctx) => AppSheetBody(title: title, child: builder(ctx)),
  );
}

/// Content wrapper used by [showAppSheet]; also usable by custom sheets.
class AppSheetBody extends StatelessWidget {
  const AppSheetBody({super.key, required this.child, this.title});
  final Widget child;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    // System navigation bar (3-button or gesture pill). Hidden by the keyboard.
    final systemBar = keyboard > 0 ? 0.0 : mq.viewPadding.bottom;
    final available = mq.size.height - keyboard - mq.viewPadding.top;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: (available * 0.92).clamp(200.0, double.infinity)),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
          padding: EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg + systemBar),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Text(title!, style: context.text.titleLarge),
                ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Branded confirmation dialog. Returns true only when confirmed.
class ConfirmationDialog extends StatelessWidget {
  const ConfirmationDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.destructive = false,
    this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final IconData? icon;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool destructive = false,
    IconData? icon,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => ConfirmationDialog(
          title: title,
          message: message,
          confirmLabel: confirmLabel,
          cancelLabel: cancelLabel,
          destructive: destructive,
          icon: icon,
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final accent = destructive ? c.errorStrong : c.primary;
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: destructive ? c.errorContainer : c.secondary, shape: BoxShape.circle),
              child: Icon(icon ?? (destructive ? Icons.delete_outline_rounded : Icons.help_outline_rounded), color: accent, size: 28),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(title, style: context.text.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.xs),
            Text(message, style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong), textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.lg),
            Row(children: [
              Expanded(child: SecondaryButton(label: cancelLabel, onPressed: () => Navigator.of(context).pop(false))),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: destructive
                    ? DestructiveButton(label: confirmLabel, onPressed: () => Navigator.of(context).pop(true))
                    : PrimaryButton(label: confirmLabel, onPressed: () => Navigator.of(context).pop(true)),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Simple text prompt dialog (rename, quick add). Returns null when cancelled.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? initial,
  String label = 'Name',
  String confirmLabel = 'Save',
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: label),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(confirmLabel)),
      ],
    ),
  ).whenComplete(ctrl.dispose);
}
