import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/presentation/atomic_design/molecules/feature_list_item.dart';
import '../../membership/models/membership_status.dart';
import '../../assessment/data/training_profile_store.dart';
import '../../assessment/models/training_profile.dart';
import '../../training/data/routine_profile.dart';
import '../../assessment/widgets/assessment_entry.dart';
import '../../gym_info/widgets/gym_info_section.dart';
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

  @override
  Widget build(BuildContext context) {
    final email = widget.previewMode
        ? 'Modo de prueba'
        : Supabase.instance.client.auth.currentUser?.email;
    final accountDescription = email == null || email.isEmpty
        ? 'Sesión activa de miembro.'
        : email;

    return FutureBuilder<AppUserProfile>(
      future: profileFuture,
      builder: (context, snapshot) {
        final profile = snapshot.data ?? AppUserProfile.empty();
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.person,
                    size: 54,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Perfil',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Información de cuenta, datos personales y preferencias.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  AssessmentEntry(
                    store: assessment,
                    membershipActive: widget.membership.active,
                    onOpenAiChat: widget.onOpenAiChat,
                    onOpenInfo: widget.onOpenInfo,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => editProfile(profile),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar datos'),
                  ),
                  const SizedBox(height: 20),
                  FeatureListItem(
                    icon: Icons.alternate_email,
                    title: 'Cuenta',
                    description: accountDescription,
                  ),
                  FeatureListItem(
                    icon: Icons.badge_outlined,
                    title: 'Membresía',
                    description: widget.membership.active
                        ? 'Membresía activa validada desde el perfil conectado.'
                        : 'Sin membresía activa. Puedes usar Inicio, tu evaluación y Perfil.',
                  ),
                  FeatureListItem(
                    icon: Icons.person_outline,
                    title: 'Nombre',
                    description: widget.membership.name.isEmpty
                        ? 'Pendiente de sincronizar desde administración.'
                        : widget.membership.name,
                  ),
                  FeatureListItem(
                    icon: Icons.cake_outlined,
                    title: 'Fecha de nacimiento',
                    description: profile.birthDate.isEmpty
                        ? 'Pendiente de completar.'
                        : profile.birthDate,
                  ),
                  FutureBuilder<TrainingProfile?>(
                    future: trainingFuture,
                    builder: (context, snapshot) {
                      final training = snapshot.data;
                      final goal = training?.goal.trim().isNotEmpty == true
                          ? training!.goal
                          : profile.goal;
                      final limitations = combineLimitations(
                        profile.limitations,
                        training?.limitations ?? '',
                      );
                      return Column(
                        children: [
                          FeatureListItem(
                            icon: Icons.flag_outlined,
                            title: 'Objetivo',
                            description: goal.isEmpty
                                ? 'Pendiente de completar.'
                                : goal,
                          ),
                          FeatureListItem(
                            icon: Icons.health_and_safety_outlined,
                            title: 'Limitaciones',
                            description: limitations.isEmpty
                                ? 'Sin limitaciones registradas.'
                                : limitations,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 16),
                  GymInfoSection(key: widget.gymInfoKey),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
