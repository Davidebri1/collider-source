// End-to-end checks that push the real fixture files through the real Studio
// codecs, the same path the file picker feeds after intake.
//
// These exist because "it compiles" and "its unit tests pass" never proved the
// full chain: bytes in -> parsed model -> rendered widget.
//
// Run: flutter test test/studio_fixtures_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:collider_flutter/features/studio/docs/docs_codec.dart';
import 'package:collider_flutter/features/studio/docs/docs_table_embed.dart';
import 'package:collider_flutter/features/studio/sheets/formula/engine.dart';
import 'package:collider_flutter/features/studio/sheets/io/xlsx_codec.dart';
import 'package:collider_flutter/features/studio/sheets/model/workbook.dart';
import 'package:collider_flutter/features/studio/shared/studio_intake.dart';
import 'package:flutter_quill/flutter_quill.dart' show Document;
import 'package:flutter_test/flutter_test.dart';

/// `tool/make_fixtures.dart` writes these. Skipped rather than failed when
/// absent, so a fresh clone does not break CI on a missing artefact.
File? _fixture(String name) {
  final f = File('fixtures/$name');
  return f.existsSync() ? f : null;
}

void main() {
  group('Writer: a real .docx reaches the editor', () {
    test('imports through the same codec the picker calls', () async {
      final file = _fixture('studio_sample.docx');
      if (file == null) {
        markTestSkipped('run tool/make_fixtures.dart first');
        return;
      }

      final result = await DocsCodec.importDocx(
        StudioFile(name: 'studio_sample.docx',
            bytes: Uint8List.fromList(file.readAsBytesSync())),
      );

      // A notice here would mean the import fell back to a blank document.
      expect(result.notice, isNull, reason: 'docx should import cleanly');

      final doc = Document.fromJson(result.delta.toJson());
      final text = doc.toPlainText();

      expect(text, contains('Studio Sample Document'));
      expect(text, contains('Formatted Run'));
      expect(text, contains('Bold'));
      expect(text, contains('italic'));
      expect(text, contains('underlined'));
      expect(text, contains('First bullet item'));

      // The table survives as an editable embed, not flattened text.
      final tables = result.delta
          .toJson()
          .where((op) => op['insert'] is DocsTableEmbed)
          .toList();
      expect(tables, hasLength(1));
      final rows = DocsTable.decode(
        (tables.single['insert'] as DocsTableEmbed).data,
      ).rows;
      expect(rows.first, ['Region', 'Units', 'Revenue']);
      expect(rows[1], ['North', '1200', '48300']);
    });
  });

  group('Sheets: a real .xlsx reaches the grid', () {
    test('values, text and formulas all import', () {
      final file = _fixture('studio_sample.xlsx');
      if (file == null) {
        markTestSkipped('run tool/make_fixtures.dart first');
        return;
      }

      final wb = Workbook();
      XlsxCodec.load(Uint8List.fromList(file.readAsBytesSync()), wb);
      final sheet = wb.active;

      expect(wb.length, 2, reason: 'two worksheets');
      expect(sheet.read(0, 0).text, 'Region');
      expect(sheet.read(1, 1).number, 1200);
      expect(sheet.read(1, 0).text, 'North');

      // row index 4 is the Total row written by the fixture generator.
      expect(sheet.read(4, 0).formula, isNull);
      expect(sheet.read(4, 1).formula, 'SUM(B2:B4)');
      expect(sheet.read(4, 2).formula, 'SUM(C2:C4)');

      final notes = wb.sheetNamed('Notes')!;
      expect(notes.read(0, 0).text, 'Note');
    });

    test('imported formulas evaluate against imported cells', () {
      final file = _fixture('studio_sample.xlsx');
      if (file == null) {
        markTestSkipped('run tool/make_fixtures.dart first');
        return;
      }

      final wb = Workbook();
      XlsxCodec.load(Uint8List.fromList(file.readAsBytesSync()), wb);
      final engine = FormulaEngine(wb);

      engine.recalcSheet(0, null);

      // B5 = SUM(B2:B4) over 1200 + 940 + 1580
      final units = wb.active.read(4, 1).cached;
      expect(units, isNotNull);
      expect(units!.isError, isFalse, reason: 'SUM must not error');
      expect(units.asNumber, 3720);

      // C5 = SUM(C2:C4) over 48300 + 39150 + 61220
      final revenue = wb.active.read(4, 2).cached;
      expect(revenue, isNotNull);
      expect(revenue!.isError, isFalse);
      expect(revenue.asNumber, 148670);

      // C6 = AVERAGE(C2:C4)
      final average = wb.active.read(5, 2).cached;
      expect(average, isNotNull);
      expect(average!.isError, isFalse);
      expect(average.asNumber, closeTo(49556.67, 0.01));
    });
  });

  group('PDF: a real .pdf is a readable file', () {
    test('intake accepts it and reports a sensible size', () {
      final file = _fixture('studio_sample.pdf');
      if (file == null) {
        markTestSkipped('run tool/make_fixtures.dart first');
        return;
      }

      final studioFile =
          StudioFile(name: 'studio_sample.pdf', bytes: Uint8List.fromList(file.readAsBytesSync()));

      expect(studioFile.extension, 'pdf');
      expect(studioFile.bytes.length, greaterThan(0));
      // A real PDF starts with the %PDF- header.
      expect(String.fromCharCodes(studioFile.bytes.take(5)), '%PDF-');
      // The module's intake filter accepts it.
      expect(StudioFormats.pdf, contains('pdf'));
    });
  });
}