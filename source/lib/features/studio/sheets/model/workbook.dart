import 'dart:math' as math;

import 'cell.dart';

/// One worksheet. Cells are stored sparsely — a 100k-row sheet with three
/// values in it costs three entries, which is what keeps scrolling cheap.
class SheetModel {
  String name;

  /// row -> col -> cell
  final Map<int, Map<int, SheetCell>> _cells = {};

  final Map<int, double> _rowHeights = {};
  final Map<int, double> _colWidths = {};

  SheetModel(this.name);

  /// Never hand out the inner map; callers rebuild on structural edits.
  Iterable<int> get usedRows => _cells.keys;

  bool hasCell(int row, int col) => _cells[row]?[col] != null;

  SheetCell? cell(int row, int col) => _cells[row]?[col];

  /// Blank cells read as [SheetCell.blank] so the grid needs no null checks.
  SheetCell read(int row, int col) => _cells[row]?[col] ?? SheetCell.blank;

  void write(int row, int col, SheetCell? cell) {
    final r = clampRow(row);
    final c = clampCol(col);
    if (cell == null || cell.isBlank) {
      _cells[r]?.remove(c);
      if (_cells[r]?.isEmpty ?? false) _cells.remove(r);
      return;
    }
    (_cells[r] ??= {})[c] = cell;
  }

  int get rowCount {
    if (_cells.isEmpty) return 0;
    return _cells.keys.reduce(math.max) + 1;
  }

  int get columnCount {
    if (_cells.isEmpty) return 0;
    var m = 0;
    for (final cols in _cells.values) {
      if (cols.isEmpty) continue;
      m = math.max(m, cols.keys.reduce(math.max));
    }
    return m + 1;
  }

  double rowHeight(int row) => _rowHeights[row] ?? 30;

  double columnWidth(int col) => _colWidths[col] ?? 104;

  void setRowHeight(int row, double h) {
    _rowHeights[row] = h.clamp(18.0, 240.0);
  }

  void setColumnWidth(int col, double w) {
    _colWidths[col] = w.clamp(40.0, 480.0);
  }

  /// Every stored cell, for export and for graph rebuilds.
  Map<CellKey, SheetCell> snapshot() {
    final out = <CellKey, SheetCell>{};
    _cells.forEach((r, cols) {
      cols.forEach((c, cell) => out[(r, c)] = cell);
    });
    return out;
  }

  void clearAll() {
    _cells.clear();
    _rowHeights.clear();
    _colWidths.clear();
  }

  /// Deep copy, used to snapshot a sheet before a structural edit so undo can
  /// put it back exactly.
  SheetModel clone() {
    final copy = SheetModel(name);
    _cells.forEach((r, cols) {
      copy._cells[r] = Map<int, SheetCell>.from(cols);
    });
    copy._rowHeights.addAll(_rowHeights);
    copy._colWidths.addAll(_colWidths);
    return copy;
  }

  /// Shift cells down from [atRow], renumbering anything that sits below.
  void insertRow(int atRow) {
    final max = rowCount;
    final moved = <int, Map<int, SheetCell>>{};
    for (var r = atRow; r < max; r++) {
      final cols = _cells.remove(r);
      if (cols != null) moved[r + 1] = cols;
    }
    moved.forEach((r, cols) => _cells[r] = cols);

    final heights = <int, double>{};
    _rowHeights.forEach((r, h) {
      if (r >= atRow) {
        heights[r + 1] = h;
      } else {
        heights[r] = h;
      }
    });
    _rowHeights
      ..clear()
      ..addAll(heights);
  }

  void removeRow(int atRow) {
    final max = rowCount;
    _cells.remove(atRow);
    for (var r = atRow + 1; r <= max; r++) {
      final cols = _cells.remove(r);
      if (cols != null) _cells[r - 1] = cols;
    }
    final heights = <int, double>{};
    _rowHeights.forEach((r, h) {
      if (r == atRow) return;
      if (r > atRow) {
        heights[r - 1] = h;
      } else {
        heights[r] = h;
      }
    });
    _rowHeights
      ..clear()
      ..addAll(heights);
  }

  void insertColumn(int atCol) {
    final byRow = <int, Map<int, SheetCell>>{};
    _cells.forEach((r, cols) {
      cols.forEach((c, cell) {
        if (c >= atCol) {
          (byRow[r] ??= {})[c + 1] = cell;
        } else {
          (byRow[r] ??= {})[c] = cell;
        }
      });
    });
    _cells
      ..clear()
      ..addAll(byRow);

    final widths = <int, double>{};
    _colWidths.forEach((c, w) {
      widths[c >= atCol ? c + 1 : c] = w;
    });
    _colWidths
      ..clear()
      ..addAll(widths);
  }

  void removeColumn(int atCol) {
    final byRow = <int, Map<int, SheetCell>>{};
    _cells.forEach((r, cols) {
      cols.forEach((c, cell) {
        if (c == atCol) return;
        (byRow[r] ??= {})[c > atCol ? c - 1 : c] = cell;
      });
    });
    _cells
      ..clear()
      ..addAll(byRow);

    final widths = <int, double>{};
    _colWidths.forEach((c, w) {
      if (c == atCol) return;
      widths[c > atCol ? c - 1 : c] = w;
    });
    _colWidths
      ..clear()
      ..addAll(widths);
  }
}

class Workbook {
  final List<SheetModel> _sheets = [];
  int _active = 0;

  Workbook() {
    _sheets.add(SheetModel('Sheet1'));
  }

  List<SheetModel> get sheets => List.unmodifiable(_sheets);

  int get activeIndex => _active;

  SheetModel get active => _sheets[_active];

  int get length => _sheets.length;

  int indexOfName(String name) => _sheets.indexWhere((s) => s.name == name);

  /// Cross-sheet reference resolution. Returns null when the sheet is gone.
  SheetModel? sheetNamed(String? name) {
    if (name == null || name.isEmpty) return active;
    final i = indexOfName(name);
    return i < 0 ? null : _sheets[i];
  }

  void selectSheet(int i) {
    if (i < 0 || i >= _sheets.length) return;
    _active = i;
  }

  SheetModel addSheet([String? name]) {
    final n = _uniqueName(name ?? 'Sheet${_sheets.length + 1}');
    final s = SheetModel(n);
    _sheets.add(s);
    _active = _sheets.length - 1;
    return s;
  }

  void renameSheet(int index, String name) {
    if (index < 0 || index >= _sheets.length) return;
    final clean = sanitizeSheetName(name);
    if (clean.isEmpty) return;
    _sheets[index].name = _uniqueName(clean, ignore: index);
  }

  /// The last sheet cannot be removed — a workbook with no sheets cannot save.
  bool removeSheet(int index) {
    if (index < 0 || index >= _sheets.length || _sheets.length <= 1) return false;
    _sheets.removeAt(index);
    if (_active >= _sheets.length) _active = _sheets.length - 1;
    return true;
  }

  void adoptSheet(int index, SheetModel model) {
    if (index < 0 || index >= _sheets.length) return;
    _sheets[index] = model;
  }

  void addSheetAt(int index, SheetModel model) {
    final i = index.clamp(0, _sheets.length);
    _sheets.insert(i, model);
    _active = i;
  }

  String _uniqueName(String base, {int? ignore}) {
    var name = base;
    var n = 2;
    bool clash(int i) => i != ignore && _sheets[i].name.toLowerCase() == name.toLowerCase();
    while (_sheets.asMap().keys.any(clash)) {
      name = '$base $n';
      n++;
    }
    return name;
  }

  /// Excel forbids `: \ / ? * [ ]` in a sheet name and caps it at 31 chars.
  static String sanitizeSheetName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
    return cleaned.length <= 31 ? cleaned : cleaned.substring(0, 31).trim();
  }
}