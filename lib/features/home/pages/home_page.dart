import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/presentation/atomic_design/atoms/glass_panel.dart';
import '../../../shared/presentation/atomic_design/atoms/gym_backdrop.dart';
import '../../../shared/presentation/atomic_design/molecules/membership_glass_pill.dart';
import '../../assessment/data/training_profile_store.dart';
import '../../assessment/widgets/assessment_entry.dart';
import '../../employee_evaluations/pages/employee_evaluation_page.dart';
import '../../membership/models/membership_status.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.membership,
    required this.onOpenAiChat,
    this.onOpenInfo,
    this.assessmentStore,
    this.previewMode = false,
  });

  final MembershipStatus membership;
  final bool previewMode;
  final VoidCallback onOpenAiChat;
  final VoidCallback? onOpenInfo;
  final TrainingProfileStore? assessmentStore;

  Widget _buildEvaluateCard(BuildContext context) {
    return GlassPanel(
      borderRadius: 20,
      blur: 14,
      padding: const EdgeInsets.all(16),
      gradientColors: const [Color(0x80180C0F), Color(0x88100A0C)],
      borderColor: Colors.white.withValues(alpha: 0.11),
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => EmployeeEvaluationPage(previewMode: previewMode),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0x24FFD166),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x47FFD166)),
            ),
            child: const Icon(
              Icons.star_outline_rounded,
              color: Color(0xFFFFD166),
              size: 22,
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Evaluar atención',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Calificá a los entrenadores en 3 pasos',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: Colors.white54,
            size: 22,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmedName = membership.name.trim();
    final greeting = trimmedName.isNotEmpty
        ? 'Hola, $trimmedName'
        : 'Bienvenido';

    return GymBackdrop(
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 112),
              children: [
                // Nivel 1 · Hero abierto (sin caja)
                const Text(
                  'FIT BODY GYM · TU ESPACIO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                    color: Color(0xFFFF6B80),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  greeting,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 32,
                    height: 1.12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: MembershipGlassPill(membership: membership),
                ),
                const SizedBox(height: 16),
                // Nivel 2 · Evaluar atención en vidrio ligero debajo de membresía
                _buildEvaluateCard(context),
                const SizedBox(height: 24),
                // Nivel 3 · Evaluación física protagonista en vidrio en 3 capas
                AssessmentEntry(
                  store: assessmentStore ?? TrainingProfileStore(),
                  membershipActive: membership.active,
                  onOpenAiChat: onOpenAiChat,
                  onOpenInfo: onOpenInfo,
                  openAutomatically: true,
                  glassStyle: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
