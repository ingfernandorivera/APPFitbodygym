import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../assessment/data/training_profile_store.dart';
import '../../assessment/models/training_profile.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_catalog_repository.dart';
import '../data/routine_profile.dart';
import '../data/trainer_alternatives.dart';
import '../data/workout_plan_store.dart';
import '../models/workout_plan.dart';
import '../widgets/exercise_video_player.dart';
import 'exercise_library_page.dart';

bool get canChooseAlternatives =>
    SupabaseConfig.isConfigured &&
    Supabase.instance.client.auth.currentUser?.appMetadata['trainer'] == true;

String _equipmentLabel(String? equipment) => switch (equipment) {
  'dumbbell' => 'Mancuernas',
  'barbell' => 'Barra',
  'cable' => 'Polea',
  'machine' => 'Máquina',
  'smith_machine' => 'Máquina Smith',
  'bodyweight' => 'Peso corporal',
  _ => 'Equipo de sala',
};

Future<WorkoutExercise?> chooseSessionAlternative(
  BuildContext context,
  WorkoutExercise exercise, {
  String? storageUserId,
  Set<String> sessionExerciseIds = const {},
  WorkoutExercise? currentExercise,
}) => _open(
  context,
  exercise,
  false,
  storageUserId: storageUserId,
  sessionExerciseIds: sessionExerciseIds,
  currentExercise: currentExercise,
);

Future<void> editSessionAlternatives(
  BuildContext context,
  WorkoutExercise exercise,
) async {
  await _open(context, exercise, true);
}

Widget _buildThumbnail(WorkoutExercise e) {
  final asset = ExerciseLibraryPage.thumbnailAssetFor(e);
  const fallback = Icon(
    Icons.fitness_center_rounded,
    size: 22,
    color: AppColors.textMuted,
  );
  return Container(
    width: 56,
    height: 44,
    decoration: BoxDecoration(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
    ),
    clipBehavior: Clip.antiAlias,
    child: asset == null
        ? fallback
        : Image.asset(
            'assets/images/exercise_thumbnails/$asset',
            fit: BoxFit.contain,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => fallback,
          ),
  );
}

Future<WorkoutExercise?> _open(
  BuildContext context,
  WorkoutExercise exercise,
  bool edit, {
  String? storageUserId,
  Set<String> sessionExerciseIds = const {},
  WorkoutExercise? currentExercise,
}) async {
  final original =
      ExerciseCatalog.exercises
          .where(
            (e) =>
                e.stableId == exercise.stableId ||
                e.id == exercise.id ||
                ExerciseCatalogRepository.normalize(e.name) ==
                    ExerciseCatalogRepository.normalize(exercise.name),
          )
          .firstOrNull ??
      exercise;
  final sourceIds = {
    original.id,
    original.stableId,
    exercise.id,
    exercise.stableId,
    if (currentExercise != null) ...[
      currentExercise.id,
      currentExercise.stableId,
    ],
  }.toList();

  Future<List<SessionAlternativeOption>> load() async {
    TrainingProfile? profile;
    if (!edit && storageUserId != null && storageUserId.isNotEmpty) {
      try {
        profile = await routineProfile(
          TrainingProfileStore(storageUserId: storageUserId),
        );
      } on StateError {
        // No ofrecer sustituciones si el perfil está pendiente de revisión.
        return [];
      }
    }

    final approved = <String>{};
    try {
      final db = Supabase.instance.client;
      final rows = await db
          .from('trainer_exercise_alternatives')
          .select('alternative_id')
          .inFilter('exercise_id', sourceIds);
      for (final r in rows) {
        final altId = r['alternative_id'];
        if (altId is String && altId.isNotEmpty) {
          approved.add(altId);
        }
      }
    } catch (_) {
      // Si Supabase no está inicializado o falla la red, usamos el catálogo oficial.
    }

    final catalog = await const ExerciseCatalogRepository().load();

    if (edit) {
      return [
        for (final e in catalog)
          if (!sourceIds.contains(e.stableId) &&
              !sourceIds.contains(e.id) &&
              !ExerciseCatalog.isExcluded(
                id: e.id,
                catalogId: e.stableId,
                name: e.name,
              ) &&
              e.mediaStatus == 'video' &&
              (e.mediaUrl?.isNotEmpty ?? false))
            SessionAlternativeOption(
              exercise: e,
              isRecommended:
                  approved.contains(e.stableId) || approved.contains(e.id),
              isTrainerApproved:
                  approved.contains(e.stableId) || approved.contains(e.id),
            ),
      ];
    }

    final excludedSessionIds = <String>{...sourceIds, ...sessionExerciseIds};
    final otherRoutineDays = <String, int>{};
    if (storageUserId != null && storageUserId.isNotEmpty) {
      try {
        final activePlan = await WorkoutPlanStore(
          storageUserId: storageUserId,
        ).load();
        if (activePlan != null) {
          for (final d in activePlan.days) {
            for (final planEx in d.exercises) {
              if (excludedSessionIds.contains(planEx.id) ||
                  excludedSessionIds.contains(planEx.stableId)) {
                continue;
              }
              otherRoutineDays.putIfAbsent(planEx.stableId, () => d.dayNumber);
              otherRoutineDays.putIfAbsent(planEx.id, () => d.dayNumber);
            }
          }
        }
      } catch (_) {}
    }

    final trainerMap = <String, Set<String>>{};
    if (approved.isNotEmpty) {
      for (final id in sourceIds) {
        trainerMap[id] = approved;
      }
    }

    return TrainerAlternativesService.sessionAlternativesFor(
      original,
      profile: profile,
      catalog: catalog,
      trainerApprovedByExercise: trainerMap,
      excludedSessionIds: excludedSessionIds,
      otherRoutineDaysByExerciseId: otherRoutineDays,
      requireVideo: true,
    );
  }

  var future = load();
  var saving = false;
  return showModalBottomSheet<WorkoutExercise>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.scaffold,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.brand.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.brand.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.swap_horiz_rounded,
                      color: AppColors.brand,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          edit
                              ? 'Elegir alternativas'
                              : 'Alternativas disponibles',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          edit
                              ? exercise.name
                              : 'Reemplazo solo para hoy · ${exercise.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
            Expanded(
              child: FutureBuilder<List<SessionAlternativeOption>>(
                future: future,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: TextButton.icon(
                        onPressed: () => refresh(() => future = load()),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('No se pudieron cargar. Reintentar'),
                      ),
                    );
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final choices = snap.requireData;
                  if (choices.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'Todavía no hay alternativas disponibles compatibles con tu rutina y restricciones.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            height: 1.4,
                          ),
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: choices.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final opt = choices[i];
                      final e = opt.exercise;
                      if (edit) {
                        return Material(
                          color: AppColors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: opt.isTrainerApproved
                                  ? AppColors.brand.withValues(alpha: 0.45)
                                  : Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: CheckboxListTile(
                            secondary: _buildThumbnail(e),
                            title: Text(
                              e.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${e.muscleGroup} · ${_equipmentLabel(e.equipment)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                            value: opt.isTrainerApproved,
                            onChanged: saving
                                ? null
                                : (value) async {
                                    refresh(() => saving = true);
                                    try {
                                      final table = Supabase.instance.client
                                          .from(
                                            'trainer_exercise_alternatives',
                                          );
                                      if (value == true) {
                                        await table.upsert({
                                          'exercise_id': original.stableId,
                                          'alternative_id': e.stableId,
                                        }, ignoreDuplicates: true);
                                      } else {
                                        await table
                                            .delete()
                                            .inFilter('exercise_id', sourceIds)
                                            .inFilter('alternative_id', [
                                              e.id,
                                              e.stableId,
                                            ]);
                                      }
                                      if (ctx.mounted) {
                                        refresh(() => future = load());
                                      }
                                    } catch (_) {
                                      if (ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'No se pudo guardar la alternativa.',
                                            ),
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (ctx.mounted) {
                                        refresh(() => saving = false);
                                      }
                                    }
                                  },
                          ),
                        );
                      }

                      final borderColor = opt.isRecommended
                          ? AppColors.brand.withValues(alpha: 0.45)
                          : Colors.white.withValues(alpha: 0.09);

                      return Material(
                        color: AppColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: borderColor),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: ExpansionTile(
                            key: ValueKey(e.stableId),
                            tilePadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              12,
                              0,
                              12,
                              12,
                            ),
                            leading: _buildThumbnail(e),
                            title: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (opt.isRecommended) ...[
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 4),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.brand.withValues(
                                        alpha: 0.16,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: AppColors.brand.withValues(
                                          alpha: 0.45,
                                        ),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.auto_awesome_rounded,
                                          size: 12,
                                          color: Color(0xFFFF6B80),
                                        ),
                                        SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            'Alternativa recomendada',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFFF6B80),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                Text(
                                  e.name,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${e.muscleGroup} · ${_equipmentLabel(e.equipment)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  if (opt.otherRoutineDayNumber != null)
                                    Text(
                                      '· También en Día ${opt.otherRoutineDayNumber}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.amberAccent,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            children: [
                              if (e.mediaUrl?.isNotEmpty ?? false) ...[
                                ExerciseVideoPlayer(url: e.mediaUrl!),
                                const SizedBox(height: 12),
                              ],
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: () => Navigator.pop(ctx, e),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(44),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.swap_horiz_rounded,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Usar hoy',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
