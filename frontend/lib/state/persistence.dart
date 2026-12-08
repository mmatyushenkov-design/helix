import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../state/app_state.dart';
import '../storage/local_store.dart';

final persistenceError = ValueNotifier<String?>(null);
final persistenceSaving = ValueNotifier<bool>(false);
var _writes = Future<void>.value();
var _persistenceBlocked = false;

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

/// JSON не меняется при UI-only действиях, поэтому они не вызывают запись.
Future<void> initPersistence({SnapshotStore? localStore}) async {
  final store = localStore ?? LocalStore();
  String? raw;
  var loadFailed = false;
  try {
    raw = await store.read();
  } catch (_) {
    loadFailed = true;
  }
  var loaded = false;
  if (raw != null) {
    try {
      final restored = AppState()
        ..loadJson(jsonDecode(raw) as Map<String, dynamic>);
      appState.loadJson(restored.toJson());
      loaded = true;
    } catch (_) {
      loadFailed = true;
    }
  }
  _persistenceBlocked = loadFailed;
  persistenceError.value = loadFailed ? 'load' : null;
  if (!loaded && !loadFailed) {
    appState.language = languageForLocale(PlatformDispatcher.instance.locale);
    final snapshot = jsonEncode(appState.toJson());
    await store.write(snapshot);
  }
  var lastSavedSnapshot = jsonEncode(appState.toJson());
  var pendingWrites = 0;

  void save() {
    if (_persistenceBlocked) return;
    final snapshot = jsonEncode(appState.toJson());
    if (snapshot == lastSavedSnapshot) return;
    pendingWrites++;
    persistenceSaving.value = true;
    _writes = _writes.then((_) async {
      try {
        if (snapshot != lastSavedSnapshot) await store.write(snapshot);
        lastSavedSnapshot = snapshot;
        persistenceError.value = null;
      } catch (error, stack) {
        persistenceError.value = 'save';
        FlutterError.reportError(FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'persistence',
        ));
      } finally {
        pendingWrites--;
        persistenceSaving.value = pendingWrites > 0;
      }
    });
  }

  appState.addListener(save);
  WidgetsBinding.instance.addObserver(_PersistenceObserver(save));
}

Future<void> flushPersistence() => _writes;
void retryPersistence() => appState.touch();
void recoverPersistence() {
  _persistenceBlocked = false;
  appState.touch();
}
