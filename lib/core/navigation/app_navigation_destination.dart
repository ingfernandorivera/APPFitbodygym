import 'package:flutter/material.dart';

typedef NavigationIconBuilder =
    Widget Function(
      BuildContext context, {
      required bool selected,
      required double size,
      required Color color,
    });

class AppNavigationDestination {
  const AppNavigationDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.tooltip,
    this.iconBuilder,
    this.transparentAppBar = false,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String tooltip;
  final NavigationIconBuilder? iconBuilder;
  final bool transparentAppBar;
}
