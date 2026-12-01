import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'haptics.dart';
import 'keypad.dart';
import 'rir_slider.dart';

enum SetSheetMode { editCycle, newCycleSet, tmCalc, newSet, editSet }

class SetSheetResult {
  final CycleSet? set;
  final bool deleted;
  final double? tm;
  final double? bestW;
  final int? bestR;
  const SetSheetResult(
      {this.set, this.deleted = false, this.tm, this.bestW, this.bestR});
}

class _AmrapNoticeDialog extends StatefulWidget {
  const _AmrapNoticeDialog();

  @override
  State<_AmrapNoticeDialog> createState() => _AmrapNoticeDialogState();
}

class _AmrapNoticeDialogState extends State<_AmrapNoticeDialog> {
  int _seconds = 5;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _seconds--);
      if (_seconds == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('amrap-notice'),
      backgroundColor: AppColors.surface2,
      title: const Text('AMRAP',
          style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w800)),
      content: const Text(
        'Столько повторений, сколько получилось сделать, не нарушая технику и темп выполнения упражнения.',
        style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.35),
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const Key('amrap-notice-dismiss'),
            onPressed: _seconds == 0
                ? () {
                    appState.dismissAmrapNotice();
                    Navigator.pop(context);
                  }
                : null,
            style: FilledButton.styleFrom(
              backgroundColor: appState.accent,
              foregroundColor: Colors.black,
              disabledBackgroundColor: AppColors.border,
              disabledForegroundColor: AppColors.textDim,
            ),
            child: Text(_seconds == 0
                ? 'Больше не показывать'
                : 'Больше не показывать ($_seconds)'),
          ),
        ),
      ],
    );
  }
}

Future<SetSheetResult?> showSetSheet(
  BuildContext context, {
  required SetSheetMode mode,
  Cycle? cycle,
  CycleSet? initial,
  RecordFormat format = RecordFormat.weightReps,
  String? exerciseName,
  int? setIndex,
}) {
  return showModalBottomSheet<SetSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => SafeArea(
      top: false,
      child: _SetSheet(
        mode: mode,
        cycle: cycle,
        initial: initial,
        format: format,
        exerciseName: exerciseName,
        setIndex: setIndex,
      ),
    ),
  );
}

enum _Field { weight, reps, pct, minutes, seconds, distance }

class _SetSheet extends StatefulWidget {
  final SetSheetMode mode;
  final Cycle? cycle;
  final CycleSet? initial;
  final RecordFormat format;
  final String? exerciseName;
  final int? setIndex;
  const _SetSheet({
    required this.mode,
    this.cycle,
    this.initial,
    required this.format,
    this.exerciseName,
    this.setIndex,
  });

  @override
  State<_SetSheet> createState() => _SetSheetState();
}

class _SetSheetState extends State<_SetSheet> {
  late String _wBuf;
  late String _rBuf;
  late String _pctBuf;
  late String _minBuf;
  late String _secBuf;
  late String _distBuf;
  _Field? _target;
  final Set<_Field> _freshFields = {};
  bool _approxW = false;
  bool _approxP = false;
  _Field _lastEdited = _Field.pct;
  int _rirIdx = 2;
  int? _rirReps;
  bool _amrap = false;
  bool _showCalculator = false;
  bool _rirManual = false;

  bool get _isCycle =>
      widget.mode == SetSheetMode.editCycle ||
      widget.mode == SetSheetMode.newCycleSet;
  bool get _isTm => widget.mode == SetSheetMode.tmCalc;
  bool get _canDelete =>
      widget.mode == SetSheetMode.editCycle ||
      widget.mode == SetSheetMode.editSet;
  RecordFormat get _format =>
      _isCycle || _isTm ? RecordFormat.weightReps : widget.format;

  @override
  void initState() {
    super.initState();
    final c = widget.cycle;
    final s = widget.initial;
    final seconds = s?.durationSec ?? 60;
    _minBuf = '${seconds ~/ 60}';
    _secBuf = '${seconds % 60}';
    if (_isTm && c != null) {
      final empty = c.tm <= 0;
      _wBuf = empty ? '0' : fmtW(appState.weightForDisplay(c.bestW));
      _rBuf = empty ? '0' : '${c.bestR}';
      _pctBuf = '75';
      _distBuf = '5';
      _target = _Field.weight;
      _freshFields.add(_Field.weight);
    } else if (s != null && _isCycle && c != null) {
      _wBuf = fmtW(appState.weightForDisplay(setWeight(c, s)));
      _rBuf = '${s.reps}';
      _distBuf = fmtW(appState.distanceFromMeters(s.distanceM));
      _rirReps = s.rirReps;
      _amrap = s.amrap;
      _rirIdx = cycleSetRir(c, s).clamp(0, 6);
      if (s.pct != null) {
        _pctBuf = fmtW(s.pct!);
        final exact = c.tm * s.pct! / 100 + c.wOffset;
        _approxW = (setWeight(c, s) - exact).abs() > 0.001;
      } else {
        _pctBuf =
            c.tm > 0 ? '${((s.w! - c.wOffset) / c.tm * 100).round()}' : '0';
        _approxP = true;
        _lastEdited = _Field.weight;
      }
    } else if (s != null) {
      _wBuf = fmtW(appState.weightForDisplay(s.w ?? 0));
      _rBuf = '${s.reps}';
      _pctBuf = '75';
      _distBuf = fmtW(appState.distanceFromMeters(s.distanceM));
      _rirIdx = s.rir.clamp(0, 6);
    } else {
      _wBuf = '0';
      _rBuf = '4';
      _pctBuf = '75';
      _distBuf = '5';
    }
    if (s != null && rirScaleIndex(_rirIdx) == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showAmrapNotice();
      });
    }
  }

  void _showAmrapNotice() {
    if (_isTm || appState.amrapNoticeCount >= 2) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AmrapNoticeDialog(),
    );
  }

  double _num(String s) => double.tryParse(s.replaceAll(',', '.')) ?? 0;

  String _buf(_Field f) => switch (f) {
        _Field.weight => _wBuf,
        _Field.reps => _rBuf,
        _Field.pct => _pctBuf,
        _Field.minutes => _minBuf,
        _Field.seconds => _secBuf,
        _Field.distance => _distBuf,
      };

  void _setBuf(_Field f, String value) {
    switch (f) {
      case _Field.weight:
        _wBuf = value;
      case _Field.reps:
        _rBuf = value;
      case _Field.pct:
        _pctBuf = value;
      case _Field.minutes:
        _minBuf = value;
      case _Field.seconds:
        _secBuf = value;
      case _Field.distance:
        _distBuf = value;
    }
  }

  void _pressKey(String k) {
    final t = _target;
    if (t == null) return;
    var buf = _buf(t);
    final fresh = _freshFields.remove(t);
    if (k == '⌫') {
      buf = fresh || buf.isEmpty ? '' : buf.substring(0, buf.length - 1);
    } else if (k == ',') {
      if (t == _Field.weight || t == _Field.distance || t == _Field.pct) {
        buf = fresh || buf.isEmpty ? '0,' : (buf.contains(',') ? buf : '$buf,');
      }
    } else if (fresh) {
      buf = k;
    } else if (buf.replaceAll(RegExp(r'[,.]'), '').length <
        (t == _Field.seconds ? 2 : 7)) {
      buf = (buf == '0' ? '' : buf) + k;
    }
    setState(() {
      _setBuf(t, buf);
      if (_isCycle && widget.cycle != null) {
        final c = widget.cycle!;
        if (t == _Field.pct) {
          _lastEdited = _Field.pct;
          final exact = _num(buf) * c.tm / 100 + c.wOffset;
          final rounded = c.step <= 0
              ? 0.0
              : ((exact / c.step).round() * c.step * 100).roundToDouble() / 100;
          _approxW = (rounded - exact).abs() > 0.001;
          _approxP = false;
          _wBuf = fmtW(appState.weightForDisplay(rounded));
        } else if (t == _Field.weight) {
          _lastEdited = _Field.weight;
          if (c.tm > 0) {
            final exactPct =
                (appState.weightToKg(_num(buf)) - c.wOffset) / c.tm * 100;
            final roundedPct = exactPct.round();
            _approxP = (roundedPct - exactPct).abs() > 0.001;
            _pctBuf = '$roundedPct';
          } else {
            _pctBuf = '0';
            _approxP = false;
          }
          _approxW = false;
        }
        if (t == _Field.reps) _rirReps = null;
        if (!_rirManual &&
            (t == _Field.pct || t == _Field.weight || t == _Field.reps)) {
          _rirIdx = calculateRir(
            trainingMax: c.tm,
            weight: appState.weightToKg(_num(_wBuf)),
            reps: _rirReps ?? int.tryParse(_rBuf) ?? 0,
            fallback: _rirIdx,
          );
        }
      }
    });
  }

  double get _tmResult {
    final reps = (int.tryParse(_rBuf) ?? 0).clamp(0, 25);
    final weight = appState.weightToKg(_num(_wBuf));
    if (reps == 1) return weight;
    return roundToStep(estimateOneRm(weight, reps), widget.cycle?.step ?? 2.5);
  }

  void _dismissKeypad() {
    hapticTick();
    setState(() {
      _target = null;
      _freshFields.clear();
    });
  }

  void _save() {
    hapticTick();
    final r = int.tryParse(_rBuf) ?? 0;
    if (_isTm) {
      Navigator.pop(
          context,
          SetSheetResult(
              tm: _tmResult,
              bestW: appState.weightToKg(_num(_wBuf)),
              bestR: r));
      return;
    }
    final format = _format;
    final weight = format.usesWeight ? appState.weightToKg(_num(_wBuf)) : null;
    final reps =
        format.usesReps ? (r == 0 ? (widget.initial?.reps ?? 5) : r) : 0;
    final result = CycleSet(
      w: _isCycle && _lastEdited != _Field.weight ? null : weight,
      pct: _isCycle && _lastEdited != _Field.weight
          ? double.tryParse(_pctBuf.replaceAll(',', '.')) ?? 75
          : null,
      reps: reps,
      rir: _rirIdx,
      amrap: _isCycle && _amrap,
      rirReps: _isCycle ? _rirReps : null,
      durationSec: format.usesTime
          ? (int.tryParse(_minBuf) ?? 0) * 60 + (int.tryParse(_secBuf) ?? 0)
          : 0,
      distanceM:
          format.usesDistance ? appState.distanceToMeters(_num(_distBuf)) : 0,
    );
    Navigator.pop(context, SetSheetResult(set: result));
  }

  Widget _field(_Field f, String unit) {
    final active = _target == f;
    final approx =
        f == _Field.weight ? _approxW : (f == _Field.pct ? _approxP : false);
    return GestureDetector(
      onTap: () => setState(() {
        _target = f;
        _freshFields.add(f);
      }),
      child: Container(
        height: 58,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: active
                  ? Theme.of(context).colorScheme.primary
                  : AppColors.border,
              width: active ? 1.5 : 1),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(children: [
              if (approx) const TextSpan(text: '~'),
              TextSpan(text: _buf(f).isEmpty ? '0' : _buf(f)),
              TextSpan(
                  text: unit,
                  style:
                      const TextStyle(fontSize: 13, color: AppColors.textDim)),
            ]),
            style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.text),
          ),
        ),
      ),
    );
  }

  Widget _separator(String value) => SizedBox(
        width: 26,
        child: Center(
          child: Text(value,
              style: const TextStyle(fontSize: 18, color: AppColors.textDim)),
        ),
      );

  Widget _title() {
    if (_isTm) {
      return const Text('Введите свой лучший подход',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800));
    }
    final name = widget.exerciseName ?? widget.cycle?.name ?? 'Упражнение';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$name:',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('Подход ${(widget.setIndex ?? 0) + 1}',
                  style:
                      const TextStyle(fontSize: 13, color: AppColors.textDim)),
            ],
          ),
        ),
        if (_format.usesWeight && _format.usesReps)
          Container(
            key: const Key('calculator-button'),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              border: Border.all(
                  color: _showCalculator
                      ? Theme.of(context).colorScheme.primary
                      : AppColors.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: IconButton(
              onPressed: () {
                hapticTick();
                setState(() => _showCalculator = !_showCalculator);
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              tooltip: 'Таблица весов',
              icon: Icon(
                _showCalculator ? Icons.calculate : Icons.calculate_outlined,
                size: 21,
                color: _showCalculator
                    ? Theme.of(context).colorScheme.primary
                    : AppColors.textDim,
              ),
            ),
          ),
      ],
    );
  }

  Widget _rmTable() {
    final weight = appState.weightToKg(_num(_wBuf));
    final reps = int.tryParse(_rBuf) ?? 0;
    final max = estimateOneRm(weight, reps);
    String value(int r) => max <= 0
        ? '—'
        : '~${appState.weightForDisplay(weightForReps(max, r)).round()} ${appState.weightLabel}';
    Widget cell(String text,
        {bool dim = false, bool center = false, bool divider = false}) {
      return Container(
        decoration: BoxDecoration(
          border: Border(
            right: center
                ? const BorderSide(color: AppColors.textDim, width: 1.4)
                : BorderSide.none,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: divider
                  ? const BorderSide(color: AppColors.border, width: 0.7)
                  : BorderSide.none,
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: Center(
            child: Text(text,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: dim ? FontWeight.w500 : FontWeight.w700,
                    color: dim ? AppColors.textDim : AppColors.text)),
          ),
        ),
      );
    }

    TableRow row(List<String> values,
        {bool dim = false, bool divider = false}) {
      return TableRow(children: [
        for (var i = 0; i < values.length; i++)
          cell(values[i], dim: dim, center: i == 1, divider: divider),
      ]);
    }

    return Container(
      key: const Key('rm-table'),
      margin: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Table(
        children: [
          row(const ['Повт.', 'Вес', 'Повт.', 'Вес'], dim: true, divider: true),
          for (var i = 1; i <= 10; i++)
            row(['$i', value(i), '${i + 10}', value(i + 10)], divider: i < 10),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final keypadOpen = _target != null;
    final format = _format;
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _title(),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.08),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: _showCalculator ? _rmTable() : const SizedBox.shrink(),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (_isCycle) ...[
                    Expanded(child: _field(_Field.pct, ' %')),
                    _separator('|'),
                  ],
                  if (format.usesWeight) ...[
                    Expanded(
                        child:
                            _field(_Field.weight, ' ${appState.weightLabel}')),
                    _separator('×'),
                  ],
                  if (format.usesTime) ...[
                    Expanded(child: _field(_Field.minutes, ' мин')),
                    _separator(':'),
                    Expanded(child: _field(_Field.seconds, ' сек')),
                  ],
                  if (format.usesReps) ...[
                    if (format.usesTime) _separator('×'),
                    Expanded(child: _field(_Field.reps, '')),
                  ],
                  if (format.usesDistance) ...[
                    _separator('·'),
                    Expanded(
                        child: _field(
                            _Field.distance, ' ${appState.distanceLabel}')),
                  ],
                ],
              ),
              if (_isTm) ...[
                const SizedBox(height: 10),
                Text(
                    'Расчётный разовый максимум: ${fmtW(appState.weightForDisplay(_tmResult))} ${appState.weightLabel}',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: accent)),
              ],
              if (!_isTm && format.usesRir)
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  child: keypadOpen
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Column(
                            children: [
                              Text(rirText(_rirIdx),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: rirScaleColor(_rirIdx))),
                              const SizedBox(height: 12),
                              RirSlider(
                                index: _rirIdx,
                                onChanged: (i) {
                                  setState(() {
                                    _rirIdx = i;
                                    if (_isCycle) _amrap = i == 1;
                                    _rirManual = true;
                                  });
                                  if (i == 1) _showAmrapNotice();
                                },
                              ),
                            ],
                          ),
                        ),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                child: keypadOpen
                    ? Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: FractionallySizedBox(
                          widthFactor: 0.7,
                          child: NumKeypad(onKey: _pressKey),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        hapticTick();
                        if (_canDelete) {
                          Navigator.pop(
                              context, const SetSheetResult(deleted: true));
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _canDelete
                            ? const Color(0xFFD06060)
                            : AppColors.text,
                        side: BorderSide(
                            color: _canDelete
                                ? const Color(0xFFA03030)
                                : AppColors.border,
                            width: _canDelete ? 1.5 : 1),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(_canDelete ? 'Удалить' : 'Отмена'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: keypadOpen && !_isTm ? _dismissKeypad : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                          _isTm
                              ? 'Применить'
                              : (keypadOpen ? 'Сохранить' : 'Сохранить подход'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
