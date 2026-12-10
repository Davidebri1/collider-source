import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds_office_engine/quds_office_engine.dart';

import '../../../core/vision/vision_kit.dart';
import '../shared/studio_exporter.dart';
import '../shared/studio_product.dart';
import 'formula/engine.dart';
import 'formula/value.dart';
import 'io/csv_codec.dart';
import 'io/xlsx_codec.dart';
import 'model/cell.dart';
import 'model/workbook.dart';
import 'sheets_session.dart';
import 'ui/empty_state.dart';
import 'ui/grid_view.dart';
import 'ui/sheet_tabs.dart';
import 'ui/toolbar.dart';

/// Formats the Sheets intake accepts. The module reads this so the two cannot
/// drift apart.
const List<String> sheetsAcceptedExtensions = ['xlsx', 'csv'];

/// The Sheets surface: toolbar, formula bar, grid and tab strip.
///
/// All of the module's state lives here rather than in the grid, because the
/// grid is rebuilt on every scroll while the document must survive being
/// switched away and back (Studio keeps the tree alive with a GlobalKey).
class SheetsController extends StatefulWidget {
  const SheetsController({super.key});

  @override
  State<SheetsController> createState() => SheetsControllerState();
}

class SheetsControllerState extends State<SheetsController> implements SheetsToolbarHost {
  final SheetsSession _session = SheetsSession();

  Workbook? _wb;
  FormulaEngine? _engine;
  String _status = '';
  bool _busy = false;

  CellKey _anchor = (0, 0);
  CellKey _focus = (0, 0);

  CellKey? _editing;

  /// Per-cell revision counters. Editing a cell bumps only its own notifier,
  /// so the grid repaints one cell rather than the visible window.
  final Map<CellKey, ValueNotifier<int>> _ticks = {};

  /// Bumped on row/column resize and sheet switches.
  final ValueNotifier<int> _layout = ValueNotifier<int>(0);

  final TextEditingController _editCtl = TextEditingController();
  final ValueNotifier<int> _editTick = ValueNotifier<int>(0);

  final TextEditingController _formulaCtl = TextEditingController();
  final FocusNode _formulaFocus = FocusNode();

  final List<_Command> _undo = [];
  final List<_Command> _redo = [];
  _Clip? _clip;

  static const int _maxUndo = 120;

  // ---------------------------------------------------------------------------
  // lifecycle
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    for (final t in _ticks.values) {
      t.dispose();
    }
    _layout.dispose();
    _editTick.dispose();
    _editCtl.dispose();
    _formulaCtl.dispose();
    _formulaFocus.dispose();
    // Writes the autosave if dirty, then disposes the notifier.
    unawaited(_session.disposeSession());
    super.dispose();
  }

  SheetModel? get _sheet => _wb?.sheets[_wb!.activeIndex];

  ValueNotifier<int> _tick(CellKey key) =>
      _ticks.putIfAbsent(key, () => ValueNotifier<int>(0));

  void _bump(Iterable<CellKey> keys) {
    for (final k in keys) {
      _tick(k).value++;
    }
  }

  void _bumpAll() {
    for (final t in _ticks.values) {
      t.value++;
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
  }

  // ---------------------------------------------------------------------------
  // build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final wb = _wb;
    final sheet = _sheet;

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetsToolbar(
            host: this,
            selectionStyle: sheet?.read(_focus.$1, _focus.$2).style ?? const CellStyleSpec(),
            canUndo: _undo.isNotEmpty,
            canRedo: _redo.isNotEmpty,
            hasWorkbook: wb != null,
            statusText: _statusLine(),
          ),
          if (wb != null && sheet != null)
            _FormulaBar(
              controller: _formulaCtl,
              focusNode: _formulaFocus,
              cellLabel: cellLabel(_focus.$1, _focus.$2),
              selectionLabel: _selectionLabel(),
              editing: _editing != null,
              onSubmit: _commitFormulaBar,
              onCancel: _editing != null ? _cancelEdit : null,
            ),
          Expanded(
            child: wb == null || sheet == null
                ? SheetsEmptyState(onOpen: onOpenFile, onNew: onNewWorkbook, busyMessage: _busy ? 'Working…' : null)
                : Stack(
                    children: [
                      SheetsGrid(
                        workbook: wb,
                        sheetIndex: wb.activeIndex,
                        sheet: sheet,
                        focus: _focus,
                        onCellCommitted: _commitCellFromGrid,
                        onSelectCell: _onSelectCell,
                      ),
                      if (_busy) const SheetsBusyOverlay(message: 'Working…'),
                    ],
                  ),
          ),
          if (wb != null) SheetsTabs(
            workbook: wb,
            activeIndex: wb.activeIndex,
            onSelect: _switchSheet,
            onAdd: () => _addSheet(),
            onRename: _renameSheet,
            onDelete: _deleteSheet,
          ),
        ],
      ),
    );
  }

  String _statusLine() {
    final sheet = _sheet;
    if (sheet == null) return _status;
    final sel = _selectionBounds;
    final count = (sel.r2 - sel.r1 + 1) * (sel.c2 - sel.c1 + 1);
    final numeric = <num>[];
    for (var r = sel.r1; r <= sel.r2; r++) {
      for (var c = sel.c1; c <= sel.c2; c++) {
        final cell = sheet.read(r, c);
        if (cell.type == CellType.number) numeric.add(cell.number!);
        if (cell.cached != null && cell.cached!.asNumber != null && !cell.cached!.isError) {
          numeric.add(cell.cached!.asNumber!);
        }
      }
    }
    final sum = numeric.isEmpty ? '' : '  ·  Σ ${numToString(numeric.reduce((a, b) => a + b))}';
    return '${_session.title}${_session.dirty ? ' •' : ''}  ·  ${cellLabel(sel.r1, sel.c1)}:$count cell${count == 1 ? '' : 's'}$sum${_status.isEmpty ? '' : '  ·  $_status'}';
  }

  String _selectionLabel() {
    final sel = _selectionBounds;
    if (sel.r1 == sel.r2 && sel.c1 == sel.c2) return cellLabel(sel.r1, sel.c1);
    return '${cellLabel(sel.r1, sel.c1)}:${cellLabel(sel.r2, sel.c2)}';
  }

  _Bounds get _selectionBounds {
    final a = _anchor;
    final f = _focus;
    return _Bounds(
      a.$1 <= f.$1 ? a.$1 : f.$1,
      a.$1 >= f.$1 ? a.$1 : f.$1,
      a.$2 <= f.$2 ? a.$2 : f.$2,
      a.$2 >= f.$2 ? a.$2 : f.$2,
    );
  }

  void _syncFormulaBar() {
    final sheet = _sheet;
    if (sheet == null) return;
    final text = sheet.read(_focus.$1, _focus.$2).editText;
    if (_formulaCtl.text != text) {
      _formulaCtl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // selection & navigation
  // ---------------------------------------------------------------------------


  void _onSelectCell(CellKey key, bool extend) {
    setState(() {
      if (!extend) _anchor = key;
      _focus = key;
    });
    _syncFormulaBar();
  }




  void _selectAll() {
    final sheet = _sheet;
    if (sheet == null) return;
    final r = (sheet.rowCount + 20).clamp(20, 4000) - 1;
    final c = (sheet.columnCount + 4).clamp(4, 260) - 1;
    setState(() {
      _anchor = (0, 0);
      _focus = (r, c);
    });
    _syncFormulaBar();
  }

  @override
  void onSelectAll() => _selectAll();

  void _move(int dr, int dc, {bool extend = false}) {
    final next = (
      clampRow(_focus.$1 + dr),
      clampCol(_focus.$2 + dc),
    );
    setState(() {
      if (!extend) _anchor = next;
      _focus = next;
    });
    _syncFormulaBar();
  }

  // ---------------------------------------------------------------------------
  // editing
  // ---------------------------------------------------------------------------

  void _startEdit({String? initial, bool replace = false}) {
    final sheet = _sheet;
    if (sheet == null) return;
    final key = _focus;
    final cell = sheet.read(key.$1, key.$2);

    setState(() => _editing = key);

    final text = replace ? (initial ?? '') : cell.editText;
    _editCtl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: replace ? text.length : _caretFor(cell, text.length),
      ),
    );
    _editTick.value++;
    _syncFormulaBar();
  }

  /// Typing over a formula replaces the whole thing, except the `=`, which the
  /// user almost always wants to keep.
  int _caretFor(SheetCell cell, int end) {
    if (cell.isFormula && end > 0) return 1;
    return end;
  }

  void _cancelEdit() {
    if (_editing == null) return;
    setState(() => _editing = null);
    _editTick.value++;
    _syncFormulaBar();
  }


  void _commitEdit(_EditMove move) {
    final sheet = _sheet;
    final key = _editing;
    if (sheet == null || key == null) return;

    final text = _editCtl.text;
    setState(() => _editing = null);

    _writeCell(key, parseCellInput(text, style: sheet.read(key.$1, key.$2).style));

    final next = switch (move) {
      _EditMove.down => (key.$1 + 1, key.$2),
      _EditMove.up => (key.$1 - 1, key.$2),
      _EditMove.right => (key.$1, key.$2 + 1),
      _EditMove.none => key,
    };
    setState(() {
      _anchor = next;
      _focus = (clampRow(next.$1), clampCol(next.$2));
    });
    _syncFormulaBar();
  }

  void _commitFormulaBar() {
    final sheet = _sheet;
    if (sheet == null) return;
    if (_editing != null) {
      _commitEdit(_EditMove.down);
      return;
    }
    _writeCell(_focus, parseCellInput(_formulaCtl.text, style: sheet.read(_focus.$1, _focus.$2).style));
  }

  /// Commit a value typed straight into the grid.
  ///
  /// PlutoGrid owns the inline editor, so this is where its output rejoins
  /// the single write path: parse, diff, undo, recalculate, mark dirty. The
  /// existing style on the cell is preserved, exactly as the formula bar path
  /// does.
  void _commitCellFromGrid(CellKey key, String raw) {
    final sheet = _sheet;
    if (sheet == null) return;
    _writeCell(key, parseCellInput(raw, style: sheet.read(key.$1, key.$2).style));
    setState(() {
      _anchor = key;
      _focus = (clampRow(key.$1), clampCol(key.$2));
    });
    _syncFormulaBar();
  }

  /// The single write path: parse, diff, record undo, recalc, tick, mark dirty.
  void _writeCell(CellKey key, SheetCell next) {
    final wb = _wb;
    final engine = _engine;
    final sheet = _sheet;
    if (wb == null || engine == null || sheet == null) return;

    final current = sheet.cell(key.$1, key.$2);
    if (current == next && current != null) return;

    engine.forgetCell(wb.activeIndex, key.$1, key.$2);

    final before = <CellKey, SheetCell?>{key: current};
    sheet.write(key.$1, key.$2, next);

    _recalc(wb.activeIndex, {key});
    _push(_CellsCommand('Edit ${cellLabel(key.$1, key.$2)}', wb.activeIndex, before, {key: next}));
    _afterChange();
  }

  /// Recalculate dependents, then repaint only the cells that moved.
  void _recalc(int sheetIndex, Set<CellKey> seeds) {
    final engine = _engine;
    final wb = _wb;
    if (engine == null || wb == null) return;

    final nodeSeeds = seeds.map((k) => (sheetIndex, k.$1, k.$2)).toSet();
    final changed = engine.recalcSheet(sheetIndex, nodeSeeds);
    _bump(seeds);
    _bump(changed.map((k) => (k.$2, k.$3)).toSet());
  }

  void _afterChange() {
    _session.touch();
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------------------
  // undo / redo
  // ---------------------------------------------------------------------------

  void _push(_Command cmd) {
    _undo.add(cmd);
    if (_undo.length > _maxUndo) _undo.removeAt(0);
    _redo.clear();
  }

  void _recordCells(String label, int sheetIndex, Map<CellKey, SheetCell?> before, Map<CellKey, SheetCell?> after) {
    _push(_CellsCommand(label, sheetIndex, before, after));
  }

  void _applyCells(int sheetIndex, Map<CellKey, SheetCell?> cells) {
    final wb = _wb;
    final engine = _engine;
    if (wb == null || engine == null) return;
    if (sheetIndex >= wb.length) return;
    final sheet = wb.sheets[sheetIndex];

    for (final entry in cells.entries) {
      engine.forgetCell(sheetIndex, entry.key.$1, entry.key.$2);
      sheet.write(entry.key.$1, entry.key.$2, entry.value);
    }
    _recalc(sheetIndex, cells.keys.toSet());
  }

  /// Apply a cell set on behalf of an undo command.
  ///
  /// Public only because `_CellsCommand` lives outside this library-private
  /// scope; it is the same path a live edit takes, minus recording a new
  /// history entry.
  void applyCellsForCommand(int sheetIndex, Map<CellKey, SheetCell?> cells) {
    _applyCells(sheetIndex, cells);
    _afterChange();
  }

  /// Restore a whole-sheet snapshot on behalf of an undo command. Offsets
  /// moved, so the graph and every memo are stale and everything recalculates.
  void applySheetSnapshotForCommand(int sheetIndex, SheetModel snapshot) {
    final wb = _wb;
    final engine = _engine;
    if (wb == null || engine == null || sheetIndex >= wb.length) return;
    final sheet = wb.sheets[sheetIndex];
    final restored = snapshot.clone();
    for (var r = 0; r < restored.rowCount; r++) {
      for (var c = 0; c < restored.columnCount; c++) {
        sheet.write(r, c, restored.cell(r, c));
      }
    }
    engine.invalidateGraph();
    engine.invalidateAll();
    engine.recalcSheet(wb.activeIndex, null);
    _bumpAll();
    _afterChange();
  }

  @override
  void onUndo() {
    if (_editing != null) {
      _cancelEdit();
      return;
    }
    final cmd = _undo.isEmpty ? null : _undo.removeLast();
    if (cmd == null) return;
    _redo.add(cmd);
    cmd.apply(this, reverse: true);
    _afterChange();
  }

  @override
  void onRedo() {
    if (_editing != null) {
      _cancelEdit();
      return;
    }
    final cmd = _redo.isEmpty ? null : _redo.removeLast();
    if (cmd == null) return;
    _undo.add(cmd);
    cmd.apply(this, reverse: false);
    _afterChange();
  }

  // ---------------------------------------------------------------------------
  // commands
  // ---------------------------------------------------------------------------

  @override
  void onClearSelection() {
    final wb = _wb;
    final sheet = _sheet;
    if (wb == null || sheet == null) return;
    final b = _selectionBounds;
    final before = <CellKey, SheetCell?>{};
    final after = <CellKey, SheetCell?>{};
    for (var r = b.r1; r <= b.r2; r++) {
      for (var c = b.c1; c <= b.c2; c++) {
        final key = (r, c);
        final cell = sheet.cell(r, c);
        if (cell == null) continue;
        before[key] = cell;
        after[key] = null;
      }
    }
    if (after.isEmpty) return;
    final engine = _engine;
    if (engine != null) {
      for (final k in after.keys) {
        engine.forgetCell(wb.activeIndex, k.$1, k.$2);
      }
    }
    _applyCells(wb.activeIndex, after);
    _recordCells('Clear cells', wb.activeIndex, before, after);
    _afterChange();
  }

  void _fill(bool down) {
    final wb = _wb;
    final sheet = _sheet;
    if (wb == null || sheet == null) return;
    final b = _selectionBounds;

    // Fill from the first row/column of the selection into the rest.
    final before = <CellKey, SheetCell?>{};
    final after = <CellKey, SheetCell?>{};

    if (down) {
      if (b.r1 == b.r2) return;
      for (var c = b.c1; c <= b.c2; c++) {
        final source = sheet.read(b.r1, c);
        for (var r = b.r1 + 1; r <= b.r2; r++) {
          final key = (r, c);
          before[key] = sheet.cell(r, c);
          after[key] = _translated(source, dr: r - b.r1);
        }
      }
    } else {
      if (b.c1 == b.c2) return;
      for (var r = b.r1; r <= b.r2; r++) {
        final source = sheet.read(r, b.c1);
        for (var c = b.c1 + 1; c <= b.c2; c++) {
          final key = (r, c);
          before[key] = sheet.cell(r, c);
          after[key] = _translated(source, dc: c - b.c1);
        }
      }
    }

    if (after.isEmpty) return;
    _applyCells(wb.activeIndex, after);
    _recordCells(down ? 'Fill down' : 'Fill right', wb.activeIndex, before, after);
    _afterChange();
  }

  /// Fill copies the value and shifts relative references by the same offset,
  /// the way dragging a fill handle does.
  SheetCell _translated(SheetCell source, {int dr = 0, int dc = 0}) {
    if (!source.isFormula) return source;
    return SheetCell(
      type: CellType.formula,
      formula: FormulaRefShift.shift(
        source.formula ?? '',
        rows: dr,
        columns: dc,
      ),
      style: source.style,
    );
  }

  @override
  void onFillDown() => _fill(true);

  @override
  void onFillRight() => _fill(false);

  // ---------------------------------------------------------------------------
  // structural edits
  // ---------------------------------------------------------------------------

  void _structural(String label, void Function(SheetModel sheet) mutate) {
    final wb = _wb;
    final engine = _engine;
    final sheet = _sheet;
    if (wb == null || engine == null || sheet == null) return;

    final before = sheet.clone();
    mutate(sheet);
    final after = sheet.clone();

    // Offsets moved, so the whole graph and every memo are stale.
    engine.invalidateGraph();
    engine.invalidateAll();
    engine.recalcSheet(wb.activeIndex, null);
    _push(_SheetCommand(label, wb.activeIndex, before, after));

    _bumpAll();
    _layout.value++;
    _afterChange();
  }

  @override
  void onInsertRow() {
    final r = _focus.$1;
    _structural('Insert row', (s) => s.insertRow(r));
  }

  @override
  void onDeleteRow() {
    final r = _focus.$1;
    _structural('Delete row', (s) => s.removeRow(r));
  }

  @override
  void onInsertColumn() {
    final c = _focus.$2;
    _structural('Insert column', (s) => s.insertColumn(c));
  }

  @override
  void onDeleteColumn() {
    final c = _focus.$2;
    _structural('Delete column', (s) => s.removeColumn(c));
  }

  void onResizeColumn(int col, double width) {
    _sheet?.setColumnWidth(col, width);
    _layout.value++;
  }

  void onResizeRow(int row, double height) {
    _sheet?.setRowHeight(row, height);
    _layout.value++;
  }

  @override
  void onAutoSizeColumn() {
    final sheet = _sheet;
    if (sheet == null) return;
    final c = _focus.$2;
    var longest = 3;
    final rows = sheet.rowCount;
    for (var r = 0; r < rows; r++) {
      final cell = sheet.read(r, c);
      if (cell.isBlank) continue;
      final text = cell.display;
      if (text.length > longest) longest = text.length;
    }
    sheet.setColumnWidth(c, niceWidth(longest));
    _layout.value++;
  }

  @override
  void onAutoSizeRow() {
    final sheet = _sheet;
    if (sheet == null) return;
    sheet.setRowHeight(_focus.$1, 30);
    _layout.value++;
  }

  // ---------------------------------------------------------------------------
  // clipboard
  // ---------------------------------------------------------------------------

  @override
  void onCopy() => _clipboard(cut: false);

  @override
  void onCut() => _clipboard(cut: true);

  void _clipboard({required bool cut}) {
    final wb = _wb;
    final sheet = _sheet;
    if (wb == null || sheet == null) return;
    final b = _selectionBounds;

    final cells = <CellKey, SheetCell>{};
    for (var r = b.r1; r <= b.r2; r++) {
      for (var c = b.c1; c <= b.c2; c++) {
        final cell = sheet.cell(r, c);
        if (cell != null) cells[(r, c)] = cell;
      }
    }
    _clip = _Clip(wb.activeIndex, b, cells, cut);
    _systemTsv(sheet, b);

    if (cut) {
      final before = <CellKey, SheetCell?>{};
      final after = <CellKey, SheetCell?>{};
      cells.forEach((key, _) {
        before[key] = sheet.cell(key.$1, key.$2);
        after[key] = null;
      });
      if (after.isNotEmpty) {
        final engine = _engine;
        engine?.invalidateAll();
        _applyCells(wb.activeIndex, after);
        _recordCells('Cut', wb.activeIndex, before, after);
        _afterChange();
      }
    }
  }

  void _systemTsv(SheetModel sheet, _Bounds b) {
    final buf = StringBuffer();
    for (var r = b.r1; r <= b.r2; r++) {
      for (var c = b.c1; c <= b.c2; c++) {
        if (c > b.c1) buf.write('\t');
        buf.write(sheet.read(r, c).display.replaceAll(RegExp(r'[\t\n]'), ' '));
      }
      buf.write('\n');
    }
    unawaited(Clipboard.setData(ClipboardData(text: buf.toString())));
  }

  @override
  void onPaste() {
    final wb = _wb;
    final sheet = _sheet;
    if (wb == null || sheet == null) return;
    final b = _selectionBounds;

    final before = <CellKey, SheetCell?>{};
    final after = <CellKey, SheetCell?>{};

    final clip = _clip;
    if (clip != null) {
      clip.cells.forEach((key, cell) {
        final target = (b.r1 + (key.$1 - clip.bounds.r1), b.c1 + (key.$2 - clip.bounds.c1));
        before[target] = sheet.cell(target.$1, target.$2);
        after[target] = cell;
      });
    } else {
      // No internal clip: fall back to the system clipboard as TSV.
      unawaited(_pasteFromSystem(b));
      return;
    }

    if (after.isEmpty) return;
    _applyCells(wb.activeIndex, after);
    _recordCells('Paste', wb.activeIndex, before, after);
    setState(() {
      _anchor = (b.r1, b.c1);
      _focus = (b.r1 + (after.keys.map((k) => k.$1).reduce((a, c) => a > c ? a : c) - b.r1),
          b.c1 + (after.keys.map((k) => k.$2).reduce((a, c) => a > c ? a : c) - b.c1));
    });
    _syncFormulaBar();
    _afterChange();
  }

  Future<void> _pasteFromSystem(_Bounds b) async {
    final sheet = _sheet;
    if (sheet == null) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;

    final rows = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final before = <CellKey, SheetCell?>{};
    final after = <CellKey, SheetCell?>{};
    for (var i = 0; i < rows.length; i++) {
      if (i > 2000) break;
      final cols = rows[i].split('\t');
      for (var j = 0; j < cols.length && j < 500; j++) {
        final key = (b.r1 + i, b.c1 + j);
        before[key] = sheet.cell(key.$1, key.$2);
        after[key] = parseCellInput(cols[j], style: sheet.read(key.$1, key.$2).style);
      }
    }
    if (after.isEmpty) return;
    _applyCells(_wb!.activeIndex, after);
    _recordCells('Paste', _wb!.activeIndex, before, after);
    _afterChange();
  }

  // ---------------------------------------------------------------------------
  // formatting
  // ---------------------------------------------------------------------------

  void _styleSelection(CellStyleSpec Function(CellStyleSpec current) mutate, String label) {
    final wb = _wb;
    final sheet = _sheet;
    if (wb == null || sheet == null) return;
    final b = _selectionBounds;

    final before = <CellKey, SheetCell?>{};
    final after = <CellKey, SheetCell?>{};
    for (var r = b.r1; r <= b.r2; r++) {
      for (var c = b.c1; c <= b.c2; c++) {
        final key = (r, c);
        final current = sheet.read(r, c);
        final styled = current.withStyle(mutate(current.style));
        if (styled == current) continue;
        before[key] = sheet.cell(r, c);
        after[key] = styled;
      }
    }
    if (after.isEmpty) return;
    _applyCells(wb.activeIndex, after);
    _recordCells(label, wb.activeIndex, before, after);
    _afterChange();
  }

  /// Toggling reads the whole selection so mixed formatting flips to all-on.
  bool _allHave(bool Function(CellStyleSpec s) test) {
    final sheet = _sheet;
    if (sheet == null) return false;
    final b = _selectionBounds;
    for (var r = b.r1; r <= b.r2; r++) {
      for (var c = b.c1; c <= b.c2; c++) {
        if (!test(sheet.read(r, c).style)) return false;
      }
    }
    return true;
  }

  @override
  void onToggleBold() {
    final target = !_allHave((s) => s.bold);
    _styleSelection((s) => s.copyWith(bold: target), target ? 'Bold' : 'Remove bold');
  }

  @override
  void onToggleItalic() {
    final target = !_allHave((s) => s.italic);
    _styleSelection((s) => s.copyWith(italic: target), target ? 'Italic' : 'Remove italic');
  }

  @override
  void onToggleUnderline() {
    final target = !_allHave((s) => s.underline);
    _styleSelection((s) => s.copyWith(underline: target), target ? 'Underline' : 'Remove underline');
  }

  @override
  void onAlign(SheetAlign align) => _styleSelection((s) => s.copyWith(align: align), 'Align');

  @override
  void onNumberFormat(SheetNumberFormat format) =>
      _styleSelection((s) => s.copyWith(numberFormat: format), 'Number format');

  @override
  void onTextColor(int? argb) => _styleSelection(
        (s) => argb == null ? s.copyWith(clearTextColor: true) : s.copyWith(textColor: argb),
        'Text colour',
      );

  @override
  void onFillColor(int? argb) => _styleSelection(
        (s) => argb == null ? s.copyWith(clearFillColor: true) : s.copyWith(fillColor: argb),
        'Fill colour',
      );

  // ---------------------------------------------------------------------------
  // sheets
  // ---------------------------------------------------------------------------

  void _switchSheet(int index) {
    final wb = _wb;
    if (wb == null) return;
    setState(() {
      wb.selectSheet(index);
      _anchor = (0, 0);
      _focus = (0, 0);
      _editing = null;
    });
    _bumpAll();
    _layout.value++;
    _syncFormulaBar();
  }

  void _addSheet() {
    final wb = _wb;
    final engine = _engine;
    if (wb == null || engine == null) return;
    wb.addSheet();
    _bumpAll();
    _layout.value++;
    setState(() {
      _anchor = (0, 0);
      _focus = (0, 0);
    });
    _syncFormulaBar();
    _afterChange();
  }

  Future<void> _renameSheet(int index) async {
    final wb = _wb;
    if (wb == null || !mounted) return;
    final name = await promptForSheetName(context, wb.sheets[index].name);
    if (name == null) return;
    wb.renameSheet(index, name);
    // References to the old name are left alone; rewriting them safely is a
    // larger job than the rename dialog can promise.
    _engine?.invalidateGraph();
    _engine?.invalidateAll();
    _afterChange();
  }

  void _deleteSheet(int index) {
    final wb = _wb;
    if (wb == null) return;
    if (!wb.removeSheet(index)) {
      _say('A workbook needs at least one sheet.');
      return;
    }
    _engine?.invalidateGraph();
    _engine?.invalidateAll();
    _bumpAll();
    _layout.value++;
    setState(() {
      _anchor = (0, 0);
      _focus = (0, 0);
    });
    _syncFormulaBar();
    _afterChange();
  }

  // ---------------------------------------------------------------------------
  // file I/O
  // ---------------------------------------------------------------------------

  @override
  Future<void> onNewWorkbook() async {
    final wb = Workbook();
    _install(wb, adopt: false);
    _afterChange();
  }

  @override
  Future<void> onOpenFile() async {
    final file = await StudioProductModule.openFile(context, sheetsAcceptedExtensions);
    if (file == null) return;

    setState(() => _busy = true);
    await Future<void>.delayed(Duration.zero);

    final wb = Workbook();
    final engine = FormulaEngine(wb);
    try {
      if (file.extension == 'csv') {
        CsvCodec.load(file.bytes, wb, sheetName: _sheetNameFrom(file.name));
      } else {
        XlsxCodec.load(file.bytes, wb);
      }
      engine.recalcSheet(0, null);
      _install(wb, engine: engine);
      _session.adoptWorkbook(file, wb);
      _status = 'Opened ${file.name}';
      if (mounted) setState(() {});
    } on XlsxException catch (e) {
      _say(e.message);
    } catch (e) {
      _say('That file could not be opened as a spreadsheet.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _sheetNameFrom(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    final clean = Workbook.sanitizeSheetName(base);
    return clean.isEmpty ? 'Sheet1' : clean;
  }

  void _install(Workbook wb, {FormulaEngine? engine, bool adopt = false}) {
    setState(() {
      _wb = wb;
      _engine = engine ?? FormulaEngine(wb);
      _anchor = (0, 0);
      _focus = (0, 0);
      _editing = null;
      _undo.clear();
      _redo.clear();
      _clip = null;
      _status = '';
    });
    if (!adopt) _session.newWorkbook(wb);
    _bumpAll();
    _layout.value++;
    _syncFormulaBar();
  }

  @override
  Future<void> onSave() async {
    final wb = _wb;
    if (wb == null) return;
    final name = _session.fileName ?? 'Untitled.xlsx';
    try {
      final bytes = await _session.serialize();
      if (bytes.isEmpty) {
        _say('There is nothing to save yet.');
        return;
      }
      final file = await StudioExporter.writeToDocuments(bytes, name);
      _session.markSaved(bytes, name: name);
      _status = 'Saved ${file.uri.pathSegments.last}';
      if (mounted) setState(() {});
    } catch (e) {
      _say('The workbook could not be saved.');
    }
  }

  @override
  Future<void> onSaveACopy() async {
    final base = _session.fileName ?? 'Untitled.xlsx';
    final stem = base.contains('.') ? base.substring(0, base.lastIndexOf('.')) : base;
    try {
      final bytes = await _session.serialize();
      if (bytes.isEmpty) {
        _say('There is nothing to save yet.');
        return;
      }
      final file = await StudioExporter.writeToDocuments(bytes, '$stem-copy.xlsx');
      _status = 'Saved ${file.uri.pathSegments.last}';
      await StudioExporter.share(file);
      if (mounted) setState(() {});
    } catch (e) {
      _say('A copy could not be written.');
    }
  }

  @override
  Future<void> onExportCsv() async {
    final sheet = _sheet;
    final base = _session.fileName ?? 'Untitled.xlsx';
    final stem = base.contains('.') ? base.substring(0, base.lastIndexOf('.')) : base;
    if (sheet == null) return;
    try {
      final text = CsvCodec.encode(sheet);
      final bytes = Uint8List.fromList(text.codeUnits);
      final file = await StudioExporter.writeToDocuments(bytes, '$stem-${Workbook.sanitizeSheetName(sheet.name)}.csv');
      _status = 'Exported ${file.uri.pathSegments.last}';
      if (mounted) setState(() {});
    } catch (e) {
      _say('The sheet could not be exported as CSV.');
    }
  }

  @override
  Future<void> onShare() async {
    try {
      final bytes = await _session.serialize();
      if (bytes.isEmpty) {
        _say('There is nothing to share yet.');
        return;
      }
      final name = _session.fileName ?? 'Untitled.xlsx';
      final file = await StudioExporter.writeToDocuments(bytes, name);
      await StudioExporter.share(file, subject: _session.title);
    } catch (e) {
      _say('Sharing is not available right now.');
    }
  }

  @override
  Future<void> onOpenIn() async {
    try {
      final bytes = await _session.serialize();
      if (bytes.isEmpty) {
        _say('There is nothing to open yet.');
        return;
      }
      final name = _session.fileName ?? 'Untitled.xlsx';
      final file = await StudioExporter.writeToDocuments(bytes, name);
      final ok = await StudioExporter.openInViewer(file);
      if (!ok) _say('No app on this device can open a spreadsheet.');
    } catch (e) {
      _say('The file could not be opened.');
    }
  }

  // ---------------------------------------------------------------------------
  // keyboard
  // ---------------------------------------------------------------------------

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final engine = _engine;
    if (engine == null) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (ctrl) {
      if (key == LogicalKeyboardKey.keyZ) {
        shift ? onRedo() : onUndo();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyY) {
        onRedo();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyC) {
        onCopy();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyX) {
        onCut();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV) {
        onPaste();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyA) {
        _selectAll();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyB) {
        onToggleBold();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyI) {
        onToggleItalic();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyU) {
        onToggleUnderline();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyS) {
        onSave();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    switch (key) {
      case LogicalKeyboardKey.arrowUp:
        _move(-1, 0, extend: shift);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        _move(1, 0, extend: shift);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        _move(0, -1, extend: shift);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        _move(0, 1, extend: shift);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.tab:
        _move(0, shift ? -1 : 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.numpadEnter:
        _startEdit();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.f2:
        _startEdit();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.delete:
      case LogicalKeyboardKey.backspace:
        onClearSelection();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.home:
        setState(() {
          _focus = (_focus.$1, 0);
          _anchor = _focus;
        });
        _syncFormulaBar();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageDown:
        _move(20, 0, extend: shift);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageUp:
        _move(-20, 0, extend: shift);
        return KeyEventResult.handled;
    }

    // Any printable character starts an edit seeded with that character,
    // which is how a spreadsheet replaces a cell as you type.
    final ch = event.character;
    if (ch != null && ch.isNotEmpty && ch.runes.length == 1) {
      _startEdit(initial: ch, replace: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------------
  // commands
  //
  // Reconstructed after the tail of this file was trimmed by mistake. The undo
  // history, the clipboard and the selection bounds all live here because they
  // are library-private and reach straight into this State's fields.
  // ---------------------------------------------------------------------------
}

/// The formula bar: the cell's address, and the raw text behind it.
///
/// Shows the formula rather than the computed result while a cell is being
/// edited, which is the only place the source of a formula is visible.
class _FormulaBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String cellLabel;
  final String selectionLabel;
  final bool editing;
  final VoidCallback onSubmit;
  final VoidCallback? onCancel;

  const _FormulaBar({
    required this.controller,
    required this.focusNode,
    required this.cellLabel,
    required this.selectionLabel,
    required this.editing,
    required this.onSubmit,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VSpace.sm, vertical: VSpace.xs),
      child: Row(
        children: [
          // Address box, the way a spreadsheet labels the current cell.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: VSpace.sm, vertical: 6),
            decoration: BoxDecoration(
              color: VColors.fillRecessed,
              borderRadius: BorderRadius.circular(VRadius.sm),
              border: Border.all(color: VColors.borderLight, width: 0.5),
            ),
            child: Text(cellLabel, style: VType.caption()),
          ),
          const SizedBox(width: VSpace.xs),
          Text('fx', style: VType.caption()),
          const SizedBox(width: VSpace.xs),
          Expanded(
            // A TextField asserts on a missing Material ancestor. The Studio
            // chrome is glass, not Material, so supply a transparent one here
            // rather than pulling a Scaffold into the middle of the surface.
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                onSubmitted: (_) => onSubmit(),
                style: VType.callout(color: VColors.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: selectionLabel,
                  hintStyle: VType.callout(color: VColors.textTertiary),
                ),
              ),
            ),
          ),
          if (onCancel != null)
            VCircleButton(
              icon: Icons.close_rounded,
              tooltip: 'Cancel edit',
              onTap: onCancel!,
            ),
        ],
      ),
    );
  }
}

/// Where the cursor goes after a cell is committed. Enter moves down and Tab
/// moves right, which is what a spreadsheet does.
enum _EditMove { down, up, right, none }

/// A rectangular span of the sheet, inclusive on both corners.
class _Bounds {
  final int r1;
  final int c1;
  final int r2;
  final int c2;

  const _Bounds(this.r1, this.c1, this.r2, this.c2);
}

/// One reversible step in the undo history.
///
/// `apply` writes either the "after" state or undoes back to "before".
abstract class _Command {
  void apply(SheetsControllerState owner, {required bool reverse});
}

/// A cell-level edit. Null in `before` means the cell was empty before the
/// edit, so undoing has to clear it rather than restore it.
class _CellsCommand extends _Command {
  final String label;
  final int sheetIndex;
  final Map<CellKey, SheetCell?> before;
  final Map<CellKey, SheetCell?> after;

  _CellsCommand(this.label, this.sheetIndex, this.before, this.after);

  @override
  void apply(SheetsControllerState owner, {required bool reverse}) =>
      owner.applyCellsForCommand(sheetIndex, reverse ? before : after);
}

/// A structural sheet edit. Inserting or removing rows and columns moves every
/// offset, so it is undone as a whole snapshot rather than cell by cell.
class _SheetCommand extends _Command {
  final String label;
  final int sheetIndex;
  final SheetModel before;
  final SheetModel after;

  _SheetCommand(this.label, this.sheetIndex, this.before, this.after);

  @override
  void apply(SheetsControllerState owner, {required bool reverse}) =>
      owner.applySheetSnapshotForCommand(sheetIndex, reverse ? before : after);
}

/// The in-app clipboard. Keeps the source bounds so a paste can be anchored
/// to the current selection's top-left, and whether it was a cut, so the
/// source can be cleared.
class _Clip {
  final int sheetIndex;
  final _Bounds bounds;
  final Map<CellKey, SheetCell> cells;
  final bool cut;

  _Clip(this.sheetIndex, this.bounds, this.cells, this.cut);
}