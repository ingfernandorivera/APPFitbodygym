import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/presentation/atomic_design/atoms/glass_panel.dart';

class GymInfoSection extends StatelessWidget {
  const GymInfoSection({super.key, this.glassStyle = false});

  final bool glassStyle;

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

  Widget _buildGlassInfoRow({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Icon(icon, size: 18, color: const Color(0xFFFF6B80)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing,
        ],
      ],
    );

    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: content,
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: content,
        ),
      ),
    );
  }

  Widget _buildGlassCard(BuildContext context) {
    return GlassPanel(
      borderRadius: 24,
      blur: 16,
      padding: const EdgeInsets.all(20),
      gradientColors: const [Color(0x8C200A0E), Color(0x9C0F0A0C)],
      borderColor: Colors.white.withValues(alpha: 0.12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    'assets/images/fit_body_gym_logo.png',
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Fit Body Gym',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Entrenamiento personalizado, rutinas con GymChat y seguimiento en sala.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Divider(height: 24, color: Colors.white.withValues(alpha: 0.09)),
          _buildGlassInfoRow(
            icon: Icons.schedule_outlined,
            title: 'Horarios',
            subtitle:
                'Lunes a viernes: 5:00 a.m. a 9:00 p.m.\nSábado: 6:00 a.m. a 5:00 p.m.',
          ),
          const SizedBox(height: 12),
          _buildGlassInfoRow(
            icon: Icons.fitness_center_outlined,
            title: 'Información del gimnasio',
            subtitle:
                'Sala de pesas, máquinas guiadas, cardio, biblioteca de ejercicios en video y evaluaciones personalizadas para miembros de Fit Body Gym.',
          ),
          const SizedBox(height: 12),
          _buildGlassInfoRow(
            icon: Icons.share_outlined,
            title: 'Compartir app',
            subtitle:
                'Invita a otras personas a usar la app oficial de Fit Body Gym.',
            onTap: () => _copyShareLink(context),
            trailing: TextButton(
              onPressed: () => _copyShareLink(context),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                backgroundColor: AppColors.brand.withValues(alpha: 0.16),
                foregroundColor: const Color(0xFFFF6B80),
                side: BorderSide(
                  color: AppColors.brand.withValues(alpha: 0.36),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Copiar',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (glassStyle) {
      return _buildGlassCard(context);
    }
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
                      'Entrenamiento personalizado, rutinas con GymChat y seguimiento en sala.',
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
