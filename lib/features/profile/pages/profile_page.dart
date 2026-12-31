import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/presentation/atomic_design/atoms/glass_panel.dart';
import '../../../shared/presentation/atomic_design/atoms/gym_backdrop.dart';
import '../../../shared/presentation/atomic_design/molecules/membership_glass_pill.dart';
import '../../assessment/data/training_profile_store.dart';
import '../../assessment/models/training_profile.dart';
import '../../assessment/widgets/assessment_entry.dart';
import '../../gym_info/widgets/gym_info_section.dart';
import '../../membership/models/membership_status.dart';
import '../../training/data/routine_profile.dart';
import '../data/app_user_profile_store.dart';
import '../models/app_user_profile.dart';
import 'edit_profile_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.membership,
    this.previewMode = false,
    this.assessmentStore,
    this.onOpenAiChat,
    this.onOpenInfo,
    this.gymInfoKey,
  });

  final MembershipStatus membership;
  final bool previewMode;
  final TrainingProfileStore? assessmentStore;
  final VoidCallback? onOpenAiChat;
  final VoidCallback? onOpenInfo;
  final Key? gymInfoKey;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Future<AppUserProfile> profileFuture;
  late final assessment =
      widget.assessmentStore ??
      TrainingProfileStore(
        storageUserId: widget.previewMode ? 'preview' : null,
      );
  late Future<TrainingProfile?> trainingFuture;

  void refreshAssessment() {
    final updated = assessment.load();
    setState(() {
      trainingFuture = updated;
    });
  }

  @override
  void dispose() {
    TrainingProfileStore.changes.removeListener(refreshAssessment);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    trainingFuture = assessment.load();
    TrainingProfileStore.changes.addListener(refreshAssessment);
    profileFuture = AppUserProfileStore(
      storageUserId: widget.previewMode ? 'preview' : null,
    ).load();
  }

  Future<void> editProfile(AppUserProfile profile) async {
    final result = await Navigator.push<AppUserProfile>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfilePage(initialProfile: profile),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        profileFuture = Future.value(result);
      });
    }
  }

  String _initialsFrom(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  String _formatBirthDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Pendiente de completar.';
    final isoMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (isoMatch != null) {
      return '${isoMatch.group(3)}/${isoMatch.group(2)}/${isoMatch.group(1)}';
    }
    return trimmed;
  }

  Widget _buildAvatar(String name) {
    final initials = _initialsFrom(name);
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x55FF1838), Color(0x448F071B)],
        ),
        border: Border.all(color: const Color(0x66FF6B80), width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33FF1838),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: initials.isNotEmpty
          ? Text(
              initials,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
                color: AppColors.textPrimary,
              ),
            )
          : const Icon(
              Icons.person_rounded,
              size: 26,
              color: Color(0xFFFF6B80),
            ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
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
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRowDivider() =>
      Divider(height: 20, color: Colors.white.withValues(alpha: 0.08));

  @override
  Widget build(BuildContext context) {
    final email = widget.previewMode
        ? 'Modo de prueba'
        : Supabase.instance.client.auth.currentUser?.email;
    final accountDescription = email == null || email.isEmpty
        ? 'Sesión activa de miembro.'
        : email;

    return GymBackdrop(
      child: SafeArea(
        bottom: false,
        child: FutureBuilder<AppUserProfile>(
          future: profileFuture,
          builder: (context, snapshot) {
            final profile = snapshot.data ?? AppUserProfile.empty();
            final rawName = widget.membership.name.trim().isNotEmpty
                ? widget.membership.name.trim()
                : profile.fullName.trim();
            final displayName = rawName.isNotEmpty ? rawName : 'Mi perfil';
            final phone = profile.phone.trim();

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 112),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Nivel 1 · Hero abierto (sin caja)
                      const Text(
                        'MI PERFIL · FIT BODY GYM',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.6,
                          color: Color(0xFFFF6B80),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _buildAvatar(rawName),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 26,
                                    height: 1.12,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  accountDescription,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: MembershipGlassPill(
                          membership: widget.membership,
                          showDetail: false,
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Nivel 2 · Evaluación física en vidrio en 3 capas
                      AssessmentEntry(
                        store: assessment,
                        membershipActive: widget.membership.active,
                        onOpenAiChat: widget.onOpenAiChat,
                        onOpenInfo: widget.onOpenInfo,
                        glassStyle: true,
                      ),
                      const SizedBox(height: 24),
                      // Nivel 3 · Datos personales en vidrio
                      GlassPanel(
                        borderRadius: 24,
                        blur: 16,
                        padding: const EdgeInsets.all(20),
                        gradientColors: const [
                          Color(0x94240B10),
                          Color(0xA3100A0C),
                        ],
                        borderColor: Colors.white.withValues(alpha: 0.13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'DATOS DE CUENTA',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: Color(0xFFFF6B80),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Tu información',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _buildInfoRow(
                              icon: Icons.alternate_email,
                              label: 'Cuenta',
                              value: accountDescription,
                            ),
                            _buildRowDivider(),
                            _buildInfoRow(
                              icon: Icons.badge_outlined,
                              label: 'Membresía',
                              value: widget.membership.active
                                  ? 'Membresía activa validada desde el perfil conectado.'
                                  : 'Sin membresía activa. Puedes usar Inicio, tu evaluación y Perfil.',
                            ),
                            _buildRowDivider(),
                            _buildInfoRow(
                              icon: Icons.person_outline,
                              label: 'Nombre',
                              value: widget.membership.name.isEmpty
                                  ? 'Pendiente de sincronizar desde administración.'
                                  : widget.membership.name,
                            ),
                            _buildRowDivider(),
                            _buildInfoRow(
                              icon: Icons.cake_outlined,
                              label: 'Fecha de nacimiento',
                              value: _formatBirthDate(profile.birthDate),
                            ),
                            if (phone.isNotEmpty) ...[
                              _buildRowDivider(),
                              _buildInfoRow(
                                icon: Icons.phone_outlined,
                                label: 'Teléfono',
                                value: phone,
                              ),
                            ],
                            _buildRowDivider(),
                            FutureBuilder<TrainingProfile?>(
                              future: trainingFuture,
                              builder: (context, snapshot) {
                                final training = snapshot.data;
                                final goal =
                                    training?.goal.trim().isNotEmpty == true
                                    ? training!.goal
                                    : profile.goal;
                                final limitations = combineLimitations(
                                  profile.limitations,
                                  training?.limitations ?? '',
                                );
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildInfoRow(
                                      icon: Icons.flag_outlined,
                                      label: 'Objetivo',
                                      value: goal.isEmpty
                                          ? 'Pendiente de completar.'
                                          : goal,
                                    ),
                                    _buildRowDivider(),
                                    _buildInfoRow(
                                      icon: Icons.health_and_safety_outlined,
                                      label: 'Limitaciones',
                                      value: limitations.isEmpty
                                          ? 'Sin limitaciones registradas.'
                                          : limitations,
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 20),
                            OutlinedButton.icon(
                              onPressed: () => editProfile(profile),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(46),
                                backgroundColor: AppColors.brand.withValues(
                                  alpha: 0.14,
                                ),
                                side: BorderSide(
                                  color: AppColors.brand.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                                foregroundColor: AppColors.textPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text(
                                'Editar datos',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Nivel 4 · Información del gimnasio en vidrio
                      GymInfoSection(key: widget.gymInfoKey, glassStyle: true),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
