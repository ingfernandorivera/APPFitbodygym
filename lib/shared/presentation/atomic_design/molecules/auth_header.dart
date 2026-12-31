import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../atoms/brand_icon.dart';

class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.icon,
    required this.iconSize,
    required this.title,
    required this.titleFontSize,
    this.subtitle,
    this.subtitleColor = Colors.white70,
    this.iconTitleSpacing = 18,
    this.titleSubtitleSpacing = 8,
    this.useBrandLogo = false,
  });

  static const brandLogoAsset = 'assets/images/fit_body_gym_logo.png';

  final IconData icon;
  final double iconSize;
  final String title;
  final double titleFontSize;
  final String? subtitle;
  final Color subtitleColor;
  final double iconTitleSpacing;
  final double titleSubtitleSpacing;
  final bool useBrandLogo;

  @override
  Widget build(BuildContext context) {
    final emblemSize = iconSize * 1.45;
    final emblem = useBrandLogo
        ? Container(
            width: emblemSize,
            height: emblemSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.brand.withValues(alpha: 0.34),
                  blurRadius: 28,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: Image.asset(
                brandLogoAsset,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => BrandIcon(icon: icon, size: iconSize),
              ),
            ),
          )
        : BrandIcon(icon: icon, size: iconSize);

    return Column(
      children: [
        emblem,
        SizedBox(height: iconTitleSpacing),
        Text(
          title,
          style: TextStyle(
            fontSize: titleFontSize,
            fontWeight: FontWeight.w900,
          ),
          textAlign: TextAlign.center,
        ),
        if (subtitle != null) ...[
          SizedBox(height: titleSubtitleSpacing),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: TextStyle(color: subtitleColor, height: 1.5),
          ),
        ],
      ],
    );
  }
}
