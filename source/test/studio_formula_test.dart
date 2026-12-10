// Formula-engine verification for the Studio Sheets module.
//
// Drives the real Workbook + FormulaEngine the app uses, with the same seeded
// recalc that SheetsController performs on every commit.
//
// Run: flutter test test/studio_formula_test.dart
import 'package:collider_flutter/features/studio/sheets/formula/engine.dart';
import 'package:collider_flutter/features/studio/sheets/formula/value.dart';
import 'package:collider_flutter/features/studio/sheets/model/cell.dart';
import 'package:collider_flutter/features/studio/sheets/model/workbook.dart';
import 'package:flutter_test/flutter_test.dart';

/// Write [formula] into A[row] and return its computed value.
///
/// Seeds the recalc with the edited cell exactly like SheetsController does.
/// Passing `null` instead reuses the engine's cached evaluation order, which
/// silently returns stale results and makes every assertion look wrong.
Object? calc(String formula, int row) {
  final wb = Workbook();
  final engine = FormulaEngine(wb);
  wb.active.write(row, 0, parseCellInput(formula));
  engine.recalcSheet(0, {(0, row, 0)});
  return _unwrap(wb.active.read(row, 0).cached);
}

Object? _unwrap(Val? v) {
  if (v == null) return null;
  if (v.isError) return v.err;
  if (v.kind == ValKind.number) return v.asNumber;
  if (v.kind == ValKind.boolean) return v.asBool;
  return v.asText;
}

void main() {
  group('arithmetic', () {
    test('precedence, parens, power, unary minus, division', () {
      expect(calc('=1+2', 1), 3);
      expect(calc('=1+2*3', 2), 7);
      expect(calc('=(1+2)*3', 3), 9);
      expect(calc('=2^10', 4), 1024);
      expect(calc('=-5+2', 5), -3);
      expect(calc('=10/4', 6), 2.5);
      expect(calc('=7-2-1', 7), 4);
    });

    test('divide by zero is #DIV/0!', () => expect(calc('=1/0', 8), '#DIV/0!'));
    test('unknown function is #NAME?', () => expect(calc('=NOSUCHFN(1)', 9), '#NAME?'));
  });

  group('comparison and logic', () {
    test('comparisons', () {
      expect(calc('=3>2', 10), true);
      expect(calc('=3=2', 11), false);
    });

    test('AND / OR / NOT / IF / IFERROR', () {
      expect(calc('=AND(TRUE,FALSE)', 12), false);
      expect(calc('=OR(TRUE,FALSE)', 13), true);
      expect(calc('=NOT(TRUE)', 14), false);
      expect(calc('=IF(1>0,"y","n")', 15), 'y');
      expect(calc('=IF(1<0,"y","n")', 16), 'n');
      expect(calc('=IFERROR(1/0,"safe")', 17), 'safe');
    });
  });

  group('ranges and aggregates', () {
    late Workbook wb;
    late FormulaEngine engine;

    setUp(() {
      wb = Workbook();
      engine = FormulaEngine(wb);
      for (var i = 0; i < 5; i++) {
        wb.active.write(i, 0, parseCellInput('${(i + 1) * 10}'));
      }
    });

    Object? at(String formula, int row) {
      wb.active.write(row, 0, parseCellInput(formula));
      engine.recalcSheet(0, {(0, row, 0)});
      return _unwrap(wb.active.read(row, 0).cached);
    }

    test('SUM / AVERAGE / MIN / MAX / COUNT over A1:A5', () {
      expect(at('=SUM(A1:A5)', 20), 150);
      expect(at('=AVERAGE(A1:A5)', 21), 30);
      expect(at('=MIN(A1:A5)', 22), 10);
      expect(at('=MAX(A1:A5)', 23), 50);
      expect(at('=COUNT(A1:A5)', 24), 5);
      expect(at('=SUM(A1)', 25), 10);
      expect(at('=SUM(A1,A3,A5)', 26), 90);
    });

    test('direct references', () {
      expect(at('=A1', 27), 10);
      expect(at('=A1+A5', 28), 60);
    });

    test('conditional aggregates', () {
      wb.active.write(0, 4, parseCellInput('5'));
      wb.active.write(1, 4, parseCellInput('1'));
      wb.active.write(2, 4, parseCellInput('9'));
      expect(at('=SUMIF(E1:E3,">3")', 29), 14);
      expect(at('=COUNTIF(E1:E3,">3")', 30), 2);
      expect(at('=AVERAGEIF(E1:E3,">3")', 31), 7);
    });

    test('lookup functions, including INDEX down a single column', () {
      wb.active.write(0, 1, parseCellInput('1'));
      wb.active.write(1, 1, parseCellInput('2'));
      wb.active.write(0, 2, parseCellInput('one'));
      wb.active.write(1, 2, parseCellInput('two'));

      expect(at('=VLOOKUP(2,B1:C2,2,FALSE)', 32), 'two');
      expect(at('=VLOOKUP(9,B1:C2,2,FALSE)', 33), '#N/A');
      expect(at('=MATCH(2,B1:B2,0)', 34), 2);
      // INDEX over a one-COLUMN range must index down the column.
      expect(at('=INDEX(C1:C2,1)', 35), 'one');
      expect(at('=INDEX(C1:C2,2)', 36), 'two');
    });
  });

  group('maths', () {
    test('rounding, powers and roots', () {
      expect(calc('=ABS(-7)', 40), 7);
      expect(calc('=ROUND(2.567,2)', 41), 2.57);
      expect(calc('=ROUNDUP(2.1,0)', 42), 3);
      expect(calc('=ROUNDDOWN(-2.1,0)', 43), -2);
      expect(calc('=FLOOR(2.9)', 44), 2);
      expect(calc('=CEILING(2.1)', 45), 3);
      expect(calc('=SQRT(16)', 46), 4);
      expect(calc('=POWER(3,3)', 47), 27);
      expect(calc('=MOD(7,3)', 48), 1);
      expect(calc('=INT(2.9)', 49), 2);
    });
  });

  group('text', () {
    test('slicing, casing, trimming, joining', () {
      expect(calc('=LEN("abcd")', 50), 4);
      expect(calc('=LEFT("abcdef",3)', 51), 'abc');
      expect(calc('=RIGHT("abcdef",2)', 52), 'ef');
      expect(calc('=MID("abcdef",2,3)', 53), 'bcd');
      expect(calc('=UPPER("ab")', 54), 'AB');
      expect(calc('=LOWER("AB")', 55), 'ab');
      expect(calc('=PROPER("hello world")', 56), 'Hello World');
      expect(calc('=TRIM("  a  b  ")', 57), 'a b');
      expect(calc('=CONCAT("a","b")', 58), 'ab');
      expect(calc('="x"&"y"', 59), 'xy');
      expect(calc('=TEXTJOIN("-",TRUE,"a","b")', 60), 'a-b');
    });
  });

  group('dependency graph', () {
    late Workbook wb;
    late FormulaEngine engine;

    setUp(() {
      wb = Workbook();
      engine = FormulaEngine(wb);
      for (var i = 0; i < 5; i++) {
        wb.active.write(i, 0, parseCellInput('${(i + 1) * 10}'));
      }
    });

    // The chain lives in column G so it does not overwrite the A1:A5 inputs.
    Object? atG(String formula, int row) {
      wb.active.write(row, 6, parseCellInput(formula));
      engine.recalcSheet(0, {(0, row, 6)});
      return _unwrap(wb.active.read(row, 6).cached);
    }

    test('chained formulas resolve transitively', () {
      atG('=SUM(A1:A5)', 0); // G1 = 150
      atG('=G1/COUNT(A1:A5)', 1); // G2 = 30
      expect(atG('=G2*2', 2), 60); // G3 = 60
    });

    test('editing an input recalculates its dependents', () {
      atG('=SUM(A1:A5)', 0);
      atG('=G1/COUNT(A1:A5)', 1);
      atG('=G2*2', 2);

      wb.active.write(0, 0, parseCellInput('20')); // A1: 10 -> 20
      engine.recalcSheet(0, {(0, 0, 0)});

      expect(_unwrap(wb.active.read(2, 6).cached), 64); // SUM=160, /5=32, *2=64
    });

    test('rewriting a formula changes its result', () {
      // Regression: the AST cache used to be keyed by cell alone, so a
      // rewritten formula kept returning the previous formula's value.
      atG('=A1', 3); // 10
      expect(atG('=A1*10', 3), 100);
    });

    test('a rewritten formula stops reading the cell it no longer uses', () {
      atG('=A1+1', 4);
      atG('=A5+1', 4);

      wb.active.write(0, 0, parseCellInput('999')); // change A1
      engine.recalcSheet(0, {(0, 0, 0)});

      expect(_unwrap(wb.active.read(4, 6).cached), 51); // A5+1 = 50+1
    });

    test('a circular reference reports an error instead of hanging', () {
      // G1 reads G2 and G2 reads G1 — both in the same column this time.
      atG('=G2', 0);
      atG('=G1', 1);
      final v = wb.active.read(0, 6).cached;
      expect(v, isNotNull);
      expect(v!.isError, isTrue);
    });
  });
}