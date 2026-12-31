import 'package:flutter/material.dart';

import '../../shared/presentation/atomic_design/atoms/gym_chat_icon.dart';
import 'app_navigation_destination.dart';

abstract final class AuthenticatedDestinations {
  static Widget _buildGymChatIcon(
    BuildContext context, {
    required bool selected,
    required double size,
    required Color color,
  }) => GymChatIcon(size: size, color: color, filled: selected);

  static const home = AppNavigationDestination(
    label: 'Inicio',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
    tooltip: 'Ir a Inicio',
    transparentAppBar: true,
  );

  static const training = AppNavigationDestination(
    label: 'Entrenar',
    icon: Icons.fitness_center_outlined,
    selectedIcon: Icons.fitness_center,
    tooltip: 'Ir a Entrenar',
  );

  static const aiChat = AppNavigationDestination(
    label: 'GymChat',
    icon: Icons.forum_outlined,
    selectedIcon: Icons.forum_rounded,
    tooltip: 'Ir a GymChat',
    iconBuilder: _buildGymChatIcon,
  );

  static const progress = AppNavigationDestination(
    label: 'Progreso',
    icon: Icons.show_chart_outlined,
    selectedIcon: Icons.show_chart,
    tooltip: 'Ir a Progreso',
  );

  static const profile = AppNavigationDestination(
    label: 'Perfil',
    icon: Icons.person_outline,
    selectedIcon: Icons.person,
    tooltip: 'Ir a Perfil',
    transparentAppBar: true,
  );

  static const all = [home, training, aiChat, progress, profile];
}
