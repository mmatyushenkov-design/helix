import 'package:flutter_test/flutter_test.dart';
import 'package:workout_tracker_frontend/screens/stats_screen.dart';

void main() {
  test('Фактические и прогнозные точки имеют одинаковый шаг по горизонтали',
      () {
    // Четыре фактические точки и три видимые прогнозные после общей текущей.
    final xs = [for (var i = 0; i < 7; i++) MetricChartPainter.pointX(i, 7)];
    final expectedStep = xs[1] - xs[0];
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i] - xs[i - 1], closeTo(expectedStep, 1e-9));
    }
  });
}
