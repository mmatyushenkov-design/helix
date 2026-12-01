import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/widgets/cycle_card.dart';

void main() {
  setUp(appState.seed);
  tearDown(appState.initializeDefaults);

  Future<void> pumpCard(WidgetTester tester, Cycle cycle) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Center(
            child: SizedBox(
              width: 340,
              child: CycleCard(cycle: cycle, accent: appState.accent),
            ),
          ),
        ),
      ),
    ));
  }

  testWidgets('Выбранный день длинного цикла показывает стрелку запуска',
      (tester) async {
    final cycle = appState.cycles.first
      ..days = [for (var i = 0; i < 7; i++) CycleDay(const [])];
    await pumpCard(tester, cycle);

    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
    expect(find.text('Начать!'), findsNothing);
    expect(find.byKey(const Key('cycle-start-selected')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Длинное название переносится и не ломает шапку цикла',
      (tester) async {
    final cycle = appState.cycles.first;
    const name = 'Очень длинное название тяжёлого базового упражнения';
    appState.exerciseById(cycle.exerciseId)!.nameRu = name;
    await pumpCard(tester, cycle);

    final title = tester.widget<Text>(find.text(name));
    expect(title.softWrap, isTrue);
    expect(tester.getSize(find.text(name)).height, greaterThan(20));
    expect(find.byKey(const Key('cycle-edit')), findsOneWidget);
    expect(find.byKey(const Key('cycle-metrics-gradient')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const Key('cycle-streak-flame')),
            matching: find.byIcon(Icons.local_fire_department)),
        findsOneWidget);
    expect(find.byType(ColorFiltered), findsNothing);
    expect(find.text('Изменить'), findsNothing);
    expect(find.text('Начать'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('После завершения цикла огонёк красный и показывает единицу',
      (tester) async {
    final cycle = appState.cycles.first;
    final entry = appState.addEntry(
      DateTime.now(),
      cycle.name,
      exerciseId: cycle.exerciseId,
      cycleId: cycle.id,
      dayIdx: cycle.days.length - 1,
      presetSets: [DiarySet(w: 100, reps: 5)],
    );
    entry.done = true;
    await pumpCard(tester, cycle);

    final flame = find.byKey(const Key('cycle-streak-flame'));
    expect(
        find.descendant(of: flame, matching: find.text('1')), findsOneWidget);
    expect(find.descendant(of: flame, matching: find.byType(ColorFiltered)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });
}
