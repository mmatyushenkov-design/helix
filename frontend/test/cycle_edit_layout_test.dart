import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/screens/cycle_edit_screen.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/theme.dart';
import 'package:workout_tracker_frontend/widgets/set_box.dart';

void main() {
  testWidgets('Подходы редактора цикла не переполняются на экране телефона',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2316);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appState.initializeDefaults();
    final cycle = appState.addCycle('Жим лёжа');
    final sets = [
      CycleSet(pct: 50, reps: 5, rir: 6),
      CycleSet(pct: 65, reps: 5, rir: 5),
      CycleSet(pct: 75, reps: 5, rir: 4),
      CycleSet(pct: 80, reps: 3, rir: 3),
      CycleSet(pct: 85, reps: 3, rir: 2),
      CycleSet(pct: 95, reps: 1, rir: 1),
    ];
    cycle.days = [CycleDay(sets)];

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(accent: appState.accent),
      home: CycleEditScreen(cycle: cycle),
    ));
    expect(find.byType(SetFlow), findsOneWidget);
    expect(tester.takeException(), isNull);

    cycle.days = [CycleDay(sets.take(3).toList())];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(accent: appState.accent),
      home: CycleEditScreen(cycle: cycle),
    ));
    expect(tester.takeException(), isNull);
  });
}
