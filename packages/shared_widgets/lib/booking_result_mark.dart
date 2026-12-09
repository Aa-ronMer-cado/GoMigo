import 'package:flutter/material.dart';

class BookingResultMark extends StatelessWidget {
  const BookingResultMark({
    super.key,
    required this.asset,
    this.declined = false,
  });

  final String asset;

  final bool declined;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 640),
    builder: (context, progress, child) {
      final circle = Curves.easeOutBack.transform((progress * 2).clamp(0, 1));
      return Center(
        child: Transform.scale(
          scale: .75 + .25 * circle,
          child: Opacity(
            opacity: (progress * 3).clamp(0, 1),
            child: CustomPaint(
              foregroundPainter: _ResultStroke(
                declined: declined,
                progress: ((progress - .25) / .75).clamp(0, 1),
              ),
              child: child,
            ),
          ),
        ),
      );
    },
    child: Image.asset(
      asset,
      width: declined ? 206 : 191,
      height: declined ? 206 : 182,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    ),
  );
}

class _ResultStroke extends CustomPainter {
  const _ResultStroke({required this.declined, required this.progress});

  final bool declined;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    Offset point(double x, double y) => center + Offset(x, y);
    final path = Path();
    if (declined) {
      path.moveTo(point(-13, -13).dx, point(-13, -13).dy);
      path.relativeLineTo(26, 26);
      path.moveTo(point(13, -13).dx, point(13, -13).dy);
      path.relativeLineTo(-26, 26);
    } else {
      path.moveTo(point(-18, 1).dx, point(-18, 1).dy);
      path.relativeLineTo(12, 12);
      path.relativeLineTo(25, -25);
    }
    final paint = Paint()
      ..color = declined ? const Color(0xFF872F27) : const Color(0xFF36563A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final metrics = path.computeMetrics().toList();
    var remaining =
        metrics.fold<double>(0, (sum, m) => sum + m.length) * progress;
    for (final metric in metrics) {
      if (remaining <= 0) break;
      canvas.drawPath(
        metric.extractPath(0, remaining.clamp(0, metric.length)),
        paint,
      );
      remaining -= metric.length;
    }
  }

  @override
  bool shouldRepaint(_ResultStroke oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.declined != declined;
}
