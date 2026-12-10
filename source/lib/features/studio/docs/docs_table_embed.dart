import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../../core/vision/vision_kit.dart';

/// A plain-text grid stored as a single block embed.
///
/// Quill 11.6 ships no table document model — `flutter_quill_extensions` 11.0
/// has no table builder either — and nothing in the Delta spec describes one.
/// Rather than fake a table with padded monospace text (which is not a table,
/// it is a drawing), the cells live in JSON inside a block embed and get a real
/// editable grid. It survives save/open, round-trips through markdown and HTML,
/// and behaves like a table everywhere it appears.
class DocsTable {
  DocsTable(List<List<String>> rows)
    : rows = rows.isEmpty
          ? [
              ['', '', ''],
              ['', '', ''],
              ['', '', ''],
            ]
          : rows;

  static const String embedType = 'x-collider-table';

  final List<List<String>> rows;

  int get rowCount => rows.length;

  int get columnCount =>
      rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);

  String cell(int row, int col) {
    if (row < 0 || row >= rows.length) return '';
    final r = rows[row];
    if (col < 0 || col >= r.length) return '';
    return r[col];
  }

  DocsTable addRow() =>
      DocsTable([...rows, List<String>.filled(columnCount, '')]);

  DocsTable addColumn() => DocsTable([
    for (final r in rows) [...r, ''],
  ]);

  DocsTable removeRow(int index) {
    if (rows.length <= 1) return this;
    return DocsTable([...rows]..removeAt(index));
  }

  DocsTable removeColumn(int index) {
    if (columnCount <= 1) return this;
    return DocsTable([
      for (final r in rows)
        if (r.length <= 1) r else ([...r]..removeAt(index)),
    ]);
  }

  DocsTable setCell(int row, int col, String value) {
    final next = [
      for (final r in rows) [...r],
    ];
    while (next.length <= row) {
      next.add(List<String>.filled(columnCount, ''));
    }
    while (next[row].length <= col) {
      next[row].add('');
    }
    next[row][col] = value;
    return DocsTable(next);
  }

  /// Markdown pipe-table syntax. Round-trips through `markdown_quill`, which is
  /// what lets a Writer document survive a trip through any markdown tool.
  String toMarkdown() {
    final buf = StringBuffer();
    for (var r = 0; r < rowCount; r++) {
      buf.writeln(
        '| ${List.generate(columnCount, (c) => cell(r, c).replaceAll('|', r'\|')).join(' | ')} |',
      );
      if (r == 0) {
        buf.writeln('|${List.generate(columnCount, (_) => '---').join('|')}|');
      }
    }
    return buf.toString();
  }

  String toHtml() {
    final buf = StringBuffer('<table>');
    for (var r = 0; r < rowCount; r++) {
      buf.write(r == 0 ? '<thead><tr>' : '<tr>');
      for (var c = 0; c < columnCount; c++) {
        buf.write(r == 0 ? '<th>' : '<td>');
        buf.write(_escape(cell(r, c)));
        buf.write(r == 0 ? '</th>' : '</td>');
      }
      buf.write(r == 0 ? '</tr></thead>' : '</tr>');
    }
    buf.write('</table>');
    return buf.toString();
  }

  static String _escape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  String encode() => jsonEncode({'rows': rows});

  static DocsTable decode(String? data) {
    if (data == null || data.trim().isEmpty) return DocsTable(const []);
    try {
      final decoded = jsonDecode(data);
      final raw = decoded is Map ? decoded['rows'] : null;
      if (raw is! List) return DocsTable(const []);
      return DocsTable([
        for (final r in raw)
          [for (final c in (r is List ? r : const [])) c?.toString() ?? ''],
      ]);
    } catch (_) {
      return DocsTable(const []);
    }
  }

  /// Reads the pipe-table syntax that `markdown_quill` parks in its
  /// `x-embed-table` payload, so an imported markdown table lands as a real
  /// editable grid instead of an embed this editor cannot render.
  static DocsTable? fromMarkdown(String syntax) {
    final lines = syntax
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.startsWith('|'))
        .toList();
    if (lines.length < 2) return null;
    final parsed = <List<String>>[];
    for (var i = 0; i < lines.length; i++) {
      // Line 1 of a pipe table is the header and line 2 is the `---` divider.
      if (i == 1 && RegExp(r'^\|[\s|:-]+\|$').hasMatch(lines[i])) continue;
      parsed.add(_splitRow(lines[i]));
    }
    return parsed.isEmpty ? null : DocsTable(parsed);
  }

  static List<String> _splitRow(String line) {
    var s = line;
    if (s.startsWith('|')) s = s.substring(1);
    if (s.endsWith('|')) s = s.substring(0, s.length - 1);
    final cells = <String>[];
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == r'\' && i + 1 < s.length && s[i + 1] == '|') {
        buf.write('|');
        i++;
      } else if (ch == '|') {
        cells.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    cells.add(buf.toString().trim());
    return cells;
  }
}

/// Block-embed wrapper. The payload is the table JSON, matching how Quill
/// stores every other embed.
class DocsTableEmbed extends BlockEmbed {
  const DocsTableEmbed(String data) : super(DocsTable.embedType, data);
}

/// Renders a [DocsTable] as an editable grid and writes every change straight
/// back into the Delta.
class DocsTableEmbedBuilder extends EmbedBuilder {
  const DocsTableEmbedBuilder();

  @override
  String get key => DocsTable.embedType;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    return _DocsTableView(
      table: DocsTable.decode(embedContext.node.value.data as String?),
      controller: embedContext.controller,
      offset: embedContext.node.offset,
    );
  }
}

class _DocsTableView extends StatefulWidget {
  const _DocsTableView({
    required this.table,
    required this.controller,
    required this.offset,
  });

  final DocsTable table;
  final QuillController controller;
  final int offset;

  @override
  State<_DocsTableView> createState() => _DocsTableViewState();
}

class _DocsTableViewState extends State<_DocsTableView> {
  late DocsTable _table;
  late List<List<TextEditingController>> _cells;

  /// The payload last written to the document. Anything else arriving from
  /// outside (undo, an opened file) is a real change and must be reflected.
  String _committed = '';

  Timer? _commitTimer;

  @override
  void initState() {
    super.initState();
    _table = widget.table;
    _committed = _table.encode();
    _cells = _buildCells(_table);
  }

  @override
  void didUpdateWidget(covariant _DocsTableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.table.encode();
    if (incoming == _committed) return;
    setState(() {
      _table = widget.table;
      _cells = _buildCells(_table);
      _committed = incoming;
    });
  }

  @override
  void dispose() {
    _commitTimer?.cancel();
    for (final row in _cells) {
      for (final c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }

  List<List<TextEditingController>> _buildCells(DocsTable t) => [
    for (var r = 0; r < t.rowCount; r++)
      [
        for (var c = 0; c < t.columnCount; c++)
          TextEditingController(text: t.cell(r, c)),
      ],
  ];

  DocsTable _currentTable() {
    var t = _table;
    for (var r = 0; r < _cells.length; r++) {
      for (var c = 0; c < _cells[r].length; c++) {
        final v = _cells[r][c].text;
        if (v != t.cell(r, c)) t = t.setCell(r, c, v);
      }
    }
    return t;
  }

  /// Typing commits on a short delay rather than per keystroke: rewriting the
  /// embed rebuilds this widget, and a rebuild per character would fight the
  /// caret. Structure changes commit immediately because they are deliberate.
  void _scheduleCommit() {
    _commitTimer?.cancel();
    _commitTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) _commit(_currentTable());
    });
  }

  void _commit(DocsTable next) {
    final encoded = next.encode();
    if (encoded == _committed) return;
    _committed = encoded;
    _table = next;
    try {
      widget.controller.replaceText(
        widget.offset,
        1,
        DocsTableEmbed(encoded),
        null,
      );
    } catch (_) {
      // A concurrent document edit moved the embed; the next commit lands.
    }
  }

  @override
  Widget build(BuildContext context) {
    final cols = _table.columnCount;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(VRadius.sm),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: VColors.borderLight, width: 0.5),
              ),
              child: Column(
                children: [
                  for (var r = 0; r < _table.rowCount; r++)
                    Row(
                      children: [
                        for (var c = 0; c < cols; c++)
                          Expanded(
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: VSpace.xs,
                              ),
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(
                                color: r == 0
                                    ? VColors.fillCell
                                    : Colors.transparent,
                                border: Border(
                                  right: c == cols - 1
                                      ? BorderSide.none
                                      : const BorderSide(
                                          color: VColors.borderLight,
                                          width: 0.5,
                                        ),
                                  bottom: r == _table.rowCount - 1
                                      ? BorderSide.none
                                      : const BorderSide(
                                          color: VColors.borderLight,
                                          width: 0.5,
                                        ),
                                ),
                              ),
                              child: TextField(
                                controller: _cells[r][c],
                                onChanged: (_) => _scheduleCommit(),
                                style: VType.callout(
                                  weight: r == 0
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                                cursorColor: VColors.textPrimary,
                                maxLines: null,
                                textAlignVertical: TextAlignVertical.center,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: VSpace.xs),
          Wrap(
            spacing: VSpace.xs,
            runSpacing: VSpace.xs,
            children: [
              VCircleButton(
                icon: Icons.add_rounded,
                size: 26,
                tooltip: 'Add row',
                onTap: () => _commit(_currentTable().addRow()),
              ),
              VCircleButton(
                icon: Icons.add,
                size: 26,
                tooltip: 'Add column',
                onTap: () => _commit(_currentTable().addColumn()),
              ),
              VCircleButton(
                icon: Icons.remove,
                size: 26,
                tooltip: 'Delete last row',
                onTap: _table.rowCount > 1
                    ? () => _commit(
                        _currentTable().removeRow(_table.rowCount - 1),
                      )
                    : null,
              ),
              VCircleButton(
                icon: Icons.remove,
                size: 26,
                tooltip: 'Delete last column',
                onTap: _table.columnCount > 1
                    ? () => _commit(
                        _currentTable().removeColumn(_table.columnCount - 1),
                      )
                    : null,
              ),
              VCircleButton(
                icon: Icons.delete_outline_rounded,
                size: 26,
                tooltip: 'Delete table',
                iconColor: VColors.accentRed,
                onTap: _removeSelf,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _removeSelf() {
    _commitTimer?.cancel();
    _committed = '';
    try {
      widget.controller.replaceText(widget.offset, 1, '', null);
    } catch (_) {
      // Same contract as _commit: a concurrent move is not fatal.
    }
  }
}
