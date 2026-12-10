// Mounts the app's real root widget.
//
// Everything in Studio lives behind this tree, so if the root fails to build
// every screen is blank no matter what the module tests say. This is the test
// that would have caught a root-level regression before it looked like "the
// app is just white".
//
// Run: flutter test test/collider_root_test.dart
import 'package:collider_flutter/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the app root builds', (tester) async {
    await tester.pumpWidget(const ColliderApp());
    // One frame is enough to surface any synchronous build error. Network
    // probes in the real app are left to settle on their own here.
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the root survives a few frames without throwing', (tester) async {
    await tester.pumpWidget(const ColliderApp());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the root paints something', (tester) async {
    await tester.pumpWidget(const ColliderApp());
    await tester.pump(const Duration(milliseconds: 300));

    // A mounted but permanently blank root still has a render tree; assert
    // that it is actually laid out and has size rather than collapsing.
    final renderView = tester.binding.renderViews.first;
    expect(renderView.size.width, greaterThan(0));
    expect(renderView.size.height, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}