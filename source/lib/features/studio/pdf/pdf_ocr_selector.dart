/// Chooses the OCR binding for the current platform.
///
/// `google_mlkit_text_recognition` ships native code for Android and iOS only.
/// Importing it unconditionally made any web or Windows build of Collider fail
/// to compile, because the package resolves on those targets but provides no
/// implementation. The conditional import keeps the ML Kit symbol out of web
/// builds entirely; desktop is caught by `MlKitSupport` inside the real
/// implementation, since `dart.library.io` is true there too.
library;

import 'pdf_ocr_stub.dart'
    if (dart.library.io) 'pdf_ocr_io.dart' as impl;
import 'pdf_ocr_types.dart';

export 'pdf_ocr_types.dart' show OcrEngine, OcrLineBox;

/// Whether this platform can recognise text.
bool get ocrIsSupported => createOcrEngine().isSupported;

/// Message shown when it cannot.
String get ocrUnavailableMessage => createOcrEngine().unavailableMessage;

/// Build the binding for this platform.
OcrEngine createOcrEngine() => impl.createOcrEngine();