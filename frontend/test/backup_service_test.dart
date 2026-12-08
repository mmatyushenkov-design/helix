import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:workout_tracker_frontend/models/models.dart';
import 'package:workout_tracker_frontend/state/app_state.dart';
import 'package:workout_tracker_frontend/storage/backup_service_io.dart';
import 'package:workout_tracker_frontend/storage/file_storage_io.dart';

void main() {
  test('ZIP backup/restore: snapshot, контрольная сумма и локальные media',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-backup-');
    addTearDown(() => directory.delete(recursive: true));
    final storage = LocalFileStorage(rootDirectory: directory);
    final service = LocalBackupService(storage: storage);
    await storage.writeBytes(
        'media/exercise/demo.txt', utf8.encode('local-media'));
    final state = AppState()..seed();
    state.language = 'en';
    state.weightUnit = WeightUnit.lb;

    final path = await service.createBackup(state.toJson());
    expect(await File(path).exists(), isTrue);
    expect(await service.backups(), hasLength(1));

    final restored = await service.restoreBackup(path);
    expect(restored['language'], 'en');
    expect(restored['weightUnit'], 'lb');
    expect(restored['cycles'], hasLength(state.cycles.length));
    expect(utf8.decode(await storage.readBytes('media/exercise/demo.txt')),
        'local-media');
  });

  test('Экспорт для отправки использует имя файла, совместимое с Windows',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-export-');
    addTearDown(() => directory.delete(recursive: true));
    final storage = LocalFileStorage(rootDirectory: directory);
    final service = LocalBackupService(storage: storage);

    final state = AppState()..seed();
    final path = await service.createExportZip(state.toJson());

    expect(
      p.basename(path).toLowerCase(),
      matches(r'^workout-save-\d{4}\.\d{2}\.\d{2}-\d{2}-\d{2}-\d{2}\.zip$'),
    );
    expect(p.basename(path), isNot(contains(':')));
    final restored = await service.restoreBackup(path);
    expect(restored['cycles'], hasLength(state.cycles.length));
  });

  test('JSON backup/restore: тот же снимок и проверка схемы', () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-json-');
    addTearDown(() => directory.delete(recursive: true));
    final storage = LocalFileStorage(rootDirectory: directory);
    final service = LocalBackupService(storage: storage);
    final state = AppState()..seed();
    final file = await storage.writeBytes(
        'imports/Workout-Save.json', utf8.encode(jsonEncode(state.toJson())));

    final restored = await service.restoreBackup(file.path);
    expect(restored['cycles'], hasLength(state.cycles.length));
    expect(restored['exercises'], hasLength(state.exercises.length));

    final invalid = await storage.writeBytes(
        'imports/invalid.json', utf8.encode('{"schemaVersion":2}'));
    await expectLater(
        service.restoreBackup(invalid.path), throwsFormatException);
  });

  test('Импорт отклоняет старый ZIP, неверный SHA-256 и другую схему',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('workout-tracker-invalid-');
    addTearDown(() => directory.delete(recursive: true));
    final storage = LocalFileStorage(rootDirectory: directory);
    final service = LocalBackupService(storage: storage);
    final state = AppState()..seed();
    final data = utf8.encode(jsonEncode(state.toJson()));

    Future<String> writeZip(Archive archive) async {
      final file = await storage.writeBytes(
          'imports/invalid.zip', ZipEncoder().encode(archive));
      return file.path;
    }

    final withoutManifest = Archive()
      ..addFile(ArchiveFile('Workout-Save.json', data.length, data));
    var path = await writeZip(withoutManifest);
    await expectLater(service.restoreBackup(path), throwsFormatException);

    final badManifest = utf8.encode(jsonEncode({
      'backup_version': 1,
      'sha256': sha256.convert(utf8.encode('other data')).toString(),
    }));
    final badChecksum = Archive()
      ..addFile(ArchiveFile('manifest.json', badManifest.length, badManifest))
      ..addFile(ArchiveFile('data.json', data.length, data));
    path = await writeZip(badChecksum);
    await expectLater(service.restoreBackup(path), throwsFormatException);

    final oldData = utf8.encode(jsonEncode({'schemaVersion': 2}));
    final oldManifest = utf8.encode(jsonEncode({
      'backup_version': 1,
      'sha256': sha256.convert(oldData).toString(),
    }));
    final oldSchema = Archive()
      ..addFile(ArchiveFile('manifest.json', oldManifest.length, oldManifest))
      ..addFile(ArchiveFile('data.json', oldData.length, oldData));
    path = await writeZip(oldSchema);
    await expectLater(service.restoreBackup(path), throwsFormatException);
  });
}
