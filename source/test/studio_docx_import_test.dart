// Independent check that the Writer module's DOCX importer actually works.
// Builds a .docx from scratch (a docx is a zip of XML), then imports it with
// the real DocsDocxImporter and asserts text/formatting survived.
//
// Run: flutter test test/studio_docx_import_test.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:collider_flutter/features/studio/docs/docs_docx_import.dart';
import 'package:collider_flutter/features/studio/docs/docs_table_embed.dart';
import 'package:flutter_quill/flutter_quill.dart' show Document;
import 'package:flutter_test/flutter_test.dart';

/// Minimal but valid .docx exercising the features the importer claims.
Uint8List buildDocx() {
  const doc = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p>
      <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
      <w:r><w:t>Quarterly Report</w:t></w:r>
    </w:p>
    <w:p>
      <w:pPr><w:jc w:val="center"/></w:pPr>
      <w:r>
        <w:rPr><w:b/><w:i/><w:u w:val="single"/><w:color w:val="FF0000"/><w:sz w:val="48"/></w:rPr>
        <w:t>Fancy Heading Text</w:t>
      </w:r>
    </w:p>
    <w:p>
      <w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr>
      <w:r><w:t>First bullet item</w:t></w:r>
    </w:p>
    <w:p>
      <w:r><w:rPr><w:strike/></w:rPr><w:t>Struck through</w:t></w:r>
      <w:r><w:t xml:space="preserve"> then normal</w:t></w:r>
    </w:p>
    <w:tbl>
      <w:tr>
        <w:tc><w:p><w:r><w:t>Cell A1</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>Cell B1</w:t></w:r></w:p></w:tc>
      </w:tr>
      <w:tr>
        <w:tc><w:p><w:r><w:t>Cell A2</w:t></w:r></w:p></w:tc>
        <w:tc><w:p><w:r><w:t>Cell B2</w:t></w:r></w:p></w:tc>
      </w:tr>
    </w:tbl>
    <w:p/>
  </w:body>
</w:document>
''';

  const contentTypes = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';

  const rels = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

  final archive = Archive();
  void add(String name, String body) {
    final bytes = utf8.encode(body);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('[Content_Types].xml', contentTypes);
  add('_rels/.rels', rels);
  add('word/document.xml', doc);

  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  test('a real .docx imports with text, formatting, list and table intact', () async {
    final delta = await DocsDocxImporter.convert(buildDocx());
    final document = Document.fromJson(delta.toJson());
    final text = document.toPlainText();

    expect(text, contains('Quarterly Report'));
    expect(text, contains('Fancy Heading Text'));
    expect(text, contains('First bullet item'));
    expect(text, contains('Struck through'));
    expect(text, contains('then normal'));

    final ops = delta.toJson();
    expect(ops, isNotEmpty);

    Map<Object?, Object?> attrsOf(Map<Object?, Object?> op) {
      final a = op['attributes'];
      return a is Map ? a : const {};
    }

    // The table becomes ONE block embed. Its cell text lives inside the embed
    // payload, not in toPlainText() — Quill renders embeds as U+FFFC.
    final tableOps = ops.where((op) => op['insert'] is DocsTableEmbed).toList();
    expect(tableOps, hasLength(1), reason: 'w:tbl should map to one table block embed');

    final embed = tableOps.single['insert'] as DocsTableEmbed;
    expect(DocsTable.decode(embed.data).rows, [
      ['Cell A1', 'Cell B1'],
      ['Cell A2', 'Cell B2'],
    ]);

    // Heading1 became a header block.
    expect(
      ops.any((op) => attrsOf(op).keys.any((k) => k.toString().startsWith('header'))),
      isTrue,
      reason: 'Heading1 should map to a header block',
    );

    // Inline run formatting survived.
    bool hasInline(String key) => ops.any((op) {
          final a = attrsOf(op);
          return a.containsKey(key) && a[key] == true;
        });

    expect(hasInline('bold'), isTrue);
    expect(hasInline('italic'), isTrue);
    expect(hasInline('underline'), isTrue);
    // Quill's attribute key is strikeThrough, not strike.
    expect(hasInline('strikeThrough'), isTrue);

    // Run colour and size came from <w:color> and <w:sz> (48 half-points = 24pt).
    expect(ops.any((op) => attrsOf(op)['color'] == '#FF0000'), isTrue);
    expect(ops.any((op) => attrsOf(op)['size'] == '24'), isTrue);
  });

  test('a non-docx fails loudly instead of yielding an empty document', () async {
    // A corrupt/unrelated file must surface a readable error, not a blank doc.
    expect(
      () => DocsDocxImporter.convert(utf8.encode('definitely not a zip file')),
      throwsA(isA<DocsDocxException>()),
    );
  });

  test('a zip without word/document.xml is rejected', () async {
    final archive = Archive();
    final bytes = utf8.encode('<hello/>');
    archive.addFile(ArchiveFile('hello.txt', bytes.length, bytes));
    final zipped = ZipEncoder().encode(archive)!;

    expect(
      () => DocsDocxImporter.convert(Uint8List.fromList(zipped)),
      throwsA(isA<DocsDocxException>()),
    );
  });
}