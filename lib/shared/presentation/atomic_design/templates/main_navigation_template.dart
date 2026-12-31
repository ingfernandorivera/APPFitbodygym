import 'package:flutter/material.dart';

import '../../../../core/navigation/app_navigation_destination.dart';
import '../organisms/main_navigation_bar.dart';

class MainNavigationTemplate extends StatelessWidget {
  const MainNavigationTemplate({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.pages,
    required this.onSignOut,
  });

  final List<AppNavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<Widget> pages;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final current = destinations[selectedIndex];
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: current.iconBuilder != null
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  current.iconBuilder!(
                    context,
                    selected: true,
                    size: 24,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(current.label),
                ],
              )
            : Text(current.label),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: IndexedStack(index: selectedIndex, children: pages),
      bottomNavigationBar: MainNavigationBar(
        destinations: destinations,
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
      ),
    );
  }
}
