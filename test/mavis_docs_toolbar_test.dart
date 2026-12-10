import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mavis/core/theme/mavis_theme.dart';
import 'package:mavis/features/docs/docs_app.dart';

/// The Docs toolbar must be painted from Mavis tokens.
///
/// Regression: flutter_quill's `config.iconTheme` never reached the regular
/// buttons, so every toolbar icon fell back to the theme's flat accent blue.
void main() {
  testWidgets('Docs toolbar icons take Mavis tokens, never a flat accent', (tester) async {
    final controller = QuillController.basic();
    addTearDown(controller.dispose);

    late MavisTokens tokens;
    await tester.pumpWidget(
      MaterialApp(
        theme: MavisTheme.dark(),
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[FlutterQuillLocalizations.delegate],
        home: Scaffold(
          body: Builder(
            builder: (context) {
              tokens = context.mavis;
              return QuillSimpleToolbar(
                controller: controller,
                config: mavisDocsToolbarConfig(tokens),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final buttons = tester.widgetList<IconButton>(find.byType(IconButton)).toList();
    expect(buttons, isNotEmpty, reason: 'the toolbar should render buttons');

    final report = <String>[];
    for (final button in buttons) {
      report.add('enabled=${button.onPressed != null} explicit=${button.color}');
    }
    for (final element in find.byType(Icon).evaluate()) {
      final icon = element.widget as Icon;
      report.add('icon ${icon.icon} effective=${icon.color ?? IconTheme.of(element).color}');
    }
    // ignore: avoid_print
    print('TOOLBAR tokens: textSecondary=${tokens.textSecondary} accent=${tokens.accent}');
    // ignore: avoid_print
    print(report.join('\n'));

    for (final button in buttons) {
      if (button.onPressed == null) continue; // Material's own disabled colour
      expect(
        button.color,
        anyOf(tokens.textSecondary, tokens.accent),
        reason: 'an enabled toolbar button must carry a Mavis token colour',
      );
    }

    final bold = find.byIcon(Icons.format_bold);
    expect(bold, findsOneWidget, reason: 'the bold button should be present');
    final boldElement = tester.element(bold);
    final boldIcon = boldElement.widget as Icon;
    expect(
      boldIcon.color ?? IconTheme.of(boldElement).color,
      tokens.textSecondary,
      reason: 'an inactive format button must rest in the text colour, not an accent',
    );
  });
}
