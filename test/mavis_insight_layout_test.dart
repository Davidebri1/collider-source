import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mavis/core/theme/mavis_controls.dart';
import 'package:mavis/core/theme/mavis_markdown.dart';
import 'package:mavis/core/theme/mavis_theme.dart';

const String _markdown = '''
## Where things stand

- **2** entries kept, **2** in the last seven days
- **1** memories you can lean on
- **0** open suggestions from the agent

### Threads

- #start — 1
''';

/// The Smart Gen insight panel must be one full-width sheet of glass.
///
/// Regression: MavisGlassPanel's Stack used the default StackFit.loose, so the
/// glass body shrink-wrapped to its child's text while the clip and the black
/// drop shadow still spanned the panel — the insight tab showed the markdown in
/// a narrow card with a black band beside it.
void main() {
  testWidgets('the insight panel fills the window body', (tester) async {
    late MavisTokens tokens;

    await tester.pumpWidget(
      MaterialApp(
        theme: MavisTheme.dark(),
        home: Scaffold(
          backgroundColor: const Color(0xFF121216),
          body: Center(
            child: SizedBox(
              width: 700,
              height: 420,
              child: Builder(
                builder: (context) {
                  tokens = context.mavis;
                  return SingleChildScrollView(
                    child: MavisGlassPanel(
                      radius: tokens.radiusMd,
                      tint: tokens.glass,
                      padding: EdgeInsets.all(tokens.spaceMd),
                      child: const MavisMarkdown(_markdown),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    final panel = tester.getSize(find.byType(MavisGlassPanel));
    final markdown = tester.getSize(find.byType(MavisMarkdown));

    expect(panel.width, 700, reason: 'the panel must fill the window body');
    // The panel carries a 0.5px hairline rim on each side.
    expect(
      markdown.width,
      closeTo(panel.width - 2 * tokens.spaceMd, 1.5),
      reason: 'the glass body must fill the panel, not shrink-wrap to its text',
    );
  });
}
