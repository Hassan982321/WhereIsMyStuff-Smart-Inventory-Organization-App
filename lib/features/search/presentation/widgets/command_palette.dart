import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/services/app_settings.dart';
import '../../../../core/utils/text_match.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../providers/search_providers.dart';

class _Command {
  const _Command(this.label, this.icon, this.keywords, {this.route, this.action});
  final String label;
  final IconData icon;
  final String keywords;
  final String? route;
  final void Function(WidgetRef ref)? action;
}

final _commands = <_Command>[
  const _Command('Add item', Icons.add_box_rounded, 'new create belonging', route: Routes.newItem),
  const _Command('Scan QR label', Icons.qr_code_scanner_rounded, 'camera code box', route: Routes.scan),
  const _Command('Search', Icons.search_rounded, 'find', route: Routes.search),
  const _Command('Ask the assistant', Icons.auto_awesome_rounded, 'where is chat question', route: Routes.assistant),
  const _Command('New reminder', Icons.alarm_add_rounded, 'warranty expiry notify', route: Routes.reminderEdit),
  const _Command('Lend an item', Icons.handshake_rounded, 'borrow loan friend', route: Routes.loanEdit),
  const _Command('Shopping list', Icons.shopping_cart_rounded, 'buy replace purchase', route: Routes.shopping),
  const _Command('Documents vault', Icons.folder_special_rounded, 'passport certificate receipt', route: Routes.documents),
  const _Command('Maintenance', Icons.build_circle_rounded, 'service repair', route: Routes.maintenance),
  const _Command('Moving mode', Icons.local_shipping_rounded, 'move house boxes pack', route: Routes.moving),
  const _Command('Box organizer', Icons.inventory_2_rounded, 'boxes containers', route: Routes.boxes),
  const _Command('Print QR labels', Icons.print_rounded, 'label sticker', route: Routes.qrLabels),
  const _Command('Insights', Icons.insights_rounded, 'statistics stats charts', route: Routes.insights),
  const _Command('Smart tips', Icons.tips_and_updates_rounded, 'recommendations suggestions organize', route: Routes.recommendations),
  const _Command('Notifications', Icons.notifications_rounded, 'alerts due', route: Routes.notifications),
  const _Command('Favorites', Icons.favorite_rounded, 'starred', route: Routes.favorites),
  const _Command('Missing items', Icons.help_center_rounded, 'lost', route: Routes.missing),
  const _Command('Household', Icons.groups_rounded, 'family share members invite', route: Routes.household),
  const _Command('Family activity', Icons.timeline_rounded, 'feed history who moved', route: Routes.activity),
  const _Command('Export inventory', Icons.ios_share_rounded, 'csv pdf report', route: Routes.exportData),
  const _Command('Backup & restore', Icons.backup_rounded, 'zip restore', route: Routes.backup),
  const _Command('Import items', Icons.upload_file_rounded, 'csv', route: Routes.importData),
  const _Command('Recently deleted', Icons.delete_sweep_rounded, 'trash restore', route: Routes.trash),
  const _Command('Settings', Icons.settings_rounded, 'preferences account', route: Routes.profile),
  _Command('Toggle dark mode', Icons.dark_mode_rounded, 'theme light night', action: (ref) {
    final mode = ref.read(themeModeProvider);
    ref.read(themeModeProvider.notifier).set(mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
  }),
];

/// Global command / search interface: jump to any tool or item.
Future<void> showCommandPalette(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const FractionallySizedBox(heightFactor: 0.85, child: _Palette()),
  );
}

class _Palette extends ConsumerStatefulWidget {
  const _Palette();

  @override
  ConsumerState<_Palette> createState() => _PaletteState();
}

class _PaletteState extends ConsumerState<_Palette> {
  final _ctrl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static bool _matches(_Command c, List<String> terms) {
    final tokens = tokenize('${c.label} ${c.keywords}');
    return terms.every((t) => tokens.any((x) => x.startsWith(t) || (t.length >= 4 && levenshtein(t, x) <= 1)));
  }

  void _run(_Command c) {
    final router = GoRouter.of(context);
    Navigator.pop(context);
    if (c.action != null) {
      c.action!(ref);
    } else if (c.route == Routes.profile) {
      router.go(c.route!);
    } else {
      router.push(c.route!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final terms = tokenize(_q);
    final cmds = terms.isEmpty ? _commands : _commands.where((cmd) => _matches(cmd, terms)).toList();
    final items = _q.trim().isEmpty ? const [] : ref.watch(searchEngineProvider).search(_q, limit: 5).items;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.sm),
        child: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.go,
          onChanged: (v) => setState(() => _q = v),
          onSubmitted: (_) {
            if (cmds.isNotEmpty) {
              _run(cmds.first);
            } else if (items.isNotEmpty) {
              Navigator.pop(context);
              context.push(Routes.item(items.first.id));
            }
          },
          decoration: const InputDecoration(prefixIcon: Icon(Icons.bolt_rounded), hintText: 'Type a command or item…'),
        ),
      ),
      Expanded(
        child: ListView(padding: EdgeInsets.symmetric(horizontal: h - 8), children: [
          if (items.isNotEmpty) ...[
            const _Label('Items'),
            for (final v in items)
              ListTile(
                leading: ItemThumb(view: v, size: 40),
                title: Text(v.name, style: context.text.titleSmall),
                subtitle: Text(v.pathText, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () {
                  Navigator.pop(context);
                  context.push(Routes.item(v.id));
                },
              ),
          ],
          if (cmds.isNotEmpty) const _Label('Commands'),
          for (final cmd in cmds)
            ListTile(
              leading: IconTile(icon: cmd.icon, size: 40),
              title: Text(cmd.label, style: context.text.titleSmall),
              trailing: Icon(Icons.keyboard_return_rounded, size: 18, color: c.textSecondary),
              onTap: () => _run(cmd),
            ),
          if (cmds.isEmpty && items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text('Nothing matches “$_q”.', textAlign: TextAlign.center, style: context.text.bodyMedium),
            ),
        ]),
      ),
    ]);
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, AppSpacing.sm, 12, 4),
        child: Text(text.toUpperCase(), style: context.text.labelSmall?.copyWith(letterSpacing: 0.8)),
      );
}
