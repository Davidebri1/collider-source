// Probe harness for quds_office_engine.
//
// This does not test my app. It drives the engine's real classes and checks
// known-good answers, so that "the as-built engine works" is a measurement
// rather than a README claim.
//
// Run with the Flutter-bundled Dart so package resolution matches the app:
//
//   C:\Users\D\flutter\bin\cache\dart-sdk\bin\dart.exe run tool/probe_quds.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:quds_office_engine/quds_office_engine.dart';

int _pass = 0;
int _fail = 0;

void check(String label, Object? actual, Object? expected) {
  final String a = '$actual';
  final String e = '$expected';
  if (a == e) {
    _pass++;
    stdout.writeln('  PASS  $label = $a');
  } else {
    _fail++;
    stdout.writeln('  FAIL  $label = "$a"  (want "$e")');
  }
}

/// Numeric comparison: the engine returns Excel doubles (100.0), not ints.
void checkNum(String label, Object? actual, num expected) {
  final Object? value = actual;
  final double? asNumber = value is num
      ? value.toDouble()
      : (value is String ? double.tryParse(value) : null);
  if (asNumber != null && (asNumber - expected).abs() < 1e-9) {
    _pass++;
    stdout.writeln('  PASS  $label = $asNumber');
  } else {
    _fail++;
    stdout.writeln('  FAIL  $label = "$actual"  (want $expected)');
  }
}

void section(String title) => stdout.writeln('\n== $title ==');

void probeXlsx() {
  section('A. XLSX write -> read round trip');
  final XlsxWorkbookBuilder wb = XlsxWorkbookBuilder();
  final XlsxSheetBuilder sheet = wb.addSheet('Ledger');
  sheet.addRow(<Object?>['Item', 'Qty', 'Price', 'Total']);
  sheet.addRow(<Object?>['Widget', 3, 2.5]);
  sheet.setCell(1, 3, '=B2*C2');
  sheet.addRow(<Object?>['Gadget', 4, 1.25]);
  sheet.setCell(2, 3, '=B3*C3');

  final Uint8List bytes = wb.build();
  stdout.writeln('  bytes: ${bytes.length}');
  check('xlsx is non-trivial', bytes.length > 1000, true);

  final List<String> names = XlsxGridReader.listSheets(bytes);
  check('sheet names', names.join(','), 'Ledger');

  final List<List<String>> grid = XlsxGridReader.readSheet(bytes, sheetIndex: 0);
  check('row count', grid.length, 3);
  check('A1', grid[0][0], 'Item');
  check('B2', grid[1][1], '3');
  check('C2', grid[1][2], '2.5');
  check('D2 keeps formula', grid[1][3].contains('B2*C2'), true);
  check('A3', grid[2][0], 'Gadget');
}

void probeFormulas() {
  section('B. Formula engine');

  final SmlWorkbook book = SmlWorkbook(
    sheets: <SmlWorksheet>[
      SmlWorksheet(name: 'Data', sheetId: 1),
      SmlWorksheet(name: 'Other', sheetId: 2),
    ],
  );
  final SmlWorksheet data = book.sheets[0];
  final SmlWorksheet other = book.sheets[1];

  for (int r = 0; r < 4; r++) {
    data.cellA1('A${r + 1}').value = (r + 1) * 10;
    data.cellA1('A${r + 1}').type = SmlCellType.number;
    data.cellA1('B${r + 1}').value = <String>['a', 'b', 'c', 'd'][r];
    data.cellA1('B${r + 1}').type = SmlCellType.string;
    data.cellA1('C${r + 1}').value = (r + 1);
    data.cellA1('C${r + 1}').type = SmlCellType.number;
  }
  other.cellA1('A1').value = 100;
  other.cellA1('A1').type = SmlCellType.number;

  final Map<String, String> formulas = <String, String>{
    'E1': '=SUM(A1:A4)',
    'E2': '=AVERAGE(A1:A4)',
    'E3': '=COUNT(A1:A4)',
    'E4': '=MAX(A1:A4)',
    'E5': '=MIN(A1:A4)',
    'E6': '=COUNTIF(A1:A4,">25")',
    'E7': '=IF(A1>5,"big","small")',
    'E8': '=VLOOKUP("c",B1:C4,2,FALSE)',
    'E9': '=INDEX(A1:A4,3)',
    'E10': '=MATCH("b",B1:B4,0)',
    'E11': '=INDEX(A1:A4,MATCH("c",B1:B4,0))',
    'E12': '=CONCATENATE(B1,"-",B2)',
    'E13': '=IFERROR(1/0,"boom")',
    'E14': '=ROUND(3.14159,2)',
    'E15': '=LEN(B1)',
    'E16': '=UPPER(B1)',
    'E17': '=IFERROR(A1/0,"div0")',
    'E18': '=SUM(Other!A1)',
    'E19': '=AND(TRUE,1>0)',
    'E20': '=OR(FALSE,1>2)',
    'E21': '=ABS(-5)',
    'E22': '=TRIM("  pad  ")',
    'E23': '=TEXT(1234.5,"0.00")',
    'E24': '=COUNTA(B1:B4)',
    'E25': '=SUMIF(A1:A4,">15")',
  };
  formulas.forEach((String addr, String f) {
    data.cellA1(addr).formula = f;
    data.cellA1(addr).type = SmlCellType.formula;
  });

  // A deliberate circular pair, to prove cycle detection rather than a hang.
  data.cellA1('G1').formula = '=G2';
  data.cellA1('G1').type = SmlCellType.formula;
  data.cellA1('G2').formula = '=G1';
  data.cellA1('G2').type = SmlCellType.formula;

  final FormulaDepGraph graph = FormulaDepGraph(book);
  final List<String> updated = graph.recalculate();
  stdout.writeln('  recalculated ${updated.length} cells');

  checkNum('E1 SUM', data.cellA1('E1').value, 100);
  checkNum('E2 AVERAGE', data.cellA1('E2').value, 25);
  checkNum('E3 COUNT', data.cellA1('E3').value, 4);
  checkNum('E4 MAX', data.cellA1('E4').value, 40);
  checkNum('E5 MIN', data.cellA1('E5').value, 10);
  checkNum('E6 COUNTIF', data.cellA1('E6').value, 2);
  check('E7 IF', data.cellA1('E7').value, 'big');
  checkNum('E8 VLOOKUP', data.cellA1('E8').value, 3);
  checkNum('E9 INDEX', data.cellA1('E9').value, 30);
  checkNum('E10 MATCH', data.cellA1('E10').value, 2);
  checkNum('E11 INDEX+MATCH', data.cellA1('E11').value, 30);
  check('E12 CONCATENATE', data.cellA1('E12').value, 'a-b');
  check('E13 IFERROR', data.cellA1('E13').value, 'boom');
  checkNum('E14 ROUND', data.cellA1('E14').value, 3.14);
  checkNum('E15 LEN', data.cellA1('E15').value, 1);
  check('E16 UPPER', data.cellA1('E16').value, 'A');
  check('E17 IFERROR div', data.cellA1('E17').value, 'div0');
  checkNum('E18 cross-sheet SUM', data.cellA1('E18').value, 100);
  check('E19 AND', data.cellA1('E19').value, true);
  check('E20 OR', data.cellA1('E20').value, false);
  checkNum('E21 ABS', data.cellA1('E21').value, 5);
  check('E22 TRIM', data.cellA1('E22').value, 'pad');
  check('E23 TEXT', data.cellA1('E23').value, '1234.50');
  checkNum('E24 COUNTA', data.cellA1('E24').value, 4);
  checkNum('E25 SUMIF', data.cellA1('E25').value, 90);
  check('G1 circular detected', data.cellA1('G1').value, '#CIRC!');
}

void probeDocx() {
  section('C. DOCX build -> read back');
  final DocxDocumentBuilder b = DocxDocumentBuilder();
  b.heading('Studio Report', level: 1);
  b.paragraph('Hello from the as-built engine.', bold: true);
  b.paragraph('Second paragraph.');
  b.table(<List<String>>[
    <String>['Item', 'Qty'],
    <String>['Widget', '3'],
    <String>['Gadget', '4'],
  ]);

  final Uint8List docx = b.build();
  stdout.writeln('  bytes: ${docx.length}');
  // Written out so an outside OOXML validator can check the engine's own
  // output, not just what this app assembles.
  final Directory out = Directory('build/sample_export');
  if (!out.existsSync()) out.createSync(recursive: true);
  File('${out.path}/engine_builtin.docx').writeAsBytesSync(docx);
  check('docx is a real zip', docx.length > 2000, true);
  check('docx zip magic', docx[0] == 0x50 && docx[1] == 0x4B, true);

  final String text = DocxPlainReader.paragraphs(docx);
  check('docx has heading text', text.contains('Studio Report'), true);
  check('docx has body text', text.contains('Hello from the as-built engine'), true);
  stdout.writeln('  plain reader text: ${text.replaceAll('\n', ' | ')}');

  final WmlDocument doc = WordDeserializer().readBytes(docx);
  check('docx section count', doc.sections.length >= 1, true);
  final int blocks = doc.sections.fold<int>(
    0,
    (int sum, WmlSection s) => sum + s.blocks.length,
  );
  stdout.writeln('  sections=${doc.sections.length} blocks=$blocks');
  check('docx blocks parsed', blocks >= 3, true);

  // The plain reader only walks top-level paragraphs, so walk the tree for
  // table cell text the way the Writer will have to.
  final List<String> cellTexts = <String>[];
  void walkBlocks(List<WmlBlock> items) {
    for (final WmlBlock block in items) {
      if (block is WmlTable) {
        for (final WmlTableRow row in block.rows) {
          for (final WmlTableCell cell in row.cells) {
            walkBlocks(cell.blocks);
          }
        }
      } else if (block is WmlParagraph) {
        cellTexts.add(block.text);
      }
    }
  }

  for (final WmlSection section in doc.sections) {
    walkBlocks(section.blocks);
  }
  stdout.writeln('  tree texts: ${cellTexts.join(' | ')}');
  check(
    'docx table cell text in tree',
    cellTexts.any((String t) => t.contains('Widget')),
    true,
  );
  check(
    'docx table cell count',
    cellTexts.where((String t) => t.contains('Widget') || t.contains('Gadget') || t.contains('Item') || t.contains('Qty')).length,
    4,
  );
}

void probePdf() {
  section('D. PDF read, annotate, incremental save, page ops');

  final File fixture = File('fixtures/studio_sample.pdf');
  if (!fixture.existsSync()) {
    stdout.writeln('  SKIP  fixtures/studio_sample.pdf not found');
    return;
  }
  final Uint8List bytes = fixture.readAsBytesSync();
  final PdfFile file = PdfFile.open(bytes);
  check('pdf opens', file.pageCount >= 1, true);
  stdout.writeln('  pages=${file.pageCount} bytes=${bytes.length}');

  final String pageText = PdfExtract.pageText(file, 0);
  stdout.writeln('  page 0 text chars: ${pageText.length}');

  check('no annots before', file.annotsOn(0).length, 0);

  final PdfAnnot added = file.addAnnot(
    0,
    PdfAnnot(
      id: 0,
      subtype: 'Text',
      rect: const PdfRect(x: 20, y: 20, width: 24, height: 24),
      contents: 'probe note',
    ),
  );
  check('annot id assigned', added.id > 0, true);
  check('annot present in memory', file.annotsOn(0).length, 1);

  final Uint8List saved = PdfIncrementalSave.write(
    originalBytes: bytes,
    file: file,
  );
  stdout.writeln('  saved bytes: ${saved.length} (was ${bytes.length})');
  check('incremental save grew the file', saved.length > bytes.length, true);
  check(
    'incremental save kept original bytes as prefix',
    saved.sublist(0, bytes.length).toString() == bytes.toString(),
    true,
  );

  final PdfFile reopened = PdfFile.open(saved);
  check('reopened page count', reopened.pageCount, file.pageCount);
  check('reopened annot count', reopened.annotsOn(0).length, 1);
  check('reopened annot text', reopened.annotsOn(0).first.contents, 'probe note');

  final Uint8List merged = PdfToolbox.merge(<PdfPageSource>[
    PdfPageSource(bytes),
    PdfPageSource(bytes),
  ]);
  final PdfFile mergedFile = PdfFile.open(merged);
  check('merged page count', mergedFile.pageCount, file.pageCount * 2);
  stdout.writeln('  merged bytes: ${merged.length}');

  final Uint8List rotated = PdfToolbox.rotate(bytes, degrees: 90);
  final PdfFile rotatedFile = PdfFile.open(rotated);
  check('rotated page count', rotatedFile.pageCount, file.pageCount);
  stdout.writeln('  rotated bytes: ${rotated.length}');
}

void main() {
  stdout.writeln('quds_office_engine probe');
  probeXlsx();
  probeFormulas();
  probeDocx();
  probePdf();
  stdout.writeln('\n$_pass passed, $_fail failed');
  if (_fail > 0) {
    exitCode = 1;
  }
}
