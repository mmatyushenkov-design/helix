import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/screens/diary_screen.dart';
import 'package:workout_tracker_frontend/screens/stats_screen.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/widgets/cycle_completion_dialog.dart';

void main() {
  setUp(appState.initializeDefaults);
  tearDown(appState.initializeDefaults);

  Future<void> openDialog(
    WidgetTester tester,
    DiaryEntry entry,
    DateTime date,
    void Function(bool?) onResult,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              onResult(await showDialog<bool>(
                context: context,
                builder: (_) => CycleCompletionDialog(
                  entry: entry,
                  date: date,
                  result: const FinishResult(130, 2.5),
                ),
              ));
            },
            child: const Text('Открыть'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
  }

  testWidgets('Окно цикла: график и обе кнопки выбора', (tester) async {
    final date = DateTime.now();
    final entry = appState.addEntry(date, 'Жим лёжа',
        presetSets: [DiarySet(w: 110, reps: 1, rir: 0)]);
    bool? result;
    await openDialog(tester, entry, date, (value) => result = value);
    expect(find.text('Жим лёжа:\nЦикл завершён!'), findsOneWidget);
    expect(
        find.byKey(const Key('cycle-complete-title-gradient')), findsOneWidget);
    expect(find.text('Увеличить расчётный\nмаксимум (130 + 2,5 кг)'),
        findsOneWidget);
    expect(find.text('оставить прежним'), findsOneWidget);
    final add = find.byKey(const Key('cycle-add-weight'));
    final keep = find.byKey(const Key('cycle-keep-weight'));
    expect(tester.getCenter(add).dy, lessThan(tester.getCenter(keep).dy));
    expect(tester.getSize(add).width, tester.getSize(keep).width);
    expect(
        tester.getSize(add).height, greaterThan(tester.getSize(keep).height));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(keep);
    await tester.tap(keep);
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('Прогноз не ломается без завершённых подходов', (tester) async {
    final date = DateTime.now();
    final entry = appState.addEntry(date, 'Жим лёжа');
    bool? result;
    await openDialog(tester, entry, date, (value) => result = value);
    expect(find.textContaining('Цикл завершён!'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final add = find.byKey(const Key('cycle-add-weight'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('Прогноз повторяет дни цикла и переключает метрики',
      (tester) async {
    final date = DateTime.now();
    final cycle = Cycle(
      name: 'Жим лёжа',
      bestW: 110,
      bestR: 1,
      tm: 130,
      step: 2.5,
      days: [
        CycleDay([CycleSet(w: 100, reps: 5, rir: 2)]),
        CycleDay([CycleSet(w: 110, reps: 3, rir: 1)]),
        CycleDay([CycleSet(w: 120, reps: 1, rir: 0)]),
        CycleDay([CycleSet(w: 50, reps: 12, rir: 5)]),
      ],
    );
    appState.cycles.add(cycle);
    final entry = appState.addEntry(date, 'Жим лёжа',
        cycleId: cycle.id, presetSets: [DiarySet(w: 110, reps: 1, rir: 0)]);
    await openDialog(tester, entry, date, (_) {});
    MetricChartPainter painter() => tester
        .widget<CustomPaint>(find.byWidgetPredicate((widget) =>
            widget is CustomPaint && widget.painter is MetricChartPainter))
        .painter! as MetricChartPainter;
    expect(painter().forecast, hasLength(cycle.days.length + 1));
    expect(painter().forecast.skip(1).map((p) => p.maxWeight),
        [102.5, 112.5, 122.5, 52.5]);
    final projected = painter().forecast.skip(1).toList();
    expect(projected[0].e1rm, closeTo(estimateOneRm(102.5, 5), 0.001));
    expect(projected[1].e1rm, closeTo(estimateOneRm(112.5, 3), 0.001));
    expect(projected[2].e1rm, 122.5);
    expect(projected[3].e1rm, closeTo(estimateOneRm(52.5, 12), 0.001));
    final realLightDay = DiaryEntry(
      name: 'Жим лёжа',
      sets: [DiarySet(w: 52.5, reps: 12, rir: 5)],
    );
    expect(sessionMetrics(dkey(date), realLightDay)!.e1rm, projected[3].e1rm);
    expect(projected[0].volume, 512.5);
    await tester.tap(find.byKey(const Key('cycle-metric-selector')));
    await tester.pumpAndSettle();
    final maxWeight = find.byKey(const Key('cycle-metric-maxw'));
    await tester.ensureVisible(maxWeight);
    await tester.tap(maxWeight);
    await tester.pumpAndSettle();
    expect(painter().metric, 'maxw');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Невыбранный вариант прогрессии открывается после перезапуска',
      (tester) async {
    final date = DateTime.now();
    final cycle = appState.addCycle('Жим лёжа')
      ..tm = 130
      ..curDay = 3;
    final entry = appState.addEntry(date, cycle.name,
        exerciseId: cycle.exerciseId,
        cycleId: cycle.id,
        dayIdx: 3,
        presetSets: [DiarySet(w: 110, reps: 1, rir: 0)]);
    appState.finishEntry(entry);

    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: DiaryScreen())));
    await tester.pumpAndSettle();

    expect(appState.tabIndex, 2);
    expect(find.text('Жим лёжа:\nЦикл завершён!'), findsOneWidget);
    expect(cycle.tm, 130);
    final keep = find.byKey(const Key('cycle-keep-weight'));
    await tester.ensureVisible(keep);
    await tester.tap(keep);
    await tester.pumpAndSettle();
    expect(cycle.curDay, 0);
    expect(appState.progressionPendingEntryId, isNull);
    expect(find.text('🎉 Цикл пройден!'), findsOneWidget);
  });
}
