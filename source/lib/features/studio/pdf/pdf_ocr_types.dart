import 'dart:typed_data';

/// A recognised text line, in raw pixel space with a top-left origin.
///
/// Deliberately not ML Kit's type. This file is the contract shared by the
/// real and stub OCR bindings and must stay free of any ML Kit import, or a
/// web build would pull it back in through the back door.
class OcrLineBox {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  const OcrLineBox(this.text, this.left, this.top, this.right, this.bottom);
}

/// The platform binding behind `PdfOcrService`.
abstract class OcrEngine {
  /// True when this platform can actually recognise text.
  bool get isSupported;

  /// Human-readable reason when [isSupported] is false.
  String get unavailableMessage;

  /// Recognise an RGBA bitmap, returning lines in pixel space.
  ///
  /// Returns null when the platform cannot do it or recognition failed. Null is
  /// distinct from an empty list on purpose: "could not read this page" and
  /// "this page has no text" are different answers, and the caller reports them
  /// differently.
  Future<List<OcrLineBox>?> recognize(Uint8List rgba, int width, int height);

  Future<void> dispose();
}