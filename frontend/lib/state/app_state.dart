import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';

String languageForLocale(Locale locale) =>
    locale.languageCode == 'ru' ? 'ru' : 'en';

class FinishResult {
  final double oldTm;
  final double step;
  const FinishResult(this.oldTm, this.step);
}

/// Единое состояние локального приложения. Все операции доступны офлайн.
class AppState extends ChangeNotifier {
  final List<Exercise> exercises = [];
  final List<Cycle> cycles = [];
  final List<WorkoutTemplate> templates = [];
  final Map<String, List<DiaryEntry>> log = {};
  Color accent = AppColors.accentOrange;
  String language = 'ru';
  String interfaceSize = 'standard';
  WeightUnit weightUnit = WeightUnit.kg;
  DistanceUnit distanceUnit = DistanceUnit.km;
  int amrapNoticeCount = 0;
  bool get amrapNoticeShown => amrapNoticeCount > 0;
  set amrapNoticeShown(bool value) => amrapNoticeCount = value ? 1 : 0;
  bool hasLaunched = false;
  int tabIndex = 0;
  String? lastAddedEntryId;
  DateTime? lastAddedEntryDate;
  String? progressionPendingEntryId;

  MapEntry<DateTime, DiaryEntry>? get progressionPendingEntry {
    for (final entry in log.entries) {
      for (final diaryEntry in entry.value) {
        if (diaryEntry.id == progressionPendingEntryId) {
          return MapEntry(DateTime.parse(entry.key), diaryEntry);
        }
      }
    }
    return null;
  }

  /// Чистое начальное состояние новой установки: стандартный каталог
  /// упражнений остаётся, а дневник, циклы и программы пусты.
  void initializeDefaults() {
    exercises
      ..clear()
      ..addAll(defaultExercises());
    cycles.clear();
    templates.clear();
    log.clear();
    progressionPendingEntryId = null;
  }

  /// Демонстрационные данные для тестов и отдельных сценариев разработки.
  void seed() {
    initializeDefaults();
    // Дополнительные названия нужны только демонстрационным сценариям тестов.
    exercises.insertAll(0, [
      Exercise(nameRu: 'Приседания', primaryMuscles: ['quads'], isCustom: true),
      Exercise(
          nameRu: 'Подтягивания', primaryMuscles: ['lats'], isCustom: true),
      Exercise(nameRu: 'Бицепс со штангой', primaryMuscles: ['biceps']),
      Exercise(
          nameRu: 'Бег',
          format: RecordFormat.timeDistance,
          primaryMuscles: ['cardio']),
    ]);
    for (final (name, bestW, bestR, tm, step, curDay) in [
      ('Приседания', 140.0, 5, 163.0, 5.0, 1),
      ('Жим лёжа', 100.0, 6, 120.0, 2.5, 0),
      ('Становая тяга', 180.0, 3, 195.0, 5.0, 3),
    ]) {
      cycles.add(Cycle(
        name: name,
        bestW: bestW,
        bestR: bestR,
        tm: tm,
        step: step,
        curDay: curDay,
        days: tmpl531days(),
      ));
    }
    final today = DateTime.now();
    void mk(int daysAgo, String name, List<List<num>> sets,
        [String? cycleId, int? dayIdx]) {
      final exercise = exerciseByName(name);
      final k = dkey(today.subtract(Duration(days: daysAgo)));
      (log[k] ??= []).add(DiaryEntry(
        exerciseId: exercise?.id,
        name: name,
        recordFormat: exercise?.format ?? RecordFormat.weightReps,
        cycleId: cycleId,
        dayIdx: dayIdx,
        done: true,
        sets: [
          for (final s in sets)
            DiarySet(
              w: s[0].toDouble(),
              reps: s[1].toInt(),
              rir: s[2].toInt(),
              durationSec: s.length > 3 ? s[3].toInt() : 0,
              distanceM: s.length > 4 ? s[4].toDouble() : 0,
            )
        ],
      ));
    }

    const benchW = [
      92.0,
      95,
      95,
      97.5,
      100,
      100,
      102.5,
      105,
      105,
      107.5,
      110,
      112.5,
      115,
      117.5
    ];
    for (var i = 0; i < benchW.length; i++) {
      mk(60 - i * 4, 'Жим лёжа', [
        [benchW[i], 5, 2],
        [benchW[i], 5, 2],
        [benchW[i], 4, 1]
      ]);
    }
    const squatW = [115.0, 120, 122.5, 125, 127.5, 130, 132.5, 135, 137.5, 140];
    for (var i = 0; i < squatW.length; i++) {
      mk(55 - i * 5, 'Приседания', [
        [squatW[i], 5, 2],
        [squatW[i], 5, 1],
        [squatW[i], 4, 1]
      ]);
    }
    const pullR = [6, 7, 7, 8, 8, 9];
    for (var i = 0; i < pullR.length; i++) {
      mk(40 - i * 6, 'Подтягивания', [
        [0, pullR[i], 2],
        [0, pullR[i] - 1, 1]
      ]);
    }
    mk(
        0,
        'Жим лёжа',
        [
          [60, 10, 5],
          [114, 3, 2],
          [114, 3, 2]
        ],
        cycles[1].id,
        0);
  }

  Exercise? exerciseById(String? id) {
    if (id == null) return null;
    for (final e in exercises) {
      if (e.id == id) return e;
    }
    return null;
  }

  Exercise? exerciseByName(String name) {
    for (final e in exercises) {
      if (e.nameRu == name || e.nameEn == name) return e;
    }
    return null;
  }

  String exerciseName(String exerciseId, [String? fallback]) =>
      exerciseById(exerciseId)?.name(language) ?? fallback ?? '';

  double weightFromKg(double kg) => kgToDisplay(kg, weightUnit);
  double weightForDisplay(double kg) {
    final value = weightFromKg(kg);
    return weightUnit == WeightUnit.lb ? value.roundToDouble() : value;
  }

  double weightToKg(double value) => displayToKg(value, weightUnit);
  double distanceFromMeters(double meters) =>
      metersToDisplay(meters, distanceUnit);
  double distanceToMeters(double value) => displayToMeters(value, distanceUnit);
  String get weightLabel => weightUnitLabel(weightUnit, language);
  String get distanceLabel => distanceUnitLabel(distanceUnit, language);

  void setAccent(Color c) {
    accent = c;
    notifyListeners();
  }

  void setLanguage(String value) {
    language = value;
    notifyListeners();
  }

  void setWeightUnit(WeightUnit value) {
    weightUnit = value;
    notifyListeners();
  }

  void setDistanceUnit(DistanceUnit value) {
    distanceUnit = value;
    notifyListeners();
  }

  void setInterfaceSize(String value) {
    interfaceSize = value == 'large' ? 'large' : 'standard';
    notifyListeners();
  }

  void goToTab(int i) {
    if (tabIndex == i) return;
    tabIndex = i;
    notifyListeners();
  }

  void touch() => notifyListeners();

  void dismissAmrapNotice() {
    if (amrapNoticeCount < 2) amrapNoticeCount++;
    notifyListeners();
  }

  Exercise saveExercise(Exercise exercise) {
    final index = exercises.indexWhere((e) => e.id == exercise.id);
    if (index < 0) {
      exercises.add(exercise);
    } else {
      exercises[index] = exercise;
    }
    notifyListeners();
    return exercise;
  }

  void archiveExercise(Exercise exercise) {
    exercise.archived = true;
    notifyListeners();
  }

  void moveExercise(Exercise exercise, Exercise target, bool after) {
    exercises.removeWhere((e) => e.id == exercise.id);
    var index = exercises.indexWhere((e) => e.id == target.id);
    if (index < 0) index = exercises.length;
    exercises.insert(after ? index + 1 : index, exercise);
    notifyListeners();
  }

  void moveCycle(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    cycles.insert(newIndex, cycles.removeAt(oldIndex));
    notifyListeners();
  }

  Cycle? cycleById(String? id) {
    if (id == null) return null;
    for (final c in cycles) {
      if (c.id == id) return c;
    }
    return null;
  }

  Cycle addCycle(String exerciseIdOrName, {CycleTemplateKind? template}) {
    final exercise =
        exerciseById(exerciseIdOrName) ?? exerciseByName(exerciseIdOrName);
    if (exercise == null) throw ArgumentError('Неизвестное упражнение');
    if (exercise.format != RecordFormat.weightReps) {
      throw ArgumentError(
          'Силовой цикл доступен только для формата «вес + повторения»');
    }
    final kind = template ??
        (mainCycleExercises.contains(exercise.nameRu)
            ? CycleTemplateKind.wendler
            : CycleTemplateKind.wave);
    final c = Cycle(
      exerciseId: exercise.id,
      name: exercise.nameRu,
      bestW: 0,
      bestR: 0,
      tm: 0,
      step: exercise.defaultStepKg,
      days: switch (kind) {
        CycleTemplateKind.wave => waveCycleDays(),
        CycleTemplateKind.wendler => tmpl531days(),
        CycleTemplateKind.custom => <CycleDay>[],
      },
    );
    cycles.add(c);
    notifyListeners();
    return c;
  }

  void deleteCycle(Cycle c) {
    for (final entries in log.values) {
      for (final entry in entries) {
        if (entry.cycleId != c.id) continue;
        entry.cycleId = null;
        entry.bumped = false;
        if (progressionPendingEntryId == entry.id) {
          progressionPendingEntryId = null;
        }
      }
    }
    cycles.removeWhere((x) => x.id == c.id);
    notifyListeners();
  }

  WorkoutTemplate saveTemplate(WorkoutTemplate template) {
    final index = templates.indexWhere((t) => t.id == template.id);
    if (index < 0) {
      templates.add(template);
    } else {
      templates[index] = template;
    }
    notifyListeners();
    return template;
  }

  void deleteTemplate(WorkoutTemplate template) {
    templates.removeWhere((t) => t.id == template.id);
    notifyListeners();
  }

  List<DiaryEntry> entriesOf(DateTime date) => log[dkey(date)] ??= [];

  /// Значения для нового подхода вне цикла: тот же номер подхода на последней
  /// тренировке этого упражнения, а при его отсутствии — предыдущий подход дня.
  CycleSet? suggestedSet(DiaryEntry entry, int setIndex, DateTime date) {
    if (entry.cycleId != null) return null;
    final selectedKey = dkey(date);
    final dates = log.keys
        .where((key) => key.compareTo(selectedKey) < 0)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    DiarySet? previousSet;
    search:
    for (final key in dates) {
      final entries = log[key]!;
      for (final previous in entries.reversed) {
        if (previous.cycleId != null ||
            (previous.exerciseId != entry.exerciseId &&
                previous.name != entry.name)) {
          continue;
        }
        if (previous.sets.length > setIndex) {
          previousSet = previous.sets[setIndex];
        }
        break search;
      }
    }
    if (previousSet == null && setIndex > 0 && entry.sets.length >= setIndex) {
      previousSet = entry.sets[setIndex - 1];
    }
    if (previousSet == null) return null;
    return CycleSet(
        w: previousSet.w,
        reps: previousSet.reps,
        rir: previousSet.rir,
        durationSec: previousSet.durationSec,
        distanceM: previousSet.distanceM);
  }

  DiarySet? heaviestSetLastMonth(Cycle cycle, {DateTime? now}) {
    final end = now ?? DateTime.now();
    final today = DateTime(end.year, end.month, end.day);
    final cutoff = today.subtract(const Duration(days: 30));
    DiarySet? best;
    for (final MapEntry(key: key, value: entries) in log.entries) {
      final date = DateTime.tryParse(key);
      if (date == null || date.isBefore(cutoff) || date.isAfter(today)) {
        continue;
      }
      for (final entry in entries) {
        if (entry.recordFormat != RecordFormat.weightReps ||
            (entry.exerciseId != cycle.exerciseId &&
                !(entry.exerciseId.isEmpty && entry.name == cycle.name))) {
          continue;
        }
        for (final set in entry.sets) {
          if (!set.planned && (best == null || set.w > best.w)) best = set;
        }
      }
    }
    return best;
  }

  int completedCycleStreak(Cycle cycle, {DateTime? now}) {
    final end = now ?? DateTime.now();
    final today = DateTime(end.year, end.month, end.day);
    final activities = <(DateTime, DiaryEntry)>[];
    for (final MapEntry(key: key, value: entries) in log.entries) {
      final date = DateTime.tryParse(key);
      if (date == null || date.isAfter(today)) continue;
      for (final entry in entries) {
        if (entry.exerciseId == cycle.exerciseId ||
            (entry.exerciseId.isEmpty && entry.name == cycle.name)) {
          activities.add((date, entry));
        }
      }
    }
    if (activities.isEmpty) return 0;
    activities.sort((a, b) => a.$1.compareTo(b.$1));
    if (today.difference(activities.last.$1).inDays > 14) return 0;

    var completed = 0;
    DateTime? previous;
    for (final (date, entry) in activities) {
      if (previous != null && date.difference(previous).inDays > 14) {
        completed = 0;
      }
      if (entry.done &&
          entry.cycleId == cycle.id &&
          entry.dayIdx == cycle.days.length - 1) {
        completed++;
      }
      previous = date;
    }
    return completed;
  }

  /// Последний сохранённый подход показывается рядом с расчётным максимумом.
  /// Сам расчётный максимум и веса цикла при этом не пересчитываются.
  void recordSavedSet(DiaryEntry entry, DiarySet set) {
    if (entry.recordFormat == RecordFormat.weightReps && !set.planned) {
      Cycle? cycle = cycleById(entry.cycleId);
      if (cycle == null) {
        for (final candidate in cycles) {
          if (candidate.exerciseId == entry.exerciseId ||
              (entry.exerciseId.isEmpty && candidate.name == entry.name)) {
            cycle = candidate;
            break;
          }
        }
      }
      if (cycle != null) {
        cycle.bestW = set.w;
        cycle.bestR = set.reps;
      }
    }
    notifyListeners();
  }

  /// Мышечные группы, задействованные в записи дня (по основным мышцам).
  Set<String> entryMuscleGroups(DiaryEntry entry) {
    final exercise =
        exerciseById(entry.exerciseId) ?? exerciseByName(entry.name);
    if (exercise == null) return {};
    final groups = <String>{};
    for (final group in muscleCatalog) {
      final codes = group.muscles.map((m) => m.code);
      if (exercise.primaryMuscles.any(codes.contains)) groups.add(group.code);
    }
    return groups;
  }

  /// Уникальные группы мышц дня в порядке каталога — для точек календаря.
  List<String> dayMuscleGroups(DateTime date) {
    final entries = log[dkey(date)];
    if (entries == null || entries.isEmpty) return const [];
    final groups = <String>{};
    for (final entry in entries) {
      groups.addAll(entryMuscleGroups(entry));
    }
    return [
      for (final group in muscleCatalog)
        if (groups.contains(group.code)) group.code
    ];
  }

  DiaryEntry addEntry(
    DateTime date,
    String name, {
    String? exerciseId,
    RecordFormat? recordFormat,
    String? cycleId,
    int? dayIdx,
    String? templateItemId,
    List<DiarySet>? presetSets,
    bool notify = true,
  }) {
    final exercise = exerciseById(exerciseId) ?? exerciseByName(name);
    final e = DiaryEntry(
      exerciseId: exercise?.id ?? exerciseId,
      name: exercise?.nameRu ?? name,
      recordFormat: recordFormat ?? exercise?.format ?? RecordFormat.weightReps,
      cycleId: cycleId,
      dayIdx: dayIdx,
      templateItemId: templateItemId,
      sets: presetSets ?? [],
    );
    entriesOf(date).add(e);
    if (notify) {
      lastAddedEntryId = e.id;
      lastAddedEntryDate = DateTime(date.year, date.month, date.day);
      notifyListeners();
    }
    return e;
  }

  void consumeLastAddedEntry() {
    lastAddedEntryId = null;
    lastAddedEntryDate = null;
  }

  void startCycleDay(Cycle c) {
    if (c.days.isEmpty) return;
    addEntry(
      DateTime.now(),
      c.name,
      exerciseId: c.exerciseId,
      recordFormat: RecordFormat.weightReps,
      cycleId: c.id,
      dayIdx: c.curDay,
      presetSets: [
        for (final s in c.days[c.curDay].sets)
          DiarySet(
              w: setWeight(c, s),
              reps: s.reps,
              rir: cycleSetRir(c, s),
              planned: true),
      ],
    );
    goToTab(2);
  }

  void applyTemplate(WorkoutTemplate template, DateTime date) {
    for (final item in template.items) {
      final exercise = exerciseById(item.exerciseId);
      if (exercise == null) continue;
      addEntry(
        date,
        exercise.nameRu,
        exerciseId: exercise.id,
        recordFormat: exercise.format,
        templateItemId: item.id,
        presetSets: [
          for (final s in item.sets)
            DiarySet(
              w: s.w,
              reps: s.reps,
              rir: s.rir,
              durationSec: s.durationSec,
              distanceM: s.distanceM,
              planned: true,
            )
        ],
        notify: false,
      );
    }
    notifyListeners();
  }

  bool _hasLater(DiaryEntry e, Cycle c) =>
      log.values.expand((x) => x).any((x) =>
          !identical(x, e) &&
          x.cycleId == c.id &&
          x.dayIdx != null &&
          x.dayIdx! > (e.dayIdx ?? -1));

  void _bump(Cycle c, double dir) {
    c.tm += c.step * dir;
    c.wOffset += c.step * dir;
    for (final d in c.days) {
      for (final s in d.sets) {
        if (s.w != null) {
          s.w = ((s.w! + c.step * dir) * 100).roundToDouble() / 100;
        }
      }
    }
  }

  FinishResult? finishEntry(DiaryEntry e) {
    e.sets.removeWhere((s) => s.planned);
    e.done = true;
    FinishResult? res;
    final c = cycleById(e.cycleId);
    if (c != null && c.days.isNotEmpty && e.dayIdx == c.curDay) {
      if (c.curDay >= c.days.length - 1) {
        res = FinishResult(c.tm, c.step);
        progressionPendingEntryId = e.id;
      } else {
        c.curDay++;
      }
    }
    notifyListeners();
    return res;
  }

  void resolveCycleProgression(DiaryEntry e, {required bool increase}) {
    if (progressionPendingEntryId != e.id) return;
    final c = cycleById(e.cycleId);
    if (c != null) {
      if (increase) {
        _bump(c, 1);
        e.bumped = true;
      }
      c.curDay = 0;
    }
    progressionPendingEntryId = null;
    notifyListeners();
  }

  void keepCycleWeight(DiaryEntry e) =>
      resolveCycleProgression(e, increase: false);

  void undoFinish(DiaryEntry e) {
    e.done = false;
    final wasPending = progressionPendingEntryId == e.id;
    if (wasPending) progressionPendingEntryId = null;
    final c = cycleById(e.cycleId);
    if (c != null && !_hasLater(e, c)) {
      if (e.bumped) {
        _bump(c, -1);
        c.curDay = e.dayIdx!;
        e.bumped = false;
      } else if (wasPending ||
          c.curDay == (e.dayIdx ?? -2) + 1 ||
          (c.curDay == 0 && e.dayIdx == c.days.length - 1)) {
        c.curDay = e.dayIdx!;
      }
    }
    notifyListeners();
  }

  void deleteEntry(DateTime date, DiaryEntry e) {
    entriesOf(date).removeWhere((x) => x.id == e.id);
    final wasPending = progressionPendingEntryId == e.id;
    if (wasPending) progressionPendingEntryId = null;
    final c = cycleById(e.cycleId);
    if (c != null && !_hasLater(e, c)) {
      if (e.bumped) {
        _bump(c, -1);
        c.curDay = e.dayIdx!;
      } else if (wasPending ||
          c.curDay == (e.dayIdx ?? -2) + 1 ||
          (c.curDay == 0 && e.dayIdx == c.days.length - 1)) {
        c.curDay = e.dayIdx!;
      }
    }
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': 3,
        'exercises': [for (final e in exercises) e.toJson()],
        'cycles': [for (final c in cycles) c.toJson()],
        'templates': [for (final t in templates) t.toJson()],
        'log': log.map((k, v) => MapEntry(k, [for (final e in v) e.toJson()])),
        'accent': accent.toARGB32(),
        'language': language,
        'interfaceSize': interfaceSize,
        'amrapNoticeShown': amrapNoticeShown,
        'amrapNoticeCount': amrapNoticeCount,
        'hasLaunched': hasLaunched,
        'progressionPendingEntryId': progressionPendingEntryId,
        'weightUnit': weightUnit.name,
        'distanceUnit': distanceUnit.name,
      };

  void loadJson(Map<String, dynamic> j) {
    const legacyNames = {
      'Жим штанги лежа': 'Жим лёжа',
      'Жим штанги лежа · накл': 'Жим лёжа · накл',
      'Армейский жим': 'Жим стоя',
      'Жим штанги сидя': 'Жим сидя',
      'Жим штанги сидя в тренажере Смита': 'Жим сидя в тренажере Смита',
      'Жим штанги узким хватом': 'Жим лёжа узким хватом',
    };
    final previous = [
      for (final raw in j['exercises'] as List? ?? const [])
        Exercise.fromJson(Map<String, dynamic>.from(raw as Map)),
    ];
    final defaults = defaultExercises();
    final defaultById = {for (final e in defaults) e.id: e};
    String? canonicalId(Exercise e) {
      if (e.isCustom) return null;
      final id = exerciseIdForName(legacyNames[e.nameRu] ?? e.nameRu);
      return defaultById.containsKey(id) ? id : null;
    }

    final idRemap = <String, String>{
      for (final e in previous)
        if (canonicalId(e) != null) e.id: canonicalId(e)!,
    };
    exercises.clear();
    final restoredDefaults = <String>{};
    for (final old in previous) {
      final id = canonicalId(old);
      if (id != null) {
        if (!restoredDefaults.add(id)) continue;
        final exercise = defaultById[id]!;
        exercise.archived = old.archived;
        exercise.favorite = old.favorite;
        if (old.nameRu == exercise.nameRu) exercise.nameEn = old.nameEn;
        exercises.add(exercise);
      } else if (!exercises.any((e) => e.id == old.id)) {
        exercises.add(old);
      }
    }
    for (final exercise in defaults) {
      if (!exercises.any((e) => e.id == exercise.id)) exercises.add(exercise);
    }
    // Одноразовая миграция порядка: становая открывает раздел ног.
    if ((j['schemaVersion'] as int? ?? 0) < 3) {
      final deadlift = exerciseByName('Становая тяга');
      if (deadlift != null) {
        final oldIndex = exercises.indexOf(deadlift);
        exercises.removeAt(oldIndex);
        final firstLeg = exercises.indexWhere(
            (exercise) => exercise.primaryMuscles.contains('quads'));
        exercises.insert(firstLeg < 0 ? oldIndex : firstLeg, deadlift);
      }
    }

    cycles
      ..clear()
      ..addAll([
        for (final c in j['cycles'] as List? ?? const []) Cycle.fromJson(c)
      ]);
    final rawLog = j['log'] as Map? ?? const {};
    log
      ..clear()
      ..addAll(rawLog.map((k, v) => MapEntry(
          k.toString(), [for (final e in v as List) DiaryEntry.fromJson(e)])));
    templates
      ..clear()
      ..addAll([
        for (final t in j['templates'] as List? ?? const [])
          WorkoutTemplate.fromJson(t)
      ]);

    // Переименования сохраняют связи старых циклов, записей и программ.
    for (final cycle in cycles) {
      cycle.exerciseId = idRemap[cycle.exerciseId] ?? cycle.exerciseId;
      final exercise =
          exerciseById(cycle.exerciseId) ?? exerciseByName(cycle.name);
      if (exercise != null) {
        cycle.exerciseId = exercise.id;
        cycle.name = exercise.nameRu;
      }
      // Пользовательские изменения не трогаем: обновляем только целиком
      // сохранившиеся старые варианты стандартных шаблонов.
      if (mainCycleExercises.contains(cycle.name)) {
        if (hasLegacyTmpl531Days(cycle)) cycle.days = tmpl531days();
      } else if (hasLegacyWaveCycleDays(cycle)) {
        cycle.days = waveCycleDays();
      }
    }
    final cycleIds = cycles.map((cycle) => cycle.id).toSet();
    for (final entries in log.values) {
      for (final entry in entries) {
        entry.exerciseId = idRemap[entry.exerciseId] ?? entry.exerciseId;
        final exercise =
            exerciseById(entry.exerciseId) ?? exerciseByName(entry.name);
        if (exercise != null) {
          entry.exerciseId = exercise.id;
          entry.name = exercise.nameRu;
          if (j['schemaVersion'] == null) entry.recordFormat = exercise.format;
        }
        if (entry.cycleId != null && !cycleIds.contains(entry.cycleId)) {
          entry.cycleId = null;
          entry.bumped = false;
        }
      }
    }
    for (final template in templates) {
      for (final item in template.items) {
        item.exerciseId = idRemap[item.exerciseId] ?? item.exerciseId;
      }
    }
    progressionPendingEntryId = j['progressionPendingEntryId']?.toString();
    final pending = progressionPendingEntry;
    final pendingCycle =
        pending == null ? null : cycleById(pending.value.cycleId);
    if (pending == null ||
        !pending.value.done ||
        pendingCycle == null ||
        pendingCycle.days.isEmpty ||
        pending.value.dayIdx != pendingCycle.days.length - 1 ||
        pendingCycle.curDay != pending.value.dayIdx) {
      progressionPendingEntryId = null;
    }
    // Единый фирменный акцент; старые пользовательские цвета игнорируем.
    accent = AppColors.accentOrange;
    language = j['language'] as String? ?? 'ru';
    interfaceSize = j['interfaceSize'] as String? ?? 'standard';
    amrapNoticeCount = ((j['amrapNoticeCount'] as num?)?.toInt() ??
            ((j['amrapNoticeShown'] as bool? ?? false) ? 1 : 0))
        .clamp(0, 2);
    // Существующие пользователи уже прошли первый запуск приложения.
    hasLaunched = j['hasLaunched'] as bool? ?? true;
    weightUnit = WeightUnit.values.firstWhere((u) => u.name == j['weightUnit'],
        orElse: () => WeightUnit.kg);
    distanceUnit = DistanceUnit.values.firstWhere(
        (u) => u.name == j['distanceUnit'],
        orElse: () => DistanceUnit.km);
  }
}

final AppState appState = AppState()..initializeDefaults();
