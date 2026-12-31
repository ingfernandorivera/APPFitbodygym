import 'package:flutter/material.dart';

class GymChatIcon extends StatelessWidget {
  const GymChatIcon({
    super.key,
    this.size = 24,
    this.color,
    this.filled = true,
  });

  final double size;
  final Color? color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.primary;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _GymChatIconPainter(color: effectiveColor, filled: filled),
      ),
    );
  }
}

class _GymChatIconPainter extends CustomPainter {
  const _GymChatIconPainter({required this.color, required this.filled});

  final Color color;
  final bool filled;

  Path _buildBubblePath() {
    return Path()
      ..moveTo(7.5, 3.2)
      ..lineTo(16.5, 3.2)
      ..quadraticBezierTo(21.4, 3.2, 21.4, 8.1)
      ..lineTo(21.4, 13.5)
      ..quadraticBezierTo(21.4, 18.4, 16.5, 18.4)
      ..lineTo(8.6, 18.4)
      ..quadraticBezierTo(6.2, 20.4, 3.7, 21.1)
      ..quadraticBezierTo(3.1, 21.25, 3.35, 20.65)
      ..quadraticBezierTo(4.1, 19.0, 4.3, 17.5)
      ..quadraticBezierTo(2.6, 16.0, 2.6, 13.5)
      ..lineTo(2.6, 8.1)
      ..quadraticBezierTo(2.6, 3.2, 7.5, 3.2)
      ..close();
  }

  Path _buildSparklePath(double cx, double cy, double r, double pinch) {
    return Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx + pinch, cy - pinch, cx + r, cy)
      ..quadraticBezierTo(cx + pinch, cy + pinch, cx, cy + r)
      ..quadraticBezierTo(cx - pinch, cy + pinch, cx - r, cy)
      ..quadraticBezierTo(cx - pinch, cy - pinch, cx, cy - r)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24.0, size.height / 24.0);

    final bubble = _buildBubblePath();
    final mainStar = _buildSparklePath(11.2, 10.8, 4.2, 0.42);
    final miniStar = _buildSparklePath(16.4, 7.6, 1.55, 0.2);

    if (filled) {
      final combined = Path()
        ..fillType = PathFillType.evenOdd
        ..addPath(bubble, Offset.zero)
        ..addPath(mainStar, Offset.zero)
        ..addPath(miniStar, Offset.zero);
      canvas.drawPath(
        combined,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
    } else {
      canvas.drawPath(
        bubble,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.85
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..isAntiAlias = true,
      );
      final fillPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.drawPath(mainStar, fillPaint);
      canvas.drawPath(miniStar, fillPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GymChatIconPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.filled != filled;
}
