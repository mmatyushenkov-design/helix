import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../state/strings.dart';
import '../theme.dart';
import '../widgets/set_box.dart';

const _monthsRu = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

class SessionMetrics {
  final String date;
  final RecordFormat format;
  final double e1rm;
  final double maxWeight;
  final int maxWeightReps;
  final double volume;
  final int maxReps;
  final int totalReps;
  final int maxDuration;
  final int totalDuration;
  final double distanceM;
  final int sets;

  const SessionMetrics({
    required this.date,
    required this.format,
    required this.e1rm,
    required this.maxWeight,
    this.maxWeightReps = 0,
    required this.volume,
    required this.maxReps,
    required this.totalReps,
    required this.maxDuration,
    required this.totalDuration,
    required this.distanceM,
    required this.sets,
  });
}

SessionMetrics? sessionMetrics(String date, DiaryEntry e) {
  final sets = e.sets.where((s) => !s.planned && s.rir != 6).toList();
  if (sets.isEmpty) return null;
  double maxDouble(Iterable<double> values) =>
      values.fold(0.0, (a, b) => b > a ? b : a);
  final work = sets.where((s) => s.rir >= 0).toList();
  final e1rmSets = work.isEmpty ? sets : work;
  final heaviest = sets.reduce((a, b) => b.w > a.w ? b : a);
  return SessionMetrics(
    date: date,
    format: e.recordFormat,
    e1rm: e.recordFormat == RecordFormat.weightReps
        ? maxDouble(e1rmSets.map((s) => estimateOneRm(s.w, s.reps)))
        : 0,
    maxWeight: heaviest.w,
    maxWeightReps: heaviest.reps,
    volume: e.recordFormat == RecordFormat.weightReps
        ? sets.fold(0.0, (a, s) => a + s.w * s.reps)
        : 0,
    maxReps: sets.fold(0, (a, s) => s.reps > a ? s.reps : a),
    totalReps: sets.fold(0, (a, s) => a + s.reps),
    maxDuration: sets.fold(0, (a, s) => s.durationSec > a ? s.durationSec : a),
    totalDuration: sets.fold(0, (a, s) => a + s.durationSec),
    distanceM: sets.fold(0.0, (a, s) => a + s.distanceM),
    sets: sets.length,
  );
}

List<(String, DiaryEntry)> entriesFor(String exerciseId) {
  final out = <(String, DiaryEntry)>[];
  final keys = appState.log.keys.toList()..sort();
  for (final key in keys) {
    for (final e in appState.log[key]!) {
      if (e.exerciseId == exerciseId) out.add((key, e));
    }
  }
  return out;
}

class MetricDef {
  final String key;
  final String ru;
  final String en;
  const MetricDef(this.key, this.ru, this.en);
  String label() => appState.language == 'en' ? en : ru;
}

List<MetricDef> metricsFor(RecordFormat format) => switch (format) {
      RecordFormat.weightReps => const [
          MetricDef('e1rm', 'Максимальный расчётный разовый максимум',
              'Max estimated one-rep max'),
          MetricDef('maxw', 'Максимальный сделанный вес', 'Max weight'),
          MetricDef('vol', 'Максимальный объём (тоннаж) тренировки',
              'Max workout volume'),
          MetricDef('maxr', 'Макс. повторений', 'Max reps'),
        ],
      RecordFormat.weightTime => const [
          MetricDef('maxw', 'Максимальный вес', 'Max weight'),
          MetricDef('maxdur', 'Максимальное время', 'Max duration'),
          MetricDef('time', 'Суммарное время', 'Total duration'),
        ],
      RecordFormat.timeReps => const [
          MetricDef('maxr', 'Макс. повторений', 'Max reps'),
          MetricDef('reps', 'Всего повторений', 'Total reps'),
          MetricDef('maxdur', 'Максимальное время', 'Max duration'),
          MetricDef('time', 'Суммарное время', 'Total duration'),
        ],
      RecordFormat.timeDistance => const [
          MetricDef('distance', 'Дистанция', 'Distance'),
          MetricDef('time', 'Время', 'Duration'),
          MetricDef('pace', 'Темп', 'Pace'),
          MetricDef('speed', 'Скорость', 'Speed'),
        ],
    };

double metricValue(SessionMetrics p, String key) {
  final distance = appState.distanceFromMeters(p.distanceM);
  final hours = p.totalDuration / 3600;
  return switch (key) {
    'e1rm' => appState.weightFromKg(p.e1rm),
    'maxw' => appState.weightFromKg(p.maxWeight),
    'vol' => appState.weightFromKg(p.volume),
    'maxr' => p.maxReps.toDouble(),
    'reps' => p.totalReps.toDouble(),
    'maxdur' => p.maxDuration.toDouble(),
    'time' => p.totalDuration.toDouble(),
    'distance' => distance,
    'pace' => distance > 0 ? p.totalDuration / distance : 0,
    'speed' => hours > 0 ? distance / hours : 0,
    _ => 0,
  };
}

String metricUnit(String key) => switch (key) {
      'e1rm' || 'maxw' || 'vol' => appState.weightLabel,
      'maxdur' || 'time' => '',
      'distance' => appState.distanceLabel,
      'pace' => 'мин/${appState.distanceLabel}',
      'speed' => '${appState.distanceLabel}/ч',
      _ => '',
    };

String formatMetric(double value, String key) {
  if (key == 'maxdur' || key == 'time') return fmtDuration(value.round());
  if (key == 'pace') {
    final seconds = value.round();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
  if ((key == 'e1rm' || key == 'maxw' || key == 'vol') &&
      appState.weightUnit == WeightUnit.lb) {
    return value.round().toString();
  }
  final rounded = (value * 10).roundToDouble() / 10;
  return rounded == rounded.truncateToDouble()
      ? rounded.truncate().toString()
      : rounded.toStringAsFixed(1).replaceAll('.', ',');
}

const _periods = [
  ('1 мес', 30),
  ('3 мес', 90),
  ('6 мес', 183),
  ('1 год', 365),
  ('Всё', 36500)
];

class StatsListScreen extends StatefulWidget {
  final bool embedded;
  const StatsListScreen({super.key, this.embedded = false});

  @override
  State<StatsListScreen> createState() => _StatsListScreenState();
}

class _StatsListScreenState extends State<StatsListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final accent = appState.accent;
    final all = appState.log.values.expand((x) => x).toList();
    final query = _query.trim().toLowerCase();
    final ids = <String>{for (final e in all) e.exerciseId}
        .where((id) => appState.exerciseName(id).toLowerCase().contains(query))
        .toList();
    ids.sort((a, b) {
      final ac = appState.cycles.any((c) => c.exerciseId == a);
      final bc = appState.cycles.any((c) => c.exerciseId == b);
      if (ac != bc) return ac ? -1 : 1;
      return appState.exerciseName(a).compareTo(appState.exerciseName(b));
    });
    final body = ListView(
      padding: EdgeInsets.all(appState.interfaceSize == 'standard' ? 8 : 16),
      children: [
        if (widget.embedded)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(tr('stats'),
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: TextField(
            key: const Key('stats-search'),
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: tr('searchExercise'),
              prefixIcon: const Icon(Icons.search, size: 20),
              filled: true,
              fillColor: AppColors.surface2,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        if (ids.isEmpty)
          Text(tr('noData'), style: const TextStyle(color: AppColors.textDim)),
        for (final id in ids)
          Container(
            margin: EdgeInsets.only(
                bottom: appState.interfaceSize == 'standard' ? 6 : 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(14),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => StatsDetailScreen(
                      exerciseId: id, name: appState.exerciseName(id)))),
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: appState.interfaceSize == 'standard' ? 10 : 15),
                child: Row(
                  children: [
                    Expanded(
                        child: Text(appState.exerciseName(id),
                            style: const TextStyle(fontSize: 15))),
                    if (appState.cycles.any((c) => c.exerciseId == id))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                            color: AppColors.accentDim(accent),
                            borderRadius: BorderRadius.circular(12)),
                        child: Text('в цикле',
                            style: TextStyle(fontSize: 12, color: accent)),
                      )
                    else
                      Text(
                          '${all.where((e) => e.exerciseId == id).length} трен.',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textDim)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
        appBar: AppBar(leading: const BackButton(), title: Text(tr('stats'))),
        body: body);
  }
}

class StatsDetailScreen extends StatefulWidget {
  final String exerciseId;
  final String name;
  const StatsDetailScreen(
      {super.key, required this.exerciseId, required this.name});

  @override
  State<StatsDetailScreen> createState() => _StatsDetailScreenState();
}

class _StatsDetailScreenState extends State<StatsDetailScreen> {
  late RecordFormat format = appState.exerciseById(widget.exerciseId)?.format ??
      RecordFormat.weightReps;
  late String metric = metricsFor(format).first.key;
  int period = 90;
  bool history = false;
  bool metricOpen = false;

  @override
  Widget build(BuildContext context) {
    final accent = appState.accent;
    final all = entriesFor(widget.exerciseId);
    final cutoff = DateTime.now().subtract(Duration(days: period));
    final points = [
      for (final (key, entry) in all)
        if (DateTime.parse(key).isAfter(cutoff) &&
            sessionMetrics(key, entry) != null)
          sessionMetrics(key, entry)!,
    ];
    final defs = metricsFor(format);
    if (!defs.any((d) => d.key == metric)) metric = defs.first.key;
    return Scaffold(
      appBar: AppBar(leading: const BackButton(), title: Text(widget.name)),
      body: ListView(
        padding: EdgeInsets.all(appState.interfaceSize == 'standard' ? 8 : 16),
        children: [
          Row(
            children: [
              for (final (i, label) in [tr('stats'), tr('history')].indexed)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i == 0 ? 8 : 0),
                    child: InkWell(
                      onTap: () => setState(() => history = i == 1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color:
                              history == (i == 1) ? accent : AppColors.surface2,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Text(label,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: history == (i == 1)
                                      ? Colors.black
                                      : AppColors.textDim)),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (!history) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final (label, days) in _periods)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              onTap: () => setState(() => period = days),
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 7),
                                decoration: BoxDecoration(
                                  color: period == days
                                      ? accent
                                      : AppColors.surface2,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Center(
                                  child: Text(label,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: period == days
                                              ? Colors.black
                                              : AppColors.textDim)),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, cons) => CustomPaint(
                      size: Size(cons.maxWidth, cons.maxWidth * 200 / 360),
                      painter: MetricChartPainter(
                          points: points, metric: metric, accent: accent),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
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
                                    '${defs.firstWhere((d) => d.key == metric).label()} ▾')),
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          child: metricOpen
                              ? Column(children: [
                                  for (final def in defs)
                                    InkWell(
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
                                                      ? accent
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
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildTiles(all, accent),
          ] else
            _buildHistory(all),
        ],
      ),
    );
  }

  Widget _buildTiles(List<(String, DiaryEntry)> all, Color accent) {
    final metrics = [
      for (final (k, e) in all)
        if (sessionMetrics(k, e) != null) sessionMetrics(k, e)!
    ];
    if (metrics.isEmpty) {
      return Text(tr('noData'),
          style: const TextStyle(color: AppColors.textDim));
    }
    final defs = metricsFor(format);
    String date(String value) =>
        '${value.substring(8, 10)}.${value.substring(5, 7)}.${value.substring(0, 4)}';
    SessionMetrics best(String key) => metrics
        .reduce((a, b) => metricValue(b, key) > metricValue(a, key) ? b : a);
    (String, String, String) metricTile(MetricDef def) {
      final point = best(def.key);
      final base =
          '${formatMetric(metricValue(point, def.key), def.key)} ${metricUnit(def.key)}'
              .trim();
      final value = def.key == 'maxw' && format == RecordFormat.weightReps
          ? '$base × ${point.maxWeightReps}'
          : base;
      return (def.label(), value, date(point.date));
    }

    final tiles = <(String, String, String)>[
      for (final def in defs.take(4)) metricTile(def),
      (
        'Всего повторений',
        '${metrics.fold(0, (a, p) => a + p.totalReps)}',
        'за всё время'
      ),
      (
        'Всего подходов',
        '${metrics.fold(0, (a, p) => a + p.sets)}',
        'за всё время'
      ),
      (
        format == RecordFormat.timeDistance
            ? 'Общая дистанция'
            : format == RecordFormat.weightReps
                ? 'Общий объём'
                : 'Общее время',
        format == RecordFormat.timeDistance
            ? '${fmtW(appState.distanceFromMeters(metrics.fold(0.0, (a, p) => a + p.distanceM)))} ${appState.distanceLabel}'
            : format == RecordFormat.weightReps
                ? '${fmtW(appState.weightForDisplay(metrics.fold(0.0, (a, p) => a + p.volume)))} ${appState.weightLabel}'
                : fmtDuration(metrics.fold(0, (a, p) => a + p.totalDuration)),
        'за всё время'
      ),
      ('Всего тренировок', '${metrics.length}', 'за всё время'),
    ];
    return GridView(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 104,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final (label, value, subtitle) in tiles)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textDim)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value,
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: accent)),
                ),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textDim)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildHistory(List<(String, DiaryEntry)> all) {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    return Column(children: [
      for (final (key, entry) in all.reversed)
        Builder(builder: (context) {
          final date = DateTime.parse(key);
          final ago = start.difference(date).inDays;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding:
                EdgeInsets.all(appState.interfaceSize == 'standard' ? 8 : 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(16),
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${date.day} ${_monthsRu[date.month - 1]}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              Text(
                  ago == 0
                      ? 'сегодня'
                      : ago == 1
                          ? 'вчера'
                          : '$ago дн. назад',
                  style:
                      const TextStyle(fontSize: 12, color: AppColors.textDim)),
              const SizedBox(height: 12),
              SetFlow(sets: [
                for (final set in entry.sets)
                  SetBoxData(
                    w: set.w,
                    reps: set.reps,
                    rir: set.rir,
                    durationSec: set.durationSec,
                    distanceM: set.distanceM,
                    format: entry.recordFormat,
                    planned: set.planned,
                  ),
              ]),
            ]),
          );
        }),
    ]);
  }
}

class MetricChartPainter extends CustomPainter {
  final List<SessionMetrics> points;
  final List<SessionMetrics> forecast;
  final String metric;
  final Color accent;
  const MetricChartPainter({
    required this.points,
    required this.metric,
    required this.accent,
    this.forecast = const [],
  });

  @visibleForTesting
  static double pointX(int index, int count) {
    const width = 360.0, left = 36.0, right = 8.0;
    return count == 1
        ? (left + width - right) / 2
        : left + index * (width - left - right) / (count - 1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty && forecast.isEmpty) return;
    canvas.scale(size.width / 360);
    const width = 360.0,
        height = 200.0,
        left = 36.0,
        right = 8.0,
        top = 26.0,
        bottom = 20.0;
    // Первая прогнозная точка совпадает с текущей тренировкой: рисуем её один раз.
    final shownForecast =
        points.isNotEmpty && forecast.isNotEmpty ? forecast.skip(1) : forecast;
    final allPoints = [...points, ...shownForecast];
    final values = [for (final p in allPoints) metricValue(p, metric)];
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final range = max - min != 0
        ? max - min
        : (max.abs() * 0.1 != 0 ? max.abs() * 0.1 : 1.0);
    final span = range / 0.5;
    final lo = min - span * 0.4, hi = max + span * 0.1;
    double x(int i) => pointX(i, allPoints.length);
    double y(double v) => top + (hi - v) / (hi - lo) * (height - top - bottom);
    final spread = hi - lo;
    final ladder = metric == 'vol' || metric == 'time' || metric == 'maxdur'
        ? [10.0, 20, 50, 100, 200, 500, 1000, 2000, 5000]
        : metric == 'maxr' || metric == 'reps'
            ? spread < 10
                ? [1.0, 2, 4]
                : spread < 20
                    ? [2.0, 4, 10]
                    : [5.0, 10, 20, 50]
            : [2.5, 5, 10, 25, 50, 100];
    final step =
        ladder.firstWhere((s) => spread / s <= 20, orElse: () => ladder.last);
    final lines = spread / step;
    final every = lines > 20
        ? 5
        : lines > 10
            ? 2
            : 1;
    final grid = Paint()
      ..color = const Color(0xFF333333)
      ..strokeWidth = 0.7;
    const style = TextStyle(fontSize: 9, color: Color(0xFF777777));
    final k0 = (lo / step - 1e-9).ceil(), k1 = (hi / step + 1e-9).floor();
    for (var k = k0; k <= k1; k++) {
      final value = (k * step * 100).roundToDouble() / 100;
      final gy = y(value);
      canvas.drawLine(Offset(left, gy), Offset(width - right, gy), grid);
      if ((k - k0) % every == 0) {
        _text(canvas, formatMetric(value, metric), Offset(left - 5, gy), style,
            alignRight: true);
      }
    }
    final indexes = <int>{
      if (points.isNotEmpty) ...[
        0,
        ((points.length - 1) * .25).round(),
        ((points.length - 1) * .5).round(),
        ((points.length - 1) * .75).round(),
        points.length - 1,
      ],
    };
    for (final i in indexes) {
      final date = points[i].date;
      _text(canvas, '${date.substring(8, 10)}.${date.substring(5, 7)}',
          Offset(x(i), height - 8), style,
          center: true);
    }
    for (var i = 0; i < shownForecast.length; i++) {
      _text(
          canvas, 'д.${i + 1}', Offset(x(points.length + i), height - 8), style,
          center: true);
    }
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final point = Offset(x(i), y(values[i]));
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = accent
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke);
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(Offset(x(i), y(values[i])), 4, Paint()..color = accent);
    }
    if (shownForecast.isNotEmpty) {
      final forecastPath = Path();
      final start = points.isEmpty ? 0 : points.length - 1;
      for (var i = start; i < allPoints.length; i++) {
        final point = Offset(x(i), y(values[i]));
        if (i == start) {
          forecastPath.moveTo(point.dx, point.dy);
        } else {
          forecastPath.lineTo(point.dx, point.dy);
        }
      }
      final forecastPaint = Paint()
        ..color = AppColors.textDim
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      canvas.drawPath(forecastPath, forecastPaint);
      for (var i = points.length; i < allPoints.length; i++) {
        canvas.drawCircle(Offset(x(i), y(values[i])), 3, forecastPaint);
      }
    }
    const valueStyle = TextStyle(
        fontSize: 8, fontWeight: FontWeight.w600, color: AppColors.textDim);
    for (var i = 0; i < allPoints.length; i++) {
      _text(canvas, formatMetric(values[i], metric),
          Offset(x(i), y(values[i]) - 11), valueStyle,
          center: true);
    }
  }

  void _text(Canvas canvas, String value, Offset at, TextStyle style,
      {bool alignRight = false, bool center = false}) {
    final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: TextDirection.ltr)
      ..layout();
    final dx = alignRight
        ? at.dx - painter.width
        : center
            ? at.dx - painter.width / 2
            : at.dx;
    painter.paint(canvas, Offset(dx, at.dy - painter.height / 2));
  }

  @override
  bool shouldRepaint(MetricChartPainter old) =>
      old.points != points ||
      old.forecast != forecast ||
      old.metric != metric ||
      old.accent != accent;
}
