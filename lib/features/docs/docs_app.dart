import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../core/theme/mavis_controls.dart';
import '../../core/theme/mavis_theme.dart';
import '../../core/theme/mavis_window.dart';
import '../../core/vision/vision_kit.dart';
import 'docs_store.dart';

/// Docs, in a window.
///
/// Ported from funwithflutter/google-docs-clone-flutter: the document grid,
/// the document page (title, saved indicator, rich-text toolbar, editor), the
/// File / Edit menus and the debounced-save controller are all kept. What is
/// different: Appwrite is gone (documents are local), Riverpod v1 is gone
/// (plain listeners), Quill 4 is now Quill 11, and the whole thing is a
/// window over the wallpaper instead of a full-screen route.
/// The Docs toolbar, themed by Mavis.
///
/// flutter_quill's `config.iconTheme` is experimental and only reaches embed
/// buttons; every regular button resolves its icon theme through
/// `QuillToolbarButtonOptionsResolver` from `buttonOptions.base`. Both are
/// set here so no toolbar icon falls back to a flat accent colour.
QuillSimpleToolbarConfig mavisDocsToolbarConfig(MavisTokens t) {
  final iconTheme = QuillIconTheme(
    iconButtonUnselectedData: IconButtonData(
      color: t.textSecondary,
      hoverColor: t.fill,
      highlightColor: t.fillActive,
      splashColor: t.fillActive,
    ),
    // The active format is an accent glyph on a glass chip — never the flat
    // blue filled square Material ships for IconButton.filled.
    iconButtonSelectedData: IconButtonData(
      color: t.accent,
      hoverColor: t.fill,
      highlightColor: t.fillActive,
      splashColor: t.fillActive,
      style: IconButton.styleFrom(backgroundColor: t.fillActive),
    ),
  );
  return QuillSimpleToolbarConfig(
    multiRowsDisplay: false,
    showDividers: false,
    showFontFamily: false,
    showFontSize: false,
    showColorButton: false,
    showBackgroundColorButton: false,
    showSearchButton: false,
    showSubscript: false,
    showSuperscript: false,
    showInlineCode: false,
    showSmallButton: false,
    showDirection: false,
    color: t.textSecondary,
    sectionDividerColor: t.hairline,
    iconTheme: iconTheme,
    // flutter_quill reads config.iconTheme for embed buttons only; every
    // regular button resolves its icon theme from buttonOptions.base.
    buttonOptions: QuillSimpleToolbarButtonOptions(
      base: QuillToolbarBaseButtonOptions(iconTheme: iconTheme),
    ),
    decoration: const BoxDecoration(color: Color(0x00000000)),
  );
}

class DocsAppWindow extends StatefulWidget {
  const DocsAppWindow({super.key, required this.onClose, this.onSendToHub});

  final VoidCallback onClose;

  /// Hands the open document's plain text to the Smart Gen hub.
  final void Function(String text)? onSendToHub;

  @override
  State<DocsAppWindow> createState() => _DocsAppWindowState();
}

class _DocsAppWindowState extends State<DocsAppWindow> {
  DocsDocumentController? _controller;
  final TextEditingController _title = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    DocsStore.instance.load().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _open(String id) {
    final page = DocsStore.instance.byId(id);
    if (page == null) return;
    _controller?.dispose();
    _title.text = page.title;
    setState(() => _controller = DocsDocumentController(page: page));
  }

  void _close() {
    _controller?.dispose();
    _controller = null;
    _title.clear();
    setState(() {});
  }

  Future<void> _create() async {
    final page = await DocsStore.instance.create();
    if (mounted) _open(page.id);
  }

  Future<void> _delete() async {
    final c = _controller;
    if (c == null) return;
    final ok = await showMavisConfirm(
      context: context,
      title: 'Delete this document?',
      message: 'It is removed from this device. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await DocsStore.instance.delete(c.page.id);
    _close();
  }

  Future<void> _duplicate() async {
    final c = _controller;
    if (c == null) return;
    final page = await DocsStore.instance.create(title: '${c.page.title} copy');
    await DocsStore.instance.update(page.copyWith(content: c.document.toDelta().toJson()));
    if (mounted) _open(page.id);
  }

  Future<void> _fileMenu() async {
    final open = _controller != null;
    await showMavisActionSheet<void>(
      context: context,
      title: 'File',
      actions: <MavisSheetAction>[
        MavisSheetAction(label: 'New document', icon: Icons.note_add_outlined, primary: open, onPressed: _create),
        if (open) MavisSheetAction(label: 'All documents', icon: Icons.grid_view_rounded, onPressed: _close),
        if (open) MavisSheetAction(label: 'Duplicate', icon: Icons.copy_rounded, onPressed: _duplicate),
        if (open && widget.onSendToHub != null)
          MavisSheetAction(
            label: 'Send to Smart Gen hub',
            icon: Icons.auto_awesome_outlined,
            onPressed: () => widget.onSendToHub?.call(_controller!.document.toPlainText().trim()),
          ),
        if (open) MavisSheetAction(label: 'Delete', icon: Icons.delete_outline_rounded, destructive: true, onPressed: _delete),
      ],
    );
  }

  Future<void> _editMenu() async {
    final c = _controller;
    if (c == null) return;
    await showMavisActionSheet<void>(
      context: context,
      title: 'Edit',
      actions: <MavisSheetAction>[
        MavisSheetAction(label: 'Undo', icon: Icons.undo_rounded, onPressed: c.quill.undo),
        MavisSheetAction(label: 'Redo', icon: Icons.redo_rounded, onPressed: c.quill.redo),
        MavisSheetAction(
          label: 'Select all',
          icon: Icons.select_all_rounded,
          onPressed: () => c.quill.updateSelection(
            TextSelection(baseOffset: 0, extentOffset: c.document.length - 1),
            ChangeSource.local,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = _controller != null;
    return MavisWindow(
      title: 'Docs',
      subtitle: open ? _controller!.page.title : 'Documents on this device',
      onClose: widget.onClose,
      leading: open
          ? MavisGlassIconButton(icon: Icons.arrow_back_rounded, tooltip: 'All documents', onPressed: _close)
          : null,
      actions: <Widget>[
        MavisGlassButton(label: 'File', icon: Icons.folder_outlined, compact: true, onPressed: _fileMenu),
        if (open) MavisGlassButton(label: 'Edit', icon: Icons.edit_outlined, compact: true, onPressed: _editMenu),
      ],
      child: _loading
          ? Center(child: MavisActivity(radius: 12))
          : AnimatedSwitcher(
              duration: MavisMotion.base,
              switchInCurve: MavisMotion.glide,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(animation), child: child),
              ),
              child: open ? _editor(_controller!) : _grid(),
            ),
    );
  }

  Widget _grid() {
    return ValueListenableBuilder<List<DocsPageData>>(
      valueListenable: DocsStore.instance.pages,
      builder: (context, pages, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MavisSectionLabel(
              'All documents',
              trailing: MavisGlassButton(label: 'New', icon: Icons.add_rounded, compact: true, tone: MavisButtonTone.prominent, onPressed: _create),
            ),
            Expanded(
              child: GridView.builder(
                padding: EdgeInsets.zero,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 230,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.86,
                ),
                itemCount: pages.length,
                itemBuilder: (context, i) {
                  final page = pages[i];
                  return _DocumentTile(page: page, onTap: () => _open(page.id))
                      .animate(delay: (i * 40).ms)
                      .fadeIn(duration: MavisMotion.base, curve: MavisMotion.glide)
                      .slideY(begin: 0.06, duration: MavisMotion.base, curve: MavisMotion.glide);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _editor(DocsDocumentController c) {
    final t = context.mavis;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: MavisField(
                controller: _title,
                style: t.title,
                placeholder: 'Untitled',
                onChanged: c.setTitle,
                padding: EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceSm),
              ),
            ),
            SizedBox(width: t.spaceSm),
            ListenableBuilder(
              listenable: c,
              builder: (context, _) => _SavedIndicator(saved: c.isSaved),
            ),
          ],
        ),
        SizedBox(height: t.spaceSm),
        MavisGlassPanel(
          radius: t.radiusMd,
          tint: t.fill,
          blurSigma: t.blurLight,
          shadow: VElev.e2,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: QuillSimpleToolbar(
            controller: c.quill,
            config: mavisDocsToolbarConfig(t),
          ),
        ),
        SizedBox(height: t.spaceSm),
        Expanded(
          child: MavisGlassPanel(
            radius: t.radiusMd,
            tint: t.glass,
            padding: EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceSm),
            child: DefaultTextStyle(
              style: t.body.copyWith(fontSize: 16, color: t.textPrimary),
              child: QuillEditor.basic(
                controller: c.quill,
                config: const QuillEditorConfig(
                  placeholder: 'Start writing…',
                  padding: EdgeInsets.zero,
                  expands: true,
                  autoFocus: false,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedIndicator extends StatelessWidget {
  const _SavedIndicator({required this.saved});

  final bool saved;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return AnimatedSwitcher(
      duration: MavisMotion.fast,
      child: Row(
        key: ValueKey<bool>(saved),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: saved ? t.success : t.warning),
          ),
          const SizedBox(width: 6),
          Text(saved ? 'Saved' : 'Saving', style: t.caption.copyWith(color: t.textMuted)),
        ],
      ),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({required this.page, required this.onTap});

  final DocsPageData page;
  final VoidCallback onTap;

  static String _preview(DocsPageData page) {
    try {
      final text = Document.fromJson(page.content).toPlainText().trim();
      return text.isEmpty ? 'Empty document' : text;
    } on Object catch (error) {
      debugPrint('Docs preview failed for ${page.id}: $error');
      return 'Unreadable document';
    }
  }

  static String _ago(DateTime time) {
    final d = DateTime.now().difference(time);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    if (d.inDays == 1) return 'Yesterday';
    return '${d.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    final title = page.title.trim().isEmpty ? 'Untitled' : page.title;
    return VPress(
      onTap: onTap,
      child: MavisGlassPanel(
        radius: t.radiusMd,
        tint: t.fill,
        blurSigma: t.blurLight,
        shadow: VElev.e2,
        padding: EdgeInsets.all(t.spaceSm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.callout.copyWith(fontWeight: FontWeight.w600)),
            SizedBox(height: t.spaceXs),
            Expanded(
              child: Text(
                _preview(page),
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: t.caption.copyWith(color: t.textMuted, height: 1.35),
              ),
            ),
            Text(_ago(page.updatedAt), style: t.caption.copyWith(color: t.textMuted)),
          ],
        ),
      ),
    );
  }
}
