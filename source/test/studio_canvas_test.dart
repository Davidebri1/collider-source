// The Canvas module: the drop-in HTML page, the module's place in the Studio
// and the session that keeps the drawing.
//
// Run: flutter test test/studio_canvas_test.dart
import 'dart:convert';

import 'package:collider_flutter/features/studio/canvas/canvas_controller.dart';
import 'package:collider_flutter/features/studio/canvas/canvas_module.dart';
import 'package:collider_flutter/features/studio/canvas/canvas_session.dart';
import 'package:collider_flutter/features/studio/shared/studio_intake.dart';
import 'package:collider_flutter/features/studio/shared/studio_session.dart';
import 'package:collider_flutter/features/studio/studio_module.dart';
import 'package:collider_flutter/features/studio/studio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the canvas page asset', () {
    test('is in the bundle, self-contained, and speaks the host API', () async {
      final html = await rootBundle.loadString('assets/html/canvas.html');

      // Self-contained: the page runs inside a webview that has no base URL,
      // so the drawing engine cannot be fetched at runtime.
      expect(html.contains('fabric.Canvas'), isTrue);
      expect(html.contains('src="http'), isFalse);
      expect(html.contains("src='http"), isFalse);

      // The API the Flutter side calls.
      expect(html.contains('window.ColliderCanvas'), isTrue);
      for (final fn in [
        'load',
        'dump',
        'exportPng',
        'exportSvg',
        'clear',
        'undo',
        'redo',
        'tool',
        'color',
        'width',
        'zoomBy',
        'resetZoom',
        'addImage',
        'addShape',
        'loadSvg',
      ]) {
        expect(html.contains("'$fn'"), isTrue, reason: '$fn is missing');
      }

      // One channel, in both directions.
      expect(html.contains('collider-canvas'), isTrue);
    });
  });

  group('the module', () {
    test('is registered with the Studio selector', () {
      expect(StudioModule.values, contains(StudioModule.canvas));
      expect(StudioModule.canvas.id, 'canvas');
      expect(StudioModule.canvas.label, 'Canvas');
      expect(StudioModule.canvas.tagline, isNotEmpty);
      expect(CanvasModule().module, StudioModule.canvas);
      expect(CanvasModule().acceptedExtensions, canvasAcceptedExtensions);
    });

    test('takes drawings, images and vector files', () {
      expect(canvasAcceptedExtensions, contains('json'));
      expect(canvasAcceptedExtensions, contains('png'));
      expect(canvasAcceptedExtensions, contains('svg'));
    });

    testWidgets('builds a surface', (tester) async {
      late Widget surface;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(builder: (ctx) {
            surface = CanvasModule().buildSurface(ctx);
            return const SizedBox.shrink();
          }),
        ),
      );
      expect(surface, isA<CanvasController>());
    });
  });

  group('the session', () {
    test('starts blank and reports nothing to save', () async {
      final s = CanvasSession();
      s.startBlank();
      expect(s.document, isNull);
      expect(s.kind, SessionKind.empty);
      expect(await s.serialize(), isEmpty);
    });

    test('keeps the document the page sends', () async {
      final s = CanvasSession();
      s.startBlank();
      s.update('{"version":"5.3.0","objects":[]}');
      expect(s.document, contains('objects'));
      expect(s.kind, SessionKind.dirty);
      expect(utf8.decode(await s.serialize()), contains('objects'));
    });

    test('prefers the rendered PNG when there is one', () async {
      final s = CanvasSession();
      s.startBlank();
      s.update('{"objects":[]}');
      s.setPng(Uint8List.fromList([1, 2, 3]));
      expect(await s.serialize(), [1, 2, 3]);
    });

    test('takes an opened drawing as the document', () async {
      final s = CanvasSession();
      final file = StudioFile(
        name: 'sketch.json',
        bytes: Uint8List.fromList(utf8.encode('{"objects":[]}')),
      );
      s.adopt(file, '{"objects":[]}');
      expect(s.document, contains('objects'));
      expect(s.fileName, 'sketch.json');
      expect(s.kind, SessionKind.opened);
    });

    test('takes an opened image as an open document with no drawing on it', () async {
      final s = CanvasSession();
      final file = StudioFile(
        name: 'photo.png',
        bytes: Uint8List.fromList([137, 80, 78, 71]),
      );
      s.adopt(file, null);
      expect(s.document, isNull);
      expect(s.fileName, 'photo.png');
      expect(s.kind, SessionKind.opened);
    });
  });

  group('the surface', () {
    testWidgets('opens on the empty state, with both ways in', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: CanvasController())),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Open or create a drawing'), findsOneWidget);
      expect(find.text('Open file'), findsOneWidget);
      expect(find.text('New drawing'), findsOneWidget);
    });

    testWidgets('the selector offers Canvas as a product', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StudioScreen(
            activeModule: null,
            onModuleChanged: (_) {},
            onClose: () {},
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Canvas'), findsOneWidget);
      expect(find.text('Draw and sketch'), findsOneWidget);
    });

    testWidgets('the Studio mounts Canvas as the active module', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StudioScreen(
            activeModule: StudioModule.canvas,
            onModuleChanged: (_) {},
            onClose: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      // The module bar carries the product name.
      expect(find.text('Canvas'), findsOneWidget);
      // And its surface is the one on screen.
      expect(find.text('Open or create a drawing'), findsOneWidget);
    });
  });
}
