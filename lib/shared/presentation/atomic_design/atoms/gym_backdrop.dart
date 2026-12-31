import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

class GymBackdrop extends StatelessWidget {
  const GymBackdrop({
    super.key,
    required this.child,
    this.darker = false,
  });

  static const assetPath = 'assets/images/home_gym_background.jpg';

  final Widget child;
  final bool darker;

  @override
  Widget build(BuildContext context) {
    final gradientColors = darker
        ? const [
            Color(0xC80D0D0E),
            Color(0x8A0D0D0E),
            Color(0xA60D0D0E),
            Color(0xD80D0D0E),
          ]
        : const [
            Color(0xB80D0D0E),
            Color(0x660D0D0E),
            Color(0x880D0D0E),
            Color(0xCC0D0D0E),
          ];

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: Image.asset(
            assetPath,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const ColoredBox(
              color: AppColors.scaffold,
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.34, 0.72, 1.0],
                  colors: gradientColors,
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
