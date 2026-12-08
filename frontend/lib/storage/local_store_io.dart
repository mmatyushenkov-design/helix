import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'local_database.dart';
import 'snapshot_store.dart';

/// Нативное локальное хранилище. Полный snapshot нужен только при первичной
/// записи и восстановлении; обычные изменения применяются инкрементально.
class LocalStore implements SnapshotStore {
  LocalStore({DatabaseFactory? factory, String? databasePath})
      : _database = LocalDatabase(factory: factory, databasePath: databasePath);

  final LocalDatabase _database;
  Map<String, dynamic>? _snapshot;

  @override
  Future<String?> read() async {
    final normalized = await _database.readSnapshot();
    if (normalized != null) {
      _snapshot = normalized;
      return jsonEncode(normalized);
    }

    final db = await _database.open();
    final rows =
        await db.query('kv', where: 'key = ?', whereArgs: ['snapshot']);
    if (rows.isEmpty) return null;
    final raw = rows.first['value'] as String;
    try {
      final snapshot = jsonDecode(raw) as Map<String, dynamic>;
      await _database.writeSnapshot(snapshot, rawValue: raw);
      _snapshot = snapshot;
      return jsonEncode(snapshot);
    } catch (_) {
      // Повреждённый старый JSON не мешает приложению открыться на сидах.
      return raw;
    }
  }

  @override
  Future<void> write(String value) async {
    final current = jsonDecode(value) as Map<String, dynamic>;
    final previous = _snapshot ?? await _database.readSnapshot();
    if (previous != null && jsonEncode(previous) == value) {
      _snapshot = current;
      return;
    }
    if (previous == null) {
      await _database.writeSnapshot(current, rawValue: value);
    } else {
      await _database.writeIncremental(previous, current, rawValue: value);
    }
    _snapshot = current;
  }

  Future<void> close() => _database.close();
}
