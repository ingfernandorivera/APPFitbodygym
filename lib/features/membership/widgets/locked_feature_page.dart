import 'package:flutter/material.dart';

class LockedFeaturePage extends StatelessWidget {
  const LockedFeaturePage({
    super.key,
    required this.title,
    required this.icon,
    this.customIcon,
  });

  final String title;
  final IconData icon;
  final Widget? customIcon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            customIcon ??
                Icon(
                  icon,
                  size: 58,
                  color: Theme.of(context).colorScheme.primary,
                ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            const Text(
              'Este módulo se desbloquea con una membresía activa. En Perfil puedes consultar los horarios y la información del gimnasio.',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
