import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../locations/presentation/widgets/location_picker.dart';
import '../../data/item_repository.dart';

/// Reusable item actions with consistent feedback (used by list, details,
/// favorites and other screens).
abstract final class ItemActions {
  static Future<bool> move(BuildContext context, WidgetRef ref, List<String> ids, {String title = 'Move to…'}) async {
    final place = await pickLocation(context, title: title, allowUnassigned: true);
    if (place == null || !context.mounted) return false;
    return runGuarded(
      context,
      () => ref.read(itemRepositoryProvider).move(ids, place),
      success: ids.length == 1 ? 'Item moved' : '${Fmt.plural(ids.length, 'item')} moved',
    );
  }

  /// Soft-deletes with an Undo action.
  static Future<bool> delete(BuildContext context, WidgetRef ref, List<String> ids, {bool confirm = true}) async {
    if (confirm) {
      final ok = await ConfirmationDialog.show(
        context,
        title: ids.length == 1 ? 'Delete this item?' : 'Delete ${ids.length} items?',
        message: 'You can restore deleted items from Recently deleted for 30 days.',
        confirmLabel: 'Delete',
        destructive: true,
      );
      if (!ok || !context.mounted) return false;
    }
    final repo = ref.read(itemRepositoryProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final done = await runGuarded(context, () => repo.softDelete(ids));
    if (done && context.mounted) {
      AppFeedback.success(
        context,
        ids.length == 1 ? 'Item deleted' : '${Fmt.plural(ids.length, 'item')} deleted',
        actionLabel: 'Undo',
        onAction: () {
          repo.restore(ids);
          messenger?.hideCurrentSnackBar();
        },
      );
    }
    return done;
  }

  static Future<bool> archive(BuildContext context, WidgetRef ref, List<String> ids, bool archived) {
    final repo = ref.read(itemRepositoryProvider);
    return runGuarded(context, () async {
      await repo.setArchived(ids, archived);
      if (context.mounted) {
        AppFeedback.success(
          context,
          archived ? (ids.length == 1 ? 'Item archived' : '${ids.length} items archived') : 'Moved back to My Items',
          actionLabel: 'Undo',
          onAction: () => repo.setArchived(ids, !archived),
        );
      }
    });
  }
}
