// Proves the PDF editor's save path keeps the document whole.
//
// The old path rebuilt every page as a bitmap, which cost the file its text
// layer and its size. The new path writes the edits as annotations and
// leaves the original bytes untouched, and that is a claim worth checking
// rather than assuming.
//
// Run: flutter test test/studio_pdf_annot_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:collider_flutter/features/studio/pdf/pdf_model.dart';
import 'package:collider_flutter/features/studio/pdf/pdf_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_engine/quds_office_engine.dart' as q;

/// The page sizes of [bytes], read the same way the app reads them.
List<Size> sizesOf(Uint8List bytes) {
  final q.PdfFile file = q.PdfFile.open(bytes);
  return <Size>[
    for (var i = 0; i < file.pageCount; i++)
      Size(
        file.pageAt(i).cropBox.urx - file.pageAt(i).cropBox.llx,
        file.pageAt(i).cropBox.ury - file.pageAt(i).cropBox.lly,
      ),
  ];
}

void main() {
  test('a highlighted, noted PDF is saved losslessly with real annotations', () async {
    final File fixture = File('fixtures/studio_sample.pdf');
    expect(
      fixture.existsSync(),
      isTrue,
      reason: 'run tool/make_fixtures.dart first',
    );
    final Uint8List base = fixture.readAsBytesSync();

    final PdfDocumentModel model = PdfDocumentModel(base, <PdfPageModel>[]);
    model.adoptDocument(bytes: base, pageSizes: sizesOf(base));
    expect(model.pageCount, greaterThan(0));

    model.addOverlay(
      0,
      const PdfOverlay(
        id: 'hl-1',
        kind: PdfOverlayKind.highlight,
        box: PdfBox(72, 700, 240, 660),
        color: PdfColorValue.yellow,
      ),
    );
    model.addNote(
      0,
      PdfNote(
        id: 'note-1',
        text: 'Check this figure before it goes out.',
        createdAt: DateTime(2026, 10, 19),
      ),
    );

    final PdfExport result = await PdfWriter.build(model);

    // The file grew, and it grew by a little.
    expect(result.bytes.length, greaterThan(base.length));
    expect(
      result.bytes.length - base.length,
      lessThan(base.length ~/ 2),
      reason: 'annotations should not cost anything like a rebuild',
    );

    // The original bytes are still there, character for character, with the
    // annotations appended after them.
    expect(
      result.bytes.sublist(0, base.length).toString(),
      base.toString(),
      reason: 'the original document must be preserved byte for byte',
    );

    // The annotations are real annotations in the file, not pixels.
    final q.PdfFile saved = q.PdfFile.open(result.bytes);
    expect(saved.pageCount, model.pageCount);
    final List<q.PdfAnnot> annots = saved.annotsOn(0);
    expect(annots, hasLength(2));

    final q.PdfAnnot highlight =
        annots.firstWhere((q.PdfAnnot a) => a.subtype == 'Highlight');
    // The rectangle came out the right way round: the app's box is measured
    // from the bottom-left, the annotation's from the top-left.
    expect(highlight.rect.width, closeTo(168, 0.5));
    expect(highlight.rect.height, closeTo(40, 0.5));
    expect(highlight.rect.height, greaterThan(0));

    final q.PdfAnnot note =
        annots.firstWhere((q.PdfAnnot a) => a.subtype == 'Text');
    expect(note.contents, contains('Check this figure'));

    // The file itself carries the highlight geometry. The engine's reader
    // does not hand /QuadPoints back, so the bytes are the evidence.
    final String raw = String.fromCharCodes(result.bytes);
    expect(raw, contains('/Subtype /Highlight'));
    expect(raw, contains('/QuadPoints'));
    expect(raw, contains('/Subtype /Text'));

    // And the page is still text, which a rebuild would have flattened.
    expect(q.PdfExtract.pageText(saved, 0).trim(), isNotEmpty);
  });

  test('an edit a PDF annotation cannot carry falls back to a rebuild', () async {
    final File fixture = File('fixtures/studio_sample.pdf');
    final Uint8List base = fixture.readAsBytesSync();

    final PdfDocumentModel model = PdfDocumentModel(base, <PdfPageModel>[]);
    model.adoptDocument(bytes: base, pageSizes: sizesOf(base));
    model.addOverlay(
      0,
      const PdfOverlay(
        id: 'box-1',
        kind: PdfOverlayKind.textBox,
        box: PdfBox(72, 700, 240, 660),
        text: 'A placed line',
      ),
    );

    final PdfExport result = await PdfWriter.build(model);

    // The rebuild route produces a new document, so the model has to adopt it.
    expect(result.rebased, isTrue);
    expect(result.bytes.length, greaterThan(base.length));
  });
}
