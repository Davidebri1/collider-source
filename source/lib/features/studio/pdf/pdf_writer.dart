import 'dart:typed_data';

import 'package:pdf/pdf.dart' as pw;
import 'package:pdfrx/pdfrx.dart' show PdfDocument, PdfPageText;

import 'pdf_annot_save.dart';
import 'pdf_engine.dart';
import 'pdf_model.dart';

/// Burns overlays into the document and writes new PDF bytes.
///
/// Why this exists at all, and why it looks the way it does: the `pdf` package
/// is a **writer only**. `PdfDocument.load` requires a `PdfDocumentParserBase`,
/// and 3.12.0 ships only the abstract base with no concrete implementation, so
/// there is no way to open an existing PDF and stamp onto it. The only way to
/// add drawn content to a real file is to rebuild it. So this class rebuilds:
/// each page is rasterised by PDFium, placed full-bleed on a page of the same
/// size, and the overlays are drawn on top in the `pdf` package's coordinate
/// space, which is bottom-left/Y-up - the same space our boxes use, so no
/// flipping is needed between selection and stamp.
///
/// Two consequences worth knowing:
///  * When a document has **no** overlays we skip all of this and hand back the
///    original bytes, so a read-only or page-op-only session stays lossless.
///  * When we do rebuild, the page art is flattened to a bitmap. To keep the
///    output selectable and searchable we re-emit the page's text invisibly
///    (text rendering mode 3), preferring the real text and falling back to the
///    OCR result.
class PdfWriter {
  PdfWriter._();

  /// Upper bound on a single page's bitmap, so a huge page cannot allocate an
  /// unreasonable amount of memory.
  static const int maxPagePixels = 16 * 1024 * 1024;

  /// Default rasterisation scale (2x is about 144 dpi).
  static const double defaultScale = 2.0;

  /// Produce the bytes for the current model.
  ///
  /// Two routes, in order of preference:
  ///
  ///  * **Annotations.** When every pending edit is something a PDF
  ///    annotation can carry — a highlight, a mark-up, a note — the edits are
  ///    written into the file as annotations and the original bytes are left
  ///    exactly as they were. The document stays selectable, searchable and
  ///    vector; the file grows by a few kilobytes rather than by megabytes.
  ///  * **Rebuild.** When the document holds something an annotation cannot
  ///    express — a placed image, a text box, a replacement of text inside
  ///    the page — the pages are rasterised and the edits drawn on top, as
  ///    described below.
  ///
  /// Returns the base bytes untouched when nothing needs writing.
  static Future<PdfExport> build(
    PdfDocumentModel model, {
    double scale = defaultScale,
    void Function(int done, int total)? onProgress,
  }) async {
    if (!model.needsFlatten || model.isEmpty) {
      return PdfExport(model.baseBytes, rebased: false);
    }

    // The annotation route is tried first because it keeps the document
    // whole. It returns null when the document holds something an annotation
    // cannot carry.
    final Uint8List? annotated = PdfAnnotSave.build(model);
    if (annotated != null) {
      return PdfExport(annotated, rebased: false);
    }

    PdfDocument? source;
    try {
      source = await PdfEngine.open(model.baseBytes, sourceName: 'studio-edit');
      if (source == null) {
        throw const PdfEngineException('The document could not be read for editing.');
      }
      if (source.pages.length != model.pageCount) {
        // The base bytes and the model disagree; refuse rather than stamp the
        // wrong content onto a page.
        throw const PdfEngineException(
          'The document changed unexpectedly. Reopen it and try again.',
        );
      }

      final out = pw.PdfDocument();
      final regular = pw.PdfFont.helvetica(out);
      final bold = pw.PdfFont.helveticaBold(out);

      final total = model.pageCount;
      for (var i = 0; i < total; i++) {
        await _emitPage(
          out: out,
          source: source,
          pageIndex: i,
          pageModel: model.pageAt(i),
          regular: regular,
          bold: bold,
          scale: scale,
        );
        onProgress?.call(i + 1, total);
      }

      return PdfExport(await out.save(), rebased: true);
    } on PdfEngineException {
      rethrow;
    } catch (e) {
      throw PdfEngineException('The edited document could not be written: $e');
    } finally {
      try {
        await source?.dispose();
      } catch (_) {
        // Best effort.
      }
    }
  }

  static Future<void> _emitPage({
    required pw.PdfDocument out,
    required PdfDocument source,
    required int pageIndex,
    required PdfPageModel pageModel,
    required pw.PdfFont regular,
    required pw.PdfFont bold,
    required double scale,
  }) async {
    final srcPage = source.pages[pageIndex];
    final geometry = PdfEngine.geometryOf(srcPage);
    final displayed = geometry.displayedSize;

    final format = pw.PdfPageFormat(
      displayed.width,
      displayed.height,
      marginAll: 0,
    );
    final page = pw.PdfPage(out, pageFormat: format);
    final g = page.getGraphics();

    // 1. the page art, full-bleed.
    final raster = await PdfEngine.renderPageRgba(
      srcPage,
      scale: scale,
      maxPixels: maxPagePixels,
    );
    if (raster != null) {
      try {
        final img = pw.PdfImage(
          out,
          image: raster.rgba,
          width: raster.width,
          height: raster.height,
          alpha: false,
        );
        g.drawImage(img, 0, 0, displayed.width, displayed.height);
      } catch (e) {
        // A page we cannot rasterise still gets its overlays and text layer.
        _log('page $pageIndex raster embed failed: $e');
      }
    }

    // 2. inline text edits: whiteout the original span, then draw the new text.
    for (final edit in pageModel.textEdits) {
      final box = geometry.toDisplayedBox(edit.box);
      if (box.isEmpty) continue;
      g.setFillColor(pw.PdfColors.white);
      g.drawRect(box.left, box.bottom, box.width, box.height);

      final size = _fitSize(box.height, 3);
      var y = box.top - size * 0.8;
      g.setFillColor(_color(PdfColorValue.black));
      for (final line in _wrap(edit.after, bold, size, box.width)) {
        if (y < box.bottom) break;
        g.drawString(bold, size, line, box.left, y);
        y -= size * 1.15;
      }
    }

    // 3. highlights (translucent) and ink, drawn under the text boxes.
    for (final o in pageModel.overlays) {
      final box = geometry.toDisplayedBox(o.box);
      if (box.isEmpty) continue;
      switch (o.kind) {
        case PdfOverlayKind.highlight:
          g.setFillColor(_colorWithAlpha(o.color, 0.45));
          g.drawRect(box.left, box.bottom, box.width, box.height);
        case PdfOverlayKind.ink:
          final pts = o.ink;
          if (pts != null && pts.length > 1) {
            g.setStrokeColor(_color(o.color));
            g.setLineWidth(o.fontSize.clamp(1.0, 12.0));
            final first = geometry.toDisplayed(pts.first.x, pts.first.y);
            g.moveTo(first.x, first.y);
            for (var i = 1; i < pts.length; i++) {
              final p = geometry.toDisplayed(pts[i].x, pts[i].y);
              g.lineTo(p.x, p.y);
            }
            g.strokePath();
          }
        case PdfOverlayKind.textBox:
        case PdfOverlayKind.image:
          break;
      }
    }

    // 4. text boxes.
    for (final o in pageModel.overlays) {
      if (o.kind != PdfOverlayKind.textBox) continue;
      final text = o.text;
      if (text == null || text.trim().isEmpty) continue;
      final box = geometry.toDisplayedBox(o.box);
      if (box.isEmpty) continue;
      final font = o.bold ? bold : regular;
      var y = box.top - o.fontSize * 0.8;
      g.setFillColor(_color(o.color));
      for (final line in _wrap(text, font, o.fontSize, box.width)) {
        if (y < box.bottom) break;
        g.drawString(font, o.fontSize, line, box.left, y);
        y -= o.fontSize * 1.2;
      }
    }

    // 5. images.
    for (final o in pageModel.overlays) {
      if (o.kind != PdfOverlayKind.image || o.image == null) continue;
      final box = geometry.toDisplayedBox(o.box);
      if (box.isEmpty) continue;
      try {
        final img = pw.PdfImage(
          out,
          image: o.image!.rgba,
          width: o.image!.width,
          height: o.image!.height,
          alpha: true,
        );
        g.drawImage(img, box.left, box.bottom, box.width, box.height);
      } catch (e) {
        _log('page $pageIndex image embed failed: $e');
      }
    }

    // 6. notes. Drawn last so they sit above any page content, in a tinted
    //    callout at the top-left margin. A note that only lived in memory was a
    //    note that vanished on save, so comments now travel with the file.
    if (pageModel.notes.isNotEmpty) {
      var y = geometry.displayedSize.height - 18;
      for (final note in pageModel.notes) {
        final body = note.text.trim();
        if (body.isEmpty) continue;

        g.setFillColor(_colorWithAlpha(const PdfColorValue(0xFF2F6FED), 0.16));
        g.drawRect(12, y - 12, geometry.displayedSize.width - 24, 16);

        const size = 9.0;
        var textY = y - size * 0.8;
        var lineBudget = 2;
        for (final line in _wrap('Note: $body', regular, size,
            geometry.displayedSize.width - 36)) {
          if (lineBudget <= 0 || textY < 0) break;
          g.setFillColor(_color(PdfColorValue.black));
          g.drawString(regular, size, line, 18, textY);
          textY -= size + 1.5;
          lineBudget--;
        }
        y -= 20 + lineBudget * (size + 1.5);
        if (y < 40) break;
      }
    }

    // 7. the invisible text layer, so the flattened page stays selectable and
    //    searchable. Prefer the real text; fall back to OCR.
    final sourceText = await PdfEngine.pageText(srcPage);
    if (sourceText != null && sourceText.fullText.trim().isNotEmpty) {
      _emitInvisibleText(g, geometry, sourceText, regular);
    } else if (pageModel.ocr.fullText.trim().isNotEmpty) {
      for (final line in pageModel.ocr.lines) {
        final box = geometry.toDisplayedBox(line.box);
        if (box.isEmpty) continue;
        final size = _fitSize(box.height, 2);
        g.drawString(
          regular,
          size,
          line.text,
          box.left,
          box.bottom + size * 0.15,
          mode: pw.PdfTextRenderingMode.invisible,
        );
      }
    }
  }

  /// Re-emit every text fragment of [text] invisibly at its own position.
  static void _emitInvisibleText(
    pw.PdfGraphics g,
    PdfPageGeometry geometry,
    PdfPageText text,
    pw.PdfFont font,
  ) {
    for (final fragment in text.fragments) {
      final raw = fragment.bounds;
      if (raw.isEmpty) continue;
      final box = geometry.toDisplayedBox(
        PdfBox(raw.left, raw.top, raw.right, raw.bottom),
      );
      final size = _fitSize(box.height, 2);
      g.drawString(
        font,
        size,
        fragment.text,
        box.left,
        box.bottom + size * 0.15,
        mode: pw.PdfTextRenderingMode.invisible,
      );
    }
  }

  /// A font size that fits a box of [height] with headroom so glyphs are not
  /// clipped, and never larger than the box itself.
  static double _fitSize(double height, double divisor) {
    final h = height / divisor;
    if (h <= 0) return 1;
    return h.clamp(1.0, 400.0);
  }

  /// Greedy word wrap using the font's own advance widths.
  static List<String> _wrap(String text, pw.PdfFont font, double size, double maxWidth) {
    final out = <String>[];
    if (maxWidth <= 0) return [text];
    for (final paragraph in text.split('\n')) {
      final words =
          paragraph.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (words.isEmpty) {
        out.add('');
        continue;
      }
      var line = words.first;
      for (var i = 1; i < words.length; i++) {
        final candidate = '$line ${words[i]}';
        if (_width(font, candidate, size) <= maxWidth) {
          line = candidate;
        } else {
          out.add(line);
          line = words[i];
        }
      }
      out.add(line);
    }
    return out;
  }

  static double _width(pw.PdfFont font, String s, double size) {
    try {
      return font.stringMetrics(s).width * size;
    } catch (_) {
      // Metrics can throw on odd strings; fall back to an average advance.
      return s.length * size * 0.5;
    }
  }

  static pw.PdfColor _color(PdfColorValue c) =>
      pw.PdfColor(c.r, c.g, c.b, c.a);

  static pw.PdfColor _colorWithAlpha(PdfColorValue c, double alpha) =>
      pw.PdfColor(c.r, c.g, c.b, alpha);

  static void _log(String s) {
    // ignore: avoid_print
    print('[PdfWriter] $s');
  }
}
