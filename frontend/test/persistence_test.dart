import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/storage/local_store_io.dart';

void main() {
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
    final state = AppState()..initializeDefaults();
    final date = DateTime(2026, 12, 1);
    final exercise = state.exerciseByName('Жим лёжа')!;
    final entry = state.addEntry(date, exercise.nameRu,
        exerciseId: exercise.id, notify: false);
    entry.sets.add(DiarySet(w: 100, reps: 5, rir: 3));
    state.recordSavedSet(entry, entry.sets.single);

    final store = LocalStore();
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
}
