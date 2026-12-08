import 'package:shared_preferences/shared_preferences.dart';

import 'snapshot_store.dart';

/// Веб-реализация: JSON-снапшот состояния в localStorage через SharedPreferences.
class LocalStore implements SnapshotStore {
  static const _key = 'snapshot';

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> write(String value) async =>
      (await SharedPreferences.getInstance()).setString(_key, value);
}
