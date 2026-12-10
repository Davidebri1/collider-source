import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

import 'pdf_model.dart';

/// Everything the module does to a PDF with PDFium (pdfrx_engine).
///
/// Page operations live here rather than in the widgets because they are the
/// one part of editing that can stay **lossless**: PDFium owns the original
/// document, so reordering, deleting, rotating, duplicating, splitting and
/// merging all rewrite the real file and keep its text layer, links and vector
/// art intact. The `pdf` package is only used later, to burn overlays in.
class PdfEngine {
  PdfEngine._();

  /// Open bytes as a PDFium document. Returns null (after reporting) when the
  /// file is corrupt, empty or password-protected.
  static Future<PdfDocument?> open(
    Uint8List bytes, {
    required String sourceName,
  }) async {
    if (bytes.isEmpty) return null;
    try {
      // The web build has no plugin registrant, so the WASM backend has to be
      // installed first; without this every open fails with
      // "PdfrxEntryFunctions.instance is not initialized" before a single page
      // is rendered.
      //
      // On Android and iOS the PDFium plugin installs the entry points during
      // plugin registration, so it is not needed there -- and it must not run
      // there either: pdfrx's own initializer asks path_provider for a cache
      // directory, which is a plugin call. Making every native open depend on
      // that would break the engine outside a running app.
      if (kIsWeb) {
        await pdfrxFlutterInitialize();
      }
      final doc = await PdfDocument.openData(bytes, sourceName: sourceName);
      if (doc.isEncrypted) {
        // Rendering an encrypted document is best-effort; PDFium will fail on
        // the pages that need the password.
        debugPrint('[PdfEngine] encrypted document: $sourceName');
      }
      return doc;
    } catch (e) {
      debugPrint('[PdfEngine] open failed for $sourceName: $e');
      return null;
    }
  }

  /// Page sizes in points, unrotated, in document order.
  static List<Size> pageSizes(PdfDocument doc) {
    try {
      return doc.pages
          .map((p) => Size(p.width <= 0 ? 612 : p.width, p.height <= 0 ? 792 : p.height))
          .toList();
    } catch (e) {
      debugPrint('[PdfEngine] pageSizes failed: $e');
      return const [];
    }
  }

  /// The page size as displayed (after its own rotation).
  static Size displayedSize(PdfPage page) {
    final swap = page.rotation == PdfPageRotation.clockwise90 ||
        page.rotation == PdfPageRotation.clockwise270;
    return swap ? Size(page.height, page.width) : Size(page.width, page.height);
  }

  static PdfPageGeometry geometryOf(PdfPage page) => PdfPageGeometry(
        pageWidth: page.width,
        pageHeight: page.height,
        rotation: page.rotation,
      );

  /// Rasterise a page to RGBA bytes the `pdf` package can embed.
  ///
  /// PDFium hands back **BGRA**; both ML Kit and our writer want RGBA, so the
  /// channels are swapped here once instead of at every call site. Alpha is
  /// forced opaque because PDFium renders onto an opaque background.
  static Future<PdfImageData?> renderPageRgba(
    PdfPage page, {
    double scale = 2,
    int? maxPixels,
  }) async {
    final displayed = displayedSize(page);
    var w = (displayed.width * scale).round();
    var h = (displayed.height * scale).round();
    if (w <= 0 || h <= 0) return null;

    // Guard against a page that would allocate an enormous bitmap.
    if (maxPixels != null && w * h > maxPixels) {
      final shrink = (maxPixels / (w * h)).toDouble().clamp(0.05, 1.0);
      final k = shrink < 1 ? _sqrt(shrink) : 1.0;
      w = (w * k).round().clamp(1, 20000);
      h = (h * k).round().clamp(1, 20000);
    }

    PdfImage? image;
    try {
      image = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble());
      if (image == null) return null;
      final rgba = bgraToRgba(image.pixels);
      final data = PdfImageData(rgba, image.width, image.height);
      return data;
    } catch (e) {
      debugPrint('[PdfEngine] render failed: $e');
      return null;
    } finally {
      try {
        image?.dispose();
      } catch (_) {
        // PDFium's dispose is best-effort.
      }
    }
  }

  /// Straight BGRA -> RGBA channel swap. Returns the input when the length is
  /// not a whole number of pixels.
  static Uint8List bgraToRgba(Uint8List bgra) {
    if (bgra.length % 4 != 0) return bgra;
    final out = Uint8List(bgra.length);
    for (var i = 0; i < bgra.length; i += 4) {
      out[i] = bgra[i + 2]; // R
      out[i + 1] = bgra[i + 1]; // G
      out[i + 2] = bgra[i]; // B
      out[i + 3] = 255; // opaque
    }
    return out;
  }

  static double _sqrt(double v) => v <= 0 ? 1 : _slowSqrt(v);

  static double _slowSqrt(double v) {
    // dart:math is fine to import, but keeping the dependency surface of this
    // file to typed_data + pdfrx makes the byte helpers easy to lift out.
    var x = v;
    for (var i = 0; i < 24 && x != 0; i++) {
      x = 0.5 * (x + v / x);
    }
    return x;
  }

  // ---------------------------------------------------------------- page ops

  /// Build a new document from [order], where each entry is a
  /// `(documentIndex, pageIndex)` pair. This one primitive backs reorder,
  /// delete, duplicate, split, extract-pages and merge.
  ///
  /// All source documents must stay alive until this returns.
  static Future<Uint8List> assembleFrom(
    List<PdfDocument> sources, {
    required List<(int, int)> order,
  }) async {
    if (order.isEmpty) {
      throw const PdfEngineException('That would leave the document with no pages.');
    }
    final target = sources.first;
    if (target.pages.isEmpty) {
      throw const PdfEngineException('The first document has no pages.');
    }

    final picked = <PdfPage>[];
    var pageNumber = 0;
    for (final (docIndex, pageIndex) in order) {
      if (docIndex < 0 || docIndex >= sources.length) {
        throw const PdfEngineException('Invalid page selection.');
      }
      final pages = sources[docIndex].pages;
      if (pageIndex < 0 || pageIndex >= pages.length) {
        throw const PdfEngineException('Invalid page selection.');
      }
      pageNumber++;
      // withPageNumber yields a distinct page instance, which is what lets the
      // same source page appear twice (duplicate) and keeps the numbering
      // consistent after a reorder.
      picked.add(pages[pageIndex].withPageNumber(pageNumber));
    }

    target.pages = picked;
    final ok = await target.assemble();
    if (!ok) {
      throw const PdfEngineException('The document could not be rebuilt.');
    }
    return target.encodePdf();
  }

  /// Merge several documents into one.
  static Future<Uint8List> merge(List<PdfDocument> sources) async {
    final order = <(int, int)>[];
    for (var d = 0; d < sources.length; d++) {
      for (var p = 0; p < sources[d].pages.length; p++) {
        order.add((d, p));
      }
    }
    return assembleFrom(sources, order: order);
  }

  /// Rotate one page of [doc] and return the new bytes. The page order is
  /// unchanged; only that page's rotation differs.
  static Future<Uint8List> rotatePage(
    PdfDocument doc,
    int pageIndex,
    PdfPageRotation delta,
  ) async {
    final pages = doc.pages;
    if (pageIndex < 0 || pageIndex >= pages.length) {
      throw const PdfEngineException('Invalid page.');
    }
    final picked = <PdfPage>[];
    for (var i = 0; i < pages.length; i++) {
      picked.add(i == pageIndex ? pages[i].rotatedBy(delta) : pages[i]);
    }
    return assemblePages(doc, picked);
  }

  /// Assemble an explicit list of page instances (already rotated and/or
  /// reordered) into [doc].
  static Future<Uint8List> assemblePages(PdfDocument doc, List<PdfPage> pages) async {
    if (pages.isEmpty) {
      throw const PdfEngineException('That would leave the document with no pages.');
    }
    final numbered = <PdfPage>[];
    for (var i = 0; i < pages.length; i++) {
      numbered.add(pages[i].withPageNumber(i + 1));
    }
    doc.pages = numbered;
    final ok = await doc.assemble();
    if (!ok) {
      throw const PdfEngineException('The document could not be rebuilt.');
    }
    return doc.encodePdf();
  }

  /// The text of a page with per-character boxes, used to find the bounds of a
  /// selection and to rebuild a selectable text layer after flattening.
  static Future<PdfPageText?> pageText(PdfPage page) async {
    try {
      return await page.loadStructuredText();
    } catch (e) {
      debugPrint('[PdfEngine] loadStructuredText failed: $e');
      return null;
    }
  }
}

/// A text selection lifted out of the viewer, ready to become an edit.
class PdfSelectionInfo {
  /// 1-based page number, matching what the UI shows.
  final int pageNumber;
  final PdfBox box;
  final String text;

  const PdfSelectionInfo({
    required this.pageNumber,
    required this.box,
    required this.text,
  });
}

/// Convert a live pdfrx selection into page space.
///
/// The selection is only meaningful for the duration of the callback, so the
/// text and the character boxes are copied out immediately.
PdfSelectionInfo? selectionInfoFrom(PdfTextSelection selection) {
  final range = selection.textSelectionPointRange;
  if (range == null) return null;

  final a = range.start;
  final b = range.end;
  if (!a.isValid || !b.isValid) return null;

  // A selection that spans pages has no single box to white out, so it is not
  // offered for editing.
  if (a.text.pageNumber != b.text.pageNumber) return null;

  final from = a.index <= b.index ? a.index : b.index;
  final to = a.index <= b.index ? b.index : a.index;
  if (from < 0 || to >= a.text.charRects.length || from > to) return null;

  final text = a.text.fullText.substring(from, to + 1);
  if (text.trim().isEmpty) return null;

  PdfBox? box;
  for (var i = from; i <= to; i++) {
    final r = a.text.charRects[i];
    final b = PdfBox(r.left, r.top, r.right, r.bottom);
    box = box == null ? b : box.union(b);
  }
  if (box == null) return null;

  return PdfSelectionInfo(
    pageNumber: a.text.pageNumber,
    box: box,
    text: text,
  );
}

/// A failure we can show the user verbatim.
class PdfEngineException implements Exception {
  final String message;
  const PdfEngineException(this.message);
  @override
  String toString() => message;
}
