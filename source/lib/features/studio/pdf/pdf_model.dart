import 'dart:ui' show Rect, Size;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart' show PdfPageRotation, PdfPoint;

import '../shared/studio_intake.dart';
import '../shared/studio_session.dart';

/// An axis-aligned box in **PDF page space** (points, origin bottom-left, Y up).
///
/// This is the same space pdfrx reports text bounds in *and* the same space the
/// `pdf` package draws into, so a box captured from a text selection can be
/// stamped without any coordinate conversion. The only place a flip is needed
/// is the overlay widget layer, which is Flutter/top-left — see
/// [PdfPageGeometry].
@immutable
class PdfBox {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const PdfBox(this.left, this.top, this.right, this.bottom);

  static const PdfBox empty = PdfBox(0, 0, 0, 0);

  double get width => right - left;
  double get height => top - bottom;
  bool get isEmpty => width <= 0 || height <= 0;
  PdfPoint get center => PdfPoint((left + right) / 2, (bottom + top) / 2);

  PdfBox inflate(double by) =>
      PdfBox(left - by, top + by, right + by, bottom - by);

  PdfBox union(PdfBox other) => PdfBox(
        left < other.left ? left : other.left,
        top > other.top ? top : other.top,
        right > other.right ? right : other.right,
        bottom < other.bottom ? bottom : other.bottom,
      );

  /// Normalise a possibly inverted box (drags can be right-to-left / bottom-up).
  static PdfBox normalized(
    double x1,
    double y1,
    double x2,
    double y2,
  ) =>
      PdfBox(
        x1 < x2 ? x1 : x2,
        y1 > y2 ? y1 : y2,
        x1 < x2 ? x2 : x1,
        y1 > y2 ? y2 : y1,
      );

  @override
  bool operator ==(Object other) =>
      other is PdfBox &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'PdfBox($left, $top, $right, $bottom)';
}

/// Maps between PDF page space and the Flutter overlay space for one page.
///
/// pdfrx hands [PdfPageOverlaysBuilder] the page's rect in *viewer* pixels,
/// which is already the displayed (rotation-applied) rect. Page space is
/// unrotated and Y-up. This class is the only place that reconciles the two.
class PdfPageGeometry {
  /// Page size in points, unrotated (pdfrx `page.width` / `page.height`).
  final double pageWidth;
  final double pageHeight;

  /// Page rotation, clockwise.
  final PdfPageRotation rotation;

  const PdfPageGeometry({
    required this.pageWidth,
    required this.pageHeight,
    this.rotation = PdfPageRotation.none,
  });

  /// The page size as the reader sees it, after rotation.
  Size get displayedSize {
    final swap = rotation == PdfPageRotation.clockwise90 ||
        rotation == PdfPageRotation.clockwise270;
    return swap
        ? Size(pageHeight, pageWidth)
        : Size(pageWidth, pageHeight);
  }

  bool get isSwapped => displayedSize.width != pageWidth;

  /// Project a point in unrotated page space into displayed page space.
  PdfPoint toDisplayed(double x, double y) => switch (rotation) {
        PdfPageRotation.none => PdfPoint(x, y),
        PdfPageRotation.clockwise90 => PdfPoint(pageHeight - y, x),
        PdfPageRotation.clockwise180 => PdfPoint(pageWidth - x, pageHeight - y),
        PdfPageRotation.clockwise270 => PdfPoint(y, pageWidth - x),
      };

  /// Project a point in displayed page space back into unrotated page space.
  PdfPoint fromDisplayed(double dx, double dy) => switch (rotation) {
        PdfPageRotation.none => PdfPoint(dx, dy),
        PdfPageRotation.clockwise90 => PdfPoint(dy, pageHeight - dx),
        PdfPageRotation.clockwise180 => PdfPoint(pageWidth - dx, pageHeight - dy),
        PdfPageRotation.clockwise270 => PdfPoint(pageWidth - dy, dx),
      };

  /// A 90-degree multiple turns an axis-aligned box into an axis-aligned box,
  /// so projecting both corners and re-normalising is exact.
  PdfBox toDisplayedBox(PdfBox b) {
    if (rotation == PdfPageRotation.none) return b;
    final a = toDisplayed(b.left, b.bottom);
    final c = toDisplayed(b.right, b.top);
    return PdfBox.normalized(a.x, a.y, c.x, c.y);
  }

  PdfBox fromDisplayedBox(PdfBox b) {
    if (rotation == PdfPageRotation.none) return b;
    final a = fromDisplayed(b.left, b.bottom);
    final c = fromDisplayed(b.right, b.top);
    return PdfBox.normalized(a.x, a.y, c.x, c.y);
  }

  /// Page-space box -> Flutter rect inside the page overlay Stack.
  ///
  /// [pageRectInViewer] is the page's rect in viewer pixels (top-left origin).
  Rect toViewerRect(PdfBox box, Rect pageRectInViewer) {
    final d = toDisplayedBox(box);
    final s = pageRectInViewer.width / displayedSize.width;
    return Rect.fromLTRB(
      pageRectInViewer.left + d.left * s,
      pageRectInViewer.top + (displayedSize.height - d.top) * s,
      pageRectInViewer.left + d.right * s,
      pageRectInViewer.top + (displayedSize.height - d.bottom) * s,
    );
  }

  /// Flutter rect inside the page overlay Stack -> page-space box.
  PdfBox fromViewerRect(Rect rect, Rect pageRectInViewer) {
    final s = pageRectInViewer.width / displayedSize.width;
    final d = PdfBox(
      (rect.left - pageRectInViewer.left) / s,
      displayedSize.height - (rect.top - pageRectInViewer.top) / s,
      (rect.right - pageRectInViewer.left) / s,
      displayedSize.height - (rect.bottom - pageRectInViewer.top) / s,
    );
    return fromDisplayedBox(d);
  }
}

/// What kind of thing was stamped onto a page.
enum PdfOverlayKind { textBox, image, highlight, ink }

/// One placed item on a page, in page space.
@immutable
class PdfOverlay {
  final String id;
  final PdfOverlayKind kind;
  final PdfBox box;

  /// Text box / ink-free note text.
  final String? text;

  /// Text box typography, or the ink stroke width, in points.
  final double fontSize;
  final PdfColorValue color;
  final bool bold;

  /// Image payload (already decoded to RGBA, ready for the `pdf` package).
  final PdfImageData? image;

  /// Freehand stroke points, for [PdfOverlayKind.ink]. Null otherwise.
  final List<PdfPoint>? ink;

  const PdfOverlay({
    required this.id,
    required this.kind,
    required this.box,
    this.text,
    this.fontSize = 14,
    this.color = PdfColorValue.black,
    this.bold = false,
    this.image,
    this.ink,
  });

  PdfOverlay copyWith({
    PdfBox? box,
    String? text,
    double? fontSize,
    PdfColorValue? color,
    bool? bold,
  }) =>
      PdfOverlay(
        id: id,
        kind: kind,
        box: box ?? this.box,
        text: text ?? this.text,
        fontSize: fontSize ?? this.fontSize,
        color: color ?? this.color,
        bold: bold ?? this.bold,
        image: image,
        ink: ink,
      );

}

/// A colour the `pdf` package can draw, kept as plain ARGB ints so the model
/// stays free of Flutter's Color and comparable in tests.
@immutable
class PdfColorValue {
  final int argb;
  const PdfColorValue(this.argb);

  static const PdfColorValue black = PdfColorValue(0xFF000000);
  static const PdfColorValue white = PdfColorValue(0xFFFFFFFF);
  static const PdfColorValue yellow = PdfColorValue(0xFFFFE066);

  double get a => ((argb >> 24) & 0xFF) / 255;
  double get r => ((argb >> 16) & 0xFF) / 255;
  double get g => ((argb >> 8) & 0xFF) / 255;
  double get b => (argb & 0xFF) / 255;

  @override
  bool operator ==(Object other) => other is PdfColorValue && other.argb == argb;
  @override
  int get hashCode => argb;
}

/// Decoded image ready to be embedded: 4 bytes per pixel, RGBA order.
@immutable
class PdfImageData {
  final Uint8List rgba;
  final int width;
  final int height;

  const PdfImageData(this.rgba, this.width, this.height);

  int get byteLength => rgba.length;
}

/// A sticky note attached to a page. Notes live in memory only; they are not
/// stamped into the page, matching the brief's "note list" scope.
@immutable
class PdfNote {
  final String id;
  final String text;
  final DateTime createdAt;
  final PdfColorValue color;

  const PdfNote({
    required this.id,
    required this.text,
    required this.createdAt,
    this.color = PdfColorValue.yellow,
  });

  PdfNote copyWith({String? text, PdfColorValue? color}) => PdfNote(
        id: id,
        text: text ?? this.text,
        createdAt: createdAt,
        color: color ?? this.color,
      );
}

/// OCR state for one page.
enum PdfOcrStatus { none, running, done, failed }

@immutable
class PdfOcrLine {
  final String text;
  final PdfBox box;
  final double fontSize;
  const PdfOcrLine(this.text, this.box, this.fontSize);
}

@immutable
class PdfOcrResult {
  final List<PdfOcrLine> lines;
  final String fullText;
  const PdfOcrResult(this.lines, this.fullText);

  static const PdfOcrResult empty = PdfOcrResult([], '');
}

/// An inline text replacement: whiteout the original span, draw new text.
@immutable
class PdfTextEdit {
  final String id;
  final PdfBox box;
  final String before;
  final String after;
  const PdfTextEdit({
    required this.id,
    required this.box,
    required this.before,
    required this.after,
  });
}

/// One page of the working document: the base bytes are shared, the overlays
/// are per page.
class PdfPageModel {
  final String id;
  final List<PdfOverlay> overlays;
  final List<PdfNote> notes;
  final List<PdfTextEdit> textEdits;

  /// Mutable: OCR progress flips these in place as a page is processed.
  PdfOcrStatus ocrStatus;
  PdfOcrResult ocr;

  PdfPageModel({
    String? id,
    List<PdfOverlay>? overlays,
    List<PdfNote>? notes,
    List<PdfTextEdit>? textEdits,
    this.ocrStatus = PdfOcrStatus.none,
    PdfOcrResult? ocr,
  })  : id = id ?? _nextId(),
        overlays = overlays ?? <PdfOverlay>[],
        notes = notes ?? <PdfNote>[],
        textEdits = textEdits ?? <PdfTextEdit>[],
        ocr = ocr ?? PdfOcrResult.empty;

  bool get hasOverlays =>
      overlays.isNotEmpty || textEdits.isNotEmpty;

  bool get isEmpty =>
      overlays.isEmpty && notes.isEmpty && textEdits.isEmpty && ocrStatus == PdfOcrStatus.none;

  PdfPageModel copyWith({
    List<PdfOverlay>? overlays,
    List<PdfNote>? notes,
    List<PdfTextEdit>? textEdits,
    PdfOcrStatus? ocrStatus,
    PdfOcrResult? ocr,
  }) =>
      PdfPageModel(
        id: id,
        overlays: overlays ?? this.overlays,
        notes: notes ?? this.notes,
        textEdits: textEdits ?? this.textEdits,
        ocrStatus: ocrStatus ?? this.ocrStatus,
        ocr: ocr ?? this.ocr,
      );
}

int _idCounter = 0;
String _nextId() => 'p${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';

/// The in-memory document: the base PDF bytes plus per-page overlays.
///
/// [baseBytes] always describes a valid, viewable PDF. Page operations rewrite
/// it through PDFium so they stay lossless; overlays are only burned in when
/// the document is exported (see PdfWriter), because the `pdf` package cannot
/// open an existing file to stamp into.
class PdfDocumentModel extends ChangeNotifier {
  Uint8List _baseBytes;
  final List<PdfPageModel> _pages;

  /// Page sizes in points, indexed like [_pages], as reported by PDFium.
  final List<Size> _pageSizes = [];

  Uint8List get baseBytes => _baseBytes;
  List<PdfPageModel> get pages => List.unmodifiable(_pages);
  int get pageCount => _pages.length;
  bool get isEmpty => _pages.isEmpty;

  /// True when at least one page carries something that must be burned in on
  /// export. When false, saving hands back the original bytes untouched.
  ///
  /// Notes count. They used to be memory-only, which meant a comment silently
  /// vanished the moment the document was saved and reopened — worse than not
  /// offering comments at all. `PdfWriter` now draws them, so they survive.
  bool get needsFlatten {
    for (final p in _pages) {
      if (p.hasOverlays || p.notes.isNotEmpty) return true;
    }
    return false;
  }

  int get overlayCount => _pages.fold(0, (n, p) => n + p.overlays.length);
  int get noteCount => _pages.fold(0, (n, p) => n + p.notes.length);
  int get ocrPageCount =>
      _pages.where((p) => p.ocrStatus == PdfOcrStatus.done).length;

  PdfDocumentModel(this._baseBytes, this._pages);

  factory PdfDocumentModel.empty() =>
      PdfDocumentModel(Uint8List(0), <PdfPageModel>[]);

  PdfPageModel pageAt(int index) =>
      (index >= 0 && index < _pages.length) ? _pages[index] : PdfPageModel();

  Size pageSizeAt(int index) =>
      (index >= 0 && index < _pageSizes.length)
          ? _pageSizes[index]
          : const Size(612, 792);

  /// Adopt a freshly opened document: base bytes + page sizes.
  void adoptDocument({required Uint8List bytes, required List<Size> pageSizes}) {
    _baseBytes = bytes;
    _pageSizes
      ..clear()
      ..addAll(pageSizes);
    _pages
      ..clear()
      ..addAll(pageSizes.map((_) => PdfPageModel()));
    notifyListeners();
  }

  /// Replace the base document after a lossless page operation, keeping the
  /// overlay/notes/OCR payloads aligned to the new page order.
  ///
  /// An index that appears more than once in [newOrder] is a duplicated page:
  /// the first occurrence keeps the original payloads and every later one gets
  /// a deep copy, so editing one copy never touches the other.
  void applyPageOperation({
    required Uint8List bytes,
    required List<Size> pageSizes,
    required List<int> newOrder,
  }) {
    final next = <PdfPageModel>[];
    final seen = <int>{};
    for (final i in newOrder) {
      final inRange = i >= 0 && i < _pages.length;
      final isFirstOccurrence = seen.add(i);
      if (inRange && isFirstOccurrence) {
        next.add(_pages[i]);
        continue;
      }
      final src = inRange ? _pages[i] : null;
      next.add(PdfPageModel(
        overlays: src?.overlays
            .map((o) => PdfOverlay(
                  id: _nextId(),
                  kind: o.kind,
                  box: o.box,
                  text: o.text,
                  fontSize: o.fontSize,
                  color: o.color,
                  bold: o.bold,
                  image: o.image,
                  ink: o.ink,
                ))
            .toList(),
        notes: src?.notes
            .map((n) => PdfNote(
                  id: _nextId(),
                  text: n.text,
                  createdAt: n.createdAt,
                  color: n.color,
                ))
            .toList(),
        textEdits: src?.textEdits
            .map((e) => PdfTextEdit(
                  id: _nextId(),
                  box: e.box,
                  before: e.before,
                  after: e.after,
                ))
            .toList(),
        ocrStatus: src?.ocrStatus ?? PdfOcrStatus.none,
        ocr: src?.ocr ?? PdfOcrResult.empty,
      ));
    }

    _baseBytes = bytes;
    _pages
      ..clear()
      ..addAll(next);
    _pageSizes
      ..clear()
      ..addAll(pageSizes);
    notifyListeners();
  }


  void updatePage(int index, PdfPageModel page) {
    if (index < 0 || index >= _pages.length) return;
    _pages[index] = page;
    notifyListeners();
  }

  void mutatePage(int index, void Function(PdfPageModel page) change) {
    if (index < 0 || index >= _pages.length) return;
    // Copy first so listeners always see a new model instance.
    change(_pages[index]);
    notifyListeners();
  }


  void addOverlay(int index, PdfOverlay overlay) =>
      mutatePage(index, (p) => p.overlays.add(overlay));

  void removeOverlay(int index, String overlayId) => mutatePage(
        index,
        (p) => p.overlays.removeWhere((o) => o.id == overlayId),
      );

  void updateOverlay(int index, PdfOverlay overlay) => mutatePage(
        index,
        (p) {
          final i = p.overlays.indexWhere((o) => o.id == overlay.id);
          if (i >= 0) p.overlays[i] = overlay;
        },
      );

  void addNote(int index, PdfNote note) =>
      mutatePage(index, (p) => p.notes.insert(0, note));

  void updateNote(int index, String noteId, String text) => mutatePage(
        index,
        (p) {
          final i = p.notes.indexWhere((n) => n.id == noteId);
          if (i >= 0) p.notes[i] = p.notes[i].copyWith(text: text);
        },
      );

  void removeNote(int index, String noteId) => mutatePage(
        index,
        (p) => p.notes.removeWhere((n) => n.id == noteId),
      );

  void addTextEdit(int index, PdfTextEdit edit) =>
      mutatePage(index, (p) => p.textEdits.add(edit));

  void removeTextEdit(int index, String editId) => mutatePage(
        index,
        (p) => p.textEdits.removeWhere((e) => e.id == editId),
      );

  void setOcrRunning(int index) => mutatePage(index, (p) {
        p.ocrStatus = PdfOcrStatus.running;
      });

  void setOcrResult(int index, PdfOcrResult result) => mutatePage(index, (p) {
        p.ocrStatus = PdfOcrStatus.done;
        p.ocr = result;
      });

  void setOcrFailed(int index) => mutatePage(index, (p) {
        p.ocrStatus = PdfOcrStatus.failed;
      });

  void clearOcr(int index) => mutatePage(index, (p) {
        p.ocrStatus = PdfOcrStatus.none;
        p.ocr = PdfOcrResult.empty;
      });

  /// The plain text of every OCR'd page, for export.
  String get ocrText {
    final parts = <String>[];
    for (var i = 0; i < _pages.length; i++) {
      final o = _pages[i].ocr;
      if (o.fullText.isNotEmpty) {
        parts.add('--- Page ${i + 1} ---\n${o.fullText}');
      }
    }
    return parts.join('\n\n');
  }
}

/// The Studio session for PDF. Content lives in [model]; this only carries the
/// shared naming/dirty/autosave lifecycle.
class PdfSession extends StudioSession {
  PdfSession(this.model);

  final PdfDocumentModel model;

  @override
  Future<Uint8List> serialize() async =>
      (await PdfExporterBridge.buildExport(model)).bytes;

  void adoptFile(StudioFile file) {
    adopt(file, model);
  }
}

/// Set by pdf_module.dart so [PdfSession] can reach the writer without a
/// circular import between the model and the writer.
abstract class PdfExporterBridge {
  static Future<PdfExport> Function(PdfDocumentModel)? builder;

  static Future<PdfExport> buildExport(PdfDocumentModel m) {
    final b = builder;
    if (b == null) return Future.value(PdfExport(m.baseBytes, rebased: false));
    return b(m);
  }
}

/// What a write produced, and what the document has to do with it.
///
/// [rebased] says whether the working model has to adopt the new bytes as its
/// base. It does when the file was rebuilt, because then the edits are baked
/// into the pages and keeping them in the model would apply them twice. It
/// does not when the edits were written as annotations, because then the file
/// is the same document plus a few annotations and the model still holds the
/// edits — which is what keeps them selectable and deletable.
class PdfExport {
  final Uint8List bytes;
  final bool rebased;

  const PdfExport(this.bytes, {required this.rebased});
}
