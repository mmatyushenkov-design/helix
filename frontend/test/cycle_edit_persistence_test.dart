import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/screens/cycle_edit_screen.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/state/persistence.dart';
import 'package:workout_tracker_frontend/storage/snapshot_store.dart';

class DelayedSnapshotStore implements SnapshotStore {
  String? value;
  bool delayed = false;
  final pending = <Completer<void>>[];

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String snapshot) async {
    if (delayed) {
      final completer = Completer<void>();
      pending.add(completer);
      await completer.future;
      pending.remove(completer);
    }
    value = snapshot;
  }

  void releaseNext() => pending.first.complete();

  void releaseAll() {
    for (final completer in pending) {
      if (!completer.isCompleted) completer.complete();
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Сохранение цикла ждёт завершения записи на диск',
      (tester) async {
    final store = DelayedSnapshotStore();
    addTearDown(store.releaseAll);
    appState.initializeDefaults();
    await initPersistence(localStore: store);
    final cycle = appState.addCycle('Жим лёжа');
    await flushPersistence();

    cycle.curDay = 2;
    cycle.days.first.sets.add(plannedCycleSet(75, 5));
    store.delayed = true;
    await tester.pumpWidget(MaterialApp(home: CycleEditScreen(cycle: cycle)));
    await tester.tap(find.byKey(const Key('cycle-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CycleEditScreen), findsOneWidget);
    expect(store.pending, hasLength(1));

    store.releaseNext();
    await tester.pumpAndSettle();
    expect(find.byType(CycleEditScreen), findsNothing);
    final saved = jsonDecode(store.value!) as Map<String, dynamic>;
    expect(saved['cycles'].single['curDay'], 2);
    expect(saved['cycles'].single['days'].first['sets'], hasLength(4));
  });
}
