import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// The same names drive the touch regions and the accessible text buttons.
class MuscleMap extends StatefulWidget {
  const MuscleMap({super.key, required this.selected});

  final String selected;

  @override
  State<MuscleMap> createState() => _MuscleMapState();
}

class _MuscleMapState extends State<MuscleMap> {
  late bool back =
      _rear.contains(widget.selected) && !_front.contains(widget.selected);
  String? highlighted;

  static const _front = [
    'Hombros',
    'Pecho',
    'Bíceps',
    'Antebrazos',
    'Abdomen',
    'Oblicuos',
    'Aductores',
    'Cuádriceps',
    'Pantorrillas',
  ];
  static const _rear = [
    'Trapecio',
    'Hombros',
    'Tríceps',
    'Espalda',
    'Antebrazos',
    'Zona lumbar',
    'Glúteos',
    'Isquiotibiales',
    'Pantorrillas',
  ];

  void highlight(String? name) {
    if (highlighted != name) setState(() => highlighted = name);
  }

  void select(String? name) {
    if (name != null) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final active = highlighted ?? widget.selected;
    final figure = back ? _Figure.rear : _Figure.front;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Mapa corporal',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Cerrar',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Text(
            'Tocá un músculo o su nombre para ver los ejercicios.',
            style: TextStyle(color: AppColors.textMuted),
          ),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: AppColors.brandDark,
              selectedForegroundColor: Colors.white,
            ),
            segments: const [
              ButtonSegment(value: false, label: Text('De frente')),
              ButtonSegment(value: true, label: Text('De espaldas')),
            ],
            selected: {back},
            onSelectionChanged: (selection) => setState(() {
              back = selection.first;
              highlighted = null;
            }),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                flex: 6,
                child: AspectRatio(
                  aspectRatio: _Figure.width / _Figure.height,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      String? hit(Offset position) =>
                          figure.hit(position * (_Figure.width / box.maxWidth));
                      return MouseRegion(
                        onHover: (event) => highlight(hit(event.localPosition)),
                        onExit: (_) => highlight(null),
                        child: GestureDetector(
                          excludeFromSemantics: true,
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (event) =>
                              highlight(hit(event.localPosition)),
                          onTapCancel: () => highlight(null),
                          onTapUp: (event) => select(hit(event.localPosition)),
                          child: CustomPaint(
                            key: const ValueKey('muscle-figure'),
                            painter: _MusclePainter(figure, active),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final name in back ? _rear : _front)
                      TextButton(
                        style: TextButton.styleFrom(
                          alignment: Alignment.centerLeft,
                          foregroundColor: AppColors.textPrimary,
                          backgroundColor: active == name
                              ? AppColors.brandDark
                              : null,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                        ),
                        onHover: (over) => highlight(over ? name : null),
                        onPressed: () => select(name),
                        child: Text(name),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Coordinates are measured from the centre line. Draw one half and mirror it
// so left and right limbs share both the outlines and their hit targets.
class _Figure {
  static const width = 220.0;
  static const height = 416.0;
  static final front = _Figure(false);
  static final rear = _Figure(true);

  final parts = <String, Path>{};
  final details = Path();

  _Figure(bool back) {
    parts[''] = Path()
      ..moveTo(0, 7)
      ..cubicTo(19, 7, 20, 19, 17, 32)
      ..quadraticBezierTo(21, 32, 16, 41)
      ..lineTo(12, 46)
      ..lineTo(13, 54)
      ..lineTo(28, 62)
      ..lineTo(0, 74)
      ..moveTo(0, 173)
      ..lineTo(36, 167)
      ..lineTo(38, 207)
      ..lineTo(0, 223)
      ..moveTo(86, 193)
      ..lineTo(94, 188)
      ..lineTo(104, 198)
      ..lineTo(108, 210)
      ..lineTo(104, 209)
      ..lineTo(101, 205)
      ..lineTo(104, 221)
      ..lineTo(99, 228)
      ..lineTo(90, 222)
      ..lineTo(86, 208)
      ..close()
      ..moveTo(12, 278)
      ..lineTo(37, 276)
      ..lineTo(35, 297)
      ..lineTo(14, 298)
      ..close()
      ..moveTo(17, 360)
      ..lineTo(31, 354)
      ..lineTo(31, 382)
      ..quadraticBezierTo(33, 391, 44, 399)
      ..lineTo(44, 405)
      ..quadraticBezierTo(31, 410, 14, 403)
      ..lineTo(15, 389)
      ..close();
    parts['Hombros'] = Path()
      ..moveTo(32, 64)
      ..cubicTo(53, 60, 66, 74, 66, 98)
      ..quadraticBezierTo(52, 95, 44, 85)
      ..close();
    parts[back ? 'Tríceps' : 'Bíceps'] = Path()
      ..moveTo(46, 89)
      ..quadraticBezierTo(56, 97, 66, 98)
      ..quadraticBezierTo(75, 117, 75, 136)
      ..lineTo(60, 143)
      ..quadraticBezierTo(44, 124, 46, 89)
      ..close();
    parts['Antebrazos'] = Path()
      ..moveTo(60, 143)
      ..lineTo(75, 136)
      ..cubicTo(89, 149, 87, 170, 95, 190)
      ..lineTo(85, 196)
      ..quadraticBezierTo(62, 165, 60, 143)
      ..close();
    parts['Pantorrillas'] = Path()
      ..moveTo(14, 297)
      ..lineTo(35, 296)
      ..cubicTo(47, 327, 33, 348, 31, 375)
      ..lineTo(18, 376)
      ..cubicTo(17, 351, 5, 338, 14, 297)
      ..close();
    details
      ..moveTo(49, 95)
      ..quadraticBezierTo(69, 120, 65, 138)
      ..moveTo(72, 140)
      ..quadraticBezierTo(72, 158, 88, 184)
      ..moveTo(14, 42)
      ..quadraticBezierTo(10, 52, 0, 52)
      ..moveTo(23, 302)
      ..quadraticBezierTo(back ? 32 : 21, 323, 24, 363);
    if (back) {
      parts['Trapecio'] = Path()
        ..moveTo(0, 51)
        ..quadraticBezierTo(12, 53, 38, 64)
        ..quadraticBezierTo(15, 78, 0, 124);
      parts['Espalda'] = Path()
        ..moveTo(37, 65)
        ..lineTo(47, 89)
        ..quadraticBezierTo(42, 113, 35, 137)
        ..lineTo(33, 154)
        ..quadraticBezierTo(12, 142, 0, 124)
        ..quadraticBezierTo(16, 77, 37, 65);
      parts['Zona lumbar'] = Path()
        ..moveTo(0, 124)
        ..quadraticBezierTo(12, 142, 33, 154)
        ..lineTo(39, 176)
        ..quadraticBezierTo(17, 169, 0, 189);
      parts['Glúteos'] = Path()
        ..moveTo(0, 189)
        ..quadraticBezierTo(16, 168, 39, 176)
        ..quadraticBezierTo(48, 197, 43, 215)
        ..quadraticBezierTo(25, 233, 0, 216);
      parts['Isquiotibiales'] = Path()
        ..moveTo(1, 217)
        ..quadraticBezierTo(25, 233, 43, 215)
        ..quadraticBezierTo(49, 238, 36, 288)
        ..lineTo(13, 290)
        ..quadraticBezierTo(1, 249, 1, 217);
      details
        ..moveTo(45, 90)
        ..quadraticBezierTo(18, 91, 5, 120)
        ..moveTo(12, 141)
        ..lineTo(7, 180)
        ..moveTo(29, 224)
        ..quadraticBezierTo(18, 251, 25, 282);
    } else {
      parts['Pecho'] = Path()
        ..moveTo(0, 70)
        ..quadraticBezierTo(11, 63, 32, 64)
        ..lineTo(46, 89)
        ..quadraticBezierTo(37, 117, 0, 106);
      parts['Abdomen'] = Path()
        ..moveTo(0, 106)
        ..lineTo(20, 109)
        ..lineTo(15, 167)
        ..quadraticBezierTo(13, 186, 0, 197);
      parts['Oblicuos'] = Path()
        ..moveTo(20, 109)
        ..quadraticBezierTo(39, 107, 46, 89)
        ..quadraticBezierTo(41, 117, 34, 145)
        ..lineTo(38, 174)
        ..lineTo(12, 181)
        ..lineTo(15, 167)
        ..close();
      parts['Aductores'] = Path()
        ..moveTo(0, 216)
        ..lineTo(7, 195)
        ..lineTo(29, 180)
        ..quadraticBezierTo(12, 218, 9, 256)
        ..close();
      parts['Cuádriceps'] = Path()
        ..moveTo(29, 180)
        ..lineTo(38, 174)
        ..cubicTo(52, 215, 43, 249, 36, 282)
        ..lineTo(25, 278)
        ..lineTo(13, 286)
        ..lineTo(9, 256)
        ..quadraticBezierTo(12, 218, 29, 180);
      for (final y in [124.0, 142.0, 160.0]) {
        details
          ..moveTo(0, y)
          ..quadraticBezierTo(8, y - 3, 16, y);
      }
      details
        ..moveTo(37, 193)
        ..quadraticBezierTo(42, 233, 25, 275)
        ..moveTo(25, 199)
        ..quadraticBezierTo(16, 245, 25, 275)
        ..moveTo(18, 284)
        ..quadraticBezierTo(24, 300, 31, 284);
    }
  }

  String? hit(Offset point) {
    final local = Offset((point.dx - width / 2).abs(), point.dy);
    // Give small targets a margin, but prefer an exact hit on a neighbour.
    for (final delta in [
      Offset.zero,
      const Offset(6, 0),
      const Offset(-6, 0),
      const Offset(0, 6),
      const Offset(0, -6),
    ]) {
      for (final part in parts.entries) {
        if (part.key.isNotEmpty && part.value.contains(local + delta)) {
          return part.key;
        }
      }
    }
    return null;
  }
}

class _MusclePainter extends CustomPainter {
  const _MusclePainter(this.figure, this.active);
  final _Figure figure;
  final String active;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, 0);
    canvas.scale(size.width / _Figure.width);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..color = AppColors.scaffold;
    final fill = Paint();
    for (final side in [1.0, -1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      for (final part in figure.parts.entries) {
        final selected = part.key == active;
        fill.shader = LinearGradient(
          colors: selected
              ? const [Color(0xffff6372), AppColors.brand, AppColors.brandDark]
              : part.key.isEmpty
              ? const [Color(0xff77747a), Color(0xff49474c)]
              : const [Color(0xff96949b), Color(0xffe3dfe1), Color(0xffaaa5ad)],
        ).createShader(part.value.getBounds());
        canvas.drawPath(part.value, fill);
        canvas.drawPath(part.value, edge);
      }
      canvas.drawPath(
        figure.details,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x700d0d0e)
          ..strokeWidth = 1.3,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MusclePainter oldDelegate) =>
      oldDelegate.active != active || oldDelegate.figure != figure;
}
