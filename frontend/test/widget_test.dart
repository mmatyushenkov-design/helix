import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:workout_tracker_frontend/main.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/screens/diary_screen.dart';
import 'package:workout_tracker_frontend/screens/settings_screen.dart';
import 'package:workout_tracker_frontend/screens/stats_screen.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/theme.dart';
import 'package:workout_tracker_frontend/widgets/rir_slider.dart';
import 'package:workout_tracker_frontend/widgets/set_box.dart';
import 'package:workout_tracker_frontend/widgets/set_sheet.dart';

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'workout_tracker_frontend',
      packageName: 'com.example.workout_tracker_frontend',
      version: '1.1.0',
      buildNumber: '6',
      buildSignature: '',
    );
    appState
      ..seed()
      ..language = 'ru'
      ..weightUnit = WeightUnit.kg
      ..distanceUnit = DistanceUnit.km
      ..amrapNoticeShown = false
      ..tabIndex = 0;
  });

  test('Разминка остаётся в дневнике, но не участвует в статистике', () {
    final warmupOnly = DiaryEntry(
      name: 'Жим лёжа',
      sets: [DiarySet(w: 200, reps: 20, rir: 6)],
    );
    expect(sessionMetrics('2026-12-07', warmupOnly), isNull);

    final entry = DiaryEntry(
      name: 'Жим лёжа',
      sets: [
        DiarySet(w: 200, reps: 20, rir: 6),
        DiarySet(w: 100, reps: 5, rir: 3),
        DiarySet(w: 110, reps: 3, rir: 1, planned: true),
      ],
    );
    final metrics = sessionMetrics('2026-12-07', entry)!;
    expect(metrics.maxWeight, 100);
    expect(metrics.maxWeightReps, 5);
    expect(metrics.maxReps, 5);
    expect(metrics.totalReps, 5);
    expect(metrics.volume, 500);
    expect(metrics.sets, 1);
    expect(metrics.e1rm, estimateOneRm(100, 5));
  });

  testWidgets('Пять разделов: навигация, заглушка программы и статистика',
      (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    expect(find.text('Приседания'), findsOneWidget);
    for (final label in [
      'Циклы',
      'Программа',
      'Дневник',
      'Статистика',
      'Настройки'
    ]) {
      expect(find.text(label), findsWidgets);
    }
    await tester.tap(find.text('Программа'));
    await tester.pumpAndSettle();
    expect(appState.tabIndex, 1);
    expect(find.text('Раздел "программа" пуст'), findsOneWidget);
    expect(
        find.text(
            'Здесь можно будет выбрать подходящую программу тренировок или создать свою.'),
        findsOneWidget);
    await tester.tap(find.text('Статистика'));
    await tester.pumpAndSettle();
    expect(appState.tabIndex, 3);
    expect(find.text('Жим лёжа'), findsWidgets);
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    expect(appState.tabIndex, 2);
    expect(find.text('+ Добавить упражнение'), findsOneWidget);
  });

  testWidgets('Настройки переключают язык и единицы измерения', (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();
    expect(find.text('Управление упражнениями'), findsNothing);
    expect(find.text('Helix Debug 1.1.0'), findsOneWidget);
    expect(helixVersionLabel('1.2.1', channel: 'Snapshot'),
        'Helix Snapshot 1.2.1');
    expect(
        helixVersionLabel('1.3.0', channel: 'Release'), 'Helix Release 1.3.0');

    await tester.tap(find.byType(DropdownButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(appState.language, 'en');
    expect(find.text('Settings'), findsWidgets);

    await tester.tap(find.byType(DropdownButton<WeightUnit>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lb').last);
    await tester.pumpAndSettle();
    expect(appState.weightUnit, WeightUnit.lb);

    // Мили отключены: в списке единиц дистанции только километры.
    await tester.tap(find.byType(DropdownButton<DistanceUnit>));
    await tester.pumpAndSettle();
    expect(find.text('ml'), findsNothing);
    expect(find.text('mi'), findsNothing);
    await tester.tap(find.text('km').last);
    await tester.pumpAndSettle();
    expect(appState.distanceUnit, DistanceUnit.km);
  });

  testWidgets('Выбор упражнения: группы, поиск и создание через плюс',
      (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Добавить упражнение'));
    await tester.pumpAndSettle();

    final search =
        tester.widget<TextField>(find.byKey(const Key('exercise-search')));
    expect(search.autofocus, isFalse);
    expect(find.byKey(const Key('muscle-group-chest')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('exercise-search')), 'Бицепс');
    await tester.pumpAndSettle();
    expect(find.text('Бицепс со штангой'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('exercise-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('muscle-group-chest')));
    await tester.pumpAndSettle();
    expect(find.text('Жим лёжа'), findsWidgets);
    expect(find.text('Приседания'), findsNothing);

    await tester.enterText(
        find.byKey(const Key('exercise-search')), 'Приседания');
    await tester.pumpAndSettle();
    expect(find.text('Упражнения не найдены'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('exercise-search')), '');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('create-exercise')));
    await tester.pumpAndSettle();
    expect(find.text('Новое упражнение'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('exercise-name')), 'Велосипед');
    await tester.tap(find.byKey(const Key('exercise-favorite')));
    await tester.tap(find.byType(DropdownButton<RecordFormat>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Время + дистанция').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    final exercise = appState.exerciseByName('Велосипед');
    expect(exercise, isNotNull);
    expect(exercise!.nameEn, 'Велосипед');
    expect(exercise.format, RecordFormat.timeDistance);
    expect(exercise.isCustom, isTrue);
    expect(exercise.favorite, isTrue);
    expect(find.byKey(const Key('exercise-search')), findsOneWidget);
  });

  testWidgets('Неделя перемещается в месяц без дублирования даты',
      (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final today = now.day.toString();
    const months = [
      'Январь',
      'Февраль',
      'Март',
      'Апрель',
      'Май',
      'Июнь',
      'Июль',
      'Август',
      'Сентябрь',
      'Октябрь',
      'Ноябрь',
      'Декабрь',
    ];
    final date = find.descendant(
      of: find.byKey(const Key('calendar')),
      matching: find.byWidgetPredicate((widget) =>
          widget is Text &&
          widget.data == today &&
          widget.style?.color == Colors.black),
    );
    expect(date, findsOneWidget);
    final collapsedY = tester.getTopLeft(date).dy;

    await tester.tap(find.byKey(const Key('calendar-handle')));
    await tester.pumpAndSettle();
    expect(date, findsOneWidget);
    expect(tester.getTopLeft(date).dy, greaterThan(collapsedY));
    expect(find.text('${months[now.month - 1]} ${now.year}'), findsOneWidget);
  });

  testWidgets('Дата соседнего месяца плавно листает календарь без overflow',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2316);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('calendar-handle')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final now = DateTime.now();
    var target = DateTime(now.year, now.month + 1);
    var direction = 1;
    Finder adjacentDate() => find.descendant(
          of: find.byKey(const Key('calendar')),
          matching: find.byWidgetPredicate((widget) =>
              widget is Text &&
              widget.data == target.day.toString() &&
              widget.style?.color == const Color(0xFF777777)),
        );
    if (adjacentDate().evaluate().isEmpty) {
      target = DateTime(now.year, now.month, 0);
      direction = -1;
    }
    expect(adjacentDate(), findsOneWidget);
    final monthView = tester
        .widgetList<PageView>(find.descendant(
          of: find.byKey(const Key('calendar')),
          matching: find.byType(PageView),
        ))
        .first;
    final initialPage = monthView.controller!.page!;

    await tester.tap(adjacentDate());
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final animatedPage = monthView.controller!.page!;
    expect(animatedPage, isNot(initialPage + direction));
    expect((animatedPage - initialPage).sign, direction.toDouble());
    await tester.pumpAndSettle();
    expect(monthView.controller!.page, initialPage + direction);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Шесть подходов цикла: единая геометрия и сжатие только по ширине',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 360,
            child: SetFlow(cycle: true, sets: [
              for (var i = 0; i < 6; i++)
                SetBoxData(
                    w: i == 5 ? 1000 : 100,
                    reps: i == 5 ? 100 : 10,
                    rir: i,
                    pct: 70),
            ]),
          ),
        ),
      ),
    ));
    expect(find.text('отказ'), findsOneWidget);
    expect(find.text('AMRAP'), findsNWidgets(2));
    expect(find.text('RIR 5+'), findsOneWidget);
    final labels = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(SetFlow),
          matching: find.byType(Text),
        ))
        .where((text) =>
            text.data == 'отказ' ||
            text.data == 'AMRAP' ||
            text.data == 'лёгк' ||
            text.data == 'размин' ||
            text.data?.startsWith('RIR') == true);
    expect(labels, hasLength(6));
    for (final label in labels) {
      expect(label.maxLines, 1);
      expect(label.softWrap, isFalse);
    }
    expect(
        find.descendant(
            of: find.byType(SetFlow), matching: find.byType(FittedBox)),
        findsNWidgets(6));
    final sizes = tester
        .widgetList<SetBox>(find.byType(SetBox))
        .map((box) => tester.getSize(find.byWidget(box)))
        .toList();
    expect(sizes, hasLength(6));
    for (final size in sizes.skip(1)) {
      expect(size, sizes.first);
    }
    for (final text in tester.widgetList<Text>(find.descendant(
        of: find.byType(SetValueText), matching: find.byType(Text)))) {
      expect(text.style?.fontSize, 13);
    }
    final valueHeight = tester.getRect(find.byType(SetValueText).first).height;
    for (var i = 1; i < 6; i++) {
      expect(
          tester.getRect(find.byType(SetValueText).at(i)).height, valueHeight);
    }
    final boxRect = tester.getRect(find.byType(SetBox).first);
    final pillRect = tester.getRect(find.byType(RirPill).first);
    expect(boxRect.bottom - pillRect.bottom, pillRect.left - boxRect.left);
    final container = tester.widget<Container>(find
        .descendant(
            of: find.byType(SetBox).first, matching: find.byType(Container))
        .first);
    expect((container.decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Редактор подхода сохраняет все четыре формата', (tester) async {
    for (final format in RecordFormat.values) {
      SetSheetResult? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showSetSheet(context,
                      mode: SetSheetMode.newSet, format: format);
                },
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Открыть'));
      await tester.pumpAndSettle();
      expect(find.text('Упражнение:'), findsOneWidget);
      await tester.tap(find.text('Сохранить подход'));
      await tester.pumpAndSettle();

      final set = result!.set!;
      expect(set.w, format.usesWeight ? 0.0 : isNull);
      expect(set.reps, format.usesReps ? 4 : 0);
      expect(set.durationSec, format.usesTime ? 60 : 0);
      expect(set.distanceM, format.usesDistance ? 5000.0 : 0);
    }
  });

  testWidgets('Клавиши сначала сворачиваются, затем сохраняется подход',
      (tester) async {
    SetSheetResult? result;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showSetSheet(context, mode: SetSheetMode.newSet);
            },
            child: const Text('Открыть'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('0 кг', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Сохранить'), findsOneWidget);
    expect(find.text('Сохранить подход'), findsNothing);

    await tester.tap(find.text('7'));
    await tester.pump();
    await tester.ensureVisible(find.text('Сохранить'));
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('Упражнение:'), findsOneWidget);
    expect(find.textContaining('7 кг', findRichText: true), findsOneWidget);
    expect(find.text('Сохранить подход'), findsOneWidget);

    await tester.tap(find.text('Сохранить подход'));
    await tester.pumpAndSettle();
    expect(result?.set?.w, 7);
  });

  testWidgets('Упражнение перетаскивается долгим нажатием', (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Добавить упражнение'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('muscle-group-chest')));
    await tester.pumpAndSettle();

    final exercise = appState.exerciseByName('Жим лёжа')!;
    final oldIndex = appState.exercises.indexOf(exercise);
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('Жим лёжа').last));
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveBy(const Offset(0, 180));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(appState.exercises.indexOf(exercise), isNot(oldIndex));
  });

  testWidgets('Поиск статистики фильтрует упражнения', (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Статистика'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('stats-search')), 'Жим');
    await tester.pumpAndSettle();
    expect(find.text('Жим лёжа'), findsOneWidget);
    expect(find.text('Приседания'), findsNothing);
  });

  testWidgets('Другой день цикла начинается только после подтверждения',
      (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    final cycle = appState.cycles.first;
    final oldDay = cycle.curDay;
    final nextDay = oldDay + 1;
    final oldTm = cycle.tm;
    final chip = find.text(dayChipLabel(cycle, nextDay)).first;
    // Выбор чипа — только просмотр, диалога нет, день цикла не меняется.
    await tester.tap(chip);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Вы уверены, что хотите начать день ${nextDay + 1}?'),
        findsNothing);
    expect(cycle.curDay, oldDay);
    // «Начать» при выбранном другом дне — предупреждение.
    await tester.tap(find.byKey(const Key('cycle-start-selected')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Вы уверены, что хотите начать день ${nextDay + 1}?'),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('future-day-no')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(cycle.curDay, oldDay);
    await tester.tap(find.byKey(const Key('cycle-start-selected')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('future-day-yes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(cycle.curDay, nextDay);
    expect(cycle.tm, oldTm);
  });

  testWidgets('Калькулятор учитывает запас по числу повторений',
      (tester) async {
    final cycle = appState.cycles.first..step = 2.5;
    SetSheetResult? result;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showSetSheet(context,
                  mode: SetSheetMode.tmCalc, cycle: cycle);
            },
            child: const Text('Открыть'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Применить'));
    await tester.pump();
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();
    final reps = cycle.bestR.clamp(0, 25);
    final expected = roundToStep(estimateOneRm(cycle.bestW, reps), cycle.step);
    expect(result!.tm, expected);
  });

  testWidgets('Редактор цикла: сохранение, обводка и равные отступы',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.byKey(const Key('cycle-edit')).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Расчётный разовый максимум'), findsOneWidget);
    expect(find.byIcon(Icons.help_outline), findsNWidgets(2));
    expect(find.byKey(const Key('cycle-save')), findsOneWidget);
    final list =
        tester.widget<ListView>(find.byKey(const Key('cycle-edit-list')));
    expect(list.padding?.resolve(TextDirection.ltr).bottom, 120);
    final addButton =
        tester.widget<TextButton>(find.byKey(const Key('cycle-add-set-0')));
    expect(addButton.style?.side?.resolve({})?.color, appState.accent);
    final cardRect = tester.getRect(find.byKey(const Key('cycle-day-card-0')));
    final addRect = tester.getRect(find.byKey(const Key('cycle-add-set-0')));
    expect(addRect.left - cardRect.left, 15);
    expect(cardRect.right - addRect.right, 15);
    // Внешний отступ карточки (12) не входит в её внутренний нижний отступ.
    expect(cardRect.bottom - addRect.bottom - 12, 15);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('cycle-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cycle-save')), findsNothing);
    expect(find.byKey(const Key('cycle-edit')).first, findsOneWidget);
  });

  testWidgets('Калькулятор весов плавно открывает таблицу без переполнения',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => showSetSheet(
              context,
              mode: SetSheetMode.newSet,
              initial: CycleSet(w: 100, reps: 4, rir: 3),
            ),
            child: const Text('Открыть'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calculator-button')), findsOneWidget);
    expect(find.byKey(const Key('rm-table')), findsNothing);

    await tester.tap(find.byKey(const Key('calculator-button')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('rm-table')), findsOneWidget);
    expect(find.byType(SlideTransition), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('20'), findsOneWidget);
    expect(find.text('~100 кг'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AMRAP: диалог с отсчётом показывается только два раза',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => showSetSheet(
              context,
              mode: SetSheetMode.editSet,
              initial: CycleSet(w: 100, reps: 5, rir: 3),
            ),
            child: const Text('Открыть'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(rirText(1), 'AMRAP');
    expect(rirText(5), 'лёгкий');
    expect(find.textContaining('примерно 1 повторение'), findsNothing);
    expect(find.textContaining('10+ повторений'), findsNothing);
    expect(find.textContaining('Столько повторений'), findsNothing);

    final slider = tester.getRect(find.byType(RirSlider));
    await tester.tapAt(Offset(
        slider.left + slider.width * 1.5 / 6, slider.top + slider.height / 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('amrap-notice')), findsOneWidget);
    final explanation =
        tester.widget<Text>(find.textContaining('Столько повторений'));
    expect(explanation.style?.color, AppColors.text);
    var button = tester
        .widget<FilledButton>(find.byKey(const Key('amrap-notice-dismiss')));
    expect(button.onPressed, isNull);
    expect(find.text('Больше не показывать (5)'), findsOneWidget);
    for (final seconds in [4, 3, 2, 1]) {
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Больше не показывать ($seconds)'), findsOneWidget);
    }
    await tester.pump(const Duration(seconds: 1));
    button = tester
        .widget<FilledButton>(find.byKey(const Key('amrap-notice-dismiss')));
    expect(button.onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('amrap-notice-dismiss')));
    await tester.pumpAndSettle();
    expect(appState.amrapNoticeCount, 1);
    expect(appState.amrapNoticeShown, isTrue);
    expect(find.byKey(const Key('amrap-notice')), findsNothing);

    await tester.tapAt(Offset(
        slider.left + slider.width * 2.5 / 6, slider.top + slider.height / 2));
    await tester.pump();
    await tester.tapAt(Offset(
        slider.left + slider.width * 1.5 / 6, slider.top + slider.height / 2));
    await tester.pump();
    expect(find.byKey(const Key('amrap-notice')), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.byKey(const Key('amrap-notice-dismiss')));
    await tester.pumpAndSettle();
    expect(appState.amrapNoticeCount, 2);

    await tester.tapAt(Offset(
        slider.left + slider.width * 2.5 / 6, slider.top + slider.height / 2));
    await tester.pump();
    await tester.tapAt(Offset(
        slider.left + slider.width * 1.5 / 6, slider.top + slider.height / 2));
    await tester.pump();
    expect(find.byKey(const Key('amrap-notice')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Редактирование AMRAP-подхода сразу показывает пояснение',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => showSetSheet(
              context,
              mode: SetSheetMode.editSet,
              initial: CycleSet(w: 100, reps: 5, rir: 1),
            ),
            child: const Text('Открыть'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('amrap-notice')), findsOneWidget);
    expect(find.text('Больше не показывать (5)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('Прокрутка дневника не сбрасывается после смены вкладки',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final today = DateTime.now();
    for (final exercise in appState.exercises.take(8)) {
      appState.addEntry(today, exercise.nameRu,
          exerciseId: exercise.id,
          presetSets: [DiarySet(w: 100, reps: 5)],
          notify: false);
    }
    appState.startCycleDay(appState.cycles.first);
    appState.tabIndex = 2;
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.pumpAndSettle();
    expect(appState.lastAddedEntryId, isNull);
    expect(appState.lastAddedEntryDate, isNull);

    final title = find.text('Тренировка — сегодня');
    final before = tester.getTopLeft(title).dy;
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(title).dy, closeTo(before, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Дневник сохраняет день и возвращается к его неделе',
      (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final selected = now.weekday < DateTime.sunday
        ? now.add(const Duration(days: 1))
        : now.subtract(const Duration(days: 1));
    final day = find.descendant(
        of: find.byKey(const Key('calendar')),
        matching: find.text('${selected.day}'));
    await tester.tap(day);
    await tester.pumpAndSettle();
    final title = find.text(workoutDateTitle(selected));
    expect(title, findsOneWidget);

    await tester.drag(find.byKey(const Key('calendar')), const Offset(-320, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();

    expect(title, findsOneWidget);
    expect(
        find.descendant(
          of: find.byKey(const Key('calendar')),
          matching: find.byWidgetPredicate((widget) =>
              widget is Text &&
              widget.data == '${selected.day}' &&
              widget.style?.color == Colors.black),
        ),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Карточки статистики не переполняются на экране телефона',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final exercise = appState.exerciseByName('Приседания')!;
    await tester.pumpWidget(MaterialApp(
      home: StatsDetailScreen(exerciseId: exercise.id, name: exercise.nameRu),
    ));
    await tester.pumpAndSettle();
    expect(find.text('за всё время'), findsWidgets);
    expect(find.text('Максимальный расчётный разовый максимум'), findsWidgets);
    expect(find.text('Максимальный объём (тоннаж) тренировки'), findsOneWidget);
    final maxWeightTitle = find.text('Максимальный сделанный вес');
    expect(maxWeightTitle, findsOneWidget);
    expect(tester.widget<Text>(maxWeightTitle).maxLines, 2);
    expect(find.text('140 кг × 5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Анимация конца цикла: дробный вес, огонёк и единицы',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 260,
            child: CelebrateAnim(oldTm: 120, step: 2.5, onReady: () {}),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    // 120 → 122,5 кг: все символы на месте, включая запятую и дробную часть.
    expect(find.text(','), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text(' кг'), findsOneWidget);
    expect(find.text('🔥 '), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Анимация заранее дополняет целый вес дробным нулём',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body:
            Center(child: CelebrateAnim(oldTm: 125, step: 2.5, onReady: () {})),
      ),
    ));
    await tester.pump();
    // 125 → 127,5: старое значение сразу занимает те же разряды — 125,0.
    expect(find.text('0'), findsOneWidget);
    expect(find.text(','), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('5'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Интерфейс занимает весь экран устройства без масштабирования',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2316);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    appState.interfaceSize = 'standard';
    await tester.pumpWidget(const WorkoutTrackerApp());

    final rect = tester.getRect(find.byType(MainShell));
    expect(rect.left, 0);
    expect(rect.top, 0);
    expect(rect.width, 360);
    expect(rect.height, 772);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Свайп недели не меняет выбранный день', (tester) async {
    await tester.pumpWidget(const WorkoutTrackerApp());
    await tester.tap(find.text('Дневник'));
    await tester.pumpAndSettle();
    final title = find.text('Тренировка — сегодня');
    expect(title, findsOneWidget);
    await tester.drag(find.byKey(const Key('calendar')), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(title, findsOneWidget);
    expect(tester.widget<Text>(title).style?.fontSize, 13.5);
    expect(tester.takeException(), isNull);
  });

  test('Первый запуск открывает циклы, следующие — дневник', () {
    expect(startupTab(false, null), 0);
    expect(startupTab(true, null), 2);
    expect(startupTab(false, '4'), 4);
  });

  test('Заголовок тренировки: сегодня без года, другая дата с годом', () {
    final now = DateTime(2026, 12, 1, 20);
    expect(workoutDateTitle(DateTime(2026, 12, 1), now: now),
        'Тренировка — сегодня');
    expect(workoutDateTitle(DateTime(2026, 11, 30), now: now),
        'Тренировка — 30 ноября 2026');
  });
}
