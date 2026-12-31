import 'package:flutter/material.dart';

import '../../../../core/navigation/app_navigation_destination.dart';
import '../molecules/auth_header.dart';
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
    final hasBackdrop = current.transparentAppBar;
    final Widget titleWidget;
    if (hasBackdrop) {
      titleWidget = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                AuthHeader.brandLogoAsset,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            current.label,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      );
    } else if (current.iconBuilder != null) {
      titleWidget = Row(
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
      );
    } else {
      titleWidget = Text(current.label);
    }

    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: hasBackdrop,
      appBar: AppBar(
        backgroundColor: hasBackdrop ? Colors.transparent : null,
        surfaceTintColor: hasBackdrop ? Colors.transparent : null,
        title: titleWidget,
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
