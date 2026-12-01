import 'package:flutter/material.dart';

import 'haptics.dart';

/// Храним прежние коды, а из шкалы убираем отдельные RIR 1 и RIR 2.
const rirScaleCodes = [0, 1, 3, 4, 5, 6];
const scaleColors = [
  Color(0xFF8E1616),
  Color(0xFFB03226),
  Color(0xFFC9A227),
  Color(0xFF3D9C80),
  Color(0xFF2E86B0),
  Color(0xFF4FA3D1),
];
const rirTexts = [
  'отказ',
  'AMRAP',
  '3+ повторения до отказа',
  '5+ повторений в запасе',
  'лёгкий',
  'разминка',
];

int rirScaleIndex(int code) {
  if (code == 2) return 1;
  final index = rirScaleCodes.indexOf(code);
  return index < 0 ? 0 : index;
}

String rirText(int code) => rirTexts[rirScaleIndex(code)];
Color rirScaleColor(int code) => scaleColors[rirScaleIndex(code)];

/// Градиентная шкала RIR: ползунок ездит по сегментам и встаёт ровно
/// в середину каждого отрезка.
class RirSlider extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  const RirSlider({super.key, required this.index, required this.onChanged});

  void _fromPosition(BuildContext context, double x) {
    final box = context.findRenderObject() as RenderBox;
    final i = (x / (box.size.width / rirScaleCodes.length))
        .floor()
        .clamp(0, rirScaleCodes.length - 1);
    if (rirScaleCodes[i] != index) hapticTick();
    onChanged(rirScaleCodes[i]);
  }

  @override
  Widget build(BuildContext context) {
    final selected = rirScaleIndex(index);
    return GestureDetector(
      onTapDown: (d) => _fromPosition(context, d.localPosition.dx),
      onHorizontalDragUpdate: (d) => _fromPosition(context, d.localPosition.dx),
      child: SizedBox(
        height: 26,
        child: LayoutBuilder(builder: (context, cons) {
          final segW = cons.maxWidth / rirScaleCodes.length;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Center(
                child: Container(
                  height: 22,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: scaleColors),
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 120),
                left: (selected + 0.5) * segW - 13,
                top: 0,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scaleColors[selected],
                    border:
                        Border.all(color: const Color(0xFF111111), width: 3),
                    boxShadow: const [
                      BoxShadow(color: Colors.black54, blurRadius: 10)
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
