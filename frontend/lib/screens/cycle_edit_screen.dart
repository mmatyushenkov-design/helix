import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../state/persistence.dart';
import '../theme.dart';
import '../widgets/cycle_card.dart';
import '../widgets/close_icon.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/dashed_border.dart';
import '../widgets/set_box.dart';
import '../widgets/set_sheet.dart';

/// Полноэкранный редактор цикла: ТМ, шаг прогресса, дни с подходами.
class CycleEditScreen extends StatefulWidget {
  final Cycle cycle;
  const CycleEditScreen({super.key, required this.cycle});

  @override
  State<CycleEditScreen> createState() => _CycleEditScreenState();
}

class _CycleEditScreenState extends State<CycleEditScreen> {
  Cycle get c => widget.cycle;

  static const stepOptions = [1.0, 1.25, 2.0, 2.5, 4.0, 5.0];

  void _mutate(VoidCallback fn) {
    setState(fn);
    appState.touch();
  }

  Future<void> _editSet(int dayIdx, int setIdx) async {
    final res = await showSetSheet(context,
        mode: SetSheetMode.editCycle,
        cycle: c,
        initial: c.days[dayIdx].sets[setIdx],
        exerciseName: c.name,
        setIndex: setIdx);
    if (res == null) return;
    _mutate(() {
      if (res.deleted) {
        c.days[dayIdx].sets.removeAt(setIdx);
      } else if (res.set != null) {
        c.days[dayIdx].sets[setIdx] = res.set!;
      }
    });
  }

  Future<void> _addSet(int dayIdx) async {
    final res = await showSetSheet(context,
        mode: SetSheetMode.newCycleSet,
        cycle: c,
        exerciseName: c.name,
        setIndex: c.days[dayIdx].sets.length);
    if (res == null || res.set == null) return;
    _mutate(() => c.days[dayIdx].sets.add(res.set!));
  }

  Future<void> _editTm() async {
    final res =
        await showSetSheet(context, mode: SetSheetMode.tmCalc, cycle: c);
    if (res == null || res.tm == null) return;
    _mutate(() {
      c.tm = res.tm!;
      c.bestW = res.bestW!;
      c.bestR = res.bestR!;
    });
  }

  Future<bool> _confirm(String text) => showConfirmDialog(context, text);

  bool _closing = false;

  Future<void> _close() async {
    if (_closing) return;
    appState.touch();
    await flushPersistence();
    if (!mounted) return;
    setState(() => _closing = true);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
        canPop: _closing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _close();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: const BackButton(),
            title: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(appState.exerciseName(c.exerciseId, c.name),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                FlameLabel(
                    text: c.tm <= 0
                        ? '? | ? ${appState.weightLabel}'
                        : '${fmtW(appState.weightForDisplay(c.tm))} ${appState.weightLabel} | ${fmtW(appState.weightForDisplay(c.bestW))}×${c.bestR}'),
              ],
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const Key('cycle-save'),
            onPressed: _close,
            backgroundColor: appState.accent,
            foregroundColor: Colors.black,
            label: const Text('Сохранить',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              key: const Key('cycle-edit-list'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
              children: [
                _parameter(
                  label: 'Расчётный разовый максимум',
                  help:
                      'Расчётный максимум — максимальный вес в этом упражнении на одно повторение, использующийся для расчёта подходов цикла (чем меньше повторений в подходе, используемом для расчёта — тем точнее вычисление).',
                  onTap: _editTm,
                  child: c.tm <= 0
                      ? const Text('?',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w700))
                      : Text.rich(
                          TextSpan(children: [
                            TextSpan(
                                text: fmtW(appState.weightForDisplay(c.tm))),
                            TextSpan(
                                text: ' ${appState.weightLabel}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.textDim)),
                          ]),
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                ),
                const SizedBox(height: 12),
                _parameter(
                  label: 'Минимальный шаг прогресса',
                  help:
                      'Минимальный шаг прогресса — вес, который прибавится к каждому подходу цикла и расчётному разовому максимуму после полного прохождения цикла. (Рекомендуется выставлять шаг меньше в упражнениях на маленькие мышечные группы (плечи, руки), и больше в упражнениях на большие мышечные группы).',
                  child: DropdownButton<double>(
                    value: c.step,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    dropdownColor: AppColors.surface2,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text),
                    items: [
                      for (final step in stepOptions)
                        DropdownMenuItem(
                            value: step,
                            child: Text(
                                '${fmtW(appState.weightForDisplay(step))} ${appState.weightLabel}')),
                    ],
                    onChanged: (v) => _mutate(() => c.step = v ?? c.step),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                    'Нажми на подход, чтобы изменить вес, процент или RIR',
                    style: TextStyle(fontSize: 12, color: AppColors.textDim)),
                const SizedBox(height: 14),
                for (var i = 0; i < c.days.length; i++) _dayCard(i),
                const SizedBox(height: 4),
                // добавить день
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: c.days.length >= 12
                      ? null
                      : () => _mutate(() => c.days.add(CycleDay([
                            plannedCycleSet(60, 5),
                            plannedCycleSet(65, 5),
                            plannedCycleSet(70, 5),
                          ]))),
                  child: DashedBorder(
                    color: AppColors.border,
                    radius: 14,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Center(
                        child: Text('+ Добавить день',
                            style: TextStyle(
                                fontSize: 14, color: AppColors.textDim)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // удалить цикл
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () async {
                      if (await _confirm('Удалить цикл «${c.name}»?')) {
                        appState.deleteCycle(c);
                        await _close();
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFD06060),
                      side: const BorderSide(
                          color: Color(0xFFA03030), width: 1.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Удалить цикл'),
                  ),
                ),
              ],
            ),
          ),
        ));
  }

  Widget _parameter({
    required String label,
    required String help,
    required Widget child,
    VoidCallback? onTap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            IconButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  backgroundColor: AppColors.surface,
                  content: Text(help),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Понятно'))
                  ],
                ),
              ),
              icon: const Icon(Icons.help_outline,
                  size: 20, color: AppColors.textDim),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: double.infinity,
            height: 48,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: child,
          ),
        ),
      ],
    );
  }

  Widget _dayCard(int i) {
    final d = c.days[i];
    return Container(
      key: Key('cycle-day-card-$i'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
                child: Text('День ${i + 1}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800))),
            GestureDetector(
              onTap: () async {
                if (await _confirm('Удалить день ${i + 1} из цикла?')) {
                  _mutate(() {
                    c.days.removeAt(i);
                    if (c.curDay >= c.days.length) {
                      c.curDay = c.days.isEmpty ? 0 : c.days.length - 1;
                    }
                  });
                }
              },
              child: const CloseBadge(size: 26),
            ),
          ]),
          const SizedBox(height: 10),
          SetFlow(
            cycle: true,
            sets: [
              for (final s in d.sets)
                SetBoxData(
                  w: setWeight(c, s),
                  reps: s.reps,
                  rir: cycleSetRir(c, s),
                  pct: s.pct ??
                      (c.tm > 0
                          ? ((s.w ?? 0) / c.tm * 100).roundToDouble()
                          : 0),
                  pctApprox: s.pct == null,
                ),
            ],
            onSetTap: (si) => _editSet(i, si),
            onReorder: (oldIndex, newIndex) => _mutate(
                () => d.sets.insert(newIndex, d.sets.removeAt(oldIndex))),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              key: Key('cycle-add-set-$i'),
              onPressed: () => _addSet(i),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
                side: BorderSide(
                    color: Theme.of(context).colorScheme.primary, width: 1.2),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('+ Подход',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
