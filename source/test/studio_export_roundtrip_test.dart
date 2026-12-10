// Round-trip checks for the Writer's .docx export and the Sheets' .xlsx
// export, driven through the same code the app uses.
//
// A file that leaves the app and comes back is only worth anything if the
// content survived the trip, so every export here is read back with the
// importer and compared.
//
// The samples are also written to build/ so an outside validator (the office
// skill's OOXML schema checker) can confirm the files are well-formed
// Word/Excel documents rather than merely files this app can read back.
//
// Run: flutter test test/studio_export_roundtrip_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:collider_flutter/features/studio/docs/docs_docx_export.dart';
import 'package:collider_flutter/features/studio/docs/docs_docx_import.dart';
import 'package:collider_flutter/features/studio/docs/docs_table_embed.dart';
import 'package:collider_flutter/features/studio/sheets/formula/engine.dart';
import 'package:collider_flutter/features/studio/sheets/io/xlsx_codec.dart';
import 'package:collider_flutter/features/studio/sheets/model/cell.dart';
import 'package:collider_flutter/features/studio/sheets/model/workbook.dart';
import 'package:flutter_quill/flutter_quill.dart' show Document;
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_test/flutter_test.dart';

/// A document that exercises every structure the export claims to carry.
Delta sampleDelta() {
  final Delta delta = Delta();
  delta
    ..insert('Quarterly Report')
    ..insert('\n', <String, dynamic>{'header': 1})
    ..insert('Plain body text. ')
    ..insert('Bold bit', <String, dynamic>{'bold': true})
    ..insert(' and ')
    ..insert('italic bit', <String, dynamic>{'italic': true})
    ..insert(' and ')
    ..insert('red bit', <String, dynamic>{'color': '#B91C1C'})
    ..insert('.')
    ..insert('\n')
    ..insert('First bullet')
    ..insert('\n', <String, dynamic>{'list': 'bullet'})
    ..insert('Second bullet')
    ..insert('\n', <String, dynamic>{'list': 'bullet'})
    ..insert('Numbered one')
    ..insert('\n', <String, dynamic>{'list': 'ordered'})
    ..insert('Centred line')
    ..insert('\n', <String, dynamic>{'align': 'center'})
    ..insert(DocsTableEmbed(DocsTable(<List<String>>[
      <String>['Region', 'Units'],
      <String>['North', '1200'],
      <String>['South', '940'],
    ]).encode()))
    ..insert('\n');
  return delta;
}

void main() {
  test('a Writer document exports to a real .docx and comes back intact', () async {
    final Uint8List bytes = await DocsDocxExporter.convert(sampleDelta());

    // A .docx is a zip: the package starts with the local file header.
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);
    expect(bytes.length, greaterThan(2000));

    final Delta back = await DocsDocxImporter.convert(bytes);
    final Document document = Document.fromJson(back.toJson());
    final String text = document.toPlainText();

    expect(text, contains('Quarterly Report'));
    expect(text, contains('Plain body text.'));
    expect(text, contains('Bold bit'));
    expect(text, contains('italic bit'));
    expect(text, contains('First bullet'));
    expect(text, contains('Numbered one'));
    expect(text, contains('Centred line'));

    final List<Map<String, dynamic>> ops = back.toJson()
        .map((dynamic e) => Map<String, dynamic>.from(e as Map))
        .toList();

    Map<String, dynamic> attrsOf(Map<String, dynamic> op) {
      final Object? a = op['attributes'];
      return a is Map ? Map<String, dynamic>.from(a) : <String, dynamic>{};
    }

    bool hasInline(String key) => ops.any(
          (Map<String, dynamic> op) => attrsOf(op)[key] == true,
        );

    expect(hasInline('bold'), isTrue, reason: 'bold run should survive');
    expect(hasInline('italic'), isTrue, reason: 'italic run should survive');
    expect(
      ops.any((Map<String, dynamic> op) => attrsOf(op)['color'] == '#B91C1C'),
      isTrue,
      reason: 'run colour should survive',
    );
    expect(
      ops.any((Map<String, dynamic> op) => attrsOf(op)['header'] == 1),
      isTrue,
      reason: 'heading should survive as a heading',
    );
    expect(
      ops.any((Map<String, dynamic> op) => attrsOf(op)['align'] == 'center'),
      isTrue,
      reason: 'alignment should survive',
    );
    expect(
      ops.any((Map<String, dynamic> op) => attrsOf(op)['list'] == 'bullet'),
      isTrue,
      reason: 'bullet list should survive as a list',
    );
    expect(
      ops.any((Map<String, dynamic> op) => attrsOf(op)['list'] == 'ordered'),
      isTrue,
      reason: 'numbered list should survive as a list',
    );

    // The table comes back as one embed with its cells intact.
    final List<Map<String, dynamic>> tables = ops
        .where((Map<String, dynamic> op) => op['insert'] is DocsTableEmbed)
        .toList();
    expect(tables, hasLength(1));
    final DocsTableEmbed embed = tables.single['insert'] as DocsTableEmbed;
    expect(DocsTable.decode(embed.data).rows, <List<String>>[
      <String>['Region', 'Units'],
      <String>['North', '1200'],
      <String>['South', '940'],
    ]);

    // Written out so an outside validator can check the package itself.
    final Directory out = Directory('build/sample_export');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/writer_sample.docx').writeAsBytesSync(bytes);
  });

  test('a workbook exports to a real .xlsx and comes back intact', () {
    final Workbook wb = Workbook();
    wb.active
      ..write(0, 0, parseCellInput('Region'))
      ..write(0, 1, parseCellInput('Units'))
      ..write(0, 2, parseCellInput('Revenue'))
      ..write(1, 0, parseCellInput('North'))
      ..write(1, 1, parseCellInput('1200'))
      ..write(1, 2, parseCellInput('48300'))
      ..write(2, 0, parseCellInput('South'))
      ..write(2, 1, parseCellInput('940'))
      ..write(2, 2, parseCellInput('39150'))
      ..write(3, 0, parseCellInput('Total'))
      ..write(3, 1, parseCellInput('=SUM(B2:B3)'))
      ..write(3, 2, parseCellInput('=SUM(C2:C3)'));

    final Uint8List? bytes = XlsxCodec.save(wb);
    expect(bytes, isNotNull);
    expect(bytes!.length, greaterThan(1500));
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);

    // Read it back with the importer the app uses.
    final Workbook back = Workbook();
    XlsxCodec.load(bytes, back);
    expect(back.length, 1);
    expect(back.sheets.first.read(0, 0).text, 'Region');
    expect(back.sheets.first.read(1, 1).number, 1200);
    expect(back.sheets.first.read(3, 1).isFormula, isTrue);
    expect(back.sheets.first.read(3, 1).formula, 'SUM(B2:B3)');

    // The formula still computes against the imported cells.
    final FormulaEngine engine = FormulaEngine(back);
    engine.recalcSheet(0, null);
    expect(back.sheets.first.read(3, 1).cached?.asNumber, 2140);
    expect(back.sheets.first.read(3, 2).cached?.asNumber, 87450);

    final Directory out = Directory('build/sample_export');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/sheets_sample.xlsx').writeAsBytesSync(bytes);
  });
}
