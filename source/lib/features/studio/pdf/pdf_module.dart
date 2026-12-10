import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdfrx/pdfrx.dart' show PdfDocument, PdfPoint;

import '../../../core/vision/vision_kit.dart';
import '../shared/studio_exporter.dart';
import '../shared/studio_intake.dart';
import '../shared/studio_product.dart';
import '../studio_module.dart';
import 'pdf_annotations.dart';
import 'pdf_dialogs.dart';
import 'pdf_engine.dart';
import 'pdf_model.dart';
import 'pdf_ocr.dart';
import 'pdf_page_ops.dart';
import 'pdf_viewer.dart';
import 'pdf_writer.dart';

/// The formats this module's intake accepts.
const List<String> kPdfExtensions = ['pdf'];

/// The PDF product: a real reader/editor built on PDFium (pdfrx) with an
/// on-device OCR pass and overlay stamping on export.
class PdfModule extends StudioProductModule {
  @override
  StudioModule get module => StudioModule.pdf;

  @override
  List<String> get acceptedExtensions => kPdfExtensions;

  @override
  Widget buildSurface(BuildContext context) => const PdfSurface();
}

/// The module's own chrome and body.
///
/// The container keeps this alive across module switches via a GlobalKey, so
/// everything the user has open - document, zoom, tool, selection - survives a
/// trip to Sheets and back.
class PdfSurface extends StatefulWidget {
  const PdfSurface({super.key});

  @override
  State<PdfSurface> createState() => _PdfSurfaceState();
}

class _PdfSurfaceState extends State<PdfSurface> {
  final PdfDocumentModel _model = PdfDocumentModel.empty();
  final PdfViewerPaneController _viewer = PdfViewerPaneController();

  /// Handle on the viewer pane, needed to read the live text selection.
  final GlobalKey<PdfViewerPaneState> _paneKey = GlobalKey<PdfViewerPaneState>();

  late final PdfSession _session = PdfSession(_model);

  /// Bumped whenever the base bytes change so the viewer rebuilds cleanly.
  int _reloadToken = 0;

  PdfToolMode _tool = PdfToolMode.none;
  final Set<String> _selected = {};

  /// Page the selected overlay lives on, so a drag does not scan every page.
  int _selectedPage = 0;
  PdfTint _tint = PdfTint.none;
  int _currentPage = 1;

  bool _busy = false;
  String? _busyLabel;
  int? _ocrDone;
  int? _ocrTotal;

  /// A long-lived PDFium handle kept for OCR; the viewer opens its own.
  PdfDocument? _ocrSource;

  @override
  void initState() {
    super.initState();
    _model.addListener(_onModelChanged);
    // Let the session's autosave produce the same bytes the Save button would.
    PdfExporterBridge.builder = (m) => PdfWriter.build(m);
  }

  @override
  void dispose() {
    _model.removeListener(_onModelChanged);
    PdfExporterBridge.builder = null;
    unawaited(_disposeOcrSource());
    unawaited(_session.disposeSession());
    super.dispose();
  }

  void _onModelChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _disposeOcrSource() async {
    final doc = _ocrSource;
    _ocrSource = null;
    try {
      await doc?.dispose();
    } catch (_) {
      // Best effort.
    }
  }

  // ------------------------------------------------------------- utilities

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Run an operation with a single busy flag, turning any failure into a
  /// message rather than a crash.
  Future<void> _guard(Future<void> Function() body) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyLabel = null;
    });
    try {
      await body();
    } on PdfEngineException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Push freshly built bytes back into the model as the new clean base, so a
  /// second save is a no-op and page operations keep working on real content.
  Future<void> _rebase(Uint8List bytes) async {
    final doc = await PdfEngine.open(bytes, sourceName: 'studio-rebase');
    var sizes = const <Size>[];
    if (doc != null) {
      sizes = PdfEngine.pageSizes(doc);
      await _dispose(doc);
    }
    _model.adoptDocument(bytes: bytes, pageSizes: sizes);
    _session.markSaved(bytes);
    _reloadToken++;
  }

  static Future<void> _dispose(PdfDocument? doc) async {
    try {
      await doc?.dispose();
    } catch (_) {
      // Best effort.
    }
  }

  String get _baseName => _session.fileName ?? 'document.pdf';

  String _suggestName(String suffix) {
    final n = _baseName;
    final dot = n.lastIndexOf('.');
    final stem = dot > 0 ? n.substring(0, dot) : n;
    return '$stem$suffix.pdf';
  }

  // ----------------------------------------------------------------- files

  Future<void> _openFile() async {
    final file = await StudioProductModule.openFile(context, kPdfExtensions);
    if (file == null) return;
    await _guard(() => _adopt(file));
  }

  Future<void> _adopt(StudioFile file) async {
    final doc = await PdfEngine.open(file.bytes, sourceName: file.name);
    if (doc == null) {
      _toast('That PDF could not be opened. It may be corrupt or encrypted.');
      return;
    }
    if (doc.pages.isEmpty) {
      await _dispose(doc);
      _toast('That PDF has no pages.');
      return;
    }
    await _disposeOcrSource();
    // The engine keeps this handle alive for OCR; the viewer opens its own.
    _ocrSource = doc;
    _model.adoptDocument(bytes: file.bytes, pageSizes: PdfEngine.pageSizes(doc));
    _session.adoptFile(file);
    _session.markClean();
    _tool = PdfToolMode.none;
    _selected.clear();
    _currentPage = 1;
    _viewer.currentPage = 1;
    _reloadToken++;
  }

  /// Replace the open document with freshly built bytes (merge, split).
  Future<void> _adoptBytes(Uint8List bytes, String name) async {
    final doc = await PdfEngine.open(bytes, sourceName: name);
    if (doc == null) {
      _toast('That document could not be read.');
      return;
    }
    if (doc.pages.isEmpty) {
      await _dispose(doc);
      _toast('That document has no pages.');
      return;
    }
    await _disposeOcrSource();
    _ocrSource = doc;
    _model.adoptDocument(bytes: bytes, pageSizes: PdfEngine.pageSizes(doc));
    _session.adoptFile(StudioFile(name: name, bytes: bytes));
    _session.markClean();
    _selected.clear();
    _tool = PdfToolMode.none;
    _currentPage = 1;
    _viewer.currentPage = 1;
    _reloadToken++;
  }

  Future<void> _save() async {
    await _guard(() async {
      setState(() => _busyLabel = 'Writing');
      final result = await PdfWriter.build(_model);
      await _adoptExport(result);
      try {
        await StudioExporter.writeToDocuments(result.bytes, _baseName);
        _toast('Saved to your Studio folder.');
      } catch (e) {
        _toast('The document was rebuilt but could not be written: $e');
      }
    });
  }

  /// Take the result of a write back into the working document.
  ///
  /// A rebuilt file is a new document, so the model adopts it. A file that
  /// only gained annotations is the same document, and the model keeps
  /// holding the edits — which is what leaves them selectable and
  /// deletable.
  Future<void> _adoptExport(PdfExport result) async {
    if (result.rebased) {
      await _rebase(result.bytes);
      return;
    }
    _session.markSaved(result.bytes);
  }

  Future<void> _share() async {
    await _guard(() async {
      setState(() => _busyLabel = 'Preparing');
      final result = await PdfWriter.build(_model);
      final f = await StudioExporter.writeToDocuments(result.bytes, _baseName);
      await StudioExporter.share(f, subject: _baseName);
    });
  }

  Future<void> _openIn() async {
    await _guard(() async {
      setState(() => _busyLabel = 'Preparing');
      final result = await PdfWriter.build(_model);
      final f = await StudioExporter.writeToDocuments(result.bytes, _baseName);
      final ok = await StudioExporter.openInViewer(f);
      if (!ok) _toast('No app on this device can open that file.');
    });
  }

  Future<void> _revert() async {
    final original = _session.originalBytes;
    if (original == null) {
      _toast('There is nothing to revert to.');
      return;
    }
    await _guard(() async {
      final doc = await PdfEngine.open(original, sourceName: 'revert');
      if (doc == null) {
        _toast('The original file could not be read.');
        return;
      }
      if (doc.pages.isEmpty) {
        await _dispose(doc);
        _toast('That file has no pages.');
        return;
      }
      await _disposeOcrSource();
      _ocrSource = doc;
      _model.adoptDocument(bytes: original, pageSizes: PdfEngine.pageSizes(doc));
      _session.markClean();
      _selected.clear();
      _reloadToken++;
      _toast('Reverted to the opened file.');
    });
  }

  // ------------------------------------------------------------ merge/split

  Future<void> _merge() async {
    final files = await StudioProductModule.openFiles(context, kPdfExtensions);
    if (files.isEmpty) return;
    await _guard(() async {
      setState(() => _busyLabel = 'Merging');
      final bytes = await PdfPageOps.mergeFiles(files);
      await _adoptBytes(bytes, 'merged.pdf');
      _toast('Merged ${files.length} files.');
    });
  }

  Future<void> _extractRange() async {
    if (_model.isEmpty) return;
    final range = await showPageRangeDialog(
      context,
      title: 'Extract pages',
      pageCount: _model.pageCount,
    );
    if (range == null) return;
    await _guard(() async {
      setState(() => _busyLabel = 'Extracting');
      final bytes = await PdfPageOps.extractRange(_model, range.from, range.to);
      final name = _suggestName('-p${range.from}-${range.to}');
      await StudioExporter.writeToDocuments(bytes, name);
      _toast('Extracted pages ${range.from}-${range.to} to $name');
    });
  }

  Future<void> _splitAt() async {
    if (_model.isEmpty) return;
    final range = await showPageRangeDialog(
      context,
      title: 'Split at page',
      pageCount: _model.pageCount,
    );
    if (range == null) return;
    await _guard(() async {
      setState(() => _busyLabel = 'Splitting');
      final second = await PdfPageOps.splitAt(_model, range.from);
      final name = _suggestName('-part2');
      await StudioExporter.writeToDocuments(second, name);
      _reloadToken++;
      _toast('Split written to $name. This document is now the first part.');
    });
  }

  // -------------------------------------------------------------- page ops

  Future<void> _rotate(int index, bool clockwise) async {
    await _guard(() async {
      setState(() => _busyLabel = 'Rotating');
      await PdfPageOps.rotatePage(_model, index, clockwise);
      _reloadToken++;
      _session.touch();
    });
  }

  Future<void> _duplicate(int index) async {
    await _guard(() async {
      setState(() => _busyLabel = 'Duplicating');
      await PdfPageOps.duplicatePage(_model, index);
      _reloadToken++;
      _session.touch();
    });
  }

  Future<void> _delete(int index) async {
    if (_model.pageCount <= 1) {
      _toast('A document needs at least one page.');
      return;
    }
    final confirmed = await showVAlert(
      context,
      icon: Icons.delete_rounded,
      title: 'Delete page ${index + 1}?',
      message: 'This removes the page from the document.',
      actions: const [
        VAlertChoice('Cancel'),
        VAlertChoice('Delete', destructive: true),
      ],
    );
    if (confirmed != 1) return;
    await _guard(() async {
      setState(() => _busyLabel = 'Deleting');
      await PdfPageOps.deletePages(_model, {index});
      _reloadToken++;
      _session.touch();
    });
  }

  Future<void> _showPageActions(int index) async {
    final action = await _pickFromMenu(<(IconData, String, String)>[
      (Icons.rotate_90_degrees_cw_rounded, 'Rotate clockwise', 'rot_cw'),
      (Icons.rotate_90_degrees_ccw_rounded, 'Rotate anticlockwise', 'rot_ccw'),
      (Icons.content_copy_rounded, 'Duplicate page', 'dup'),
      (Icons.delete_rounded, 'Delete page', 'del'),
      (Icons.notes_rounded, 'Notes for this page', 'notes'),
      (Icons.content_cut_rounded, 'Extract this page', 'extract_one'),
    ], title: 'Page ${index + 1}');
    if (action == null || !mounted) return;

    switch (action) {
      case 'rot_cw':
        await _rotate(index, true);
      case 'rot_ccw':
        await _rotate(index, false);
      case 'dup':
        await _duplicate(index);
      case 'del':
        await _delete(index);
      case 'notes':
        await _showNotes(index);
      case 'extract_one':
        await _extractRange();
    }
  }

  /// The shared glass menu used by both the toolbar menu and page actions.
  Future<String?> _pickFromMenu(
    List<(IconData, String, String)> rows, {
    String? title,
  }) {
    return showDialog<String>(
      context: context,
      barrierColor: VOverlay.scrim,
      builder: (context) {
        final size = MediaQuery.sizeOf(context);
        return Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: size.width < 768 ? 300 : 340,
                maxHeight: size.height * 0.7,
              ),
              child: VGlass(
                material: VMaterial.modal,
                radius: VRadius.lg,
                padding: const EdgeInsets.all(VSpace.xs),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (title != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          VSpace.sm,
                          VSpace.xs,
                          VSpace.sm,
                          VSpace.xs,
                        ),
                        child: Row(
                          children: [
                            Text(title, style: VType.title2()),
                            const Spacer(),
                            VCircleButton(
                              icon: Icons.close_rounded,
                              size: 28,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                    for (final r in rows)
                      PdfMenuRow(
                        icon: r.$1,
                        label: r.$2,
                        onTap: () => Navigator.of(context).pop(r.$3),
                      ),
                    const SizedBox(height: VSpace.xxs),
                    PdfMenuRow(
                      icon: Icons.close_rounded,
                      label: 'Close',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------------ notes

  Future<void> _showNotes(int index) async {
    if (index < 0 || index >= _model.pageCount) return;
    await showNotesPanel(
      context,
      pageNumber: index + 1,
      notes: List.of(_model.pageAt(index).notes),
      onAdd: (text) {
        _model.addNote(
          index,
          PdfNote(
            id: 'n${DateTime.now().microsecondsSinceEpoch}',
            text: text,
            createdAt: DateTime.now(),
          ),
        );
        _session.touch();
      },
      onEdit: (id, text) {
        _model.updateNote(index, id, text);
        _session.touch();
      },
      onDelete: (id) {
        _model.removeNote(index, id);
        _session.touch();
      },
    );
    if (mounted) setState(() {});
  }

  // -------------------------------------------------------------------- OCR

  Future<void> _runOcr({required bool allPages}) async {
    if (_model.isEmpty) return;
    if (!PdfOcrService.isSupported) {
      _toast(PdfOcrService.unavailableMessage);
      return;
    }
    await _guard(() async {
      final source = await _ensureOcrSource();
      if (source == null) {
        _toast('The document could not be read for OCR.');
        return;
      }
      final targets = allPages
          ? List<int>.generate(_model.pageCount, (i) => i)
          : [if (_currentPage - 1 < _model.pageCount) _currentPage - 1];
      if (targets.isEmpty) return;

      setState(() {
        _ocrDone = 0;
        _ocrTotal = targets.length;
        _busyLabel = 'Reading text';
      });
      await PdfOcrService.recognizePages(
        _model,
        source,
        pageIndices: targets,
        onProgress: (done, total) {
          if (mounted) setState(() => _ocrDone = done);
        },
      );
      if (mounted) {
        setState(() {
          _ocrDone = null;
          _ocrTotal = null;
        });
      }
      final found = _model.ocrPageCount;
      _toast('Text recognised on $found page(s).');
    });
  }

  Future<PdfDocument?> _ensureOcrSource() async {
    final existing = _ocrSource;
    if (existing != null) return existing;
    final doc = await PdfEngine.open(_model.baseBytes, sourceName: 'studio-ocr');
    _ocrSource = doc;
    return doc;
  }

  Future<void> _exportOcrText() async {
    final text = _model.ocrText;
    if (text.trim().isEmpty) {
      _toast('No recognised text yet. Run OCR first.');
      return;
    }
    await _guard(() async {
      final bytes = Uint8List.fromList(text.codeUnits);
      final f = await StudioExporter.writeToDocuments(bytes, _suggestName('-ocr'));
      await StudioExporter.share(f, subject: 'OCR text');
    });
  }

  Future<void> _clearOcr() async {
    await _guard(() async {
      for (var i = 0; i < _model.pageCount; i++) {
        _model.clearOcr(i);
      }
    });
  }

  // --------------------------------------------------------------- overlays

  Future<void> _onPlace(int pageIndex, PdfPoint point) async {
    switch (_tool) {
      case PdfToolMode.textBox:
        final draft = await showTextBoxEditor(context, title: 'Add text box');
        if (draft == null || !mounted) return;
        _model.addOverlay(
          pageIndex,
          PdfOverlay(
            id: 'o${DateTime.now().microsecondsSinceEpoch}',
            kind: PdfOverlayKind.textBox,
            // A first box big enough to read at a glance.
            box: PdfBox(point.x, point.y + 60, point.x + 220, point.y),
            text: draft.text,
            fontSize: draft.fontSize,
            color: draft.color,
            bold: draft.bold,
          ),
        );
        _session.touch();
        _setTool(PdfToolMode.none);
      case PdfToolMode.image:
        final data = await _pickImage();
        if (data == null || !mounted) return;
        _model.addOverlay(
          pageIndex,
          PdfOverlay(
            id: 'o${DateTime.now().microsecondsSinceEpoch}',
            kind: PdfOverlayKind.image,
            box: _imageBox(pageIndex, point, data),
            image: data,
          ),
        );
        _session.touch();
        _setTool(PdfToolMode.none);
      case PdfToolMode.highlight:
        _model.addOverlay(
          pageIndex,
          PdfOverlay(
            id: 'o${DateTime.now().microsecondsSinceEpoch}',
            kind: PdfOverlayKind.highlight,
            box: PdfBox(point.x, point.y, point.x + 140, point.y + 14),
            color: PdfColorValue.yellow,
          ),
        );
        _session.touch();
      case PdfToolMode.none:
      case PdfToolMode.select:
      case PdfToolMode.ink:
      case PdfToolMode.note:
        break;
    }
  }

  void _setTool(PdfToolMode mode) {
    if (mounted) setState(() => _tool = mode);
  }

  /// A box with the image's aspect ratio, capped to a sensible page fraction
  /// and kept inside the page.
  PdfBox _imageBox(int pageIndex, PdfPoint point, PdfImageData data) {
    final size = _model.pageSizeAt(pageIndex);
    final maxW = size.width * 0.4;
    final maxH = size.height * 0.4;
    final ar = data.height == 0 ? 1.0 : data.width / data.height;
    var w = maxW;
    var h = w / ar;
    if (h > maxH) {
      h = maxH;
      w = h * ar;
    }
    final left = point.x.clamp(0.0, (size.width - w).clamp(0.0, double.infinity));
    final bottom =
        point.y.clamp(0.0, (size.height - h).clamp(0.0, double.infinity));
    return PdfBox(left, bottom + h, left + w, bottom);
  }

  Future<PdfImageData?> _pickImage() async {
    if (kIsWeb) {
      _toast('Inserting an image is not available on the web build.');
      return null;
    }
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
      );
      if (file == null) return null;
      // The await matters: without it a decode failure escapes this catch.
      return await decodeToRgba(await file.readAsBytes());
    } catch (e) {
      _toast('That image could not be opened: $e');
      return null;
    }
  }

  /// Decode any image Flutter can read into raw RGBA for the `pdf` package.
  /// Uses the engine's own codec rather than a third-party decoder, so there
  /// is no extra dependency to justify.
  static Future<PdfImageData?> decodeToRgba(Uint8List bytes) async {
    if (bytes.isEmpty) return null;
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return PdfImageData(
        data.buffer.asUint8List(),
        frame.image.width,
        frame.image.height,
      );
    } catch (_) {
      return null;
    } finally {
      codec?.dispose();
    }
  }

  void _onInkStroke(int pageIndex, List<PdfPoint> stroke) {
    if (stroke.length < 2) return;
    var minX = stroke.first.x, maxX = stroke.first.x;
    var minY = stroke.first.y, maxY = stroke.first.y;
    for (final p in stroke) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    _model.addOverlay(
      pageIndex,
      PdfOverlay(
        id: 'o${DateTime.now().microsecondsSinceEpoch}',
        kind: PdfOverlayKind.ink,
        box: PdfBox(minX, maxY, maxX, minY),
        color: const PdfColorValue(0xFFD93025),
        fontSize: 2.5,
        ink: stroke,
      ),
    );
    _session.touch();
  }

  /// Find which page an overlay id lives on.
  int _pageOfOverlay(String id) {
    for (var i = 0; i < _model.pageCount; i++) {
      if (_model.pageAt(i).overlays.any((o) => o.id == id)) return i;
    }
    return -1;
  }

  PdfOverlay? _overlayById(String id) {
    for (var i = 0; i < _model.pageCount; i++) {
      for (final o in _model.pageAt(i).overlays) {
        if (o.id == id) return o;
      }
    }
    return null;
  }

  Future<void> _editSelectedText() async {
    final selection = _paneKey.currentState?.takeSelection();
    if (selection == null) {
      _toast('Select some text on the page first.');
      return;
    }
    final draft = await showTextEditDialog(
      context,
      before: selection.text,
      after: selection.text,
    );
    if (draft == null || !mounted) return;
    final pageIndex = selection.pageNumber - 1;
    if (pageIndex < 0 || pageIndex >= _model.pageCount) return;
    _model.addTextEdit(
      pageIndex,
      PdfTextEdit(
        id: 'e${DateTime.now().microsecondsSinceEpoch}',
        box: selection.box,
        before: selection.text,
        after: draft.text,
      ),
    );
    _session.touch();
    _paneKey.currentState?.clearTextSelection();
    if (mounted) setState(() {});
  }

  Future<void> _editTextBox(String overlayId) async {
    final match = _overlayById(overlayId);
    if (match == null) return;
    final pageIndex = _pageOfOverlay(overlayId);
    final draft = await showTextBoxEditor(
      context,
      title: 'Edit text box',
      initialText: match.text ?? '',
      initialSize: match.fontSize,
      initialColor: match.color,
      initialBold: match.bold,
    );
    if (draft == null || !mounted) return;
    _model.updateOverlay(
      pageIndex,
      match.copyWith(
        text: draft.text,
        fontSize: draft.fontSize,
        color: draft.color,
        bold: draft.bold,
      ),
    );
    _session.touch();
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    if (_model.isEmpty) return _buildEmpty(context);

    return Column(
      children: [
        _buildToolbar(context),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: VSpace.xs),
            child: PdfViewerPane(
              key: _paneKey,
              model: _model,
              controller: _viewer,
              reloadToken: _reloadToken,
              toolMode: _tool,
              selectedIds: _selected,
              tint: _tint,
              onPageChanged: (p) => setState(() => _currentPage = p),
              onPlace: _onPlace,
              onSelectOverlay: (o) => setState(() {
                _selected
                  ..clear()
                  ..add(o.id);
                _selectedPage = _pageOfOverlay(o.id);
              }),
              onMoveOverlay: (id, box) {
                final pageIndex = _selectedPage >= 0 ? _selectedPage : _pageOfOverlay(id);
                final match = _overlayById(id);
                if (match == null || pageIndex < 0) return;
                _model.updateOverlay(pageIndex, match.copyWith(box: box));
              },
              onDeleteOverlay: (id) {
                final pageIndex = _pageOfOverlay(id);
                if (pageIndex < 0) return;
                _model.removeOverlay(pageIndex, id);
                _session.touch();
                setState(() => _selected.clear());
              },
              onEditTextBox: _editTextBox,
              onInkStroke: _onInkStroke,
            ),
          ),
        ),
        _buildStatusBar(context),
        PdfThumbnailStrip(
          model: _model,
          currentPage: _currentPage,
          reloadToken: _reloadToken,
          onTapPage: (i) {
            _viewer.goToPage(i + 1);
            setState(() => _currentPage = i + 1);
          },
          onLongPressPage: _showPageActions,
        ),
      ],
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(VSpace.lg),
            child: VGlass(
              material: VMaterial.elevated,
              radius: VRadius.lg,
              padding: const EdgeInsets.all(VSpace.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.picture_as_pdf_rounded,
                    size: 32,
                    color: VColors.textSecondary,
                  ),
                  const SizedBox(height: VSpace.xs),
                  Text('No document open', style: VType.title2()),
                  const SizedBox(height: VSpace.xxs),
                  Text(
                    'Open a PDF to read, annotate, run OCR on, or reorganise pages.',
                    style: VType.footnote(),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: VSpace.md),
                  VButton(
                    label: 'Open PDF',
                    icon: Icons.folder_open_rounded,
                    variant: VButtonVariant.primary,
                    expand: true,
                    onTap: _openFile,
                  ),
                  const SizedBox(height: VSpace.xs),
                  VButton(
                    label: 'Merge PDFs',
                    icon: Icons.call_merge_rounded,
                    expand: true,
                    onTap: _merge,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(VSpace.sm, VSpace.xs, VSpace.sm, 0),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ToolButton(
                    icon: Icons.text_fields_rounded,
                    label: 'Text box',
                    active: _tool == PdfToolMode.textBox,
                    onTap: () => _setTool(
                      _tool == PdfToolMode.textBox ? PdfToolMode.none : PdfToolMode.textBox,
                    ),
                  ),
                  _ToolButton(
                    icon: Icons.image_rounded,
                    label: 'Image',
                    active: _tool == PdfToolMode.image,
                    onTap: () => _setTool(
                      _tool == PdfToolMode.image ? PdfToolMode.none : PdfToolMode.image,
                    ),
                  ),
                  _ToolButton(
                    icon: Icons.border_color_rounded,
                    label: 'Highlight',
                    active: _tool == PdfToolMode.highlight,
                    onTap: () => _setTool(
                      _tool == PdfToolMode.highlight ? PdfToolMode.none : PdfToolMode.highlight,
                    ),
                  ),
                  _ToolButton(
                    icon: Icons.gesture_rounded,
                    label: 'Draw',
                    active: _tool == PdfToolMode.ink,
                    onTap: () => _setTool(
                      _tool == PdfToolMode.ink ? PdfToolMode.none : PdfToolMode.ink,
                    ),
                  ),
                  _ToolButton(
                    icon: Icons.notes_rounded,
                    label: 'Notes',
                    active: false,
                    onTap: () => _showNotes(_currentPage - 1),
                  ),
                  _ToolButton(
                    icon: Icons.text_format_rounded,
                    label: 'Edit text',
                    active: false,
                    onTap: _editSelectedText,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: VSpace.xs),
          if (_busy && _busyLabel != null)
            Padding(
              padding: const EdgeInsets.only(right: VSpace.xs),
              child: Text(_busyLabel!, style: VType.caption()),
            )
          else
            Text('$_currentPage / ${_model.pageCount}', style: VType.caption()),
          const SizedBox(width: VSpace.xs),
          VPress(
            tooltip: 'PDF menu',
            onTap: _showMenu,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: VColors.fillCell,
                borderRadius: BorderRadius.circular(VRadius.full),
              ),
              child: const Icon(Icons.more_horiz_rounded, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBar(BuildContext context) {
    if (_ocrDone != null && _ocrTotal != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(VSpace.sm, VSpace.xs, VSpace.sm, 0),
        child: PdfProgressRow(
          label: 'Reading text',
          done: _ocrDone!,
          total: _ocrTotal!,
        ),
      );
    }
    final parts = <String>[];
    final overlays = _model.overlayCount;
    if (overlays > 0) parts.add('$overlays overlay${overlays == 1 ? '' : 's'}');
    final notes = _model.noteCount;
    if (notes > 0) parts.add('$notes note${notes == 1 ? '' : 's'}');
    final ocr = _model.ocrPageCount;
    if (ocr > 0) parts.add('$ocr page${ocr == 1 ? '' : 's'} recognised');
    if (parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(VSpace.sm, VSpace.xs, VSpace.sm, 0),
      child: Text(parts.join(' · '), style: VType.caption()),
    );
  }

  Future<void> _showMenu() async {
    final action = await _pickFromMenu(<(IconData, String, String)>[
      (Icons.folder_open_rounded, 'Open PDF', 'open'),
      (Icons.save_rounded, 'Save', 'save'),
      (Icons.ios_share_rounded, 'Share', 'share'),
      (Icons.open_in_new_rounded, 'Open in', 'open_in'),
      (Icons.call_merge_rounded, 'Merge PDFs', 'merge'),
      (Icons.content_cut_rounded, 'Extract pages', 'extract'),
      (Icons.splitscreen_rounded, 'Split at page', 'split'),
      (Icons.document_scanner_rounded, 'OCR this page', 'ocr_page'),
      (Icons.text_fields_rounded, 'OCR all pages', 'ocr_all'),
      (Icons.notes_rounded, 'Export OCR text', 'ocr_text'),
      (Icons.layers_clear_rounded, 'Clear OCR text', 'ocr_clear'),
      (Icons.fit_screen_rounded, 'Fit width', 'fit_width'),
      (Icons.aspect_ratio_rounded, 'Fit page', 'fit_page'),
      (Icons.zoom_in_rounded, 'Zoom in', 'zoom_in'),
      (Icons.zoom_out_rounded, 'Zoom out', 'zoom_out'),
      (Icons.wb_sunny_rounded, 'Reading tint', 'tint'),
      (Icons.restart_alt_rounded, 'Revert to original', 'revert'),
    ]);
    if (action == null || !mounted) return;

    switch (action) {
      case 'open':
        await _openFile();
      case 'save':
        await _save();
      case 'share':
        await _share();
      case 'open_in':
        await _openIn();
      case 'merge':
        await _merge();
      case 'extract':
        await _extractRange();
      case 'split':
        await _splitAt();
      case 'ocr_page':
        await _runOcr(allPages: false);
      case 'ocr_all':
        await _runOcr(allPages: true);
      case 'ocr_text':
        await _exportOcrText();
      case 'ocr_clear':
        await _clearOcr();
      case 'fit_width':
        await _viewer.fitWidth();
      case 'fit_page':
        await _viewer.fitPage();
      case 'zoom_in':
        await _viewer.zoomIn();
      case 'zoom_out':
        await _viewer.zoomOut();
      case 'tint':
        setState(() {
          _tint = switch (_tint) {
            PdfTint.none => PdfTint.sepia,
            PdfTint.sepia => PdfTint.dark,
            PdfTint.dark => PdfTint.none,
          };
        });
      case 'revert':
        await _revert();
    }
  }
}

/// A toolbar button that shows its tool state.
class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ToolButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: VSpace.xxs),
      child: VPress(
        onTap: onTap,
        tooltip: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: VSpace.xs),
          height: 30,
          decoration: BoxDecoration(
            color: active ? VColors.fillActive : VColors.fillCell,
            borderRadius: BorderRadius.circular(VRadius.full),
            border: Border.all(
              color: active ? VColors.accentBlue : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: active ? VColors.accentBlue : VColors.textSecondary,
              ),
              const SizedBox(width: VSpace.xxs),
              Text(
                label,
                style: VType.caption(
                  color: active ? VColors.accentBlue : VColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row in the module's glass menu.
class PdfMenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const PdfMenuRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VSpace.xxs),
        child: Row(
          children: [
            Icon(icon, size: 17, color: VColors.textSecondary),
            const SizedBox(width: VSpace.sm),
            Expanded(child: Text(label, style: VType.callout())),
          ],
        ),
      ),
    );
  }
}
