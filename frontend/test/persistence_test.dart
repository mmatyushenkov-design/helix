import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/state/persistence.dart';
import 'package:workout_tracker_frontend/storage/local_database.dart';
import 'package:workout_tracker_frontend/storage/local_store_io.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);
  test('Первый запуск: русский только для русской системной локали', () {
    expect(languageForLocale(const Locale('ru', 'RU')), 'ru');
    expect(languageForLocale(const Locale('en', 'US')), 'en');
    expect(languageForLocale(const Locale('de', 'DE')), 'en');
  });

  test('Новая установка: пустые дневник, циклы и программы', () {
    final initial = AppState()..initializeDefaults();
    expect(initial.exercises, isNotEmpty);
    expect(initial.log, isEmpty);
    expect(initial.cycles, isEmpty);
    expect(initial.templates, isEmpty);
  });

  test('Снапшот состояния: сериализация и восстановление без потерь', () {
    final before = AppState()..seed();
    final c = before.cycles.first;
    c.tm += c.step; // имитируем изменение
    before.exercises.first.favorite = true;
    final moved = before.exercises.first;
    final target = before.exercises[2];
    before.moveExercise(moved, target, true);
    before.goToTab(1);

    final restored = AppState()..seed();
    restored.loadJson(
        jsonDecode(jsonEncode(before.toJson())) as Map<String, dynamic>);

    expect(restored.cycles.length, before.cycles.length);
    expect(restored.cycles.first.tm, c.tm);
    expect(restored.cycles.first.days.length, c.days.length);
    expect(restored.log.length, before.log.length);
    expect(restored.accent.toARGB32(), before.accent.toARGB32());
    expect(restored.exercises[2].favorite, isTrue);
    expect(restored.exercises.map((e) => e.id).toList(),
        before.exercises.map((e) => e.id).toList());
    // id продолжаются без коллизий
    final nc = restored.addCycle('Жим стоя');
    expect(restored.cycles.any((x) => x.id == nc.id && !identical(x, nc)),
        isFalse);
  });

  test('SQLite: добавленные упражнения и подходы восстанавливаются', () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-store-');
    final store = LocalStore(
        factory: databaseFactoryFfi,
        databasePath: p.join(directory.path, 'test.db'));
    addTearDown(() async {
      await store.close();
      await directory.delete(recursive: true);
    });
    final state = AppState()..initializeDefaults();
    final date = DateTime(2026, 12, 1);
    final exercise = state.exerciseByName('Жим лёжа')!;
    final entry = state.addEntry(date, exercise.nameRu,
        exerciseId: exercise.id, notify: false);
    entry.sets.add(DiarySet(w: 100, reps: 5, rir: 3));
    state.recordSavedSet(entry, entry.sets.single);

    await store.write(jsonEncode(state.toJson()));
    final raw = await store.read();
    expect(raw, isNotNull);
    final restored = AppState()
      ..loadJson(jsonDecode(raw!) as Map<String, dynamic>);
    final restoredEntry = restored.entriesOf(date).single;
    expect(restoredEntry.name, 'Жим лёжа');
    expect(restoredEntry.sets.single.w, 100);
    expect(restoredEntry.sets.single.reps, 5);
    expect(restoredEntry.sets.single.rir, 3);
  });

  test('Автосохранение: пересозданный цикл переживает повторное открытие',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-persistence-');
    final path = p.join(directory.path, 'cycles.db');
    final store = LocalStore(factory: databaseFactoryFfi, databasePath: path);
    addTearDown(() async {
      await store.close();
      await directory.delete(recursive: true);
    });
    appState.initializeDefaults();
    await initPersistence(localStore: store);

    final oldCycle = appState.addCycle('Жим лёжа');
    oldCycle.days.first.sets.addAll([
      plannedCycleSet(75, 5),
      plannedCycleSet(80, 5),
      plannedCycleSet(85, 5),
    ]);
    appState.touch();
    await flushPersistence();
    final oldId = oldCycle.id;

    appState.deleteCycle(oldCycle);
    final replacement = appState.addCycle('Жим лёжа');
    replacement.curDay = 2;
    appState.touch();
    await flushPersistence();
    await store.close();

    final reopened =
        LocalStore(factory: databaseFactoryFfi, databasePath: path);
    final raw = await reopened.read();
    await reopened.close();
    final restored = AppState()
      ..loadJson(jsonDecode(raw!) as Map<String, dynamic>);
    expect(restored.cycles, hasLength(1));
    expect(restored.cycles.single.id, replacement.id);
    expect(restored.cycles.single.id, isNot(oldId));
    expect(restored.cycles.single.days.first.sets, hasLength(3));
    expect(restored.cycles.single.curDay, 2);
    expect(persistenceError.value, isNull);
  });

  test('Повреждённое хранилище не перезаписывается начальным состоянием',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-corrupt-');
    final path = p.join(directory.path, 'corrupt.db');
    final legacy =
        LocalDatabase(factory: databaseFactoryFfi, databasePath: path);
    final legacyDb = await legacy.open();
    await legacyDb.insert('kv', {'key': 'snapshot', 'value': 'not-json'});
    await legacy.close();
    final store = LocalStore(factory: databaseFactoryFfi, databasePath: path);
    addTearDown(() async {
      await store.close();
      await directory.delete(recursive: true);
    });

    appState.initializeDefaults();
    await initPersistence(localStore: store);
    expect(persistenceError.value, 'load');
    appState.addCycle('Жим лёжа');
    await flushPersistence();

    final verification =
        LocalDatabase(factory: databaseFactoryFfi, databasePath: path);
    final db = await verification.open();
    final rows =
        await db.query('kv', where: 'key = ?', whereArgs: ['snapshot']);
    expect(rows.single['value'], 'not-json');
    await verification.close();
  });
}
