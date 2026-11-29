import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../items/data/item_repository.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../domain/search_engine.dart';
import '../providers/search_providers.dart';

class _Message {
  _Message.user(this.text) : fromUser = true, answer = null;
  _Message.bot(AssistantAnswer a) : fromUser = false, text = a.text, answer = a;
  final bool fromUser;
  final String text;
  final AssistantAnswer? answer;
}

/// "Where Is It?" assistant. Answers are composed only from the user's own
/// records (AssistantComposer) — nothing is invented and no AI service is used.
/// The conversation is kept in memory for this visit only.
class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({super.key});

  @override
  ConsumerState<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends ConsumerState<AssistantPage> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <_Message>[];
  bool _thinking = false;

  static const _starters = ['Where is my passport?', 'Show my favorite items', 'What’s in the garage?', 'Show missing items'];

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _ask(String q) async {
    final text = q.trim();
    if (text.isEmpty || _thinking) return;
    _ctrl.clear();
    setState(() {
      _messages.add(_Message.user(text));
      _thinking = true;
    });
    _toBottom();
    // A short pause makes the reply feel conversational (skipped with reduced motion).
    if (!AppMotion.reduced(context)) await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    final answer = AssistantComposer.answer(ref.read(searchEngineProvider), text);
    setState(() {
      _thinking = false;
      _messages.add(_Message.bot(answer));
    });
    _toBottom();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: AppMotion.of(context, AppMotion.base), curve: AppMotion.enter);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: AppTopBar(
        title: 'Where Is It?',
        subtitle: 'Answers from your own inventory',
        actions: [
          if (_messages.isNotEmpty)
            IconButton(tooltip: 'Clear conversation', icon: const Icon(Icons.refresh_rounded), onPressed: () => setState(_messages.clear)),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: _messages.isEmpty
                ? _Intro(starters: _starters, onAsk: _ask)
                : ListView.builder(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppSpacing.md),
                    itemCount: _messages.length + (_thinking ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == _messages.length) return const _Typing();
                      final m = _messages[i];
                      return m.fromUser ? _UserBubble(m.text) : _BotCard(answer: m.answer!, onAsk: _ask);
                    },
                  ),
          ),
          Container(
            decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.border))),
            padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  textInputAction: TextInputAction.send,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: _ask,
                  decoration: const InputDecoration(hintText: 'Ask about anything you own…'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              IconButton.filled(
                tooltip: 'Send',
                style: IconButton.styleFrom(backgroundColor: c.primary, foregroundColor: c.onPrimary, minimumSize: const Size(52, 52)),
                onPressed: () => _ask(_ctrl.text),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.starters, required this.onAsk});
  final List<String> starters;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListView(padding: const EdgeInsets.all(AppSpacing.lg), children: [
      const SizedBox(height: AppSpacing.lg),
      Center(
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: [c.primary, c.primaryDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Icon(Icons.auto_awesome_rounded, color: c.onPrimary, size: 34),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Text('Ask me where things are', style: context.text.titleLarge, textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.xs),
      Text('I only answer from items you have saved — if something isn’t recorded, I’ll say so.',
          style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong), textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.lg),
      for (final s in starters)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: AppCard(
            onTap: () => onAsk(s),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 14),
            child: Row(children: [
              Icon(Icons.chat_bubble_outline_rounded, size: 18, color: c.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(s, style: context.text.bodyLarge)),
              Icon(Icons.north_east_rounded, size: 18, color: c.textSecondary),
            ]),
          ),
        ),
    ]);
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        margin: const EdgeInsets.only(bottom: AppSpacing.sm, top: AppSpacing.xs),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: c.primary,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(4)),
        ),
        child: Text(text, style: context.text.bodyLarge?.copyWith(color: c.onPrimary)),
      ),
    );
  }
}

class _BotCard extends ConsumerWidget {
  const _BotCard({required this.answer, required this.onAsk});
  final AssistantAnswer answer;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final shown = answer.items.take(5).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm, right: 32),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: c.primary),
              const SizedBox(width: AppSpacing.xs),
              Expanded(child: Text(answer.text, style: context.text.bodyLarge)),
            ]),
          ),
          for (final v in shown)
            ItemListTile(
              view: v,
              onTap: () {
                ref.read(itemRepositoryProvider).recordView(v.id);
                context.push(Routes.item(v.id));
              },
              trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
            ),
          if (answer.items.length > shown.length)
            TextButton(
              onPressed: () => context.push('${Routes.search}?q=${Uri.encodeQueryComponent(answer.scope != null ? 'everything in ${answer.scope!.path.last}' : answer.items.first.name)}'),
              child: Text('See all ${answer.items.length} results'),
            ),
          if (answer.scope != null)
            TextButton.icon(
              onPressed: () => context.push(placeRoute(answer.scope!.place)),
              icon: const Icon(Icons.place_rounded, size: 18),
              label: Text('Open ${answer.scope!.path.last}'),
            ),
          if (answer.suggestions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                Text('Did you mean:', style: context.text.bodySmall),
                for (final s in answer.suggestions) ActionChip(label: Text(s), onPressed: () => onAsk('Where is my $s?')),
              ]),
            ),
          if (answer.items.isEmpty && answer.scope == null && answer.text.startsWith('I couldn'))
            TextButton.icon(
              onPressed: () => context.push(Routes.newItem),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add it to your inventory'),
            ),
        ]),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: c.surface, borderRadius: AppRadius.lgAll, border: Border.all(color: c.border)),
        child: Semantics(
          label: 'Assistant is typing',
          child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.primary)),
        ),
      ),
    );
  }
}
