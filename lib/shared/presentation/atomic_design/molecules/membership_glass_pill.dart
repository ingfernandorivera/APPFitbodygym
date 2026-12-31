import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../features/membership/models/membership_status.dart';
import '../atoms/glass_panel.dart';

class MembershipGlassPill extends StatelessWidget {
  const MembershipGlassPill({
    super.key,
    required this.membership,
    this.showDetail = true,
  });

  final MembershipStatus membership;
  final bool showDetail;

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  @override
  Widget build(BuildContext context) {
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
          if (showDetail && detail != null) ...[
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
}
