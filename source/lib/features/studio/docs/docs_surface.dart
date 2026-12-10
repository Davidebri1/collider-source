import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_quill_extensions/flutter_quill_extensions.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/vision/vision_kit.dart';
import '../shared/studio_exporter.dart';
import '../shared/studio_intake.dart';
import '../shared/studio_product.dart';
import 'docs_codec.dart';
import 'docs_find_replace.dart';
import 'docs_docx_export.dart';
import 'docs_format_bar.dart';
import 'docs_session.dart';
import 'docs_spell_check.dart';
import 'docs_spell_sheet.dart';
import 'docs_table_embed.dart';
import 'docs_ui.dart';

/// Formats Writer can hand back out.
enum DocsFormat {
  html('html', 'HTML', 'Web page — opens anywhere, keeps inline styling'),
  markdown(
    'md',
    'Markdown',
    'Plain text markup — round-trips through any markdown tool',
  ),
  docx(
    'docx',
    'Word document',
    'A real .docx — opens in Word, Pages and Google Docs',
  ),
  writer('json', 'Writer file', 'The full Quill document, exactly as edited');

  const DocsFormat(this.extension, this.label, this.blurb);

  final String extension;
  final String label;
  final String blurb;

  /// The native format is the one that can honestly claim the session is
  /// saved; the others are derivatives of it.
  bool get isNative => this == DocsFormat.writer;
}

/// Writer: toolbar, page, status strip and menus.
///
/// State lives here rather than in the module because the container keeps this
/// widget alive with a GlobalKey — the point is that walking to Sheets and back
/// does not lose an unsaved document.
class DocsSurface extends StatefulWidget {
  const DocsSurface({super.key});

  @override
  State<DocsSurface> createState() => _DocsSurfaceState();
}

class _DocsSurfaceState extends State<DocsSurface> {
  late final QuillController _controller;
  late final FocusNode _focus;
  late final ScrollController _scroll;
  late final DocsSession _session;
  late final DocsFindController _find;
  late final DocsSpellChecker _spell;

  Timer? _settle;

  /// A document is "open" once the user made or opened one. Until then Writer
  /// shows its own door rather than an empty page that silently discards.
  bool _open = false;

  int _words = 0;
  int _characters = 0;
  int _paragraphs = 0;

  @override
  void initState() {
    super.initState();
    _controller = QuillController.basic();
    _focus = FocusNode();
    _scroll = ScrollController();
    _session = DocsSession(() => _controller.document.toDelta());
    _find = DocsFindController(_controller);
    _spell = DocsSpellChecker(_controller);
    _controller.addListener(_onDocumentChanged);
    _session.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    _settle?.cancel();
    _controller.removeListener(_onDocumentChanged);
    _session.removeListener(_onSessionChanged);
    _find.dispose();
    _spell.dispose();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    // Async by design: it may still be flushing an autosave file.
    unawaited(_session.disposeSession());
    super.dispose();
  }

  // ---- document lifecycle ----

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  /// Coalesced so a burst of typing costs one recount and one dirty flag, not
  /// one per keystroke.
  void _onDocumentChanged() {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      if (_open) _session.touch();
      _recount();
      // Only discards results if the text really changed; revealing an issue
      // just moves the caret, and that must not cancel the review.
      _spell.invalidate();
    });
  }

  void _recount() {
    final text = _controller.document.toPlainText();
    final trimmed = text.trim();
    final words = trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
    final paragraphs = text
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .length;
    setState(() {
      _words = words;
      _characters = trimmed.length;
      _paragraphs = paragraphs;
    });
    _find.refresh();
  }

  void _loadDocument(Delta delta) {
    _controller.document = Document.fromDelta(delta);
    _open = true;
    _recount();
  }

  void _newDocument() {
    _controller.document = Document.fromDelta(DocsCodec.blank());
    _session.reset();
    _open = true;
    _recount();
    _focus.requestFocus();
  }

  Future<void> _openFile() async {
    final file = await StudioProductModule.openFile(
      context,
      StudioFormats.docs,
    );
    if (file == null || !mounted) return;
    // Word goes down the async path: importing one can write its pictures out.
    final result = file.extension == 'docx'
        ? await DocsCodec.importDocx(file)
        : DocsCodec.importFile(file);
    if (!mounted) return;
    _loadDocument(result.delta);
    // The payload is the Delta, so the session can serialise, revert and
    // report a size without re-reading the original file.
    _session.adopt(file, result.delta);
    if (result.notice != null) {
      docsToast(context, result.notice!, isError: true);
    }
    _focus.requestFocus();
  }

  String get _baseName {
    final n = _session.fileName ?? 'Untitled';
    final dot = n.lastIndexOf('.');
    return dot > 0 ? n.substring(0, dot) : n;
  }

  // ---- export ----

  Future<void> _write(DocsFormat format, {bool share = false}) async {
    try {
      final delta = _controller.document.toDelta();
      final Uint8List bytes = switch (format) {
        DocsFormat.html => Uint8List.fromList(utf8.encode(DocsCodec.toHtml(delta))),
        DocsFormat.markdown =>
          Uint8List.fromList(utf8.encode(DocsCodec.toMarkdown(delta))),
        DocsFormat.docx => await DocsDocxExporter.convert(delta),
        DocsFormat.writer =>
          Uint8List.fromList(utf8.encode(DocsCodec.toDeltaJson(delta))),
      };
      final name = '$_baseName.${format.extension}';
      final file = await StudioExporter.writeToDocuments(bytes, name);
      if (!mounted) return;

      if (share) {
        await StudioExporter.share(file, subject: _baseName);
        return;
      }
      // Only the native format can honestly claim the session is saved; the
      // HTML and Markdown copies are derivatives and would leave the editor
      // still holding unsaved work.
      if (format.isNative) _session.markSaved(bytes, name: name);
      docsToast(context, 'Saved $name');
    } catch (e) {
      if (mounted) docsToast(context, 'Export failed: $e', isError: true);
    }
  }

  // ---- embeds ----

  Future<void> _addImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2400,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      final path = await _persist(picked);
      if (!mounted) return;
      _insertEmbed(BlockEmbed.image(path));
    } catch (e) {
      if (mounted) {
        docsToast(context, 'That image could not be added: $e', isError: true);
      }
    }
  }

  /// The picker hands back a temporary copy that the OS may delete, and the
  /// Delta stores a path. Move it somewhere that survives so the document
  /// still renders tomorrow.
  Future<String> _persist(XFile picked) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final folder = Directory('${dir.path}/collider_studio/media');
      if (!await folder.exists()) await folder.create(recursive: true);
      final name = picked.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final target = File(
        '${folder.path}/${DateTime.now().millisecondsSinceEpoch}_$name',
      );
      await target.writeAsBytes(await picked.readAsBytes(), flush: true);
      return target.path;
    } catch (_) {
      // Fall back to the picker's path; better a temporary image than none.
      return picked.path;
    }
  }

  void _insertEmbed(BlockEmbed embed) {
    try {
      final selection = _controller.selection;
      final index = selection.baseOffset < 0 ? 0 : selection.baseOffset;
      final length = selection.extentOffset - selection.start;
      _controller
        ..skipRequestKeyboard = true
        ..replaceText(
          index,
          length.clamp(0, _controller.document.length - index),
          embed,
          null,
        )
        ..moveCursorToPosition(index + 1);
    } catch (e) {
      docsToast(context, 'That could not be inserted here: $e', isError: true);
    }
  }

  void _insertTable() =>
      _insertEmbed(DocsTableEmbed(DocsTable(const []).encode()));

  // ---- assists ----

  Future<void> _runAssist(String title) async {
    try {
      final changed = DocsAssists.apply(
        _controller,
        DocsAssists.transformFor(title),
      );
      docsToast(
        context,
        changed == 0
            ? 'Nothing to change — $title found no matches.'
            : '$title applied to $changed runs.',
      );
    } catch (e) {
      docsToast(context, '$title failed: $e', isError: true);
    }
  }

  // ---- build ----

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _commandBar(),
        if (_open) ...[
          DocsFormatBar(
            controller: _controller,
            onPickImage: () => _addImage(ImageSource.gallery),
            onTakePhoto: () => _addImage(ImageSource.camera),
            onInsertTable: _insertTable,
          ),
        ],
        Expanded(child: _open ? _page() : _emptyState()),
        _statusStrip(),
      ],
    );
  }

  Widget _commandBar() {
    return Container(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: VColors.borderLight, width: 0.5),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        VSpace.sm,
        VSpace.xs,
        VSpace.xs,
        VSpace.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Text(
                  _session.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VType.callout(weight: FontWeight.w600),
                ),
                if (_session.dirty) ...[
                  const SizedBox(width: VSpace.xs),
                  Tooltip(
                    message: 'Unsaved changes',
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: VColors.accentOrange,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_open) ...[
            VCircleButton(
              icon: Icons.search_rounded,
              size: 28,
              tooltip: 'Find & replace',
              onTap: () async {
                await showDocsFindReplace(context, _find);
                if (mounted) _focus.requestFocus();
              },
            ),
            const SizedBox(width: VSpace.xxs),
            VCircleButton(
              icon: Icons.save_rounded,
              size: 28,
              tooltip: 'Save',
              onTap: () => _write(DocsFormat.writer),
            ),
            const SizedBox(width: VSpace.xxs),
            VCircleButton(
              icon: Icons.ios_share_rounded,
              size: 28,
              tooltip: 'Export & share',
              onTap: () => showDocsSheet<void>(
                context: context,
                child: DocsSheet(
                  title: 'Export',
                  subtitle: 'Saved to Documents/Studio',
                  child: Column(
                    children: [
                      for (final f in DocsFormat.values) ...[
                        DocsMenuRow(
                          title: 'Save as ${f.label}',
                          subtitle: f.blurb,
                          icon: Icons.save_alt_rounded,
                          onTap: () {
                            Navigator.of(context).pop();
                            _write(f);
                          },
                        ),
                        const SizedBox(height: VSpace.xxs),
                      ],
                      for (final f in DocsFormat.values)
                        DocsMenuRow(
                          title: 'Share ${f.label}',
                          subtitle: 'Opens the system share sheet',
                          icon: Icons.ios_share_rounded,
                          onTap: () {
                            Navigator.of(context).pop();
                            _write(f, share: true);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: VSpace.xxs),
            VCircleButton(
              icon: Icons.auto_fix_high_rounded,
              size: 28,
              tooltip: 'Writing assists',
              onTap: () => showDocsSheet<void>(
                context: context,
                child: DocsSheet(
                  title: 'Writing assists',
                  subtitle:
                      'Spell check uses the system dictionary. The transforms below '
                      'only rewrite text — they do not know what a word is.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _SectionLabel('Dictionary'),
                      DocsMenuRow(
                        title: 'Check spelling',
                        subtitle: _spell.isRunning
                            ? 'Checking with the system dictionary…'
                            : 'Real spell check via the OS dictionary. '
                                  'Android and iOS only; nothing leaves the device.',
                        icon: Icons.spellcheck_rounded,
                        onTap: () async {
                          Navigator.of(context).pop();
                          await showDocsSpellSheet(context, _spell);
                        },
                      ),
                      const SizedBox(height: VSpace.sm),
                      const _SectionLabel('Text transforms'),
                      for (final title in DocsAssists.descriptions.keys) ...[
                        DocsMenuRow(
                          title: title,
                          subtitle: DocsAssists.descriptions[title],
                          icon: Icons.play_arrow_rounded,
                          onTap: () {
                            Navigator.of(context).pop();
                            _runAssist(title);
                          },
                        ),
                        const SizedBox(height: VSpace.xxs),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: VSpace.xxs),
          ],
          VCircleButton(
            icon: Icons.note_add_rounded,
            size: 28,
            tooltip: 'New document',
            onTap: _newDocument,
          ),
          const SizedBox(width: VSpace.xxs),
          VCircleButton(
            icon: Icons.folder_open_rounded,
            size: 28,
            tooltip: 'Open file',
            onTap: _openFile,
          ),
        ],
      ),
    );
  }

  Widget _page() {
    return Padding(
      padding: const EdgeInsets.all(VSpace.sm),
      child: VGlass(
        material: VMaterial.work,
        radius: VRadius.card,
        padding: EdgeInsets.zero,
        child: QuillEditor(
          controller: _controller,
          focusNode: _focus,
          scrollController: _scroll,
          config: QuillEditorConfig(
            placeholder: 'Start writing…',
            padding: const EdgeInsets.fromLTRB(
              VSpace.xl,
              VSpace.lg,
              VSpace.xl,
              VSpace.xxxl,
            ),
            maxContentWidth: 760,
            customStyles: _darkStyles(),
            embedBuilders: [
              const DocsTableEmbedBuilder(),
              // Video is not offered in the toolbar, so it is not registered
              // here either: a Delta can still carry one from an import.
              ...FlutterQuillEmbeds.editorBuilders(
                videoEmbedConfig: null,
                imageEmbedConfig: const QuillEditorImageEmbedConfig(
                  shouldRemoveImageCallback: _neverRemoveImage,
                  imageErrorWidgetBuilder: _imageError,
                ),
              ),
            ],
            textCapitalization: TextCapitalization.sentences,
            enableAlwaysIndentOnTab: true,
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(VSpace.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: VGlass(
            material: VMaterial.work,
            radius: VRadius.card,
            padding: const EdgeInsets.all(VSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: VColors.fillCell,
                  ),
                  child: const Icon(
                    Icons.description_rounded,
                    size: 24,
                    color: VColors.textSecondary,
                  ),
                ),
                const SizedBox(height: VSpace.md),
                Text(
                  'Open or create a document',
                  style: VType.title2(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: VSpace.xs),
                Text(
                  'Writer opens .docx, .txt, .md, .html and its own .json documents, '
                  'and exports back to HTML, Markdown or a Writer file.',
                  textAlign: TextAlign.center,
                  style: VType.caption(),
                ),
                const SizedBox(height: VSpace.lg),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: VSpace.xs,
                  runSpacing: VSpace.xs,
                  children: [
                    VButton(
                      label: 'Open file',
                      icon: Icons.folder_open_rounded,
                      variant: VButtonVariant.primary,
                      onTap: _openFile,
                    ),
                    VButton(
                      label: 'New document',
                      icon: Icons.note_add_rounded,
                      onTap: _newDocument,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusStrip() {
    String stat(String label, int value) => '$label $value';
    final minutes = (_words / 220).ceil();
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: VColors.borderLight, width: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: VSpace.md,
        vertical: VSpace.xs,
      ),
      child: Row(
        children: [
          Text(stat('Words', _words), style: VType.caption()),
          const SizedBox(width: VSpace.md),
          Text(stat('Characters', _characters), style: VType.caption()),
          const SizedBox(width: VSpace.md),
          Text(stat('Paragraphs', _paragraphs), style: VType.caption()),
          const Spacer(),
          if (_open && _words > 0)
            Text(
              '~${minutes < 1 ? 1 : minutes} min read',
              style: VType.caption(),
            ),
        ],
      ),
    );
  }
}

/// Group label inside a menu, so "dictionary" and "transforms" never read as
/// one undifferentiated list.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: VSpace.xs, bottom: VSpace.xs),
    child: Text(text.toUpperCase(), style: VType.caption()),
  );
}

/// Quill draws dark-on-light by default. Collider's page is glass over a dark
/// wallpaper, so the whole text style set is restated here in V type — otherwise
/// a document body would be near-invisible.
DefaultStyles _darkStyles() {
  final base = VType.body();
  const hs = HorizontalSpacing(0, 0);

  TextStyle block(TextStyle s) => s.copyWith(
    color: VColors.textPrimary,
    decoration: TextDecoration.none,
    height: 1.35,
  );

  TextStyle heading(double size) => block(
    base.copyWith(fontSize: size, fontWeight: FontWeight.w700, height: 1.18),
  );

  return DefaultStyles(
    h1: DefaultTextBlockStyle(
      heading(30),
      hs,
      const VerticalSpacing(12, 0),
      VerticalSpacing.zero,
      null,
    ),
    h2: DefaultTextBlockStyle(
      heading(24),
      hs,
      const VerticalSpacing(10, 0),
      VerticalSpacing.zero,
      null,
    ),
    h3: DefaultTextBlockStyle(
      heading(19),
      hs,
      const VerticalSpacing(8, 0),
      VerticalSpacing.zero,
      null,
    ),
    h4: DefaultTextBlockStyle(
      heading(17),
      hs,
      const VerticalSpacing(8, 0),
      VerticalSpacing.zero,
      null,
    ),
    h5: DefaultTextBlockStyle(
      heading(16),
      hs,
      const VerticalSpacing(6, 0),
      VerticalSpacing.zero,
      null,
    ),
    h6: DefaultTextBlockStyle(
      heading(15),
      hs,
      const VerticalSpacing(6, 0),
      VerticalSpacing.zero,
      null,
    ),
    paragraph: DefaultTextBlockStyle(
      block(base),
      hs,
      const VerticalSpacing(6, 0),
      VerticalSpacing.zero,
      null,
    ),
    lineHeightNormal: DefaultTextBlockStyle(
      block(base.copyWith(height: 1.2)),
      hs,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    lineHeightTight: DefaultTextBlockStyle(
      block(base.copyWith(height: 1.15)),
      hs,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    lineHeightOneAndHalf: DefaultTextBlockStyle(
      block(base.copyWith(height: 1.5)),
      hs,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    lineHeightDouble: DefaultTextBlockStyle(
      block(base.copyWith(height: 2)),
      hs,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    bold: const TextStyle(fontWeight: FontWeight.w700),
    italic: const TextStyle(fontStyle: FontStyle.italic),
    underline: const TextStyle(decoration: TextDecoration.underline),
    strikeThrough: const TextStyle(decoration: TextDecoration.lineThrough),
    subscript: const TextStyle(fontFeatures: [FontFeature.subscripts()]),
    superscript: const TextStyle(fontFeatures: [FontFeature.superscripts()]),
    small: const TextStyle(fontSize: VType.sm),
    color: VColors.textPrimary,
    link: VType.body().copyWith(
      color: VColors.accentBlue,
      decoration: TextDecoration.underline,
    ),
    inlineCode: InlineCodeStyle(
      style: block(
        base.copyWith(
          fontFamily: 'Consolas',
          fontSize: VType.sm,
          color: VColors.accentTeal,
        ),
      ),
      backgroundColor: VColors.fillCell,
      radius: const Radius.circular(VRadius.xs),
    ),
    placeHolder: DefaultTextBlockStyle(
      base.copyWith(color: VColors.textTertiary, height: 1.35),
      hs,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    lists: DefaultListBlockStyle(
      block(base),
      hs,
      const VerticalSpacing(4, 0),
      VerticalSpacing.zero,
      null,
      _DarkCheckbox(),
    ),
    quote: DefaultTextBlockStyle(
      base.copyWith(color: VColors.textSecondary),
      hs,
      const VerticalSpacing(8, 0),
      const VerticalSpacing(8, 0),
      const BoxDecoration(
        border: Border(left: BorderSide(width: 3, color: VColors.borderHeavy)),
      ),
    ),
    code: DefaultTextBlockStyle(
      block(
        base.copyWith(
          fontFamily: 'Consolas',
          fontSize: VType.sm,
          color: VColors.accentTeal,
        ),
      ),
      hs,
      const VerticalSpacing(8, 0),
      const VerticalSpacing(8, 0),
      BoxDecoration(
        color: VColors.fillCell,
        borderRadius: BorderRadius.circular(VRadius.sm),
      ),
    ),
    indent: DefaultTextBlockStyle(
      block(base),
      const HorizontalSpacing(24, 0),
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    align: DefaultTextBlockStyle(
      block(base),
      hs,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    leading: DefaultTextBlockStyle(
      block(base),
      hs,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    ),
    sizeSmall: block(base.copyWith(fontSize: 13)),
    sizeLarge: block(base.copyWith(fontSize: 20)),
    sizeHuge: block(base.copyWith(fontSize: 28)),
  );
}

/// Quill's default checkbox is built from `colorScheme.surface`, which is a
/// pale slab in a dark app.
class _DarkCheckbox extends QuillCheckboxBuilder {
  @override
  Widget build({
    required BuildContext context,
    required bool isChecked,
    required ValueChanged<bool> onChanged,
  }) {
    return VPress(
      onTap: () => onChanged(!isChecked),
      child: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: isChecked ? VColors.accentBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isChecked ? VColors.accentBlue : VColors.borderHeavy,
            width: 1,
          ),
        ),
        child: isChecked
            ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
            : null,
      ),
    );
  }
}

/// A removed image should not delete the user's photo. Writer keeps the file
/// and lets the OS cache decide.
Future<bool> _neverRemoveImage(String url) async => false;

Widget _imageError(BuildContext context, Object error, StackTrace? stackTrace) {
  return Container(
    height: 72,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: VColors.fillCell,
      borderRadius: BorderRadius.circular(VRadius.sm),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.broken_image_rounded,
          size: 16,
          color: VColors.textTertiary,
        ),
        const SizedBox(width: VSpace.xs),
        Text('Image unavailable', style: VType.caption()),
      ],
    ),
  );
}
