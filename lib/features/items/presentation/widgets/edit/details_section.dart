import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/database/app_database.dart';
import '../../../../../core/widgets/app_card.dart';
import '../../../../../core/widgets/app_text_field.dart';
import 'tags_input.dart';

/// Text controllers and dates of the "More details" section.
class DetailsControllers {
  final price = TextEditingController();
  final currency = TextEditingController();
  final serial = TextEditingController();
  final notes = TextEditingController();
  DateTime? purchaseDate;
  DateTime? warranty;
  DateTime? expiry;

  List<TextEditingController> get all => [price, currency, serial, notes];

  bool get hasAny =>
      price.text.isNotEmpty || serial.text.isNotEmpty || notes.text.isNotEmpty || purchaseDate != null || warranty != null || expiry != null;

  void load(Item i) {
    price.text = i.purchasePrice == null ? '' : i.purchasePrice!.toStringAsFixed(2);
    currency.text = i.currency ?? '';
    serial.text = i.serialNumber ?? '';
    notes.text = i.notes ?? '';
    purchaseDate = i.purchaseDate;
    warranty = i.warrantyExpiresOn;
    expiry = i.expiresOn;
  }

  void dispose() {
    for (final c in all) {
      c.dispose();
    }
  }
}

/// Collapsible purchase / warranty / expiry / tags / notes section.
class DetailsSection extends StatefulWidget {
  const DetailsSection({
    super.key,
    required this.controllers,
    required this.tags,
    required this.tagSuggestions,
    required this.onTags,
    required this.onChanged,
    this.initiallyExpanded = false,
  });

  final DetailsControllers controllers;
  final List<String> tags;
  final List<String> tagSuggestions;
  final ValueChanged<List<String>> onTags;
  final VoidCallback onChanged;
  final bool initiallyExpanded;

  @override
  State<DetailsSection> createState() => _DetailsSectionState();
}

class _DetailsSectionState extends State<DetailsSection> {
  late bool _open = widget.initiallyExpanded || widget.tags.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final d = widget.controllers;
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 4),
            leading: const IconTile(icon: Icons.tune_rounded, size: 32),
            title: Text('More details', style: context.text.titleMedium),
            subtitle: const Text('Purchase, warranty, expiry, serial, tags, notes'),
            trailing: AnimatedRotation(turns: _open ? 0.5 : 0, duration: const Duration(milliseconds: 200), child: Icon(Icons.expand_more_rounded, color: c.textSecondary)),
            onTap: () => setState(() => _open = !_open),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DateField(
                  label: 'Purchase date',
                  value: d.purchaseDate,
                  icon: Icons.shopping_bag_outlined,
                  lastDate: DateTime.now(),
                  onChanged: (v) => setState(() {
                    d.purchaseDate = v;
                    widget.onChanged();
                  }),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 2,
                    child: AppTextField(
                      label: 'Purchase price',
                      controller: d.price,
                      hint: '0.00',
                      prefixIcon: Icons.payments_outlined,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final p = double.tryParse(v.replaceAll(',', '.'));
                        if (p == null) return 'Enter a number';
                        if (p < 0) return 'Can’t be negative';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppTextField(
                      label: 'Currency',
                      controller: d.currency,
                      hint: 'PKR',
                      maxLength: 3,
                      textCapitalization: TextCapitalization.characters,
                    ),
                  ),
                ]),
                const SizedBox(height: AppSpacing.md),
                AppTextField(label: 'Serial number', controller: d.serial, prefixIcon: Icons.qr_code_2_rounded, maxLength: 100),
                const SizedBox(height: AppSpacing.md),
                DateField(
                  label: 'Warranty expires',
                  value: d.warranty,
                  icon: Icons.verified_user_outlined,
                  onChanged: (v) => setState(() {
                    d.warranty = v;
                    widget.onChanged();
                  }),
                ),
                const SizedBox(height: AppSpacing.md),
                DateField(
                  label: 'Expiry date',
                  value: d.expiry,
                  icon: Icons.event_busy_outlined,
                  onChanged: (v) => setState(() {
                    d.expiry = v;
                    widget.onChanged();
                  }),
                ),
                const SizedBox(height: AppSpacing.md),
                TagsInput(tags: widget.tags, suggestions: widget.tagSuggestions, onChanged: widget.onTags),
                const SizedBox(height: AppSpacing.md),
                AppTextField(label: 'Notes', controller: d.notes, maxLines: 4, minLines: 2, maxLength: 2000),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
