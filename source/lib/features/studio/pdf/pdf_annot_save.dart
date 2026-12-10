import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart' show PdfPoint;
import 'package:quds_office_engine/quds_office_engine.dart' as q;

import 'pdf_model.dart';

/// Writes the pending edits into a PDF as **real annotations**, appended to
/// the original file.
///
/// The other way to do this — rebuild every page as a bitmap and draw the
/// edits on top — destroys the thing a PDF is for. The text stops being
/// selectable, the vectors stop being vectors, the file grows by megabytes,
/// and a fifty page document turns into fifty images.
///
/// A PDF annotation is how the format was always meant to carry a highlight,
/// a mark-up or a note, and appending one leaves the rest of the file exactly
/// as it was: the original bytes are still there, character for character,
/// with the annotations added after them.
///
/// Returns null when the document holds an edit an annotation cannot express
/// — a placed image, a text box, or a replacement of text inside the page.
/// The caller then rebuilds the page art instead, which handles those but
/// costs the file its text layer.
class PdfAnnotSave {
  PdfAnnotSave._();

  /// The alpha a highlight is drawn with in the app.
  static const double highlightAlpha = 0.45;

  /// Build the annotated file, or null when the document needs the rebuild
  /// path instead.
  static Uint8List? build(PdfDocumentModel model) {
    if (model.baseBytes.isEmpty || model.pageCount == 0) return null;
    if (!model.needsFlatten) return model.baseBytes;

    final q.PdfFile file;
    try {
      file = q.PdfFile.open(model.baseBytes);
    } on Object {
      return null;
    }
    // The base and the model disagree about the document; refuse rather than
    // annotate the wrong pages.
    if (file.pageCount != model.pageCount) return null;

    var id = 1;
    for (var pageIndex = 0; pageIndex < model.pageCount; pageIndex++) {
      final PdfPageModel page = model.pageAt(pageIndex);
      // Replacing text inside the page changes the page content itself, which
      // an annotation cannot do.
      if (page.textEdits.isNotEmpty) return null;

      final q.PdfPageInfo info = file.pageAt(pageIndex);
      final q.PdfBox crop = info.cropBox;

      for (final PdfOverlay overlay in page.overlays) {
        final q.PdfAnnot? annot = _annotFor(overlay, crop, id);
        if (annot == null) return null;
        file.addAnnot(pageIndex, annot);
        id++;
      }

      for (final PdfNote note in page.notes) {
        final String body = note.text.trim();
        if (body.isEmpty) continue;
        file.addAnnot(
          pageIndex,
          q.PdfAnnot(
            id: id++,
            subtype: 'Text',
            // A note marks the top-left of the page it belongs to.
            rect: q.PdfRect(
              x: 18 - crop.llx,
              y: 18,
              width: 18,
              height: 18,
            ),
            contents: body,
            color: 0xFF2F6FED,
          ),
        );
      }
    }

    try {
      return q.PdfIncrementalSave.write(
        originalBytes: model.baseBytes,
        file: file,
      );
    } on Object {
      return null;
    }
  }

  /// The annotation for one placed item, or null when a PDF annotation cannot
  /// carry it.
  static q.PdfAnnot? _annotFor(PdfOverlay overlay, q.PdfBox crop, int id) {
    switch (overlay.kind) {
      case PdfOverlayKind.highlight:
        return q.PdfAnnot(
          id: id,
          subtype: 'Highlight',
          rect: _rect(overlay.box, crop),
          quads: <q.PdfQuad>[_quad(overlay.box, crop)],
          color: _opaque(overlay.color.argb, highlightAlpha),
        );

      case PdfOverlayKind.ink:
        final List<PdfPoint>? points = overlay.ink;
        if (points == null || points.length < 2) return null;
        var left = points.first.x;
        var right = points.first.x;
        var bottom = points.first.y;
        var top = points.first.y;
        for (final PdfPoint p in points) {
          if (p.x < left) left = p.x;
          if (p.x > right) right = p.x;
          if (p.y < bottom) bottom = p.y;
          if (p.y > top) top = p.y;
        }
        return q.PdfAnnot(
          id: id,
          subtype: 'Ink',
          rect: _rect(PdfBox(left, top, right, bottom), crop),
          ink: <List<q.PdfPoint>>[
            <q.PdfPoint>[
              for (final PdfPoint p in points)
                q.PdfPoint(p.x - crop.llx, crop.ury - p.y),
            ],
          ],
          color: overlay.color.argb,
        );

      case PdfOverlayKind.textBox:
        // An annotation's appearance is a filled box, which is not what a text
        // box is. Those go through the rebuild path instead.
        return null;

      case PdfOverlayKind.image:
        return null;
    }
  }

  /// The app works in page space: unrotated, y measured upward, origin at the
  /// bottom-left. An annotation's rectangle is measured from the crop box with
  /// y running downward, so the two differ by a flip.
  static q.PdfRect _rect(PdfBox box, q.PdfBox crop) => q.PdfRect(
        x: box.left - crop.llx,
        y: crop.ury - box.top,
        width: box.right - box.left,
        height: box.top - box.bottom,
      );

  /// The four corners of a highlight, counter-clockwise from the bottom-left
  /// as the PDF specification asks.
  static q.PdfQuad _quad(PdfBox box, q.PdfBox crop) => q.PdfQuad(
        x1: box.left - crop.llx,
        y1: crop.ury - box.bottom,
        x2: box.right - crop.llx,
        y2: crop.ury - box.bottom,
        x3: box.right - crop.llx,
        y3: crop.ury - box.top,
        x4: box.left - crop.llx,
        y4: crop.ury - box.top,
      );

  /// An annotation's appearance is painted opaquely, while the app paints a
  /// translucent wash. Blending the same colour against the page by the same
  /// amount gives the same picture in both places.
  static int _opaque(int argb, double alpha) {
    final double a = alpha.clamp(0.0, 1.0);
    int mix(int channel) =>
        (channel * a + 255 * (1 - a)).round().clamp(0, 255);
    final int r = mix((argb >> 16) & 0xFF);
    final int g = mix((argb >> 8) & 0xFF);
    final int b = mix(argb & 0xFF);
    return 0xFF000000 | (r << 16) | (g << 8) | b;
  }
}
