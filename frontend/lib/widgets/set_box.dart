import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'dashed_border.dart';

const pillColors = [
  Color(0xFF8A3030),
  Color(0xFF96422E),
  Color(0xFF9C6A24),
  Color(0xFF8A7F2A),
  Color(0xFF2F8A70),
  Color(0xFF2E7D9E),
  Color(0xFF4F87A8),
];
const pillWarm = Color(0xFF4A4A4A);

class SetBoxData {
  final double w;
  final int reps;
  final int rir;
  final int durationSec;
  final double distanceM;
  final RecordFormat format;
  final double? pct;
  final bool pctApprox;
  final bool planned;
  final bool amrap;

  const SetBoxData({
    this.w = 0,
    this.reps = 0,
    this.rir = 0,
    this.durationSec = 0,
    this.distanceM = 0,
    this.format = RecordFormat.weightReps,
    this.pct,
    this.pctApprox = false,
    this.planned = false,
    this.amrap = false,
  });
}

class SetFlow extends StatelessWidget {
  final List<SetBoxData> sets;
  final void Function(int index)? onSetTap;
  final void Function(int oldIndex, int newIndex)? onReorder;
  final bool cycle;
  const SetFlow({
    super.key,
    required this.sets,
    this.onSetTap,
    this.onReorder,
    this.cycle = false,
  });

  static const double gap = 8;

  bool get _compact {
    if (sets.length != 5) return false;
    return sets.every((s) =>
        _value(s, cycle: cycle).replaceAll(RegExp(r'\D'), '').length <= 5);
  }

  static String _value(SetBoxData s, {bool cycle = false}) {
    final weight = fmtW(appState.weightFromKg(s.w));
    final distance = fmtW(appState.distanceFromMeters(s.distanceM));
    return switch (s.format) {
      RecordFormat.weightReps =>
        s.amrap || (cycle && s.rir == 0) ? '$weight×?' : '$weight×${s.reps}',
      RecordFormat.weightTime => '$weight×${fmtDuration(s.durationSec)}',
      RecordFormat.timeReps => '${fmtDuration(s.durationSec)}×${s.reps}',
      RecordFormat.timeDistance => '${fmtDuration(s.durationSec)}×$distance',
    };
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, cons) {
      final standard = appState.interfaceSize == 'standard';
      final compact = standard ? sets.length >= 6 : _compact;
      final columns = standard ? (sets.length >= 6 ? 6 : 5) : (compact ? 5 : 4);
      final spacing = standard ? 4.0 : gap;
      final itemW = (cons.maxWidth - spacing * (columns - 1)) / columns;
      final hasPct = sets.any((s) => s.pct != null);
      final hasTwoValues = sets.any((s) =>
          s.format == RecordFormat.weightTime ||
          s.format == RecordFormat.timeDistance);
      final baseH = standard ? (cycle ? 49.0 : 52.0) : 56.0;
      final itemH = baseH + (hasPct ? 14.0 : 0.0) + (hasTwoValues ? 20.0 : 0.0);
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (var i = 0; i < sets.length; i++)
            SizedBox(
              width: itemW,
              height: itemH,
              child: Builder(builder: (context) {
                final box =
                    SetBox(data: sets[i], compact: compact, cycle: cycle);
                final child = GestureDetector(
                  onTap: onSetTap == null ? null : () => onSetTap!(i),
                  child: box,
                );
                if (onReorder == null) return child;
                return DragTarget<int>(
                  onWillAcceptWithDetails: (details) => details.data != i,
                  onAcceptWithDetails: (details) => onReorder!(details.data, i),
                  builder: (context, candidate, _) => LongPressDraggable<int>(
                    data: i,
                    feedback: Material(
                      color: Colors.transparent,
                      child: SizedBox(width: itemW, height: itemH, child: box),
                    ),
                    childWhenDragging: Opacity(opacity: 0.25, child: box),
                    child: Opacity(
                      opacity: candidate.isEmpty ? 1 : 0.6,
                      child: child,
                    ),
                  ),
                );
              }),
            ),
        ],
      );
    });
  }
}

class SetBox extends StatelessWidget {
  final SetBoxData data;
  final bool compact;
  final bool cycle;
  const SetBox(
      {super.key,
      required this.data,
      this.compact = false,
      this.cycle = false});

  @override
  Widget build(BuildContext context) {
    // Плановый подход цикла: серая пунктирная обводка и серая RIR-плашка.
    // После сохранения подхода обводка сплошная, плашка — в цвет RIR.
    final standard = appState.interfaceSize == 'standard';
    final radius = cycle && standard ? 10.0 : 12.0;
    final box = Container(
      padding: EdgeInsets.fromLTRB(
          5, cycle && standard ? 2 : (standard ? 5 : 8), 5, 5),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        border: data.planned ? null : Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: cycle && standard
            ? MainAxisAlignment.end
            : MainAxisAlignment.center,
        children: [
          if (data.format == RecordFormat.weightTime ||
              data.format == RecordFormat.timeDistance) ...[
            // Время сверху, второй показатель под ним — оба крупно, с единицами.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(fmtDurationUnit(data.durationSec),
                  maxLines: 1,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                data.format == RecordFormat.weightTime
                    ? '${fmtW(appState.weightFromKg(data.w))} ${appState.weightLabel}'
                    : fmtDistanceMeters(data.distanceM),
                maxLines: 1,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ] else
            SetValueText(data: data, compact: compact, cycle: cycle),
          if (data.pct != null)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text('${data.pctApprox ? '~' : ''}${fmtW(data.pct!)}%',
                  style:
                      const TextStyle(fontSize: 11, color: AppColors.textDim)),
            ),
          SizedBox(height: standard ? 3 : 4),
          if (data.format.usesRir) RirPill(code: data.rir, gray: data.planned),
        ],
      ),
    );
    if (data.planned) {
      return Opacity(
        opacity: 0.75,
        child: DashedBorder(
            color: const Color(0xFF666666), radius: radius, child: box),
      );
    }
    return Opacity(opacity: data.rir == -1 ? 0.5 : 1, child: box);
  }
}

class SetValueText extends StatelessWidget {
  final SetBoxData data;
  final bool compact;
  final bool cycle;
  const SetValueText(
      {super.key,
      required this.data,
      this.compact = false,
      this.cycle = false});

  @override
  Widget build(BuildContext context) {
    final text = SetFlow._value(data, cycle: cycle);
    final digits = text.replaceAll(RegExp(r'\D'), '').length;
    final separator = data.format == RecordFormat.timeDistance
        ? ' · '
        : (digits >= 5 ? '×' : ' × ');
    final parts = text.split('×');
    final shown = parts.length == 2 ? '${parts[0]}$separator${parts[1]}' : text;
    final style = TextStyle(
        fontSize: cycle && appState.interfaceSize == 'standard' ? 13 : 14,
        fontWeight: data.format == RecordFormat.timeDistance
            ? FontWeight.w600
            : FontWeight.w700,
        letterSpacing: digits >= 7
            ? -0.8
            : digits >= 5
                ? -0.5
                : 0);
    return LayoutBuilder(builder: (context, cons) {
      final painter = TextPainter(
          text: TextSpan(text: shown, style: style),
          maxLines: 1,
          textDirection: Directionality.of(context))
        ..layout();
      final height = painter.height;
      final scaleX =
          painter.width > cons.maxWidth ? cons.maxWidth / painter.width : 1.0;
      painter.dispose();
      return SizedBox(
        width: cons.maxWidth,
        height: height,
        child: OverflowBox(
          minWidth: 0,
          maxWidth: double.infinity,
          alignment: Alignment.center,
          child: Transform.scale(
            scaleX: scaleX,
            scaleY: 1,
            alignment: Alignment.center,
            child: Text(shown, maxLines: 1, softWrap: false, style: style),
          ),
        ),
      );
    });
  }
}

class RirPill extends StatelessWidget {
  final int code;
  final bool gray;
  const RirPill({super.key, required this.code, this.gray = false});

  @override
  Widget build(BuildContext context) {
    final bg = (gray || code == -1) ? pillWarm : pillColors[code.clamp(0, 6)];
    return Container(
      height: 20,
      constraints: const BoxConstraints(minWidth: 40),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            rirLabel(code),
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.15),
          ),
        ),
      ),
    );
  }
}
