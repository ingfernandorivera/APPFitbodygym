import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../assessment/data/training_profile_store.dart';
import '../../assessment/models/training_profile.dart';
import '../data/exercise_catalog_repository.dart';
import '../data/exercise_catalog.dart';
import '../data/routine_profile.dart';
import '../data/training_rules.dart';
import '../models/workout_plan.dart';
import '../widgets/exercise_video_player.dart';

bool get canChooseAlternatives =>
    SupabaseConfig.isConfigured &&
    Supabase.instance.client.auth.currentUser?.appMetadata['trainer'] == true;

Future<WorkoutExercise?> chooseSessionAlternative(
  BuildContext context,
  WorkoutExercise exercise, {
  String? storageUserId,
}) => _open(context, exercise, false, storageUserId: storageUserId);

Future<void> editSessionAlternatives(
  BuildContext context,
  WorkoutExercise exercise,
) async {
  await _open(context, exercise, true);
}

Future<WorkoutExercise?> _open(
  BuildContext context,
  WorkoutExercise exercise,
  bool edit, {
  String? storageUserId,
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
    exercise.stableId,
  }.toList();
  Future<List<(WorkoutExercise, bool)>> load() async {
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
    final db = Supabase.instance.client;
    final rows = await db
        .from('trainer_exercise_alternatives')
        .select('alternative_id')
        .inFilter('exercise_id', sourceIds);
    final approved = rows.map((r) => r['alternative_id']).toSet();
    final catalog = await const ExerciseCatalogRepository().load();
    return [
      for (final e in catalog)
        if (!sourceIds.contains(e.stableId) &&
            !sourceIds.contains(e.id) &&
            !ExerciseCatalog.isExcluded(
              id: e.id,
              catalogId: e.stableId,
              name: e.name,
            ) &&
            (edit || profile == null || allowedExercise(e, profile)) &&
            (edit ||
                (approved.contains(e.stableId) || approved.contains(e.id))) &&
            e.mediaStatus == 'video' &&
            (e.mediaUrl?.isNotEmpty ?? false))
          (e, (approved.contains(e.stableId) || approved.contains(e.id))),
    ];
  }

  var future = load();
  var saving = false;
  return showModalBottomSheet<WorkoutExercise>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          children: [
            ListTile(
              title: Text(
                edit ? 'Elegir alternativas' : 'Alternativas del entrenador',
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: future,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: () => refresh(() => future = load()),
                        child: const Text('No se pudieron cargar. Reintentar'),
                      ),
                    );
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final choices = snap.requireData;
                  if (choices.isEmpty) {
                    return const Center(
                      child: Text('Todavía no hay alternativas disponibles.'),
                    );
                  }
                  return ListView.builder(
                    itemCount: choices.length,
                    itemBuilder: (context, i) {
                      final (e, selected) = choices[i];
                      if (edit) {
                        return CheckboxListTile(
                          title: Text(e.name),
                          value: selected,
                          onChanged: saving
                              ? null
                              : (value) async {
                                  refresh(() => saving = true);
                                  try {
                                    final table = Supabase.instance.client.from(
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
                        );
                      }
                      final filename = Uri.parse(e.mediaUrl!).pathSegments.last
                          .toLowerCase()
                          .replaceAll(RegExp('[^a-z0-9]+'), '_');
                      return ExpansionTile(
                        key: ValueKey(e.stableId),
                        title: Text(e.name),
                        leading: Image.asset(
                          'assets/images/exercise_thumbnails/$filename.jpg',
                          width: 64,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.fitness_center),
                        ),
                        children: [
                          ExerciseVideoPlayer(url: e.mediaUrl!),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, e),
                            child: const Text('Usar hoy'),
                          ),
                        ],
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
