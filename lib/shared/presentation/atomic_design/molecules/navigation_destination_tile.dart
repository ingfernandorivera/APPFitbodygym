import 'package:flutter/material.dart';

import '../../../../core/navigation/app_navigation_destination.dart';

class NavigationDestinationTile extends StatelessWidget {
  const NavigationDestinationTile({super.key, required this.destination});

  final AppNavigationDestination destination;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unselectedColor =
        Theme.of(context).navigationBarTheme.iconTheme?.resolve({})?.color ??
        scheme.onSurfaceVariant;
    final selectedColor =
        Theme.of(
          context,
        ).navigationBarTheme.iconTheme?.resolve({WidgetState.selected})?.color ??
        scheme.primary;

    return NavigationDestination(
      tooltip: destination.tooltip,
      icon: destination.iconBuilder != null
          ? destination.iconBuilder!(
              context,
              selected: false,
              size: 24,
              color: unselectedColor,
            )
          : Icon(destination.icon),
      selectedIcon: destination.iconBuilder != null
          ? destination.iconBuilder!(
              context,
              selected: true,
              size: 24,
              color: selectedColor,
            )
          : Icon(destination.selectedIcon),
      label: destination.label,
    );
  }
}
