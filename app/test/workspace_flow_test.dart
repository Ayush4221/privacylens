// Match the bundled Material widgets used by the app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:privacylens/main.dart';
import 'package:privacylens/widgets/document_canvas.dart';
import 'package:privacylens/widgets/workspace.dart';

void main() {
  testWidgets(
    'phone surfaces use glass with an opaque accessibility fallback',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      await tester.pumpWidget(const PrivacyLensApp());
      expect(find.byType(BackdropFilter), findsAtLeastNWidgets(2));

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(highContrast: true);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
    },
  );

  testWidgets('Document step keeps the word on one line at phone widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final (width, scale) in [(390.0, 1.0), (480.0, 1.0), (320.0, 1.8)]) {
      tester.view.physicalSize = Size(width, 800);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(const PrivacyLensApp());

      final label = find.descendant(
        of: find.byType(StepHeader),
        matching: find.textContaining('Document'),
      );
      final paragraph = tester.renderObject<RenderParagraph>(label);
      final boxes = paragraph.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 8),
      );
      expect(boxes.map((box) => box.top).toSet(), hasLength(1));
    }
  });

  for (final (width, scale) in [(320.0, 1.8), (1280.0, 1.0)]) {
    testWidgets('synthetic manual flow at width $width and text scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const PrivacyLensApp());

      final sample = find.text('Try a sample');
      await tester.ensureVisible(sample);
      await tester.tap(sample);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Identity card'));
        await tester.pump();
        await _waitFor(tester, find.text('Identity card sample'));
      });

      final custom = find.text('Custom');
      await tester.ensureVisible(custom);
      await tester.tap(custom);
      await tester.pumpAndSettle();
      final purpose = find.byType(TextFormField);
      await tester.ensureVisible(purpose);
      await tester.enterText(purpose, 'Identity check for a venue');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final marathi = find.text('मराठी');
      await tester.ensureVisible(marathi);
      await tester.tap(marathi);
      final manual = find.text('Mark fields manually');
      await tester.ensureVisible(manual);
      await tester.tap(manual);
      await tester.pumpAndSettle();
      expect(find.text('Custom · मराठी'), findsOneWidget);

      final add = find.text('Add box');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      final canvas = tester.getRect(find.byType(DocumentCanvas));
      await tester.dragFrom(
        canvas.topLeft + const Offset(15, 15),
        const Offset(65, 32),
      );
      await tester.pumpAndSettle();
      expect(find.text('What does this box contain?'), findsOneWidget);
      await tester.tap(find.text('Name'));
      await tester.pumpAndSettle();

      final action = find.widgetWithText(TextButton, 'Remove');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      final keep = find.widgetWithText(TextButton, 'Keep');
      expect(keep, findsOneWidget);
      await tester.tap(keep);
      await tester.pumpAndSettle();
      final mask = find.widgetWithText(TextButton, 'Mask');
      expect(mask, findsOneWidget);
      await tester.tap(mask);
      await tester.pumpAndSettle();
      expect(action, findsOneWidget);
      expect(find.text('Create safe copy').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Create safe copy'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('I checked the document'));
        await tester.pump();
        await _waitFor(tester, find.text('Your safe copy is ready'));
      });

      expect(find.bySemanticsLabel('Watermarked safe copy'), findsOneWidget);
      final another = find.text('Try another recipient');
      await tester.ensureVisible(another);
      await tester.tap(another);
      await tester.pumpAndSettle();
      expect(find.text('Identity card sample'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  final deadline = DateTime.now().add(const Duration(seconds: 8));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await tester.pump(const Duration(milliseconds: 30));
  }
  expect(finder, findsOneWidget);
}
