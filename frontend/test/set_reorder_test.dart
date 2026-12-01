import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/widgets/set_box.dart';

void main() {
  testWidgets('Подходы меняют порядок визуально во время горизонтального drag',
      (tester) async {
    appState.initializeDefaults();
    (int, int)? reorder;
    const sets = [
      SetBoxData(w: 100, reps: 5),
      SetBoxData(w: 200, reps: 5),
      SetBoxData(w: 300, reps: 5),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 360,
            child: SetFlow(
              sets: sets,
              onReorder: (oldIndex, newIndex) => reorder = (oldIndex, newIndex),
            ),
          ),
        ),
      ),
    ));
    final secondBefore = tester.getTopLeft(find.text('200 × 5')).dx;

    final gesture =
        await tester.startGesture(tester.getCenter(find.text('100 × 5')));
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveBy(const Offset(150, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.getTopLeft(find.text('200 × 5')).dx, lessThan(secondBefore));
    expect(reorder, isNull);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(reorder?.$1, 0);
    expect(reorder?.$2, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}
