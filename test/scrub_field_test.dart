import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrubfield/scrubfield.dart';

/// Exercises typing, keyboard stepping, scrubbing and cancellation.
void main() {
  late List<double> edits;
  late List<double> previews;
  setUp(() {
    edits = [];
    previews = [];
  });
  Future<void> mount(WidgetTester tester, {bool enabled = true}) async {
    double value = 24;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => ScrubField(
              label: 'Width',
              value: value,
              enabled: enabled,
              min: 0,
              max: 300,
              onChanged: (next) => update(() {
                previews.add(next);
                value = next;
              }),
              onCommitted: (next) => update(() {
                edits.add(next);
                value = next;
              }),
              unitScales: LengthUnit.pixels.scales(254),
              percentageReference: 24,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('mixed units survive preview echoes and commit once on submit', (tester) async {
    await mount(tester);
    await tester.enterText(find.byType(TextField), '2 cm + 3,5 px');
    await tester.pump();
    expect(previews.single, closeTo(203.5, 1e-8));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(edits.single, closeTo(203.5, 1e-8));
  });
  testWidgets('incomplete input survives typing and restores the baseline on escape', (tester) async {
    await mount(tester);
    await tester.enterText(find.byType(TextField), '17');
    await tester.pump();
    await tester.enterText(find.byType(TextField), '17 +');
    await tester.pump();
    expect(find.text('17 +'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(previews, [17, 24]);
    expect(edits, isEmpty);
    expect(find.text('24'), findsOneWidget);
  });
  testWidgets('clamping and rejected input report errors and restore saved values', (tester) async {
    await mount(tester);
    for (final String source in ['500', '1 / 0']) {
      await tester.enterText(find.byType(TextField), source);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text(source == '500' ? 'Value limited to range' : 'Invalid expression'), findsOneWidget);
      await tester.pump(ScrubField.invalidFlashDuration);
    }
    expect(edits, [300]);
  });
  testWidgets('arrow modifiers and scrubbing commit one edit per gesture', (tester) async {
    await mount(tester);
    await tester.tap(find.byType(TextField));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(edits, [34]);
    await tester.drag(find.text('Width'), const Offset(40, 0));
    await tester.pump();
    expect(edits, [34, 74]);
    expect(previews.last, 74);
  });
  testWidgets('cancelling a drag rolls back live feedback without committing', (tester) async {
    await mount(tester);
    final TestGesture gesture = await tester.startGesture(tester.getCenter(find.text('Width')));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(previews.last, 64);
    await gesture.cancel();
    await tester.pump();
    expect(previews.last, 24);
    expect(edits, isEmpty);
    expect(find.text('24'), findsOneWidget);
  });

  testWidgets('disabled field ignores drags', (tester) async {
    await mount(tester, enabled: false);
    await tester.drag(find.text('Width'), const Offset(60, 0));
    expect(edits, isEmpty);
  });

  testWidgets('Escape closes an enclosing dialog when nothing is being edited', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                content: SizedBox(
                  width: 300,
                  child: ScrubField(label: 'Width', value: 24, onCommitted: (_) {}),
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '30');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
