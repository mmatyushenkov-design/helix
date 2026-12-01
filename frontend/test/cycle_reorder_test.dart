import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/screens/cycles_screen.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';

void main() {
  testWidgets('Верх карточки перетаскивает цикл с живым смещением соседа',
      (tester) async {
    appState.seed();
    addTearDown(appState.initializeDefaults);
    final first = appState.cycles[0];
    final second = appState.cycles[1];
    await tester.pumpWidget(const MaterialApp(home: CyclesScreen()));
    await tester.pumpAndSettle();
    final secondBefore = tester.getTopLeft(find.text(second.name)).dy;

    final gesture =
        await tester.startGesture(tester.getCenter(find.text(first.name)));
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveBy(const Offset(0, 250));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
        tester.getTopLeft(find.text(second.name)).dy, lessThan(secondBefore));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(appState.cycles.indexOf(first), greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}
