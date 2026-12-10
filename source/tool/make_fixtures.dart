// Builds the three fixtures used to verify Studio by hand:
//   fixtures/studio_sample.docx  - headings, formatting, list, table
//   fixtures/studio_sample.pdf   - 3 pages of real text
//   fixtures/studio_sample.xlsx  - numbers, text and live formulas
//
// Run: dart run tool/make_fixtures.dart
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  final dir = Directory('fixtures');
  if (!dir.existsSync()) dir.createSync(recursive: true);

  File('${dir.path}/studio_sample.docx')
      .writeAsBytesSync(ZipEncoder().encode(_docx())!);
  stdout.writeln('wrote studio_sample.docx');

  File('${dir.path}/studio_sample.xlsx').writeAsBytesSync(_xlsx());
  stdout.writeln('wrote studio_sample.xlsx');

  _pdf().then((bytes) {
    File('${dir.path}/studio_sample.pdf').writeAsBytesSync(bytes);
    stdout.writeln('wrote studio_sample.pdf');
  });
}

// ------------------------------------------------------------------ docx

const _docXml = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
      <w:r><w:t>Studio Sample Document</w:t></w:r>
    </w:p>
    <w:p>
      <w:r><w:t>This paragraph is plain body text so the editor has something ordinary to lay out.</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:pStyle w:val="Heading2"/></w:pPr>
      <w:r><w:t>Formatted Run</w:t></w:r>
    </w:p>
    <w:p>
      <w:r><w:rPr><w:b/></w:rPr><w:t>Bold</w:t></w:r>
      <w:r><w:t xml:space="preserve"> then </w:t></w:r>
      <w:r><w:rPr><w:i/></w:rPr><w:t>italic</w:t></w:r>
      <w:r><w:t xml:space="preserve"> then </w:t></w:r>
      <w:r><w:rPr><w:u w:val="single"/></w:rPr><w:t>underlined</w:t></w:r>
      <w:r><w:t xml:space="preserve"> then </w:t></w:r>
      <w:r><w:rPr><w:color w:val="B91C1C"/><w:sz w:val="32"/></w:rPr><w:t>large red</w:t></w:r>
      <w:r><w:t>.</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:pStyle w:val="Heading2"/></w:pPr>
      <w:r><w:t>A List</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr>
      <w:r><w:t>First bullet item</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr>
      <w:r><w:t>Second bullet item</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:pStyle w:val="Heading2"/></w:pPr>
      <w:r><w:t>A Table</w:t></w:r>
    </w:p>
    <w:tbl>
      <w:tr>
        <w:tc><w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Region</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Units</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Revenue</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>North</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>1200</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>48300</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>South</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>940</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>39150</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>East</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>1580</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>61220</w:t></w:r></w:p></w:tc>
      </w:tr>
    </w:tbl>
    <w:p/>
  </w:body>
</w:document>
''';

const _ct = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';

const _rels = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

Archive _docx() {
  final a = Archive();
  void add(String name, String body) {
    final b = utf8.encode(body);
    a.addFile(ArchiveFile(name, b.length, b));
  }

  add('[Content_Types].xml', _ct);
  add('_rels/.rels', _rels);
  add('word/document.xml', _docXml);
  return a;
}

// ------------------------------------------------------------------ xlsx

List<int> _xlsx() {
  final excel = Excel.createExcel();
  final sheet = excel['Sheet1'];

  // excel's CellIndex is column-first with named params, which reads badly at
  // the call site, so the fixtures address cells the spreadsheet way.
  CellIndex at(int col, int row) =>
      CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row);

  const rows = <List<dynamic>>[
    ['Region', 'Units', 'Revenue'],
    ['North', 1200, 48300],
    ['South', 940, 39150],
    ['East', 1580, 61220],
  ];

  for (var r = 0; r < rows.length; r++) {
    for (var c = 0; c < rows[r].length; c++) {
      final v = rows[r][c];
      final value = v is num
          ? DoubleCellValue(v.toDouble())
          : TextCellValue(v.toString());
      sheet.updateCell(at(c, r), value);
    }
  }

  // Totals over the imported cells, so the formula engine has real precedents.
  sheet.updateCell(at(0, 4), TextCellValue('Total'));
  sheet.updateCell(at(1, 4), FormulaCellValue('SUM(B2:B4)'));
  sheet.updateCell(at(2, 4), FormulaCellValue('SUM(C2:C4)'));
  sheet.updateCell(at(2, 5), FormulaCellValue('AVERAGE(C2:C4)'));

  final notes = excel['Notes'];
  notes.appendRow([TextCellValue('Note')]);
  notes.appendRow([
    TextCellValue('Second sheet, so the tab bar has something to switch to.')
  ]);

  return excel.save()!;
}

// ------------------------------------------------------------------- pdf

Future<List<int>> _pdf() async {
  final doc = pw.Document();

  doc.addPage(
    pw.Page(
      build: (ctx) => pw.Center(
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            pw.Text('Studio Sample PDF',
                style: pw.TextStyle(
                    fontSize: 34, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 12),
            pw.Text('Page one of three',
                style: const pw.TextStyle(fontSize: 16)),
            pw.SizedBox(height: 24),
            pw.Text('Type a phrase such as invoice to test search.',
                style: const pw.TextStyle(fontSize: 13)),
          ],
        ),
      ),
    ),
  );

  doc.addPage(
    pw.Page(
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Quarterly Summary',
              style: pw.TextStyle(
                  fontSize: 26, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 16),
          pw.Text(
              'This second page exists so reordering, splitting and page '
              'operations have something real to move around.'),
          pw.SizedBox(height: 12),
          pw.Text(
              'Invoice totals rose across every region this quarter, which is '
              'the sentence search should find.'),
        ],
      ),
    ),
  );

  doc.addPage(
    pw.Page(
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Third Page',
              style: pw.TextStyle(
                  fontSize: 26, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 16),
          pw.Text(
              'Three pages is the minimum for a reorder strip to be '
              'meaningful rather than decorative.'),
        ],
      ),
    ),
  );

  return doc.save();
}