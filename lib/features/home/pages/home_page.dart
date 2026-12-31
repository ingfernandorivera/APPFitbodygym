import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/presentation/atomic_design/atoms/glass_panel.dart';
import '../../../shared/presentation/atomic_design/atoms/gym_backdrop.dart';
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

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  Widget _buildMembershipGlass() {
    final warning = membership.active && membership.days <= 7;
    final Color statusColor = !membership.active
        ? Colors.redAccent
        : warning
        ? Colors.orangeAccent
        : const Color(0xFF4ADE80);

    final String statusLabel = membership.authorizedAccess
        ? 'Acceso autorizado'
        : !membership.active
        ? (membership.end == null
              ? 'Sin membresía vinculada'
              : 'Membresía inactiva')
        : warning
        ? 'Próxima a vencer'
        : 'Membresía activa';

    String? dateText;
    if (membership.authorizedAccess &&
        membership.authorizedAccessExpiresAt != null) {
      dateText =
          'Acceso hasta ${_formatDate(membership.authorizedAccessExpiresAt!)}';
    } else if (membership.end != null) {
      dateText = 'Vence ${_formatDate(membership.end!)}';
    }

    String? detail;
    if (!membership.active) {
      detail =
          'Renueva para acceder a entrenamiento, GymChat y progreso. Tu evaluación sigue disponible.';
    } else if (warning) {
      detail = 'Tu membresía vence en ${membership.days} día(s).';
    }

    return GlassPanel(
      borderRadius: 16,
      blur: 14,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      gradientColors: const [Color(0x88140C0E), Color(0x8C0D0A0B)],
      borderColor: statusColor.withValues(alpha: 0.30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.8),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      statusLabel,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              if (dateText != null)
                Text(
                  '· $dateText',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(
              detail,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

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
                  child: _buildMembershipGlass(),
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
