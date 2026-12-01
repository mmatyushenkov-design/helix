import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/stats_screen.dart';
import '../state/app_state.dart';
import '../theme.dart';

class CycleCompletionDialog extends StatefulWidget {
  final DiaryEntry entry;
  final DateTime date;
  final FinishResult result;

  const CycleCompletionDialog({
    super.key,
    required this.entry,
    required this.date,
    required this.result,
  });

  @override
  State<CycleCompletionDialog> createState() => _CycleCompletionDialogState();
}

class _CycleCompletionDialogState extends State<CycleCompletionDialog> {
  late String metric = metricsFor(widget.entry.recordFormat).first.key;
  bool metricOpen = false;

  SessionMetrics _projection(DateTime date, double e1rm) => SessionMetrics(
        date: dkey(date),
        format: widget.entry.recordFormat,
        e1rm: e1rm,
        maxWeight: 0,
        volume: 0,
        maxReps: 0,
        totalReps: 0,
        maxDuration: 0,
        totalDuration: 0,
        distanceM: 0,
        sets: 0,
      );

  SessionMetrics _projectDay(
      Cycle cycle, int dayIndex, DateTime date, double weightDelta) {
    final projected = DiaryEntry(
      exerciseId: widget.entry.exerciseId,
      name: widget.entry.name,
      recordFormat: widget.entry.recordFormat,
      sets: [
        for (final s in cycle.days[dayIndex].sets)
          DiarySet(
            w: roundToStep(setWeight(cycle, s) + weightDelta, cycle.step),
            reps: s.reps,
            rir: cycleSetRir(cycle, s),
            durationSec: s.durationSec,
            distanceM: s.distanceM,
          ),
      ],
    );
    return sessionMetrics(dkey(date), projected) ??
        _projection(date, widget.result.oldTm);
  }

  @override
  Widget build(BuildContext context) {
    final cutoff = DateTime.now().subtract(const Duration(days: 90));
    final points = [
      for (final (key, item) in entriesFor(widget.entry.exerciseId))
        if (DateTime.parse(key).isAfter(cutoff) &&
            sessionMetrics(key, item) != null)
          sessionMetrics(key, item)!,
    ];
    final current = sessionMetrics(dkey(widget.date), widget.entry);
    final currentE1rm = current?.e1rm ?? widget.result.oldTm;
    final cycle = appState.cycleById(widget.entry.cycleId);
    // finishEntry уже прибавил шаг; при самостоятельном показе окна delta его восстанавливает.
    final weightDelta = cycle == null
        ? 0.0
        : widget.result.oldTm + widget.result.step - cycle.tm;
    final forecast = [current ?? _projection(widget.date, currentE1rm)];
    if (cycle != null) {
      for (var i = 0; i < cycle.days.length; i++) {
        forecast.add(_projectDay(cycle, i,
            widget.date.add(Duration(days: (i + 1) * 10)), weightDelta));
      }
    }
    final defs = metricsFor(widget.entry.recordFormat);
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ShaderMask(
              key: const Key('cycle-complete-title-gradient'),
              shaderCallback: (r) => const LinearGradient(
                colors: [Color(0xFFFF9D45), Color(0xFFE05A2B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ).createShader(r),
              child: Text(
                '${widget.entry.name}:\nЦикл завершён!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white),
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) => CustomPaint(
                size: Size(
                  constraints.maxWidth,
                  constraints.maxWidth * 200 / 360,
                ),
                painter: MetricChartPainter(
                  points: points,
                  forecast: forecast,
                  metric: metric,
                  accent: appState.accent,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              key: const Key('cycle-metric-selector'),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  InkWell(
                    onTap: () => setState(() => metricOpen = !metricOpen),
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Center(
                        child: Text(
                            '${defs.firstWhere((d) => d.key == metric).label()} ▾'),
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    child: metricOpen
                        ? Column(children: [
                            for (final def in defs)
                              InkWell(
                                key: Key('cycle-metric-${def.key}'),
                                onTap: () => setState(() {
                                  metric = def.key;
                                  metricOpen = false;
                                }),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(11),
                                  decoration: const BoxDecoration(
                                      border: Border(
                                          top: BorderSide(
                                              color: AppColors.border))),
                                  child: Center(
                                    child: Text(def.label(),
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: metric == def.key
                                                ? appState.accent
                                                : AppColors.textDim)),
                                  ),
                                ),
                              ),
                          ])
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('cycle-add-weight'),
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: appState.accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Увеличить расчётный\nмаксимум (${fmtW(appState.weightForDisplay(widget.result.oldTm))} + ${fmtW(appState.weightForDisplay(widget.result.step))} ${appState.weightLabel})',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: const Key('cycle-keep-weight'),
                onPressed: () => Navigator.pop(context, false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textDim,
                  backgroundColor: AppColors.surface2,
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('оставить прежним'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
