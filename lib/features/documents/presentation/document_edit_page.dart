import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/services/image_service.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_picker.dart';
import '../../items/presentation/widgets/item_widgets.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/document_repository.dart';
import 'documents_page.dart';

class DocumentEditPage extends ConsumerStatefulWidget {
  const DocumentEditPage({super.key, this.documentId, this.itemId});
  final String? documentId;
  final String? itemId;

  @override
  ConsumerState<DocumentEditPage> createState() => _DocumentEditPageState();
}

class _DocumentEditPageState extends ConsumerState<DocumentEditPage> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _number = TextEditingController();
  final _notes = TextEditingController();
  String _type = 'passport';
  DateTime? _issued;
  DateTime? _expires;
  String? _itemId;
  String? _existingHint;
  String? _existingLocal;
  String? _existingStorage;
  String? _existingMime;
  String? _newFile;
  bool _removeFile = false;
  bool _loading = true;
  bool _saving = false;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _itemId = widget.itemId;
    _load();
  }

  Future<void> _load() async {
    if (widget.documentId != null) {
      final d = await ref.read(documentRepositoryProvider).byId(widget.documentId!);
      if (d != null) {
        _title.text = d.title;
        _notes.text = d.notes ?? '';
        _type = d.docType;
        _issued = d.issuedOn;
        _expires = d.expiresOn;
        _itemId = d.itemId;
        _existingHint = d.numberHint;
        _existingLocal = d.localPath;
        _existingStorage = d.storagePath;
        _existingMime = d.mimeType;
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _title.dispose();
    _number.dispose();
    _notes.dispose();
    // Discard a picked-but-unsaved file.
    if (_newFile != null && !_saved) ref.read(imageServiceProvider).deleteFile(_newFile);
    super.dispose();
  }

  bool _saved = false;

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _picking = true);
    try {
      final img = await ref.read(imageServiceProvider).pick(source, folder: 'documents');
      if (img != null) _setNewFile(img.path);
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickPdf() async {
    setState(() => _picking = true);
    try {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
      final path = files.isEmpty ? null : files.first.path;
      if (path != null) {
        if (await File(path).length() > 10 * 1024 * 1024) throw Exception('too big');
        final copy = await ref.read(imageServiceProvider).importFile(path, folder: 'documents');
        _setNewFile(copy);
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, 'That PDF couldn’t be added (max 10 MB).');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _setNewFile(String path) {
    if (_newFile != null) ref.read(imageServiceProvider).deleteFile(_newFile);
    setState(() {
      _newFile = path;
      _removeFile = false;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    String? id;
    final ok = await runGuarded(context, () async {
      id = await ref.read(documentRepositoryProvider).save(
            id: widget.documentId,
            title: _title.text,
            docType: _type,
            number: _number.text,
            issuedOn: _issued,
            expiresOn: _expires,
            itemId: _itemId,
            newFilePath: _newFile,
            removeFile: _removeFile,
            notes: _notes.text,
          );
    }, success: widget.documentId == null ? 'Document saved to your vault' : 'Document updated');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      _saved = true;
      if (widget.documentId == null && id != null) {
        context.pushReplacement('/document/$id');
      } else {
        context.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final item = _itemId == null ? null : ref.watch(itemViewProvider(_itemId!));
    final fileLocal = _newFile ?? (_removeFile ? null : _existingLocal);
    final fileStorage = _newFile != null || _removeFile ? null : _existingStorage;
    final hasFile = fileLocal != null || fileStorage != null;
    final isPdf = (_newFile != null ? p.extension(_newFile!).toLowerCase() == '.pdf' : _existingMime == 'application/pdf');
    return Scaffold(
      appBar: AppTopBar(title: widget.documentId == null ? 'Add document' : 'Edit document'),
      bottomNavigationBar: BottomActionBar(
        child: PrimaryButton(label: 'Save document', icon: Icons.lock_rounded, isLoading: _saving, onPressed: _loading || _picking ? null : _save),
      ),
      body: _loading
          ? const LoadingWidget()
          : Form(
              key: _form,
              child: ListView(
                padding: EdgeInsets.fromLTRB(AppSpacing.screen(context), AppSpacing.xs, AppSpacing.screen(context), AppSpacing.xl),
                children: [
                  FormSection(title: 'File', icon: Icons.attach_file_rounded, children: [
                    if (hasFile)
                      ClipRRect(
                        borderRadius: AppRadius.mdAll,
                        child: SizedBox(
                          height: 180,
                          child: isPdf
                              ? Container(
                                  color: c.surfaceMuted,
                                  alignment: Alignment.center,
                                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                                    Icon(Icons.picture_as_pdf_rounded, size: 56, color: c.errorStrong),
                                    const SizedBox(height: 6),
                                    Text(_newFile != null ? p.basename(_newFile!) : 'PDF attached', style: context.text.bodySmall),
                                  ]),
                                )
                              : StoredImage(
                                  localPath: fileLocal,
                                  storagePath: fileStorage,
                                  bucket: StorageBuckets.documents,
                                  fit: BoxFit.cover,
                                  placeholder: Container(color: c.surfaceMuted),
                                ),
                        ),
                      ),
                    Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
                      ActionChip(avatar: const Icon(Icons.photo_camera_rounded, size: 18), label: const Text('Scan with camera'), onPressed: _picking ? null : () => _pickPhoto(ImageSource.camera)),
                      ActionChip(avatar: const Icon(Icons.photo_library_rounded, size: 18), label: const Text('Photo'), onPressed: _picking ? null : () => _pickPhoto(ImageSource.gallery)),
                      ActionChip(avatar: const Icon(Icons.picture_as_pdf_rounded, size: 18), label: const Text('PDF'), onPressed: _picking ? null : _pickPdf),
                      if (hasFile)
                        ActionChip(
                          avatar: Icon(Icons.delete_outline_rounded, size: 18, color: c.errorStrong),
                          label: const Text('Remove file'),
                          onPressed: () => setState(() {
                            if (_newFile != null) ref.read(imageServiceProvider).deleteFile(_newFile);
                            _newFile = null;
                            _removeFile = true;
                          }),
                        ),
                    ]),
                    if (_picking) const LinearProgressIndicator(),
                  ]),
                  FormSection(title: 'Details', icon: Icons.badge_rounded, children: [
                    ChoiceChips<String>(
                      label: 'Type',
                      options: [for (final t in DocTypes.all) (t, DocTypes.label(t))],
                      icons: {for (final t in DocTypes.all) t: docIcon(t)},
                      value: _type,
                      onChanged: (t) => setState(() => _type = t),
                    ),
                    AppTextField(
                      label: 'Title',
                      requiredField: true,
                      controller: _title,
                      hint: 'e.g. Ayesha’s passport',
                      textCapitalization: TextCapitalization.sentences,
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Please enter a title' : null,
                    ),
                    AppTextField(
                      label: 'Document number (optional)',
                      controller: _number,
                      prefixIcon: Icons.pin_rounded,
                      hint: _existingHint == null ? null : 'Saved: •••• $_existingHint',
                      helperText: 'For your privacy only the last 4 characters are stored.',
                    ),
                    Row(children: [
                      Expanded(child: DateField(label: 'Issued', value: _issued, onChanged: (d) => setState(() => _issued = d))),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: DateField(label: 'Expires', value: _expires, icon: Icons.event_busy_rounded, onChanged: (d) => setState(() => _expires = d))),
                    ]),
                    LinkedItemField(
                      item: item,
                      label: 'Related item (optional)',
                      onPick: () async {
                        final id = await pickItem(context, title: 'Related item');
                        if (id != null) setState(() => _itemId = id);
                      },
                      onClear: () => setState(() => _itemId = null),
                    ),
                    AppTextField(label: 'Notes (optional)', controller: _notes, maxLines: 3, minLines: 2, maxLength: 500),
                  ]),
                  AppCard(
                    color: c.secondary,
                    child: Row(children: [
                      Icon(Icons.shield_rounded, color: c.onSecondary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text('Files are stored privately on this device and, when signed in, in your private cloud storage. They are never public.',
                            style: context.text.bodySmall?.copyWith(color: c.onSecondary)),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
    );
  }
}
