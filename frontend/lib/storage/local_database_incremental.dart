part of 'local_database.dart';

extension LocalDatabaseIncremental on LocalDatabase {
  Future<void> writeIncremental(
    Map<String, dynamic> previous,
    Map<String, dynamic> current, {
    required String rawValue,
  }) async {
    final db = await open();
    final now = LocalDatabase._now();
    await db.transaction((txn) async {
      final previousExercises =
          <String, ({int position, Map<String, dynamic> value})>{
        for (final (index, exercise)
            in _snapshotItems(previous, 'exercises').indexed)
          _exerciseKey(exercise): (position: index, value: exercise)
      };
      final currentExercises = _snapshotItems(current, 'exercises');
      final currentExerciseIds = <String>{};
      for (final (position, exercise) in currentExercises.indexed) {
        final id = _exerciseKey(exercise);
        currentExerciseIds.add(id);
        final old = previousExercises[id];
        if (old == null ||
            old.position != position ||
            !_sameJson(old.value, exercise)) {
          await _upsertExercise(txn, exercise, position, now);
        }
      }

      final previousCycles =
          <String, ({int position, Map<String, dynamic> value})>{
        for (final (index, cycle) in _snapshotItems(previous, 'cycles').indexed)
          _cycleKey(cycle): (position: index, value: cycle)
      };
      final currentCycles = _snapshotItems(current, 'cycles');
      final currentCycleIds = <String>{};
      for (final (position, cycle) in currentCycles.indexed) {
        final id = _cycleKey(cycle);
        currentCycleIds.add(id);
        final old = previousCycles[id];
        if (old == null ||
            old.position != position ||
            !_sameJson(old.value, cycle)) {
          await _upsertCycle(txn, cycle, position, now);
        }
      }

      final previousEntries = _snapshotEntries(previous);
      final currentEntries = _snapshotEntries(current);
      for (final wrapped in currentEntries.values) {
        final id = _entryKey(wrapped['entry']);
        final old = previousEntries[id];
        if (old == null || !_sameJson(old, wrapped)) {
          await _upsertEntry(txn, wrapped, now, currentCycleIds);
        }
      }

      final previousTemplates = {
        for (final template in _snapshotItems(previous, 'templates'))
          template['id'].toString(): template
      };
      final currentTemplates = _snapshotItems(current, 'templates');
      final currentTemplateIds = <String>{};
      for (final template in currentTemplates) {
        final id = template['id'].toString();
        currentTemplateIds.add(id);
        final old = previousTemplates[id];
        if (old == null || !_sameJson(old, template)) {
          await _upsertTemplate(txn, template, now);
        }
      }

      for (final id in previousEntries.keys
          .toSet()
          .difference(currentEntries.keys.toSet())) {
        await txn.delete('workout_entries', where: 'id = ?', whereArgs: [id]);
      }
      for (final id
          in previousTemplates.keys.toSet().difference(currentTemplateIds)) {
        await txn.delete('workout_templates', where: 'id = ?', whereArgs: [id]);
      }
      for (final id
          in previousCycles.keys.toSet().difference(currentCycleIds)) {
        await txn.delete('cycles', where: 'id = ?', whereArgs: [id]);
      }
      for (final id
          in previousExercises.keys.toSet().difference(currentExerciseIds)) {
        await txn.delete('exercises', where: 'id = ?', whereArgs: [id]);
      }

      if (_settingsJson(previous) != _settingsJson(current)) {
        await _writeSettings(txn, current, now);
      }
      await txn.insert(
        'kv',
        {'key': 'snapshot', 'value': rawValue},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }
}

List<Map<String, dynamic>> _snapshotItems(
        Map<String, dynamic> snapshot, String key) =>
    [
      for (final item in snapshot[key] as List? ?? const [])
        Map<String, dynamic>.from(item as Map)
    ];

Map<String, Map<String, dynamic>> _snapshotEntries(
    Map<String, dynamic> snapshot) {
  final result = <String, Map<String, dynamic>>{};
  final log = snapshot['log'] as Map? ?? const {};
  for (final dateEntry in log.entries) {
    for (final (position, entry) in (dateEntry.value as List).indexed) {
      final json = Map<String, dynamic>.from(entry as Map);
      result[_entryKey(json)] = {
        'date': dateEntry.key.toString(),
        'position': position,
        'entry': json,
      };
    }
  }
  return result;
}

String _exerciseKey(Map<String, dynamic> exercise) =>
    (exercise['id'] ?? exerciseIdForName(exercise['nameRu'] as String))
        .toString();
String _cycleKey(Map<String, dynamic> cycle) =>
    LocalDatabase._entityId('cycle', cycle['id']);
String _entryKey(Map<String, dynamic> entry) =>
    LocalDatabase._entityId('entry', entry['id']);
bool _sameJson(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);

String _settingsJson(Map<String, dynamic> snapshot) => jsonEncode({
      for (final key in [
        'accent',
        'language',
        'weightUnit',
        'distanceUnit',
        'interfaceSize',
        'amrapNoticeCount',
        'amrapNoticeShown',
        'hasLaunched',
        'progressionPendingEntryId',
      ])
        key: snapshot[key]
    });

Future<void> _upsertExercise(DatabaseExecutor txn, Map<String, dynamic> e,
    int position, String now) async {
  final id = _exerciseKey(e);
  final ru = e['nameRu'] as String? ?? e['name'] as String? ?? 'Упражнение';
  await txn.insert(
    'exercises',
    {
      'id': id,
      'slug': e['slug'] ?? 'exercise:$id',
      'owner_id': LocalDatabase._localUserId,
      'record_format': e['format'] ?? 'WEIGHT_REPS',
      'default_step_kg': e['defaultStepKg'] ?? 5,
      'is_custom': e['isCustom'] == true ? 1 : 0,
      'is_archived': e['archived'] == true ? 1 : 0,
      'is_favorite': e['favorite'] == true ? 1 : 0,
      'position': position,
      'created_at': now,
      'updated_at': now,
      'deleted_at': null,
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  await txn.delete('exercise_translations',
      where: 'exercise_id = ?', whereArgs: [id]);
  await txn
      .delete('exercise_muscles', where: 'exercise_id = ?', whereArgs: [id]);
  for (final (lang, name) in [
    ('ru', ru),
    ('en', e['nameEn'] as String? ?? ru)
  ]) {
    await txn.insert('exercise_translations', {
      'exercise_id': id,
      'language_code': lang,
      'name': name,
    });
  }
  for (final role in ['primary', 'secondary']) {
    final key = role == 'primary' ? 'primaryMuscles' : 'secondaryMuscles';
    for (final code in e[key] as List? ?? const []) {
      await txn.insert(
        'exercise_muscles',
        {
          'exercise_id': id,
          'muscle_id': stableId('muscle', code),
          'role': role,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }
}

Future<void> _upsertCycle(DatabaseExecutor txn, Map<String, dynamic> cycle,
    int position, String now) async {
  final id = _cycleKey(cycle);
  await txn.insert(
    'cycles',
    {
      'id': id,
      'legacy_id': cycle['id'] is int ? cycle['id'] : null,
      'owner_id': LocalDatabase._localUserId,
      'exercise_id': cycle['exerciseId']?.toString() ??
          exerciseIdForName(cycle['name'] as String),
      'best_weight_kg': cycle['bestW'],
      'best_reps': cycle['bestR'],
      'tm_kg': cycle['tm'],
      'step_kg': cycle['step'],
      'weight_offset_kg': cycle['wOffset'] ?? 0,
      'current_day': cycle['curDay'],
      'position': position,
      'created_at': now,
      'updated_at': now,
      'deleted_at': null,
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  await txn.delete('cycle_days', where: 'cycle_id = ?', whereArgs: [id]);
  final days = cycle['days'] as List;
  for (var dayIndex = 0; dayIndex < days.length; dayIndex++) {
    final dayId = stableId('cycle-day', '$id/$dayIndex');
    await txn.insert('cycle_days', {
      'id': dayId,
      'cycle_id': id,
      'position': dayIndex,
      'created_at': now,
      'updated_at': now,
      'deleted_at': null,
    });
    final sets = days[dayIndex]['sets'] as List;
    for (var setIndex = 0; setIndex < sets.length; setIndex++) {
      final set = sets[setIndex];
      await txn.insert('cycle_sets', {
        'id': stableId('cycle-set', '$id/$dayIndex/$setIndex'),
        'day_id': dayId,
        'position': setIndex,
        'weight_kg': set['w'],
        'pct': set['pct'],
        'reps': set['reps'],
        'rir': set['rir'],
        'duration_sec': set['durationSec'] ?? 0,
        'distance_m': set['distanceM'] ?? 0,
      });
    }
  }
}

Future<void> _upsertEntry(DatabaseExecutor txn, Map<String, dynamic> wrapped,
    String now, Set<String> currentCycleIds) async {
  final entry = wrapped['entry'] as Map<String, dynamic>;
  final id = _entryKey(entry);
  final linkedCycleId = entry['cycleId'] == null
      ? null
      : LocalDatabase._entityId('cycle', entry['cycleId']);
  final cycleId =
      currentCycleIds.contains(linkedCycleId) ? linkedCycleId : null;
  await txn.insert(
    'workout_entries',
    {
      'id': id,
      'legacy_id': entry['id'] is int ? entry['id'] : null,
      'owner_id': LocalDatabase._localUserId,
      'date': wrapped['date'],
      'exercise_id':
          entry['exerciseId'] ?? exerciseIdForName(entry['name'] as String),
      'record_format': entry['recordFormat'] ?? 'WEIGHT_REPS',
      'cycle_id': cycleId,
      'cycle_day': entry['dayIdx'],
      'source_template_item_id': entry['templateItemId'],
      'position': wrapped['position'],
      'done': entry['done'] == true ? 1 : 0,
      'bumped': entry['bumped'] == true ? 1 : 0,
      'created_at': now,
      'updated_at': now,
      'deleted_at': null,
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  await txn.delete('workout_sets', where: 'entry_id = ?', whereArgs: [id]);
  final sets = entry['sets'] as List;
  for (var index = 0; index < sets.length; index++) {
    await txn.insert('workout_sets', {
      'id': stableId('entry-set', '$id/$index'),
      'entry_id': id,
      'position': index,
      ...LocalDatabase._setColumns(sets[index],
          planned: sets[index]['planned'] == true),
    });
  }
}

Future<void> _upsertTemplate(
    DatabaseExecutor txn, Map<String, dynamic> template, String now) async {
  final templateId = template['id'].toString();
  await txn.insert(
    'workout_templates',
    {
      'id': templateId,
      'owner_id': LocalDatabase._localUserId,
      'name': template['name'],
      'description': template['description'] ?? '',
      'created_at': now,
      'updated_at': now,
      'deleted_at': null,
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  await txn.delete('workout_template_items',
      where: 'template_id = ?', whereArgs: [templateId]);
  final items = template['items'] as List? ?? const [];
  for (var itemIndex = 0; itemIndex < items.length; itemIndex++) {
    final item = items[itemIndex];
    final itemId = item['id'].toString();
    await txn.insert('workout_template_items', {
      'id': itemId,
      'template_id': templateId,
      'exercise_id': item['exerciseId'],
      'position': itemIndex,
      'created_at': now,
      'updated_at': now,
      'deleted_at': null,
    });
    final sets = item['sets'] as List? ?? const [];
    for (var setIndex = 0; setIndex < sets.length; setIndex++) {
      await txn.insert('workout_template_sets', {
        'id': stableId('template-set', '$itemId/$setIndex'),
        'item_id': itemId,
        'position': setIndex,
        ...LocalDatabase._setColumns(sets[setIndex]),
      });
    }
  }
}

Future<void> _writeSettings(
    DatabaseExecutor txn, Map<String, dynamic> snapshot, String now) async {
  await txn.insert(
    'user_settings',
    {
      'user_id': LocalDatabase._localUserId,
      'language_code': snapshot['language'] ?? 'ru',
      'weight_unit': snapshot['weightUnit'] ?? 'kg',
      'distance_unit': snapshot['distanceUnit'] ?? 'km',
      'theme': 'dark',
      'accent': snapshot['accent'],
      'sync_enabled': 0,
      'updated_at': now,
    },
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  final metadata = {
    'snapshot_initialized': '1',
    'snapshot_format': LocalDatabase._snapshotFormat,
    'interface_size': snapshot['interfaceSize']?.toString() ?? 'standard',
    'has_launched': (snapshot['hasLaunched'] == true).toString(),
    'progression_pending_entry_id':
        snapshot['progressionPendingEntryId']?.toString() ?? '',
    'amrap_notice_count': (snapshot['amrapNoticeCount'] ??
            (snapshot['amrapNoticeShown'] == true ? 1 : 0))
        .toString(),
  };
  for (final entry in metadata.entries) {
    await txn.insert('app_meta', {'key': entry.key, 'value': entry.value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
