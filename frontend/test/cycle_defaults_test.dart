import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/screens/cycles_screen.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/theme.dart';
import 'package:workout_tracker_frontend/widgets/set_box.dart';
import 'package:workout_tracker_frontend/widgets/set_sheet.dart';

void main() {
  test('5/3/1: точные веса, RIR и AMRAP для ТМ 130 кг', () {
    final state = AppState()..initializeDefaults();
    expect(state.exerciseByName('Жим лёжа')!.defaultStepKg, 2.5);
    final bench = state.addCycle('Жим лёжа');
    expect(bench.step, 2.5);
    expect(bench.tm, 0);
    expect(bench.bestW, 0);
    expect(bench.bestR, 0);
    expect(bench.days, hasLength(4));
    expect(bench.days[0].sets.map((s) => (s.pct, s.reps, s.amrap)),
        [(60.0, 5, false), (65.0, 5, false), (70.0, 5, true)]);
    expect(bench.days[1].sets.map((s) => (s.pct, s.reps, s.amrap)),
        [(65.0, 3, false), (70.0, 3, false), (75.0, 3, true)]);
    expect(bench.days[2].sets.map((s) => (s.pct, s.reps, s.amrap)),
        [(70.0, 5, false), (75.0, 3, false), (85.0, 1, true)]);
    expect(bench.days[3].sets.map((s) => (s.pct, s.reps, s.amrap)),
        [(50.0, 5, false), (50.0, 5, false), (50.0, 5, false)]);

    bench.tm = 130;
    final expectedWeights = [
      [77.5, 85.0, 90.0],
      [85.0, 90.0, 97.5],
      [90.0, 97.5, 110.0],
      [65.0, 65.0, 65.0],
    ];
    final expectedRir = [
      [5, 4, 1],
      [4, 3, 1],
      [4, 3, 1],
      [5, 5, 5],
    ];
    for (var i = 0; i < bench.days.length; i++) {
      expect(bench.days[i].sets.map((s) => setWeight(bench, s)),
          expectedWeights[i]);
      expect(
          bench.days[i].sets.map((s) => cycleSetRir(bench, s)), expectedRir[i]);
    }

    bench.curDay = 2;
    state.startCycleDay(bench);
    final entry = state.entriesOf(DateTime.now()).single;
    expect(entry.sets.map((s) => s.w), [90.0, 97.5, 110.0]);
    expect(entry.sets.map((s) => s.reps), [5, 3, 1]);
    expect(entry.sets.map((s) => s.rir), [4, 3, 1]);
    expect(entry.sets.every((s) => s.planned), isTrue);

    final restored = CycleSet.fromJson(bench.days[1].sets.first.toJson());
    expect(restored.pct, 65.0);
    expect(restored.amrap, isFalse);
    final restoredAmrap = CycleSet.fromJson(bench.days[2].sets.last.toJson());
    expect(restoredAmrap.amrap, isTrue);
  });

  test('RIR: legacy поля читаются, но в JSON остаётся только текущая шкала',
      () {
    final amrap = CycleSet.fromJson({'reps': 5, 'rir': 2});
    final oldAmrap = CycleSet.fromJson({'reps': 5, 'rir': 5, 'amrap': true});
    final exactReserve = CycleSet.fromJson({'reps': 1, 'rir': 0, 'rirReps': 4});
    expect(amrap.rir, 1);
    expect(amrap.amrap, isTrue);
    expect(oldAmrap.rir, 1);
    expect(exactReserve.rir, 3);
    for (final set in [amrap, oldAmrap, exactReserve]) {
      expect(set.toJson(), isNot(contains('amrap')));
      expect(set.toJson(), isNot(contains('rirReps')));
      expect(set.toJson()['rir'], isIn(currentRirCodes));
    }
    final diarySet = DiarySet.fromJson({'reps': 8, 'rir': 2});
    expect(diarySet.rir, 1);
    expect(diarySet.toJson(), isNot(contains('amrap')));
    expect(diarySet.toJson(), isNot(contains('rirReps')));
  });

  test('Волна: четыре дня, точные проценты и заданные RIR', () {
    final state = AppState()..initializeDefaults();
    final accessory = state.addCycle('Французский жим');
    expect(accessory.days, hasLength(4));
    final expected = [
      [(68.8, 10, 5, false), (74.1, 9, 4, false), (76.9, 8, 1, true)],
      [(75.1, 8, 4, false), (77.8, 7, 3, false), (82.3, 6, 1, true)],
      [(79.0, 6, 3, false), (84.4, 5, 1, true), (88.9, 4, 0, false)],
      [(50.0, 12, 5, false), (50.0, 12, 5, false), (50.0, 12, 5, false)],
    ];
    for (var i = 0; i < accessory.days.length; i++) {
      expect(accessory.days[i].sets.map((s) => (s.pct, s.reps, s.rir, s.amrap)),
          expected[i]);
    }
  });

  test('Новый подход: прежняя тренировка, затем предыдущий подход дня', () {
    final state = AppState()..initializeDefaults();
    final exercise = state.exerciseByName('Жим лёжа')!;
    final oldDate = DateTime(2026, 1, 10);
    final currentDate = DateTime(2026, 1, 20);
    state.addEntry(oldDate, exercise.nameRu,
        exerciseId: exercise.id,
        presetSets: [
          DiarySet(w: 80, reps: 8, rir: 3),
          DiarySet(w: 90, reps: 5, rir: 2),
        ]);
    final current = state.addEntry(currentDate, exercise.nameRu,
        exerciseId: exercise.id,
        presetSets: [
          DiarySet(w: 80, reps: 8, rir: 3),
          DiarySet(w: 85, reps: 7, rir: 2)
        ]);
    expect(state.suggestedSet(current, 1, currentDate)?.w, 90);
    expect(state.suggestedSet(current, 1, currentDate)?.reps, 5);
    expect(state.suggestedSet(current, 2, currentDate)?.w, 85);
    expect(state.suggestedSet(current, 2, currentDate)?.reps, 7);
  });

  test('Сохранённый подход цикла обновляется без пересчёта максимума', () {
    final state = AppState()..initializeDefaults();
    final cycle = state.addCycle('Жим лёжа')..tm = 130;
    final entry = state.addEntry(DateTime(2026, 1, 20), 'Жим лёжа',
        exerciseId: cycle.exerciseId);

    state.recordSavedSet(entry, DiarySet(w: 97.5, reps: 4, rir: 2));

    expect(cycle.bestW, 97.5);
    expect(cycle.bestR, 4);
    expect(cycle.tm, 130);
    expect(cycle.days[2].sets.map((s) => setWeight(cycle, s)),
        [90.0, 97.5, 110.0]);
  });

  test('Лучший подход цикла: максимальный вес за последние 30 дней', () {
    final state = AppState()..initializeDefaults();
    final cycle = state.addCycle('Жим лёжа');
    final now = DateTime(2026, 2, 20, 12);
    state.addEntry(DateTime(2026, 1, 20), 'Жим лёжа',
        exerciseId: cycle.exerciseId, presetSets: [DiarySet(w: 200, reps: 1)]);
    state.addEntry(DateTime(2026, 2, 1), 'Жим лёжа',
        exerciseId: cycle.exerciseId,
        presetSets: [
          DiarySet(w: 110, reps: 5),
          DiarySet(w: 150, reps: 1, planned: true),
        ]);
    state.addEntry(DateTime(2026, 2, 10), 'Жим лёжа',
        exerciseId: cycle.exerciseId, presetSets: [DiarySet(w: 105, reps: 8)]);
    state.addEntry(DateTime(2026, 2, 10), 'Приседания',
        presetSets: [DiarySet(w: 300, reps: 1)]);

    final best = state.heaviestSetLastMonth(cycle, now: now);
    expect(best?.w, 110);
    expect(best?.reps, 5);
    expect(
        state.heaviestSetLastMonth(state.addCycle('Становая тяга'), now: now),
        isNull);
  });

  test('Серия циклов: активность сохраняет, 14 дней паузы сбрасывают', () {
    final state = AppState()..initializeDefaults();
    final cycle = state.addCycle('Жим лёжа');
    final now = DateTime(2026, 10, 12);
    expect(state.completedCycleStreak(cycle, now: now), 0);

    void workout(DateTime date, int? day, {bool withCycle = true}) {
      final entry = state.addEntry(date, 'Жим лёжа',
          exerciseId: cycle.exerciseId,
          cycleId: withCycle ? cycle.id : null,
          dayIdx: day,
          presetSets: [DiarySet(w: 100, reps: 5)],
          notify: false);
      entry.done = true;
    }

    // Перерыв 17 дней внутри первой серии сбрасывает предыдущий прогресс.
    for (final (date, day) in [
      (DateTime(2026, 9, 1), 0),
      (DateTime(2026, 9, 3), 1),
      (DateTime(2026, 9, 20), 2),
      (DateTime(2026, 9, 22), 3),
      (DateTime(2026, 9, 24), 0),
      (DateTime(2026, 9, 26), 1),
      (DateTime(2026, 9, 28), 2),
      (DateTime(2026, 9, 30), 3),
    ]) {
      workout(date, day);
    }
    expect(state.completedCycleStreak(cycle, now: now), 2);

    // Обычная запись упражнения вне цикла тоже считается активностью.
    workout(DateTime(2026, 10, 10), null, withCycle: false);
    expect(state.completedCycleStreak(cycle, now: now), 2);
    expect(state.completedCycleStreak(cycle, now: DateTime(2026, 10, 25)), 0);
    expect(state.completedCycleStreak(state.addCycle('Жим лёжа'), now: now), 0);
  });

  test('Ручной RIR цикла сохраняется, калькулятор доступен для редактора', () {
    expect(calculateRir(trainingMax: 130, weight: 100, reps: 5), 4);
    expect(calculateRir(trainingMax: 130, weight: 130, reps: 1), 0);
    final state = AppState()..initializeDefaults();
    final cycle = state.addCycle('Жим лёжа')..tm = 130;
    final set = CycleSet(w: 100, reps: 5, rir: 0)..rir = 3;
    expect(cycleSetRir(cycle, set), 3);
    expect(CycleSet.fromJson(set.toJson()).rir, 3);
  });

  test('Формула 1ПМ: сингл точный, округление ближайшее, разминка ручная', () {
    expect(estimateOneRm(122.5, 1), 122.5);
    expect(roundToStep(111.2, 2.5), 110);
    expect(roundToStep(111.3, 2.5), 112.5);
    expect(weightForReps(estimateOneRm(100, 8), 8), closeTo(100, 1e-9));
    expect(rirCodeFromReps(2), 1);
    expect(rirCodeFromReps(8), 4);
    expect(rirCodeFromReps(10), 5);
    expect(rirCodeFromReps(20), isNot(6));
  });

  test('Свой цикл пустой и не запускается без дней', () {
    final state = AppState()..initializeDefaults();
    final cycle =
        state.addCycle('Жим лёжа', template: CycleTemplateKind.custom);
    expect(cycle.days, isEmpty);
    state.startCycleDay(cycle);
    expect(state.log, isEmpty);
  });

  test('Размер интерфейса и два показа AMRAP переживают JSON roundtrip', () {
    final state = AppState()
      ..seed()
      ..setInterfaceSize('large')
      ..dismissAmrapNotice()
      ..dismissAmrapNotice();
    final restored = AppState()..loadJson(state.toJson());
    expect(restored.interfaceSize, 'large');
    expect(restored.amrapNoticeCount, 2);
    expect(restored.amrapNoticeShown, isTrue);
    restored.dismissAmrapNotice();
    expect(restored.amrapNoticeCount, 2);

    final legacy = AppState()
      ..loadJson(const {'schemaVersion': 3, 'amrapNoticeShown': true});
    expect(legacy.amrapNoticeCount, 1);
    final oldSnapshot = AppState()..loadJson(const {'schemaVersion': 3});
    expect(oldSnapshot.amrapNoticeCount, 0);
    expect(oldSnapshot.amrapNoticeShown, isFalse);
  });

  test('Завершение цикла ждёт выбора и переживает JSON roundtrip', () {
    final state = AppState()..initializeDefaults();
    final cycle = state.addCycle('Жим лёжа')
      ..tm = 130
      ..curDay = 3;
    final date = DateTime(2026, 1, 20);
    final entry = state.addEntry(date, cycle.name,
        exerciseId: cycle.exerciseId,
        cycleId: cycle.id,
        dayIdx: 3,
        presetSets: [DiarySet(w: 110, reps: 1, rir: 0)]);

    state.finishEntry(entry);
    expect(cycle.tm, 130);
    expect(cycle.curDay, 3);
    expect(entry.bumped, isFalse);
    expect(state.progressionPendingEntryId, entry.id);

    final restored = AppState()..loadJson(state.toJson());
    expect(restored.progressionPendingEntryId, entry.id);
    expect(restored.progressionPendingEntry?.value.id, entry.id);

    state.resolveCycleProgression(entry, increase: false);
    expect(cycle.tm, 130);
    expect(cycle.curDay, 0);
    expect(entry.bumped, isFalse);
    expect(state.progressionPendingEntryId, isNull);

    state.undoFinish(entry);
    expect(entry.done, isFalse);
    expect(cycle.curDay, 3);
    state.finishEntry(entry);
    state.resolveCycleProgression(entry, increase: true);
    expect(cycle.tm, 132.5);
    expect(cycle.curDay, 0);
    expect(entry.bumped, isTrue);
    expect(state.progressionPendingEntryId, isNull);

    state.undoFinish(entry);
    expect(cycle.tm, 130);
    expect(cycle.curDay, 3);
    state.finishEntry(entry);
    state.deleteEntry(date, entry);
    expect(cycle.tm, 130);
    expect(cycle.curDay, 3);
    expect(state.progressionPendingEntryId, isNull);
  });

  test('Старые названия мигрируют без дубликатов и потери связей', () {
    final old = Exercise(nameRu: 'Жим штанги лежа');
    final cycle = Cycle(
        exerciseId: old.id,
        name: old.nameRu,
        bestW: 100,
        bestR: 5,
        tm: 120,
        step: 2.5,
        days: legacyTmpl531days());
    final state = AppState();
    state.loadJson({
      'schemaVersion': 2,
      'exercises': [old.toJson()],
      'cycles': [cycle.toJson()],
      'templates': const [],
      'log': const {},
    });
    expect(state.exerciseByName('Жим штанги лежа'), isNull);
    expect(state.exerciseByName('Жим лёжа'), isNotNull);
    expect(
        state.cycles.single.exerciseId, state.exerciseByName('Жим лёжа')!.id);
    expect(state.cycles.single.name, 'Жим лёжа');
    expect(state.cycles.single.days[1].sets.map((s) => (s.pct, s.reps)),
        [(65.0, 3), (70.0, 3), (75.0, 3)]);
    expect(state.cycles.single.days[2].sets.last.amrap, isTrue);
  });

  test('Мигрируются только целиком сохранённые старые шаблоны', () {
    Cycle cycle(String name, List<CycleDay> days) =>
        Cycle(name: name, bestW: 0, bestR: 0, tm: 130, step: 2.5, days: days);
    final customDays = legacyWaveCycleDays();
    customDays.first.sets.first.reps = 6;
    final state = AppState();
    state.loadJson({
      'schemaVersion': 2,
      'exercises': const [],
      'cycles': [
        cycle('Жим лёжа', previousTmpl531days()).toJson(),
        cycle('Французский жим', legacyWaveCycleDays()).toJson(),
        cycle('Тяга блока к поясу сидя', previousWaveCycleDays()).toJson(),
        cycle('Тяга верхнего блока', customDays).toJson(),
      ],
      'templates': const [],
      'log': const {},
    });

    final main = state.cycleById(state.cycles[0].id)!;
    expect(main.days[0].sets.map((s) => (s.pct, s.reps, s.rir, s.amrap)),
        [(60.0, 5, 5, false), (65.0, 5, 4, false), (70.0, 5, 1, true)]);
    expect(main.days[1].sets.map((s) => s.rir), [4, 3, 1]);
    expect(main.days[2].sets.map((s) => s.rir), [4, 3, 1]);
    expect(main.days[3].sets.map((s) => s.rir), [5, 5, 5]);
    expect(state.cycles[1].days, hasLength(4));
    expect(state.cycles[1].days[2].sets.map((s) => s.reps), [6, 5, 4]);
    expect(state.cycles[2].days[2].sets.map((s) => (s.pct, s.reps, s.rir)),
        [(79.0, 6, 3), (84.4, 5, 1), (88.9, 4, 0)]);
    expect(state.cycles[3].days, hasLength(6));
    expect(state.cycles[3].days.first.sets.first.reps, 6);
  });

  test('Последние старые шаблоны обновляются до AMRAP', () {
    Cycle cycle(String name, List<CycleDay> days) =>
        Cycle(name: name, bestW: 0, bestR: 0, tm: 130, step: 2.5, days: days);
    final state = AppState();
    state.loadJson({
      'schemaVersion': 3,
      'exercises': const [],
      'cycles': [
        cycle('Жим лёжа', previousTmpl531daysV2()).toJson(),
        cycle('Тяга верхнего блока', previousWaveCycleDaysV3()).toJson(),
        cycle('Тяга блока к поясу сидя', previousWaveCycleDaysV4()).toJson(),
      ],
      'templates': const [],
      'log': const {},
    });
    expect(state.cycles[0].days[0].sets.map((s) => s.rir), [5, 4, 1]);
    expect(state.cycles[1].days[0].sets.map((s) => s.rir), [5, 4, 1]);
    expect(state.cycles[1].days[0].sets.last.amrap, isTrue);
    expect(state.cycles[1].days[1].sets.last.amrap, isTrue);
    expect(
        state.cycles[1].days[2].sets.map((s) => s.amrap), [false, true, false]);
    expect(state.cycles[2].days[0].sets.last.amrap, isTrue);
  });

  testWidgets('Калькулятор: нули и замена значения первой цифрой',
      (tester) async {
    final state = AppState()..initializeDefaults();
    final cycle = state.addCycle('Жим лёжа');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          return FilledButton(
            onPressed: () =>
                showSetSheet(context, mode: SetSheetMode.tmCalc, cycle: cycle),
            child: const Text('Открыть'),
          );
        }),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.text('Введите свой лучший подход'), findsOneWidget);
    await tester.tap(find.text('7'));
    await tester.pump();
    expect(find.textContaining('7 кг', findRichText: true), findsOneWidget);
    await tester.tap(find.text('2'));
    await tester.pump();
    expect(find.textContaining('72 кг', findRichText: true), findsOneWidget);
  });

  testWidgets('Плашка повторений без плюса, процент — без лишних нулей',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: SetFlow(cycle: true, sets: [
            SetBoxData(w: 122.5, reps: 1, rir: 1, pct: 95),
          ]),
        ),
      ),
    ));
    expect(find.text('122,5 × ?'), findsOneWidget);
    expect(find.text('122,5 × 1'), findsNothing);
    expect(find.text('95%'), findsOneWidget);
    expect(find.text('AMRAP'), findsOneWidget);
  });

  testWidgets('Отказной подход цикла скрывает плановые повторения',
      (tester) async {
    Widget flow(bool cycle) => MaterialApp(
          home: Scaffold(
            body: Center(
              child: SetFlow(cycle: cycle, sets: const [
                SetBoxData(w: 110, reps: 4, rir: 0),
              ]),
            ),
          ),
        );
    await tester.pumpWidget(flow(true));
    expect(find.text('110 × ?'), findsOneWidget);
    expect(find.text('110 × 4'), findsNothing);

    await tester.pumpWidget(flow(false));
    expect(find.text('110 × 4'), findsOneWidget);
    expect(find.text('110 × ?'), findsNothing);
  });

  testWidgets('Пустой экран циклов содержит новые рекомендации',
      (tester) async {
    appState.initializeDefaults();
    addTearDown(appState.initializeDefaults);
    await tester.pumpWidget(const MaterialApp(home: CyclesScreen()));
    expect(find.textContaining('ВНИМАНИЕ!'), findsOneWidget);
    expect(find.textContaining('в хорошей технике'), findsOneWidget);
    expect(find.textContaining('два раза в неделю'), findsOneWidget);
    expect(find.textContaining('Не забывайте про разминочные подходы.'),
        findsOneWidget);
    expect(find.textContaining('не чаще, чем один раз в 4 недели.'),
        findsOneWidget);
    expect(
        find.textContaining('именно на такой режим тренировок'), findsNothing);
  });

  testWidgets('В полном списке цикла соблюдается заданный приоритет',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appState.initializeDefaults();
    addTearDown(appState.initializeDefaults);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          return FilledButton(
            onPressed: () => showExercisePicker(context),
            child: const Text('Открыть список'),
          );
        }),
      ),
    ));
    await tester.tap(find.text('Открыть список'));
    await tester.pumpAndSettle();
    expect(find.text('Тяга верхнего блока'), findsNothing);
    await tester.tap(find.text('Все упражнения'));
    await tester.pumpAndSettle();

    const names = [
      'Жим лёжа',
      'Становая тяга',
      'Приседания со штангой',
      'Жим стоя',
      'Тяга верхнего блока',
      'Тяга блока к поясу сидя',
      'Подтягивания',
      'Сгибание рук со штангой',
      'Разгибание рук на блоке',
      'Шраги в тренажере Смита',
    ];
    final positions = <double>[];
    for (final name in names) {
      expect(find.text(name), findsOneWidget);
      positions.add(tester.getTopLeft(find.text(name)).dy);
    }
    final sorted = [...positions]..sort();
    expect(positions, orderedEquals(sorted));
  });

  testWidgets('Шаблон открывается под выбранным упражнением', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appState.initializeDefaults();
    addTearDown(appState.initializeDefaults);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          return FilledButton(
            onPressed: () => showExercisePicker(context),
            child: const Text('Открыть список'),
          );
        }),
      ),
    ));
    await tester.tap(find.text('Открыть список'));
    await tester.pumpAndSettle();
    final search = tester
        .widget<TextField>(find.byKey(const Key('cycle-exercise-search')));
    expect(search.autofocus, isFalse);
    await tester.tap(find.text('Жим лёжа'));
    await tester.pumpAndSettle();

    expect(find.text('Волновая периодизация'), findsOneWidget);
    expect(find.text('Цикл 5/3/1'), findsOneWidget);
    expect(find.text('Свой цикл'), findsOneWidget);
    for (final title in ['Волновая периодизация', 'Цикл 5/3/1', 'Свой цикл']) {
      final button = tester.widget<MenuItemButton>(find.ancestor(
          of: find.text(title), matching: find.byType(MenuItemButton)));
      final shape = button.style?.shape?.resolve({}) as RoundedRectangleBorder?;
      expect(shape?.side.color, AppColors.border);
    }
    expect(tester.getTopLeft(find.text('Волновая периодизация')).dy,
        greaterThan(tester.getBottomLeft(find.text('Жим лёжа')).dy));

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Волновая периодизация'), findsNothing);
    await tester.tap(find.text('Становая тяга'));
    await tester.pumpAndSettle();
    expect(find.text('Волновая периодизация'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Выбор шаблона жима закрывает меню и окно без затемнения',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appState.initializeDefaults();
    addTearDown(appState.initializeDefaults);
    ExerciseCycleChoice? choice;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          return FilledButton(
            onPressed: () async => choice = await showExercisePicker(context),
            child: const Text('Открыть список'),
          );
        }),
      ),
    ));
    await tester.tap(find.text('Открыть список'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Жим лёжа'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Волновая периодизация'));
    await tester.pumpAndSettle();

    expect(choice?.exerciseId, appState.exerciseByName('Жим лёжа')!.id);
    expect(choice?.template, CycleTemplateKind.wave);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(MenuAnchor), findsNothing);
    expect(find.text('Волновая периодизация'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Свайп списка закрывает меню без зависшего затемнения',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appState.initializeDefaults();
    addTearDown(appState.initializeDefaults);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          return FilledButton(
            onPressed: () => showExercisePicker(context),
            child: const Text('Открыть список'),
          );
        }),
      ),
    ));
    await tester.tap(find.text('Открыть список'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Жим лёжа'));
    await tester.pumpAndSettle();
    expect(find.text('Волновая периодизация'), findsOneWidget);

    await tester.drag(find.byType(TextField), const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(MenuAnchor), findsNothing);
    expect(find.text('Волновая периодизация'), findsNothing);
    expect(find.text('Открыть список'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
