import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart'
    show PdfDocument, PdfPage, PdfPageRotation, PdfPageWithRotationExtension;

import '../../../core/vision/vision_kit.dart';
import '../shared/studio_intake.dart';
import 'pdf_engine.dart';
import 'pdf_model.dart';

/// Page-level operations, all lossless.
///
/// Every one of these runs through PDFium on the real document, so the text
/// layer, links, vector art and form data all survive. Nothing here rasterises.
class PdfPageOps {
  PdfPageOps._();

  /// Move a page to a new position. [from] and [to] are 0-based.
  static Future<Uint8List> movePage(
    PdfDocumentModel model,
    int from,
    int to,
  ) async {
    final order = List<int>.generate(model.pageCount, (i) => i);
    if (from < 0 || from >= order.length) {
      throw const PdfEngineException('That page no longer exists.');
    }
    final target = to.clamp(0, order.length - 1);
    if (target == from) return model.baseBytes;
    order.removeAt(from);
    order.insert(target, from);
    return _apply(model, order);
  }

  /// Delete the given 0-based page indices.
  static Future<Uint8List> deletePages(
    PdfDocumentModel model,
    Set<int> indices,
  ) async {
    final keep = <int>[
      for (var i = 0; i < model.pageCount; i++)
        if (!indices.contains(i)) i,
    ];
    if (keep.isEmpty) {
      throw const PdfEngineException('A document needs at least one page.');
    }
    return _apply(model, keep);
  }

  /// Put a second copy of [index] immediately after it.
  static Future<Uint8List> duplicatePage(
    PdfDocumentModel model,
    int index,
  ) async {
    if (index < 0 || index >= model.pageCount) {
      throw const PdfEngineException('That page no longer exists.');
    }
    final order = List<int>.generate(model.pageCount, (i) => i)
      ..insert(index + 1, index);
    return _apply(model, order);
  }

  /// Rotate one page clockwise (or counter-clockwise) by 90 degrees.
  static Future<Uint8List> rotatePage(
    PdfDocumentModel model,
    int index,
    bool clockwise,
  ) async {
    final doc = await PdfEngine.open(model.baseBytes, sourceName: 'studio-pageop');
    if (doc == null) {
      throw const PdfEngineException('The document could not be read.');
    }
    try {
      final pages = doc.pages;
      if (index < 0 || index >= pages.length) {
        throw const PdfEngineException('That page no longer exists.');
      }
      final delta = clockwise
          ? PdfPageRotation.clockwise90
          : PdfPageRotation.clockwise270;
      final rotated = <PdfPage>[];
      for (var i = 0; i < pages.length; i++) {
        rotated.add(i == index ? pages[i].rotatedBy(delta) : pages[i]);
      }
      final bytes = await PdfEngine.assemblePages(doc, rotated);
      // Rotation does not change the page count or order, so the payloads stay
      // where they are; only the page sizes can change.
      final sizes = await _pageSizesOf(bytes);
      model.applyPageOperation(
        bytes: bytes,
        pageSizes: sizes,
        newOrder: [for (var i = 0; i < model.pageCount; i++) i],
      );
      return bytes;
    } finally {
      await _dispose(doc);
    }
  }

  /// Extract a 1-based inclusive page range into a brand new document.
  static Future<Uint8List> extractRange(
    PdfDocumentModel model,
    int fromPage,
    int toPage,
  ) async {
    final doc = await PdfEngine.open(model.baseBytes, sourceName: 'studio-split');
    if (doc == null) {
      throw const PdfEngineException('The document could not be read.');
    }
    try {
      final total = doc.pages.length;
      final from = fromPage.clamp(1, total) - 1;
      final to = toPage.clamp(1, total) - 1;
      if (to < from) {
        throw const PdfEngineException('That range is empty.');
      }
      final order = [for (var i = from; i <= to; i++) (0, i)];
      return await PdfEngine.assembleFrom([doc], order: order);
    } finally {
      await _dispose(doc);
    }
  }

  /// Split at a page: everything before it in one document, the rest in
  /// another, and the model becomes the first half.
  static Future<Uint8List> splitAt(
    PdfDocumentModel model,
    int atPage,
  ) async {
    final total = model.pageCount;
    if (atPage <= 1 || atPage > total) {
      throw const PdfEngineException('Pick a page to split at.');
    }
    // Extract the tail from the original bytes first, then reduce the model to
    // the head.
    final second = await extractRange(model, atPage, total);
    await _apply(model, [for (var i = 0; i < atPage - 1; i++) i]);
    return second;
  }

  /// Combine several PDFs into a new document.
  static Future<Uint8List> mergeFiles(List<StudioFile> files) async {
    if (files.isEmpty) {
      throw const PdfEngineException('Pick at least one PDF.');
    }
    final docs = <PdfDocument>[];
    try {
      for (final f in files) {
        final d = await PdfEngine.open(f.bytes, sourceName: f.name);
        if (d != null) docs.add(d);
      }
      if (docs.isEmpty) {
        throw const PdfEngineException('None of those files could be read.');
      }
      if (docs.length < files.length) {
        // Carry on with what opened; the caller reports the count.
      }
      return await PdfEngine.merge(docs);
    } finally {
      for (final d in docs) {
        await _dispose(d);
      }
    }
  }

  /// Apply a new page order to the model, refreshing the base bytes and
  /// carrying the per-page payloads across in the same order.
  static Future<Uint8List> _apply(
    PdfDocumentModel model,
    List<int> order,
  ) async {
    final doc = await PdfEngine.open(model.baseBytes, sourceName: 'studio-pageop');
    if (doc == null) {
      throw const PdfEngineException('The document could not be read.');
    }
    try {
      final bytes = await PdfEngine.assembleFrom(
        [doc],
        order: [for (final i in order) (0, i)],
      );
      // Re-open the result to read the authoritative page sizes of the new
      // document, since a rebuild can normalise them.
      final sizes = await _pageSizesOf(bytes);
      model.applyPageOperation(
        bytes: bytes,
        pageSizes: sizes,
        newOrder: order,
      );
      return bytes;
    } finally {
      await _dispose(doc);
    }
  }

  static Future<List<Size>> _pageSizesOf(Uint8List bytes) async {
    final doc = await PdfEngine.open(bytes, sourceName: 'studio-verify');
    if (doc == null) return const [];
    try {
      return PdfEngine.pageSizes(doc);
    } finally {
      await _dispose(doc);
    }
  }

  static Future<void> _dispose(PdfDocument? doc) async {
    try {
      await doc?.dispose();
    } catch (_) {
      // Best effort.
    }
  }
}

/// A horizontal strip of page thumbnails that can be dragged to reorder.
///
/// Thumbnails render lazily and are cached, because rasterising every page up
/// front is far too slow for a long document.
class PdfThumbnailStrip extends StatefulWidget {
  final PdfDocumentModel model;
  final int currentPage;
  final int reloadToken;
  final void Function(int pageIndex) onTapPage;
  final void Function(int pageIndex) onLongPressPage;

  const PdfThumbnailStrip({
    super.key,
    required this.model,
    required this.currentPage,
    required this.reloadToken,
    required this.onTapPage,
    required this.onLongPressPage,
  });

  @override
  State<PdfThumbnailStrip> createState() => _PdfThumbnailStripState();
}

class _PdfThumbnailStripState extends State<PdfThumbnailStrip> {
  final Map<int, PdfImageData> _thumbs = {};

  @override
  void didUpdateWidget(covariant PdfThumbnailStrip old) {
    super.didUpdateWidget(old);
    if (old.reloadToken != widget.reloadToken) _thumbs.clear();
    if (old.model.pageCount != widget.model.pageCount) _thumbs.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.model.pageCount == 0) return const SizedBox.shrink();
    return SizedBox(
      height: 108,
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.symmetric(horizontal: VSpace.sm, vertical: VSpace.xs),
        itemCount: widget.model.pageCount,
        onReorder: _reorder,
        proxyDecorator: (child, index, animation) => Material(
          color: Colors.transparent,
          child: Transform.scale(scale: 1.06, child: child),
        ),
        itemBuilder: (context, i) {
          return Padding(
            key: ValueKey('thumb-${widget.model.pageAt(i).id}'),
            padding: const EdgeInsets.only(right: VSpace.xs),
            child: _Thumb(
              index: i,
              model: widget.model,
              reloadToken: widget.reloadToken,
              thumb: _thumbs[i],
              selected: i == widget.currentPage - 1,
              onTap: () => widget.onTapPage(i),
              onLongPress: () => widget.onLongPressPage(i),
              onReady: (data) {
                if (!mounted || data == null) return;
                setState(() => _thumbs[i] = data);
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    // ReorderableListView reports the drop index before the removal shift when
    // moving forward.
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target == oldIndex) return;
    try {
      await PdfPageOps.movePage(widget.model, oldIndex, target);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }
}

class _Thumb extends StatefulWidget {
  final int index;
  final PdfDocumentModel model;
  final int reloadToken;
  final PdfImageData? thumb;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final void Function(PdfImageData?) onReady;

  const _Thumb({
    required this.index,
    required this.model,
    required this.reloadToken,
    required this.thumb,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onReady,
  });

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _maybeLoad();
  }

  @override
  void didUpdateWidget(covariant _Thumb old) {
    super.didUpdateWidget(old);
    if (old.reloadToken != widget.reloadToken || old.thumb != widget.thumb) {
      _maybeLoad();
    }
  }

  Future<void> _maybeLoad() async {
    if (_loading || widget.thumb != null) return;
    final token = widget.reloadToken;
    final bytes = widget.model.baseBytes;
    if (bytes.isEmpty) return;
    _loading = true;
    PdfDocument? doc;
    try {
      doc = await PdfEngine.open(bytes, sourceName: 'studio-thumb-$token');
      if (doc == null || widget.index >= doc.pages.length) {
        widget.onReady(null);
        return;
      }
      final data = await PdfEngine.renderPageRgba(
        doc.pages[widget.index],
        scale: 0.35,
        maxPixels: 400 * 600,
      );
      if (!mounted) return;
      widget.onReady(data);
    } catch (_) {
      if (mounted) widget.onReady(null);
    } finally {
      _loading = false;
      await PdfPageOps._dispose(doc);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.thumb;
    return ReorderableDragStartListener(
      index: widget.index,
      child: VPress(
        onTap: widget.onTap,
        tooltip: 'Page ${widget.index + 1}',
        child: Container(
          width: 68,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: VColors.fillCell,
            borderRadius: BorderRadius.circular(VRadius.xs),
            border: Border.all(
              color: widget.selected ? VColors.accentBlue : VColors.borderLight,
              width: widget.selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(VRadius.xs - 2),
                  child: data == null
                      ? const ColoredBox(
                          color: VColors.fillRecessed,
                          child: Center(
                            child: Icon(
                              Icons.description_rounded,
                              size: 14,
                              color: VColors.textTertiary,
                            ),
                          ),
                        )
                      : Image.memory(data.rgba, fit: BoxFit.contain, gaplessPlayback: true),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${widget.index + 1}',
                style: VType.caption(
                  color: widget.selected ? VColors.accentBlue : VColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
