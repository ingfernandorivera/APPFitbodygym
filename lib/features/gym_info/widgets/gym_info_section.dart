import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';

class GymInfoSection extends StatelessWidget {
  const GymInfoSection({super.key});

  static const officialAppUrl =
      'https://ingfernandorivera.github.io/APPFitbodygym/';

  Future<void> _copyShareLink(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: officialAppUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Enlace de Fit Body Gym copiado para compartir.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.outline.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.scaffold,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Image.asset(
                  'assets/images/fit_body_gym_logo.png',
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fit Body Gym',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Entrenamiento personalizado, rutinas con Coach IA y seguimiento en sala.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.schedule_outlined, color: AppColors.brand),
            title: Text('Horarios'),
            subtitle: Text(
              'Lunes a viernes: 5:00 a.m. a 9:00 p.m.\nSábado: 6:00 a.m. a 5:00 p.m.',
            ),
          ),
          const ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.fitness_center_outlined, color: AppColors.brand),
            title: Text('Información del gimnasio'),
            subtitle: Text(
              'Sala de pesas, máquinas guiadas, cardio, biblioteca de ejercicios en video y evaluaciones personalizadas para miembros de Fit Body Gym.',
            ),
          ),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.share_outlined, color: AppColors.brand),
            title: const Text('Compartir app'),
            subtitle: const Text(
              'Invita a otras personas a usar la app oficial de Fit Body Gym.',
            ),
            trailing: TextButton(
              onPressed: () => _copyShareLink(context),
              child: const Text('Copiar'),
            ),
            onTap: () => _copyShareLink(context),
          ),
        ],
        ),
      ),
    );
  }
}
