import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../state/strings.dart';
import '../theme.dart';
import '../widgets/cycle_card.dart';
import 'cycle_edit_screen.dart';

typedef ExerciseCycleChoice = ({
  String exerciseId,
  CycleTemplateKind template,
});

/// Выбор упражнения и шаблона для нового цикла.
Future<ExerciseCycleChoice?> showExercisePicker(BuildContext context) {
  return showModalBottomSheet<ExerciseCycleChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => const _ExercisePicker(),
  );
}

List<MenuItemButton> _templateOptions(BuildContext context, String exerciseId) {
  final maxWidth = MediaQuery.of(context).size.width - 56;
  MenuItemButton option(String title, String subtitle, CycleTemplateKind kind) {
    return MenuItemButton(
      style: MenuItemButton.styleFrom(
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      onPressed: () => Navigator.pop(
        context,
        (exerciseId: exerciseId, template: kind),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                softWrap: true,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(subtitle,
                softWrap: true,
                style:
                    const TextStyle(fontSize: 11.5, color: AppColors.textDim)),
          ],
        ),
      ),
    );
  }

  return [
    option('Волновая периодизация', 'оптимальна для роста мышц',
        CycleTemplateKind.wave),
    option(
        'Цикл 5/3/1',
        'рекомендуется только для прогрессии силовых в тяжёлых базовых упражнениях',
        CycleTemplateKind.wendler),
    option('Свой цикл', 'дни и подходы добавляются вручную',
        CycleTemplateKind.custom),
  ];
}

class _ExercisePicker extends StatefulWidget {
  const _ExercisePicker();

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  String _filter = '';
  String? _group;
  late bool _showAll = appState.cycles.isNotEmpty;

  static const mainPriorityNames = [
    'Жим лёжа',
    'Становая тяга',
    'Приседания со штангой',
    'Жим стоя',
  ];

  static const priorityNames = [
    ...mainPriorityNames,
    'Тяга верхнего блока',
    'Тяга блока к поясу сидя',
    'Подтягивания',
    'Сгибание рук со штангой',
    'Разгибание рук на блоке',
    'Шраги в тренажере Смита',
  ];

  @override
  Widget build(BuildContext context) {
    final language = appState.language;
    final searching = _filter.isNotEmpty || _group != null;
    final items = appState.exercises.where((e) {
      // Формат отсекаем до поиска: время и дистанция недоступны для циклов.
      if (e.archived || !e.canUseInCycle) return false;
      if (!e.name(language).toLowerCase().contains(_filter.toLowerCase()) &&
          !e.nameRu.toLowerCase().contains(_filter.toLowerCase())) {
        return false;
      }
      if (_group != null) {
        final codes = muscleCatalog
            .firstWhere((g) => g.code == _group)
            .muscles
            .map((m) => m.code);
        return [...e.primaryMuscles, ...e.secondaryMuscles].any(codes.contains);
      }
      if (!searching && !_showAll && !mainPriorityNames.contains(e.nameRu)) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final ai = priorityNames.indexOf(a.nameRu);
        final bi = priorityNames.indexOf(b.nameRu);
        if (ai >= 0 || bi >= 0) {
          if (ai < 0) return 1;
          if (bi < 0) return -1;
          return ai.compareTo(bi);
        }
        return 0;
      });
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              TextField(
                key: const Key('cycle-exercise-search'),
                autofocus: false,
                decoration: InputDecoration(
                  hintText: tr('searchExercise'),
                  filled: true,
                  fillColor: AppColors.surface2,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (v) => setState(() => _filter = v),
              ),
              const SizedBox(height: 10),
              DropdownButton<String>(
                value: _group,
                hint: Text(tr('allGroups')),
                isExpanded: true,
                dropdownColor: AppColors.surface2,
                items: [
                  DropdownMenuItem(value: null, child: Text(tr('allGroups'))),
                  for (final g in muscleCatalog)
                    DropdownMenuItem(
                        value: g.code, child: Text(g.name(language))),
                ],
                onChanged: (v) => setState(() => _group = v),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  itemCount: items.length + (!_showAll && !searching ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == items.length) {
                      return TextButton.icon(
                        onPressed: () => setState(() => _showAll = true),
                        icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                        label: const Text('Все упражнения'),
                      );
                    }
                    final exercise = items[i];
                    final hasCycle =
                        appState.cycles.any((c) => c.exerciseId == exercise.id);
                    return MenuAnchor(
                      alignmentOffset: const Offset(0, 4),
                      style: const MenuStyle(
                        backgroundColor:
                            WidgetStatePropertyAll(AppColors.surface),
                      ),
                      menuChildren: _templateOptions(context, exercise.id),
                      builder: (context, controller, _) => InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: hasCycle
                            ? null
                            : () => controller.isOpen
                                ? controller.close()
                                : controller.open(),
                        child: Opacity(
                          opacity: hasCycle ? 0.38 : 1,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                vertical: 14, horizontal: 12),
                            decoration: BoxDecoration(
                              color: AppColors.surface2,
                              border: Border.all(color: AppColors.border),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Row(children: [
                              Expanded(
                                child: Text(exercise.name(language),
                                    style: const TextStyle(fontSize: 15)),
                              ),
                              if (hasCycle)
                                const Text('Уже в цикле',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textDim)),
                            ]),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CyclesScreen extends StatelessWidget {
  const CyclesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final accent = appState.accent;
        return ReorderableListView(
          padding: EdgeInsets.fromLTRB(
              appState.interfaceSize == 'standard' ? 8 : 16,
              8,
              appState.interfaceSize == 'standard' ? 8 : 16,
              24),
          buildDefaultDragHandles: false,
          onReorderItem: appState.moveCycle,
          header: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(tr('cycles'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      FocusScope.of(context).unfocus();
                      final choice = await showExercisePicker(context);
                      if (choice == null || !context.mounted) return;
                      final c = appState.addCycle(choice.exerciseId,
                          template: choice.template);
                      Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => CycleEditScreen(cycle: c)));
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                    ),
                    child: Text(tr('newCycle'),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (appState.cycles.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 42, left: 22, right: 22),
                  child: Text(
                    'ВНИМАНИЕ!\n\n'
                    'Для правильного подбора нагрузки и избежания травм '
                    'необходимо выполнять упражнение в хорошей технике. '
                    'Не забывайте про разминочные подходы.\n\n'
                    'Составление программы тренировок с использованием '
                    'тренировочных циклов (периодизации) помогает стабильнее '
                    'прогрессировать в рабочих весах за счёт чередования '
                    'тяжёлых и лёгких тренировочных дней, использования разных '
                    'диапазонов повторений и регулирования нагрузки.\n\n'
                    'Для наиболее эффективного прогресса в выбранном упражнении '
                    'рекомендуется делать его два раза в неделю. '
                    'Опытным атлетам рекомендуется повышать расчетный максимум '
                    'цикла не чаще, чем один раз в 4 недели.',
                    style: TextStyle(
                        fontSize: 15, height: 1.45, color: Color(0xFF858585)),
                  ),
                ),
            ],
          ),
          children: [
            for (final (i, c) in appState.cycles.indexed)
              CycleCard(
                  key: ValueKey(c.id), cycle: c, accent: accent, dragIndex: i),
          ],
        );
      },
    );
  }
}
