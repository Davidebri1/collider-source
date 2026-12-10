import 'dart:typed_data';

import 'pdf_ocr_types.dart';

/// Fallback binding for platforms with no ML Kit (web, and any host without
/// the native side).
///
/// It reports unavailability honestly and never fabricates a result. Returning
/// an empty list would read as "no text found", which is a different and wrong
/// claim, so this returns null — the same signal the real engine uses for
/// failure, and the one `PdfOcrService` already handles.
class UnsupportedOcrEngine implements OcrEngine {
  @override
  bool get isSupported => false;

  @override
  String get unavailableMessage =>
      'Text recognition is only available on Android and iOS.';

  @override
  Future<List<OcrLineBox>?> recognize(
    Uint8List rgba,
    int width,
    int height,
  ) async =>
      null;

  @override
  Future<void> dispose() async {}
}

/// Factory used by the conditional import in `pdf_ocr_selector.dart`.
OcrEngine createOcrEngine() => UnsupportedOcrEngine();