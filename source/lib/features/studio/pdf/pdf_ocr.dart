import 'package:pdfrx/pdfrx.dart' show PdfDocument;

import 'pdf_engine.dart';
import 'pdf_model.dart';
import 'pdf_ocr_selector.dart';

/// On-device OCR, backed by ML Kit where it exists. Free and offline.
///
/// The pipeline is: PDFium rasterises the page to BGRA, we swap to RGBA, hand
/// it to ML Kit as a raw bitmap, then convert the returned line boxes from
/// pixels back into page points so they can be drawn as an invisible text layer
/// or exported as text.
///
/// The ML Kit import itself lives behind `pdf_ocr_selector.dart`, because this
/// file is reachable from web builds where ML Kit does not exist.
class PdfOcrService {
  PdfOcrService._();

  /// Pixels per point used for recognition. 2.0 is roughly 144 dpi, which is
  /// the sweet spot for ML Kit on a page of body text.
  static const double renderScale = 2.0;

  /// Cap a page bitmap so a poster-sized page cannot blow up memory.
  static const int maxPagePixels = 12 * 1024 * 1024;

  /// OCR is a mobile-only capability here. On desktop and web we report that
  /// plainly instead of failing obscurely.
  static bool get isSupported => ocrIsSupported;

  static String get unavailableMessage => ocrUnavailableMessage;

  static OcrEngine? _engine;

  static OcrEngine get _shared {
    return _engine ??= createOcrEngine();
  }

  static Future<void> disposeService() async {
    final e = _engine;
    _engine = null;
    try {
      await e?.dispose();
    } catch (_) {
      // Best effort.
    }
  }

  /// Recognise a single page of [source] and return the result in page points.
  ///
  /// Returns null when the page cannot be rasterised or recognised; the caller
  /// marks the page failed and carries on.
  static Future<PdfOcrResult?> recognizePage(
    PdfDocument source,
    int pageIndex,
  ) async {
    if (!isSupported) return null;
    if (pageIndex < 0 || pageIndex >= source.pages.length) return null;

    final page = source.pages[pageIndex];
    PdfImageData? raster;
    try {
      raster = await PdfEngine.renderPageRgba(
        page,
        scale: renderScale,
        maxPixels: maxPagePixels,
      );
    } catch (e) {
      _log('raster failed on page $pageIndex: $e');
      return null;
    }
    if (raster == null) return null;

    List<OcrLineBox>? boxes;
    try {
      boxes = await _shared.recognize(raster.rgba, raster.width, raster.height);
    } catch (e) {
      _log('recognition failed on page $pageIndex: $e');
      return null;
    }
    if (boxes == null) return null;

    return _toPageSpace(
      boxes,
      PdfEngine.geometryOf(page),
      raster.width,
      raster.height,
    );
  }

  /// Convert recognised pixel-space boxes into page points.
  ///
  /// ML Kit reports boxes top-left origin in image pixels; our boxes are
  /// bottom-left origin in page points, hence the vertical flip. The raster is
  /// the page *as displayed* (PDFium already applied the page rotation), so
  /// the geometry's displayed size is what the pixels map onto.
  static PdfOcrResult _toPageSpace(
    List<OcrLineBox> boxes,
    PdfPageGeometry geometry,
    int imageWidth,
    int imageHeight,
  ) {
    final displayed = geometry.displayedSize;
    final pageW = displayed.width;
    final pageH = displayed.height;
    final sx = imageWidth == 0 ? 1.0 : pageW / imageWidth;
    final sy = imageHeight == 0 ? 1.0 : pageH / imageHeight;

    final lines = <PdfOcrLine>[];
    final buffer = StringBuffer();
    for (final box in boxes) {
      final left = box.left * sx;
      final right = box.right * sx;
      final topFromTop = box.top * sy;
      final bottomFromTop = box.bottom * sy;
      final height = (bottomFromTop - topFromTop).abs();
      lines.add(
        PdfOcrLine(
          box.text,
          PdfBox(
            left,
            pageH - topFromTop,
            right,
            pageH - bottomFromTop,
          ),
          height < 4 ? 10 : height * 0.8,
        ),
      );
      if (buffer.isNotEmpty) buffer.write('\n');
      buffer.write(box.text);
    }

    return PdfOcrResult(lines, buffer.toString().trim());
  }

  /// Run OCR across a set of page indices, reporting progress as it goes.
  ///
  /// The recognizer is reused for the whole run; each page is independent, so a
  /// failure on one page does not stop the rest.
  static Future<void> recognizePages(
    PdfDocumentModel model,
    PdfDocument source, {
    required List<int> pageIndices,
    void Function(int done, int total)? onProgress,
  }) async {
    if (!isSupported) return;
    final total = pageIndices.length;
    var done = 0;
    for (final i in pageIndices) {
      model.setOcrRunning(i);
      final result = await recognizePage(source, i);
      if (result == null) {
        model.setOcrFailed(i);
      } else {
        model.setOcrResult(i, result);
      }
      done++;
      onProgress?.call(done, total);
    }
  }

  static void _log(String s) {
    // ignore: avoid_print
    print('[PdfOcr] $s');
  }
}
