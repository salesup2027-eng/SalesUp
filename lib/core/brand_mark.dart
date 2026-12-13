import 'package:flutter/material.dart';

import 'theme.dart';

/// The SalesUp mark: a follow-up loop (open circle with an arrow head) around
/// an upward growth arrow. Drawn from the brand SVG (120 × 120 view box).
class SalesUpMark extends StatelessWidget {
  const SalesUpMark({super.key, this.size = 48, this.reversed = false});

  final double size;

  /// White loop, for use on the brand green.
  final bool reversed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final loop = reversed
        ? Colors.white
        : (dark ? Brand.greenDark : Brand.green);
    final arrow = dark ? Brand.amberDark : Brand.amber;
    return Semantics(
      label: 'SalesUp',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _MarkPainter(loop: loop, arrow: arrow)),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.loop, required this.arrow});

  final Color loop;
  final Color arrow;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 120);
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final circle = Path()
      ..moveTo(96, 38)
      ..arcToPoint(const Offset(100, 72),
          radius: const Radius.circular(44), largeArc: true, clockwise: false);
    final head = Path()
      ..moveTo(84, 30)
      ..lineTo(98, 36)
      ..lineTo(96, 20);
    final up = Path()
      ..moveTo(60, 82)
      ..lineTo(60, 42)
      ..moveTo(44, 56)
      ..lineTo(60, 40)
      ..lineTo(76, 56);

    canvas.drawPath(circle, stroke(loop));
    canvas.drawPath(head, stroke(loop));
    canvas.drawPath(up, stroke(arrow));
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.loop != loop || old.arrow != arrow;
}
