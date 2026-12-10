import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'pdf_ocr_types.dart';

/// ML Kit has Dart bindings everywhere but a native side only on Android/iOS.
///
/// The conditional import selects this file whenever `dart:io` exists, which
/// still includes desktop, so the real platform check has to live here.
abstract final class MlKitSupport {
  static bool get isMobile {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }
}

/// Real ML Kit binding. Only ever reached on Android or iOS.
class MlKitOcrEngine implements OcrEngine {
  TextRecognizer? _recognizer;

  @override
  bool get isSupported => MlKitSupport.isMobile;

  @override
  String get unavailableMessage =>
      'Text recognition is only available on Android and iOS.';

  Future<TextRecognizer> _ensure() async {
    final existing = _recognizer;
    if (existing != null) return existing;
    final created = TextRecognizer(script: TextRecognitionScript.latin);
    _recognizer = created;
    return created;
  }

  @override
  Future<List<OcrLineBox>?> recognize(
    Uint8List rgba,
    int width,
    int height,
  ) async {
    if (!isSupported) return null;

    // ML Kit's bitmap path expects RGBA in memory order on both platforms
    // (InputImageConverter.handleBitmapImage on Android, a
    // premultipliedLast CGContext on iOS). PdfEngine has already swapped the
    // PDFium BGRA channels for us, so this goes straight in.
    final input =
        InputImage.fromBitmap(bitmap: rgba, width: width, height: height);

    try {
      final recognizer = await _ensure();
      final result = await recognizer.processImage(input);
      final lines = <OcrLineBox>[];
      for (final block in result.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.isEmpty) continue;
          final r = line.boundingBox;
          lines.add(OcrLineBox(text, r.left, r.top, r.right, r.bottom));
        }
      }
      return lines;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> dispose() async {
    final r = _recognizer;
    _recognizer = null;
    try {
      await r?.close();
    } catch (_) {
      // Best effort.
    }
  }
}

/// Factory used by the conditional import in `pdf_ocr_selector.dart`.
OcrEngine createOcrEngine() => MlKitOcrEngine();