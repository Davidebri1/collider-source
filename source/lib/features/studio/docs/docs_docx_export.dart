import 'dart:typed_data';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:quds_office_engine/quds_office_engine.dart';

import 'docs_docx_image.dart';
import 'docs_docx_tidy.dart';
import 'docs_table_embed.dart';

/// Writes a Writer document out as a real `.docx`.
///
/// The output is an OOXML package written by `quds_office_engine`'s Word
/// writer, so it opens in Word, Pages, LibreOffice and Google Docs, and it
/// carries the formatting Writer holds: headings, bold/italic/underline runs,
/// colour and size, alignment, lists, quotes and tables.
///
/// The document is the app's own, not a print-out of it: a table becomes a
/// table, a heading becomes a heading, and a list becomes a list.
class DocsDocxExporter {
  /// [numId] 1 is the bullet list and 2 the numbered list in the numbering
  /// definition the writer emits.
  static const int bulletNumId = 1;
  static const int orderedNumId = 2;

  static Future<Uint8List> convert(Delta delta) async {
    final WmlDocument document = WmlDocument(
      sections: <WmlSection>[WmlSection(blocks: await _blocks(delta))],
    );
    // The engine's writer is correct about content but not always about
    // element order, so the package is tidied against the OOXML schema before
    // it leaves. See [DocsDocxTidy].
    final OpcPackage package = WordSerializer().write(document);
    DocsDocxTidy.tidy(package);
    return package.save();
  }

  static Future<List<WmlBlock>> _blocks(Delta delta) async {
    final List<WmlBlock> blocks = <WmlBlock>[];
    final List<WmlInline> inlines = <WmlInline>[];
    var skipNextNewline = false;

    void flushParagraph(Map<String, dynamic>? attributes) {
      blocks.add(
        WmlParagraph(
          inlines: List<WmlInline>.from(inlines),
          properties: _paragraphProperties(attributes),
        ),
      );
      inlines.clear();
    }

    for (final op in delta.toList()) {
      final Object? data = op.data;

      if (data is String) {
        if (data == '\n') {
          // A block embed owns the line that follows it; that newline is the
          // embed's, not a paragraph of its own.
          if (skipNextNewline) {
            skipNextNewline = false;
            continue;
          }
          flushParagraph(op.attributes);
          continue;
        }
        inlines.add(
          WmlRun(
            text: data,
            properties: _runProperties(op.attributes),
            hyperlink: _hyperlink(op.attributes),
          ),
        );
        continue;
      }

      if (data is DocsTableEmbed) {
        if (inlines.isNotEmpty) flushParagraph(null);
        final DocsTable table = DocsTable.decode(data.data);
        blocks.add(_table(table));
        skipNextNewline = true;
        continue;
      }

      if (data is Embeddable) {
        // A picture is worth keeping: the Writer can hold images and a
        // document that silently loses them is worse than one that keeps them.
        final Uint8List? bytes = await _imageBytes(data);
        if (bytes != null) {
          if (inlines.isNotEmpty) flushParagraph(null);
          blocks.add(
            WmlVisual(
              visual: OfficeVisual(
                kind: OfficeVisualKind.picture,
                imageBytes: bytes,
              ),
            ),
          );
          skipNextNewline = true;
        }
        continue;
      }
    }

    if (inlines.isNotEmpty) flushParagraph(null);
    return blocks;
  }

  /// Quill keeps a paragraph's settings on the line break that ends it.
  static WmlParagraphProps _paragraphProperties(Map<String, dynamic>? attributes) {
    final Map<String, dynamic> attrs = attributes ?? const <String, dynamic>{};
    final props = WmlParagraphProps();

    final Object? header = attrs['header'];
    if (header is int && header >= 1 && header <= 6) {
      props.headingLevel = header;
      props.styleId = 'Heading$header';
    }

    final Object? list = attrs['list'];
    if (list == 'bullet' || list == 'ordered') {
      props.numId = list == 'bullet' ? bulletNumId : orderedNumId;
      final Object? indent = attrs['indent'];
      final int level = indent is int ? indent : 1;
      props.ilvl = (level - 1).clamp(0, 8);
    }

    final Object? align = attrs['align'];
    if (align == 'center') {
      props.justification = WmlJustification.center;
    } else if (align == 'right') {
      props.justification = WmlJustification.right;
    } else if (align == 'justify') {
      props.justification = WmlJustification.justify;
    }

    if (attrs['blockquote'] == true) {
      props.indent = const WmlIndent(left: 36);
    } else {
      final Object? indent = attrs['indent'];
      if (indent is int && indent > 1 && props.numId == null) {
        props.indent = WmlIndent(left: 36.0 * indent);
      }
    }
    return props;
  }

  static WmlTable _table(DocsTable table) {
    final WmlTable out = WmlTable();
    for (final List<String> row in table.rows) {
      final WmlTableRow line = WmlTableRow();
      for (final String cell in row) {
        line.cells.add(
          WmlTableCell(
            blocks: <WmlBlock>[
              WmlParagraph(
                inlines: <WmlInline>[WmlRun(text: cell)],
              ),
            ],
          ),
        );
      }
      out.rows.add(line);
    }
    return out;
  }

  static WmlRunProps _runProperties(Map<String, dynamic>? attributes) {
    final Map<String, dynamic> attrs = attributes ?? const <String, dynamic>{};
    final props = WmlRunProps();

    if (attrs['bold'] == true) props.bold = true;
    if (attrs['italic'] == true) props.italic = true;
    if (attrs['underline'] == true) props.underline = WmlUnderline.single;
    if (attrs['strikeThrough'] == true) props.strike = true;

    final String? color = attrs['color'];
    if (color is String && color.startsWith('#') && color.length == 7) {
      props.color = color.substring(1).toUpperCase();
    }

    final String? background = attrs['background'];
    if (background is String && background.startsWith('#') && background.length == 7) {
      props.highlight = background.substring(1).toUpperCase();
    }

    final Object? size = attrs['size'];
    if (size is String) {
      final double? points = double.tryParse(size);
      if (points != null && points > 0) {
        props.fontSizeHalfPoints = (points * 2).round();
      }
    }

    final Object? font = attrs['font'];
    if (font is String && font.isNotEmpty) {
      props.asciiFont = font;
      props.csFont = font;
    }

    final Object? script = attrs['script'];
    if (script == 'super') {
      props.vertAlign = WmlVertAlign.superscript;
    } else if (script == 'sub') {
      props.vertAlign = WmlVertAlign.subscript;
    }
    return props;
  }

  static WmlHyperlink? _hyperlink(Map<String, dynamic>? attributes) {
    final Object? link = attributes?['link'];
    if (link is String && link.isNotEmpty) {
      return WmlHyperlink(url: link);
    }
    return null;
  }

  /// Quill stores a picture as a path (or a URL). A local file is read; a
  /// remote one is left out rather than fetched behind the user's back.
  static Future<Uint8List?> _imageBytes(Embeddable embed) async {
    final String path = embed.data;
    if (path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return null;
    return readDocxImage(path);
  }
}
