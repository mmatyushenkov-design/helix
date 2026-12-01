import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../state/app_state.dart';
import '../storage/local_store.dart';

class _PersistenceObserver extends WidgetsBindingObserver {
  final void Function() onBackground;
  _PersistenceObserver(this.onBackground);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      onBackground();
    }
  }
}

/// Загружает локальный снапшот и подписывается на автосохранение.
/// На нативных платформах LocalStore внутри использует нормализованную SQLite;
/// JSON остаётся только форматом обмена с текущим AppState и резервной копией.
Future<void> initPersistence() async {
  final store = LocalStore();
  final raw = await store.read();
  var loaded = false;
  if (raw != null) {
    try {
      appState.loadJson(jsonDecode(raw) as Map<String, dynamic>);
      loaded = true;
    } catch (_) {
      // Битый снапшот — остаёмся на сидах и сохраняем их как новую копию.
    }
  }
  if (!loaded) {
    appState.language = languageForLocale(PlatformDispatcher.instance.locale);
    await store.write(jsonEncode(appState.toJson()));
  }

  Future<void> writes = Future<void>.value();
  void save() {
    final snapshot = jsonEncode(appState.toJson());
    // Каждое изменение сразу ставится в очередь записи: без отложенного
    // дебаунса, при котором завершение процесса теряло последние подходы.
    writes = writes
        .then((_) => store.write(snapshot))
        .onError((Object error, StackTrace stack) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'persistence',
      ));
    });
  }

  appState.addListener(save);
  WidgetsBinding.instance.addObserver(_PersistenceObserver(save));
}
