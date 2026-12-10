import 'dart:typed_data';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:quds_office_engine/quds_office_engine.dart';

import 'docs_docx_image.dart';
import 'docs_table_embed.dart';

/// A docx that could not be read, phrased for someone holding the file.
///
/// Every failure in here names the format on purpose: "could not open" tells
/// a person nothing, "that .docx could not be read" tells them what to try.
class DocsDocxException implements Exception {
  const DocsDocxException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads a Word document into a Delta.
///
/// The reading is `quds_office_engine`'s Word reader, which parses the OOXML
/// package properly: relationships, numbering, styles, tracked changes,
/// comments, footnotes and tables all arrive as a document tree rather than
/// as raw XML to be re-derived here.
///
/// What survives the trip is what the file states: headings, lists, tables,
/// alignment and the run formatting Word applies directly. Word's visual style
/// cascade is resolved by the reader, so a paragraph that *looks* like a
/// heading imports as one.
class DocsDocxImporter {
  static Future<Delta> convert(Uint8List bytes) async {
    final WmlDocument document;
    try {
      document = WordDeserializer().readBytes(bytes);
    } on Object catch (e) {
      throw DocsDocxException(
        'That .docx could not be opened — the file may be damaged or '
        'password-protected ($e).',
      );
    }

    if (document.sections.isEmpty) {
      throw const DocsDocxException(
        'That file is not a Word document: it has no word/document.xml inside it.',
      );
    }

    final _Reader reader = _Reader();
    // Pictures are written to disk up front so the body walk can stay
    // synchronous: a Delta stores a path, not bytes.
    await reader._extractImages(document);

    for (final WmlSection section in document.sections) {
      reader._blocks(section.blocks);
    }

    if (reader.delta.isEmpty) {
      throw const DocsDocxException('That .docx has no readable text in it.');
    }
    return reader.delta;
  }
}

class _Reader {
  final Delta delta = Delta();

  /// Writes every referenced picture into app storage.
  Future<void> _extractImages(WmlDocument document) async {
    final List<WmlVisual> pictures = <WmlVisual>[];
    void walk(List<WmlBlock> blocks) {
      for (final WmlBlock block in blocks) {
        if (block is WmlVisual) {
          pictures.add(block);
        } else if (block is WmlFrame) {
          walk(block.blocks);
        }
      }
    }

    for (final WmlSection section in document.sections) {
      walk(section.blocks);
    }
    if (pictures.isEmpty) return;

    var n = 0;
    for (final WmlVisual picture in pictures) {
      final Uint8List? bytes = picture.visual.imageBytes;
      if (bytes == null || bytes.isEmpty) continue;
      final String name = picture.visual.title
          .split('/')
          .last
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      // On a platform with no writable storage this returns null and the
      // picture is left out; every word of the text still arrives.
      final String? path =
          await writeDocxImage(bytes, '${n++}_${name.isEmpty ? 'image' : name}');
      if (path == null) continue;
      picture.visual.title = path;
    }
  }

  void _blocks(List<WmlBlock> blocks) {
    for (final WmlBlock block in blocks) {
      switch (block) {
        case WmlParagraph():
          _paragraph(block);
        case WmlTable():
          _table(block);
        case WmlVisual():
          final String path = block.visual.title;
          if (path.isEmpty) break;
          delta.insert(BlockEmbed.image(path));
        case WmlFrame():
          _blocks(block.blocks);
        default:
          break;
      }
    }
  }

  void _paragraph(WmlParagraph paragraph) {
    final Map<String, dynamic> block = _blockAttributes(paragraph.properties);
    for (final WmlInline inline in paragraph.inlines) {
      if (inline is WmlRun) {
        final String text = inline.text;
        if (text.isEmpty) continue;
        delta.insert(text, _runAttributes(inline.properties, inline.hyperlink));
      }
    }
    // A paragraph that carries nothing still owns its line break, or the rest
    // of the document welds onto it.
    delta.insert('\n', block.isEmpty ? null : block);
  }

  void _table(WmlTable table) {
    final rows = <List<String>>[];
    for (final WmlTableRow row in table.rows) {
      final cells = <String>[];
      for (final WmlTableCell cell in row.cells) {
        cells.add(_plainText(cell.blocks));
      }
      if (cells.isNotEmpty) rows.add(cells);
    }
    if (rows.isEmpty) return;
    delta
      ..insert(DocsTableEmbed(DocsTable(rows).encode()))
      // A block embed needs its own line, exactly as Writer emits one.
      ..insert('\n');
  }

  static String _plainText(List<WmlBlock> blocks) {
    final parts = <String>[];
    void walk(List<WmlBlock> items) {
      for (final WmlBlock block in items) {
        if (block is WmlParagraph) {
          final String text = block.text.trim();
          if (text.isNotEmpty) parts.add(text);
        } else if (block is WmlTable) {
          for (final WmlTableRow row in block.rows) {
            for (final WmlTableCell cell in row.cells) {
              walk(cell.blocks);
            }
          }
        }
      }
    }

    walk(blocks);
    return parts.join(' ');
  }

  // ---- properties ----

  Map<String, dynamic> _blockAttributes(WmlParagraphProps props) {
    final attrs = <String, dynamic>{};

    final int? heading = props.headingLevel;
    if (heading != null && heading >= 1 && heading <= 6) {
      attrs['header'] = heading;
    }

    final String style = (props.styleId ?? '').toLowerCase().replaceAll(
      RegExp(r'[\s-]'),
      '',
    );
    if (style == 'quote' || style == 'intensequote') {
      attrs['blockquote'] = true;
    }

    final String? align = switch (props.justification) {
      WmlJustification.center => 'center',
      WmlJustification.right => 'right',
      WmlJustification.justify => 'justify',
      WmlJustification.distributed => 'justify',
      WmlJustification.left => null,
    };
    if (align != null) attrs['align'] = align;

    final String? label = props.listLabel;
    if (props.numId != null || label != null) {
      attrs['list'] = _isBullet(label) ? 'bullet' : 'ordered';
      final int level = props.ilvl;
      if (level > 0) attrs['indent'] = (level + 1).clamp(1, 3);
    } else if (props.indent.left > 0) {
      // Indentation in points; 36pt is one Writer indent step.
      final int step = (props.indent.left / 36).floor();
      if (step > 0) attrs['indent'] = step.clamp(1, 3);
    }
    return attrs;
  }

  /// Word's numbering is resolved by the reader into a rendered label. A
  /// bullet's label is a glyph; an ordered list's label starts with a number
  /// or a letter and a stop.
  static bool _isBullet(String? label) {
    if (label == null || label.isEmpty) return false;
    final String trimmed = label.trim();
    if (trimmed.isEmpty) return false;
    if (RegExp(r'^\d').hasMatch(trimmed)) return false;
    if (RegExp(r'^[a-zA-Z][.)]').hasMatch(trimmed)) return false;
    return true;
  }

  Map<String, dynamic> _runAttributes(WmlRunProps props, WmlHyperlink? link) {
    final attrs = <String, dynamic>{};
    if (props.bold) attrs['bold'] = true;
    if (props.italic) attrs['italic'] = true;
    if (props.underline != WmlUnderline.none) attrs['underline'] = true;
    if (props.strike) attrs['strikeThrough'] = true;

    final String color = props.color.toUpperCase();
    // Black is the document default, so saying it again is noise.
    if (color.length == 6 && color != '000000') {
      attrs['color'] = '#$color';
    }

    final String? highlight = props.highlight;
    if (highlight != null && highlight.isNotEmpty) {
      attrs['background'] = '#${highlight.toUpperCase()}';
    }

    // Word stores size in half-points; Quill stores a plain point number.
    if (props.fontSizeHalfPoints > 0 && props.fontSizeHalfPoints != 22) {
      attrs['size'] = (props.fontSizeHalfPoints / 2).round().toString();
    }

    final String font = props.asciiFont;
    if (font.isNotEmpty && font != 'Arial') attrs['font'] = font;

    if (props.vertAlign == WmlVertAlign.superscript) {
      attrs['script'] = 'super';
    } else if (props.vertAlign == WmlVertAlign.subscript) {
      attrs['script'] = 'sub';
    }

    final String? url = link?.url;
    if (url != null && url.isNotEmpty) attrs['link'] = url;
    return attrs;
  }
}
