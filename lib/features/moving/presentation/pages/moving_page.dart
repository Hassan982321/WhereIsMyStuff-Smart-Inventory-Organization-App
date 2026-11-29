import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../locations/data/location_repository.dart';
import '../../data/moving_repository.dart';
import '../widgets/moving_boxes_tab.dart';
import '../widgets/moving_checklist_tab.dart';
import '../widgets/moving_summary_tab.dart';

/// Moving Home mode: packing boxes, checklist and progress summary.
class MovingPage extends ConsumerWidget {
  const MovingPage({super.key});

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final boxes = ref.read(catalogValueProvider).locations.spots.where((s) => s.movingStatus == MovingStatus.unpacked).toList();
    if (boxes.isEmpty) {
      AppFeedback.info(context, 'Mark boxes as unpacked first.');
      return;
    }
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Finish the move?',
      message: '${boxes.length} unpacked boxes will leave Moving mode. They stay in your locations with all their items.',
      confirmLabel: 'Finish',
      icon: Icons.celebration_rounded,
    );
    if (!ok || !context.mounted) return;
    await runGuarded(context, () async {
      final repo = ref.read(locationRepositoryProvider);
      for (final b in boxes) {
        await repo.setMovingStatus(b.id, null);
      }
    }, success: 'Welcome home! Boxes archived from Moving mode.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(catalogProvider);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Moving mode'),
          actions: [
            IconButton(tooltip: 'Print moving box labels', icon: const Icon(Icons.print_rounded), onPressed: () => context.push('${Routes.qrLabels}?filter=moving')),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) => _finish(context, ref),
              itemBuilder: (_) => const [PopupMenuItem(value: 'finish', child: ListTile(leading: Icon(Icons.flag_rounded), title: Text('Finish move')))],
            ),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Boxes'), Tab(text: 'Checklist'), Tab(text: 'Summary')]),
        ),
        body: async.when(
          loading: () => const SkeletonList(),
          error: (e, _) => const ErrorStateWidget(message: 'Couldn’t load your moving boxes.'),
          data: (catalog) => TabBarView(children: [
            MovingBoxesTab(catalog: catalog),
            const MovingChecklistTab(),
            MovingSummaryTab(catalog: catalog),
          ]),
        ),
      ),
    );
  }
}
