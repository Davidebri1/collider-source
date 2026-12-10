// Regression guard for the Sheets grid.
//
// The grid used to throw "RangeError (index): index should be less than 27: 27"
// the first time it painted at the far edge of the viewport, because the
// visible-range search returned the end sentinel of the offset table and every
// caller then read one past it. Unit tests that drove the model directly never
// built this widget, so nothing caught it.
//
// Run: flutter test test/studio_grid_render_test.dart
import 'package:collider_flutter/features/studio/sheets/sheets_module.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the grid paints without throwing when scrolled to the far edge',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SheetsModuleSurface(),
        ),
      ),
    );

    // Create a sheet through the module's own controller, which is what the
    // "New spreadsheet" button does.
    await tester.tap(find.text('New spreadsheet'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'creating a spreadsheet must not throw');

    // The grid is now on screen. Scroll it hard to the far corner, which is the
    // path that produced the RangeError.
    // Scroll the grid body hard to the far corner, which is the path that
    // produced the RangeError. It is a pair of SingleChildScrollViews
    // (vertical outer, horizontal inner), so drag the vertical one.
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(-4000, -4000),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'scrolling to the far edge must not throw');
  });
}

/// Mounts the real module surface without the Studio chrome around it.
class SheetsModuleSurface extends StatelessWidget {
  const SheetsModuleSurface({super.key});

  @override
  Widget build(BuildContext context) => SheetsModule().buildSurface(context);
}