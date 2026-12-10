import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/vision/vision_kit.dart';
import 'pdf_annotations.dart';
import 'pdf_engine.dart';
import 'pdf_model.dart';

/// Page tint. `none` is the real page; the others are reading aids.
enum PdfTint { none, sepia, dark }

/// Where a tap landed, resolved against the viewer's page layout.
class PdfPageHit {
  final int pageIndex;
  final PdfPoint point;
  const PdfPageHit(this.pageIndex, this.point);
}

/// Imperative handle the module uses to drive the viewer.
///
/// Kept separate from pdfrx's own controller so the module never has to care
/// whether the viewer has finished attaching yet.
class PdfViewerPaneController {
  PdfViewerController? _viewer;

  int _currentPage = 1;
  int get currentPage => _currentPage;
  set currentPage(int v) => _currentPage = v < 1 ? 1 : v;

  void _attach(PdfViewerController c) => _viewer = c;
  void _detach(PdfViewerController c) {
    if (identical(_viewer, c)) _viewer = null;
  }

  bool get isReady => _viewer?.isReady ?? false;

  Future<void> goToPage(int pageNumber) async {
    final v = _viewer;
    if (v == null) return;
    try {
      await v.goToPage(pageNumber: pageNumber);
    } catch (_) {
      // Navigating to a page that does not exist is not worth a crash.
    }
  }

  Future<void> zoomIn() async {
    try {
      await _viewer?.zoomUp();
    } catch (_) {}
  }

  Future<void> zoomOut() async {
    try {
      await _viewer?.zoomDown();
    } catch (_) {}
  }

  /// Zoom so the current page fills the viewport's width.
  Future<void> fitWidth() async {
    await _fit(onlyWidth: true);
  }

  /// Zoom so the whole current page is visible at once.
  Future<void> fitPage() async {
    await _fit(onlyWidth: false);
  }

  Future<void> _fit({required bool onlyWidth}) async {
    final v = _viewer;
    if (v == null || !v.isReady) return;
    try {
      final pages = v.pages;
      final index = (_currentPage - 1).clamp(0, pages.length - 1);
      if (pages.isEmpty) return;
      final size = PdfEngine.displayedSize(pages[index]);
      if (size.width <= 0 || size.height <= 0) return;
      final fitW = v.viewSize.width / size.width;
      final fitH = v.viewSize.height / size.height;
      final zoom = onlyWidth ? fitW : (fitW < fitH ? fitW : fitH);
      await v.setZoom(v.visibleRect.center, zoom.clamp(v.minScale, v.maxScale));
    } catch (_) {}
  }

  void clearTextSelection() {
    try {
      _viewer?.textSelectionDelegate.clearTextSelection();
    } catch (_) {}
  }
}

/// The document surface: pdfrx's viewer plus our overlay layer.
class PdfViewerPane extends StatefulWidget {
  final PdfDocumentModel model;
  final PdfViewerPaneController controller;

  /// Bumped whenever the base bytes change, forcing a clean viewer rebuild.
  final int reloadToken;

  final PdfToolMode toolMode;
  final Set<String> selectedIds;
  final PdfTint tint;

  final void Function(int pageNumber) onPageChanged;
  final void Function(int pageIndex, PdfPoint point) onPlace;
  final void Function(PdfOverlay overlay) onSelectOverlay;
  final void Function(String overlayId, PdfBox box) onMoveOverlay;
  final void Function(String overlayId) onDeleteOverlay;
  final void Function(String overlayId) onEditTextBox;
  final void Function(int pageIndex, List<PdfPoint> stroke) onInkStroke;

  const PdfViewerPane({
    super.key,
    required this.model,
    required this.controller,
    required this.reloadToken,
    required this.toolMode,
    required this.selectedIds,
    required this.tint,
    required this.onPageChanged,
    required this.onPlace,
    required this.onSelectOverlay,
    required this.onMoveOverlay,
    required this.onDeleteOverlay,
    required this.onEditTextBox,
    required this.onInkStroke,
  });

  @override
  State<PdfViewerPane> createState() => PdfViewerPaneState();
}

class PdfViewerPaneState extends State<PdfViewerPane> {
  final PdfViewerController _viewer = PdfViewerController();

  PdfTextSelection? _selection;
  String? _error;

  /// Ink strokes in progress, keyed by 1-based page number.
  final Map<int, List<PdfPoint>> _ink = {};
  int _inkPage = 0;
  PdfPoint? _inkLast;

  @override
  void dispose() {
    super.dispose();
  }

  /// The live text selection, lifted into page space.
  /// Called by the module when the user asks to edit what they selected.
  PdfSelectionInfo? takeSelection() {
    final s = _selection;
    if (s == null) return null;
    return selectionInfoFrom(s);
  }

  /// Drop the current selection, dismissing the selection handles.
  void clearTextSelection() {
    _selection = null;
    try {
      _viewer.textSelectionDelegate.clearTextSelection();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  void _handlePageChanged(int? pageNumber) {
    // The page counter is the only chrome that tracks scrolling, and it is
    // driven from here rather than from the transform, so a pan does not
    // rebuild the viewer on every frame.
    final p = pageNumber ?? widget.controller._currentPage;
    if (p == widget.controller._currentPage) return;
    widget.controller._currentPage = p < 1 ? 1 : p;
    widget.onPageChanged(widget.controller._currentPage);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    Widget viewer = PdfViewer.data(
      widget.model.baseBytes,
      // The source name must be unique per document or the viewer may reuse a
      // cached handle; the token keeps it unique across reloads.
      sourceName: 'studio-${widget.reloadToken}',
      controller: _viewer,
      params: PdfViewerParams(
        margin: VSpace.sm,
        backgroundColor: VColors.fillRecessed,
        onPageChanged: _handlePageChanged,
        onViewerReady: (document, controller) {
          widget.controller._attach(controller);
          if (mounted) setState(() {});
        },
        onDocumentChanged: (document) {
          if (document == null) widget.controller._detach(_viewer);
        },
        onDocumentLoadFinished: (documentRef, loadSucceeded) {
          if (loadSucceeded) {
            if (_error != null && mounted) setState(() => _error = null);
            return;
          }
          if (mounted) {
            setState(() => _error =
                'This PDF could not be opened. It may be corrupt or password-protected.');
          }
        },
        textSelectionParams: PdfTextSelectionParams(
          enabled: true,
          onTextSelectionChange: (selection) => _selection = selection,
        ),
        // A tap on the page arms the current tool. Returning false lets the
        // viewer keep its own tap behaviour (links, selection) when no
        // placement tool is active.
        onGeneralTap: (context, controller, details) {
          if (!_isPlacing) return false;
          final hit = _hitTest(details.documentPosition);
          if (hit == null) return true;
          widget.onPlace(hit.pageIndex, hit.point);
          return true;
        },
        pageOverlaysBuilder: (context, pageRectInViewer, page) {
          final index = page.pageNumber - 1;
          if (index < 0 || index >= widget.model.pageCount) {
            return const [];
          }
          return [
            PdfOverlayLayer(
              geometry: PdfEngine.geometryOf(page),
              pageRectInViewer: pageRectInViewer,
              page: widget.model.pageAt(index),
              selectedIds: widget.selectedIds,
              mode: widget.toolMode,
              textEdits: widget.model.pageAt(index).textEdits,
              onSelect: widget.onSelectOverlay,
              onMove: widget.onMoveOverlay,
              onDelete: widget.onDeleteOverlay,
              onEditText: widget.onEditTextBox,
              onPlace: (_) {},
            ),
          ];
        },
      ),
    );

    final filter = _tintFilter(widget.tint);
    if (filter != null) {
      viewer = ColorFiltered(colorFilter: filter, child: viewer);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(VRadius.sm),
      child: Stack(
        children: [
          Positioned.fill(child: viewer),
          if (widget.toolMode == PdfToolMode.ink)
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _onInkDown,
                onPointerMove: _onInkMove,
                onPointerUp: (_) => _onInkUp(),
                onPointerCancel: (_) => _onInkUp(),
              ),
            ),
          if (_error != null)
            Positioned.fill(
              child: _ErrorCard(
                message: _error!,
                onDismiss: () => setState(() => _error = null),
              ),
            ),
        ],
      ),
    );
  }

  bool get _isPlacing =>
      widget.toolMode == PdfToolMode.textBox ||
      widget.toolMode == PdfToolMode.image ||
      widget.toolMode == PdfToolMode.highlight;

  /// Resolve a document-space point to a page index and a page-space point.
  ///
  /// `pageLayouts` gives each page's rect in document space (top-left origin);
  /// page space is bottom-left origin, hence the flip on the Y axis.
  PdfPageHit? _hitTest(Offset documentPosition) {
    try {
      if (!_viewer.isReady) return null;
      final rects = _viewer.layout.pageLayouts;
      for (var i = 0; i < rects.length; i++) {
        final r = rects[i];
        if (!r.contains(documentPosition)) continue;
        final x = (documentPosition.dx - r.left).clamp(0.0, r.width);
        final y = (r.bottom - documentPosition.dy).clamp(0.0, r.height);
        return PdfPageHit(i, PdfPoint(x, y));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Local pointer position -> document position, via the inverse of the
  /// viewer's own transform matrix.
  Offset? _toDocument(Offset local) {
    try {
      if (!_viewer.isReady) return null;
      final inverse = Matrix4.inverted(Matrix4.fromFloat64List(_viewer.value.storage));
      return MatrixUtils.transformPoint(inverse, local);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ ink

  void _onInkDown(PointerDownEvent e) {
    final doc = _toDocument(e.localPosition);
    if (doc == null) return;
    final hit = _hitTest(doc);
    if (hit == null) return;
    _inkPage = hit.pageIndex + 1;
    _inkLast = hit.point;
    _ink[_inkPage] = [hit.point];
    if (mounted) setState(() {});
  }

  void _onInkMove(PointerMoveEvent e) {
    if (_inkPage == 0) return;
    final doc = _toDocument(e.localPosition);
    if (doc == null) return;
    final hit = _hitTest(doc);
    if (hit == null || hit.pageIndex + 1 != _inkPage) return;
    final last = _inkLast;
    if (last == null) return;
    // Skip sub-pixel jitter so a stroke stays a sensible size.
    if ((hit.point.x - last.x).abs() < 0.7 &&
        (hit.point.y - last.y).abs() < 0.7) {
      return;
    }
    _ink[_inkPage]?.add(hit.point);
    _inkLast = hit.point;
    if (mounted) setState(() {});
  }

  void _onInkUp() {
    if (_inkPage == 0) return;
    final page = _inkPage;
    final stroke = _ink[page];
    _inkPage = 0;
    _inkLast = null;
    if (stroke != null && stroke.length > 1) {
      widget.onInkStroke(page - 1, stroke);
    }
    if (mounted) setState(() {});
  }

  ColorFilter? _tintFilter(PdfTint tint) => switch (tint) {
        PdfTint.none => null,
        // Warm the whole page toward paper.
        PdfTint.sepia => const ColorFilter.matrix(<double>[
            0.393, 0.769, 0.189, 0, 0,
            0.349, 0.686, 0.168, 0, 0,
            0.272, 0.534, 0.131, 0, 0,
            0, 0, 0, 1, 0,
          ]),
        // Invert so a white page reads as a dark one.
        PdfTint.dark => const ColorFilter.matrix(<double>[
            -1, 0, 0, 0, 255,
            0, -1, 0, 0, 255,
            0, 0, -1, 0, 255,
            0, 0, 0, 1, 0,
          ]),
      };
}

/// A corrupt or encrypted document degrades to a readable message rather than
/// a red screen.
class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _ErrorCard({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: VColors.fillRecessed,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: VGlass(
            material: VMaterial.modal,
            radius: VRadius.lg,
            padding: const EdgeInsets.all(VSpace.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: VColors.textSecondary,
                  size: 28,
                ),
                const SizedBox(height: VSpace.xs),
                Text('This page could not be shown', style: VType.title2()),
                const SizedBox(height: VSpace.xxs),
                Text(message, style: VType.caption(), textAlign: TextAlign.center),
                const SizedBox(height: VSpace.sm),
                VButton(label: 'Dismiss', dense: true, onTap: onDismiss),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
