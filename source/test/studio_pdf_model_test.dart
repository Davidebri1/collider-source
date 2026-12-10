// Guard for PDF annotation persistence.
//
// Notes used to be memory-only, so a comment was gone the instant the document
// was saved and reopened. `PdfDocumentModel.needsFlatten` is the switch that
// decides whether an export burns annotations in or hands back the original
// bytes, and it ignored notes.
//
// Run: flutter test test/studio_pdf_model_test.dart
import 'dart:typed_data';

import 'package:collider_flutter/features/studio/pdf/pdf_model.dart';
import 'package:flutter_test/flutter_test.dart';

PdfDocumentModel _modelWith({int notes = 0, int overlays = 0, int textEdits = 0}) {
  final page = PdfPageModel();
  for (var i = 0; i < notes; i++) {
    page.notes.add(PdfNote(
      id: 'n$i',
      text: 'Comment number $i',
      createdAt: DateTime.utc(2026, 1, 1),
    ));
  }
  for (var i = 0; i < overlays; i++) {
    page.overlays.add(PdfOverlay(
      id: 'o$i',
      kind: PdfOverlayKind.textBox,
      box: const PdfBox(10, 10, 100, 40),
      text: 'Box $i',
    ));
  }
  for (var i = 0; i < textEdits; i++) {
    page.textEdits.add(PdfTextEdit(
      id: 'e$i',
      box: const PdfBox(0, 0, 50, 12),
      before: 'old$i',
      after: 'new$i',
    ));
  }
  // Pages come from the source document at adopt time; updatePage only
  // replaces an existing entry, so the page is supplied up front.
  return PdfDocumentModel(Uint8List.fromList([1, 2, 3]), <PdfPageModel>[page]);
}

void main() {
  test('an untouched document does not need flattening', () {
    expect(_modelWith().needsFlatten, isFalse,
        reason: 'no annotations means the original bytes are saved untouched');
  });

  test('a page with only notes still forces a flatten', () {
    // The regression: a notes-only document reported false, so the save wrote
    // the original bytes and the comments silently disappeared.
    final model = _modelWith(notes: 2);
    expect(model.needsFlatten, isTrue);
    expect(model.noteCount, 2);
  });

  test('overlays and text edits continue to force a flatten', () {
    expect(_modelWith(overlays: 1).needsFlatten, isTrue);
    expect(_modelWith(textEdits: 1).needsFlatten, isTrue);
  });

  test('note text is retained on the page model', () {
    final model = _modelWith(notes: 1);
    final page = model.pages.first;
    expect(page.notes.single.text, 'Comment number 0');
    expect(page.isEmpty, isFalse,
        reason: 'a page holding a comment is not empty');
  });
}