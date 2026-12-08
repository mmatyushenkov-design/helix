import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/storage/file_storage_io.dart';
import 'package:workout_tracker_frontend/storage/local_database.dart';
import 'package:workout_tracker_frontend/storage/local_store_io.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('SQLite: нормализованный снапшот сохраняется и восстанавливается',
      () async {
    final db = LocalDatabase(
        factory: databaseFactoryFfi, databasePath: inMemoryDatabasePath);
    final state = AppState()..seed();
    final uniqueExerciseIds = <String>{};
    state.exercises.removeWhere((e) => !uniqueExerciseIds.add(e.id));
    state.exercises.first.favorite = true;
    state.moveExercise(state.exercises.first, state.exercises[2], true);
    state.moveCycle(0, 2);
    state.hasLaunched = true;
    state.amrapNoticeCount = 2;
    final pendingCycle = state.cycles.first;
    pendingCycle.curDay = pendingCycle.days.length - 1;
    final pendingEntry = state.addEntry(
        DateTime(2026, 12, 7), pendingCycle.name,
        exerciseId: pendingCycle.exerciseId,
        cycleId: pendingCycle.id,
        dayIdx: pendingCycle.curDay,
        presetSets: [DiarySet(w: 100, reps: 1, rir: 0)]);
    state.finishEntry(pendingEntry);
    await db.writeSnapshot(state.toJson());

    final snapshot = await db.readSnapshot();
    expect(snapshot, isNotNull);
    final restored = AppState()..seed();
    restored.loadJson(snapshot!);
    expect(restored.cycles.length, state.cycles.length);
    expect(restored.cycles.first.days.first.sets.length, 3);
    expect(restored.cycles.first.days[2].sets.last.rir, 1);
    expect(restored.cycles.first.days[2].sets.last.amrap, isTrue);
    expect(restored.cycles.first.days[2].sets.last.toJson(),
        isNot(contains('amrap')));
    expect(restored.log.length, state.log.length);
    expect(restored.accent.toARGB32(), state.accent.toARGB32());
    expect(
        restored.exercises.map((e) => e.id), state.exercises.map((e) => e.id));
    expect(restored.cycles.map((c) => c.id), state.cycles.map((c) => c.id));
    expect(
        restored.exercises
            .singleWhere((e) => e.id == state.exercises[2].id)
            .favorite,
        isTrue);
    expect(restored.hasLaunched, isTrue);
    expect(restored.amrapNoticeCount, 2);
    expect(restored.progressionPendingEntryId, pendingEntry.id);
    expect(restored.progressionPendingEntry?.value.id, pendingEntry.id);

    final rawDb = await db.open();
    expect((await rawDb.query('cycles')).length, state.cycles.length);
    expect((await rawDb.query('workout_entries')).isNotEmpty, isTrue);
    expect((await rawDb.query('workout_sets')).isNotEmpty, isTrue);
    expect((await rawDb.query('exercises')).length, greaterThanOrEqualTo(3));
    await db.close();
  });

  test('Удаление цикла сохраняет дневник и очищает битые связи', () async {
    final state = AppState()..initializeDefaults();
    final cycle = state.addCycle('Жим лёжа');
    final date = DateTime(2026, 12, 7);
    final entry = state.addEntry(date, cycle.name,
        exerciseId: cycle.exerciseId,
        cycleId: cycle.id,
        dayIdx: 2,
        presetSets: [DiarySet(w: 100, reps: 5, rir: 3)]);
    entry.done = true;
    entry.bumped = true;
    final broken = state.toJson();
    broken['cycles'] = <Map<String, dynamic>>[];

    state.deleteCycle(cycle);
    expect(state.entriesOf(date).single, same(entry));
    expect(entry.cycleId, isNull);
    expect(entry.dayIdx, 2);
    expect(entry.bumped, isFalse);
    final replacement = state.addCycle('Жим лёжа');
    expect(entry.cycleId, isNot(replacement.id));

    final recovered = AppState()..loadJson(broken);
    expect(recovered.entriesOf(date).single.cycleId, isNull);

    final db = LocalDatabase(
        factory: databaseFactoryFfi, databasePath: inMemoryDatabasePath);
    await db.writeSnapshot(broken);
    final snapshot = await db.readSnapshot();
    expect(snapshot, isNotNull);
    final restored = AppState()..loadJson(snapshot!);
    expect(restored.entriesOf(date).single.sets.single.w, 100);
    expect(restored.entriesOf(date).single.cycleId, isNull);
    await db.close();
  });

  test('Инкрементальная запись меняет только выбранную тренировку', () async {
    final state = AppState()..initializeDefaults();
    state.addCycle('Жим лёжа');
    final otherCycle = state.addCycle('Жим стоя');
    final firstEntry = state.addEntry(DateTime(2026, 12, 6), 'Жим лёжа',
        presetSets: [DiarySet(w: 100, reps: 5, rir: 3)]);
    final otherEntry = state.addEntry(DateTime(2026, 12, 7), 'Жим стоя',
        presetSets: [DiarySet(w: 60, reps: 5, rir: 3)]);
    final previous = state.toJson();
    final db = LocalDatabase(
        factory: databaseFactoryFfi, databasePath: inMemoryDatabasePath);
    await db.writeSnapshot(previous, rawValue: jsonEncode(previous));
    final raw = await db.open();
    const sentinel = 'unchanged';
    await raw.update('cycles', {'updated_at': sentinel});
    await raw.update('workout_entries', {'updated_at': sentinel});

    firstEntry.sets.single.reps = 8;
    final current = state.toJson();
    await db.writeIncremental(previous, current, rawValue: jsonEncode(current));

    final cycles = await raw.query('cycles',
        where: 'id = ?', whereArgs: [otherCycle.id], limit: 1);
    final entries = await raw.query('workout_entries',
        where: 'id = ?', whereArgs: [otherEntry.id], limit: 1);
    final changed = await raw.query('workout_entries',
        where: 'id = ?', whereArgs: [firstEntry.id], limit: 1);
    expect(cycles.single['updated_at'], sentinel);
    expect(entries.single['updated_at'], sentinel);
    expect(changed.single['updated_at'], isNot(sentinel));
    final sets = await raw.query('workout_sets',
        where: 'entry_id = ?', whereArgs: [firstEntry.id]);
    expect(sets.single['reps'], 8);
    await db.close();
  });

  test('Цикл: изменение, удаление и пересоздание переживают перезапуск',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-cycle-restart-');
    final path = p.join(directory.path, 'cycles.db');
    addTearDown(() => directory.delete(recursive: true));
    final state = AppState()..initializeDefaults();
    final oldCycle = state.addCycle('Жим лёжа');
    oldCycle.days.first.sets.addAll([
      plannedCycleSet(75, 5),
      plannedCycleSet(80, 5),
      plannedCycleSet(85, 5),
    ]);
    oldCycle.curDay = 0;
    final oldId = oldCycle.id;
    final linkedEntry = state.addEntry(DateTime(2026, 12, 7), oldCycle.name,
        exerciseId: oldCycle.exerciseId,
        cycleId: oldCycle.id,
        dayIdx: 0,
        presetSets: [DiarySet(w: 100, reps: 5, rir: 3)]);

    var store = LocalStore(factory: databaseFactoryFfi, databasePath: path);
    await store.write(jsonEncode(state.toJson()));
    await store.close();
    store = LocalStore(factory: databaseFactoryFfi, databasePath: path);
    var raw = await store.read();
    var restored = AppState()
      ..loadJson(jsonDecode(raw!) as Map<String, dynamic>);
    expect(restored.cycles.single.id, oldId);
    expect(restored.cycles.single.days.first.sets, hasLength(6));
    expect(restored.cycles.single.curDay, 0);

    oldCycle.curDay = 1;
    await store.write(jsonEncode(state.toJson()));
    raw = await store.read();
    restored = AppState()..loadJson(jsonDecode(raw!) as Map<String, dynamic>);
    expect(restored.cycles.single.curDay, 1);

    state.deleteCycle(oldCycle);
    expect(linkedEntry.cycleId, isNull);
    final replacement = state.addCycle('Жим лёжа');
    replacement.curDay = 2;
    replacement.tm = 130;
    await store.write(jsonEncode(state.toJson()));
    await store.close();

    store = LocalStore(factory: databaseFactoryFfi, databasePath: path);
    raw = await store.read();
    await store.close();
    restored = AppState()..loadJson(jsonDecode(raw!) as Map<String, dynamic>);
    expect(restored.cycles, hasLength(1));
    expect(restored.cycles.single.id, replacement.id);
    expect(restored.cycles.single.id, isNot(oldId));
    expect(restored.cycles.single.days.first.sets, hasLength(3));
    expect(restored.cycles.single.curDay, 2);
    expect(restored.cycles.single.tm, 130);
  });

  test('Миграция: старый JSON из kv переносится в нормализованные таблицы',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-migration-');
    final path = p.join(directory.path, 'legacy.db');
    final state = AppState()..seed();
    final legacy =
        LocalDatabase(factory: databaseFactoryFfi, databasePath: path);
    final legacyDb = await legacy.open();
    await legacyDb
        .insert('kv', {'key': 'snapshot', 'value': jsonEncode(state.toJson())});
    await legacy.close();

    final store = LocalStore(factory: databaseFactoryFfi, databasePath: path);
    final raw = await store.read();
    expect(raw, isNotNull);
    expect((jsonDecode(raw!) as Map<String, dynamic>)['cycles'],
        hasLength(state.cycles.length));
    await store.close();

    final normalizedDb =
        LocalDatabase(factory: databaseFactoryFfi, databasePath: path);
    final normalized = await normalizedDb.readSnapshot();
    expect(normalized, isNotNull);
    expect(normalized!['cycles'], hasLength(state.cycles.length));
    final db = await normalizedDb.open();
    expect((await db.query('workout_sets')).isNotEmpty, isTrue);
    expect((await db.query('kv')).single['value'], isNotEmpty);
    await normalizedDb.close();
    await directory.delete(recursive: true);
  });

  test('Backup: загрузка и повторное сохранение не возвращают legacy RIR',
      () async {
    const path = String.fromEnvironment('BACKUP_JSON');
    if (path.isEmpty) return;
    final source =
        jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
    final state = AppState()..loadJson(source);
    final restored = state.toJson();

    expect(
        restored['exercises'], hasLength((source['exercises'] as List).length));
    expect(restored['cycles'], hasLength((source['cycles'] as List).length));
    expect(
        restored['templates'], hasLength((source['templates'] as List).length));
    expect(restored['log'], hasLength((source['log'] as Map).length));
    int entryCount(Map<String, dynamic> snapshot) => (snapshot['log'] as Map)
        .values
        .fold<int>(0, (total, entries) => total + (entries as List).length);
    expect(entryCount(restored), entryCount(source));

    Map<int, int> histogramOf(dynamic root) {
      final histogram = <int, int>{};
      void visit(dynamic value) {
        if (value is Map) {
          for (final entry in value.entries) {
            if (entry.key == 'rir') {
              final rir = entry.value as int;
              histogram.update(rir, (count) => count + 1, ifAbsent: () => 1);
            } else {
              visit(entry.value);
            }
          }
        } else if (value is List) {
          value.forEach(visit);
        }
      }

      visit(root);
      return histogram;
    }

    void expectCurrentFormat(dynamic value) {
      if (value is Map) {
        expect(value, isNot(contains('amrap')));
        expect(value, isNot(contains('rirReps')));
        if (value.containsKey('rir')) {
          expect(const {0, 1, 3, 4, 5, 6}, contains(value['rir']));
        }
        value.values.forEach(expectCurrentFormat);
      } else if (value is List) {
        value.forEach(expectCurrentFormat);
      }
    }

    expectCurrentFormat(restored);
    expect(histogramOf(restored), histogramOf(source));
  });

  test('FileStorage: файлы остаются локальными, а выход за корень запрещён',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-files-');
    final storage = LocalFileStorage(rootDirectory: directory);
    await storage.writeBytes('media/exercise/demo.txt', [1, 2, 3, 4]);

    expect(await storage.exists('media/exercise/demo.txt'), isTrue);
    expect(await storage.readBytes('media/exercise/demo.txt'),
        orderedEquals([1, 2, 3, 4]));
    await expectLater(
        storage.writeBytes('../outside.txt', [5]), throwsArgumentError);

    await storage.delete('media/exercise/demo.txt');
    expect(await storage.exists('media/exercise/demo.txt'), isFalse);
    await directory.delete(recursive: true);
  });
}
