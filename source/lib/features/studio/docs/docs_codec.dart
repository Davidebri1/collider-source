import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_quill_delta_from_html/flutter_quill_delta_from_html.dart'
    show HtmlToDelta;
// `markdown` is resolved transitively by markdown_quill; it is imported here
// directly only for the `md.Document` that MarkdownToDelta parses against.
// ignore: depend_on_referenced_packages
import 'package:markdown/markdown.dart' as md;
import 'package:markdown_quill/markdown_quill.dart'
    show DeltaToMarkdown, EmbedToMarkdown, MarkdownToDelta;
import 'package:vsc_quill_delta_to_html/vsc_quill_delta_to_html.dart'
    show QuillDeltaToHtmlConverter;

import '../shared/studio_intake.dart';
import '../shared/studio_session.dart';
import 'docs_docx_import.dart';
import 'docs_table_embed.dart';

/// What an intake produced, plus anything the user needs to know about it.
///
/// A parse that fell back still has to open *something* — a word processor that
/// refuses to open a file because of a format gap is a dead end — so the
/// result carries the reason instead of hiding it.
class DocsImport {
  const DocsImport(this.delta, {this.notice});

  final Delta delta;
  final String? notice;
}

/// Turns bytes into a Delta and a Delta back into bytes.
///
/// Every entry point is total: a file that cannot be parsed becomes a readable
/// message and a blank document, never an exception thrown into the editor.
class DocsCodec {
  static DocsImport importFile(StudioFile file) {
    try {
      final text = StudioSession.decodeText(file.bytes);
      final delta = switch (file.extension) {
        'md' || 'markdown' => _fromMarkdown(text),
        'html' || 'htm' => _fromHtml(text),
        'json' => _fromStoredDelta(text),
        _ => _plain(text),
      };
      return DocsImport(delta);
    } catch (e) {
      return DocsImport(
        _plain(file.name),
        notice:
            '"${file.name}" could not be read as ${file.extension.toUpperCase()} '
            '($e). Opened a new document instead.',
      );
    }
  }

  /// Word documents take the async path because importing one can write its
  /// pictures to disk.
  static Future<DocsImport> importDocx(StudioFile file) async {
    try {
      final delta = _normalise(await DocsDocxImporter.convert(file.bytes));
      return DocsImport(delta);
    } on DocsDocxException catch (e) {
      // The importer already says what is wrong, in terms about docx.
      return DocsImport(_plain(file.name), notice: e.message);
    } catch (e) {
      return DocsImport(
        _plain(file.name),
        notice:
            'That .docx could not be read ($e). Opened a new document instead.',
      );
    }
  }

  static Delta blank() => Delta()..insert('\n');

  static Delta _plain(String text) {
    final t = text.endsWith('\n') ? text : '$text\n';
    return Delta()..insert(t);
  }

  /// `markdown_quill` needs an `md.Document` to parse against. `markdown` is
  /// resolved through `markdown_quill`; it is imported directly only for that
  /// constructor argument.
  static Delta _fromMarkdown(String text) {
    final delta = MarkdownToDelta(
      markdownDocument: md.Document(),
    ).convert(text);
    return _normalise(delta);
  }

  static Delta _fromHtml(String html) {
    // Tables come across as paragraphs: the HTML parser has no table embed and
    // asking for one would hand the editor an embed it cannot render.
    final delta = HtmlToDelta().convert(html, transformTableAsEmbed: false);
    return _normalise(delta);
  }

  static Delta _fromStoredDelta(String json) {
    final decoded = jsonDecode(json);
    final ops = decoded is Map ? decoded['ops'] : decoded;
    if (ops is! List) {
      throw const FormatException('not a Quill Delta');
    }
    return _normalise(Delta.fromJson(ops));
  }

  /// Makes a freshly parsed Delta safe to hand to the editor.
  ///
  /// Two jobs: Quill requires a document to end in a newline, and any embed
  /// the editor has no builder for makes `QuillEditor` throw while building.
  /// `markdown_quill` parks pipe tables in `x-embed-table`, so those are
  /// converted into Writer's own table embed rather than dropped.
  static Delta _normalise(Delta delta) {
    final out = Delta();
    for (final op in delta.toList()) {
      final data = op.data;
      if (data is String) {
        out.insert(data, op.attributes);
      } else if (data is Embeddable) {
        if (data.type == 'x-embed-table') {
          final table = DocsTable.fromMarkdown(data.data?.toString() ?? '');
          if (table != null) {
            out.insert(DocsTableEmbed(table.encode()), op.attributes);
          }
        } else {
          // Images, video and Writer's own table pass straight through.
          // Anything else is carried over rather than dropped.
          out.insert(data, op.attributes);
        }
      }
    }
    if (!out.toList().any(
      (op) => op.data is String && (op.data as String).endsWith('\n'),
    )) {
      out.insert('\n');
    }
    return out;
  }

  // ---- export ----

  static String toHtml(Delta delta) {
    final ops = delta
        .toJson()
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final body = QuillDeltaToHtmlConverter(ops).convert();
    return '<!DOCTYPE html>\n<html>\n<head>\n'
        '<meta charset="utf-8">\n'
        '<title>Document</title>\n'
        '</head>\n<body>\n$body\n</body>\n</html>\n';
  }

  static String toMarkdown(Delta delta) {
    final handlers = <String, EmbedToMarkdown>{
      DocsTable.embedType: (embed, out) => out.writeln(
        DocsTable.decode(embed.value.data as String?).toMarkdown(),
      ),
    };
    return DeltaToMarkdown(customEmbedHandlers: handlers).convert(delta);
  }

  static String toDeltaJson(Delta delta) =>
      const JsonEncoder.withIndent('  ').convert(delta.toJson());
}

/// The "writing assists" offered alongside the keyboard.
///
/// Flutter's spell checker is wired through `SpellCheckConfiguration` on
/// `TextField`, and Quill 11 drives its own `TextInputClient` with no hook for
/// it — so there is no honest way to offer a spell checker here, and a
/// hardcoded word list would be a lie dressed as one. What follows are real
/// typographic transforms, applied to the document, undoable like any edit.
class DocsAssists {
  static const capitalizeSentencesTitle = 'Capitalise sentences';
  static const smartQuotesTitle = 'Smart quotes';
  static const smartDashesTitle = 'Em dashes';
  static const ellipsisTitle = 'Ellipses';

  /// What each assist does, in the user's words.
  static const descriptions = <String, String>{
    capitalizeSentencesTitle:
        'Upper-case the first letter after . ! ? and at the start.',
    smartQuotesTitle: 'Straight " and \' become curly, opening and closing.',
    smartDashesTitle: 'A spaced double hyphen becomes an em dash.',
    ellipsisTitle: 'Three dots become a single …',
  };

  static String Function(String) transformFor(String title) => switch (title) {
    capitalizeSentencesTitle => _capitalizeSentences,
    smartQuotesTitle => _smartQuotes,
    smartDashesTitle => _smartDashes,
    ellipsisTitle => _ellipsis,
    _ => (s) => s,
  };

  /// Rewrites only the runs an assist actually changes.
  ///
  /// Walking backwards keeps every earlier offset valid, and rewriting run by
  /// run keeps inline styles, undo history and the caret intact — which
  /// replacing the whole document would not.
  static int apply(
    QuillController controller,
    String Function(String) transform,
  ) {
    final ops = controller.document.toDelta().toList();
    var offset = 0;
    final edits = <({int at, int len, String text})>[];

    for (final op in ops) {
      final data = op.data;
      if (data is String) {
        final next = transform(data);
        if (next != data) edits.add((at: offset, len: data.length, text: next));
      }
      offset += op.data is String ? (op.data as String).length : 1;
    }

    for (final e in edits.reversed) {
      controller.replaceText(e.at, e.len, e.text, null);
    }
    return edits.length;
  }

  static String _capitalizeSentences(String input) {
    final out = StringBuffer();
    var atStart = true;
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (atStart && ch != ' ' && ch != '\n' && ch != '\t') {
        out.write(ch.toUpperCase());
        atStart = false;
        continue;
      }
      if (ch == '.' || ch == '!' || ch == '?' || ch == '\n') atStart = true;
      out.write(ch);
    }
    return out.toString();
  }

  static String _smartQuotes(String input) {
    final out = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch != '"' && ch != "'") {
        out.write(ch);
        continue;
      }
      // A quote is opening when nothing word-like sits immediately before it.
      final prev = i == 0 ? '' : input[i - 1];
      final isWord = prev.isNotEmpty && (RegExp(r'[\w]').hasMatch(prev));
      out.write(ch == '"' ? (isWord ? '”' : '“') : (isWord ? '’' : '‘'));
    }
    return out.toString();
  }

  static String _smartDashes(String input) =>
      input.replaceAll(RegExp(r'(\s)--(\s)'), r'$1—$2');

  static String _ellipsis(String input) => input.replaceAll('...', '…');
}
