import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../state/persistence.dart';
import '../state/strings.dart';
import '../storage/backup_service.dart';
import '../theme.dart';
import '../widgets/haptics.dart';

const buildChannel = String.fromEnvironment('HELIX_CHANNEL',
    defaultValue: kDebugMode ? 'Debug' : 'Release');

String helixVersionLabel(String version, {String channel = buildChannel}) =>
    'Helix $channel $version';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Экспорт: JSON со всеми данными → ZIP → системное окно «Поделиться»
  /// (Telegram, почта, WhatsApp и другие приложения через «Ещё»).
  Future<void> _exportData(BuildContext context) async {
    try {
      final path =
          await LocalBackupService().createExportZip(appState.toJson());
      await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _restore(BuildContext context) async {
    try {
      final picked = await FilePicker.pickFiles(
          type: FileType.custom, allowedExtensions: ['zip', 'json']);
      if (picked.isEmpty) return;
      final path = picked.single.path;
      if (path == null) return;
      final service = LocalBackupService();
      await service.createBackup(appState.toJson()); // страховка перед импортом
      final snapshot = await service.restoreBackup(path);
      final restored = AppState()..loadJson(snapshot);
      appState.loadJson(restored.toJson());
      recoverPersistence();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Данные восстановлены')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) => ListView(
        padding: EdgeInsets.fromLTRB(
            appState.interfaceSize == 'standard' ? 8 : 16,
            8,
            appState.interfaceSize == 'standard' ? 8 : 16,
            24),
        children: [
          Padding(
            padding: EdgeInsets.only(
                bottom: appState.interfaceSize == 'standard' ? 10 : 14),
            child: Text(tr('settings'),
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          _group(tr('appearance'), [
            _row(
              tr('language'),
              trailing: SizedBox(
                height: 26,
                child: DropdownButton<String>(
                  value: appState.language,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  dropdownColor: AppColors.surface2,
                  items: const [
                    DropdownMenuItem(value: 'ru', child: Text('Русский')),
                    DropdownMenuItem(value: 'en', child: Text('English')),
                  ],
                  onChanged: (v) {
                    hapticTick();
                    appState.setLanguage(v ?? 'ru');
                  },
                ),
              ),
            ),
            _row(
              'Размер интерфейса',
              trailing: SizedBox(
                height: 26,
                child: DropdownButton<String>(
                  value: appState.interfaceSize,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  dropdownColor: AppColors.surface2,
                  items: const [
                    DropdownMenuItem(
                        value: 'standard', child: Text('Стандарт')),
                    DropdownMenuItem(value: 'large', child: Text('Большой')),
                  ],
                  onChanged: (v) {
                    hapticTick();
                    appState.setInterfaceSize(v ?? 'standard');
                  },
                ),
              ),
            ),
          ]),
          _group(tr('training'), [
            _row(
              tr('weightUnits'),
              trailing: SizedBox(
                height: 26,
                child: DropdownButton<WeightUnit>(
                  value: appState.weightUnit,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  dropdownColor: AppColors.surface2,
                  items: [
                    DropdownMenuItem(
                        value: WeightUnit.kg,
                        child: Text(
                            weightUnitLabel(WeightUnit.kg, appState.language))),
                    const DropdownMenuItem(
                        value: WeightUnit.lb, child: Text('lb')),
                  ],
                  onChanged: (v) {
                    hapticTick();
                    appState.setWeightUnit(v ?? WeightUnit.kg);
                  },
                ),
              ),
            ),
            _row(
              tr('distanceUnits'),
              trailing: SizedBox(
                height: 26,
                child: DropdownButton<DistanceUnit>(
                  value: appState.distanceUnit == DistanceUnit.mi
                      ? DistanceUnit.km
                      : appState.distanceUnit,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  dropdownColor: AppColors.surface2,
                  items: [
                    DropdownMenuItem(
                        value: DistanceUnit.km,
                        child: Text(distanceUnitLabel(
                            DistanceUnit.km, appState.language))),
                    // Мили временно отключены: учёт дистанции только в метрах/км.
                  ],
                  onChanged: (v) {
                    hapticTick();
                    appState.setDistanceUnit(v ?? DistanceUnit.km);
                  },
                ),
              ),
            ),
          ]),
          _group(tr('data'), [
            _row(
              tr('backup'),
              trailing: const _Val('›'),
              onTap: () => _exportData(context),
            ),
            _row(tr('restore'),
                trailing: const _Val('›'), onTap: () => _restore(context)),
          ]),
          _group(tr('about'), [
            _row(
              tr('version'),
              trailing: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snapshot) => _Val(snapshot.hasData
                    ? helixVersionLabel(snapshot.data!.version)
                    : '…'),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _group(String title, List<Widget> rows) {
    final standard = appState.interfaceSize == 'standard';
    return Padding(
      padding: EdgeInsets.only(bottom: standard ? 12 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, standard ? 8 : 10),
            child: Text(title.toUpperCase(),
                style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textDim,
                    letterSpacing: 0.5)),
          ),
          ...rows,
        ],
      ),
    );
  }

  Widget _row(String label, {required Widget trailing, VoidCallback? onTap}) {
    final standard = appState.interfaceSize == 'standard';
    return Container(
      margin: EdgeInsets.only(bottom: standard ? 6 : 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                hapticTick();
                onTap();
              },
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: standard ? 12 : 16, vertical: standard ? 6 : 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                  child: Text(label, style: const TextStyle(fontSize: 14))),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _Val extends StatelessWidget {
  final String text;
  const _Val(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(fontSize: 14, color: AppColors.textDim));
}
