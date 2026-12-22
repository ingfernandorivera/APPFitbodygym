import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../data/exercise_catalog_repository.dart';
import '../models/workout_plan.dart';
import '../widgets/exercise_video_player.dart';

bool get canChooseAlternatives =>
    SupabaseConfig.isConfigured &&
    Supabase.instance.client.auth.currentUser?.appMetadata['trainer'] == true;

Future<WorkoutExercise?> chooseSessionAlternative(
  BuildContext context,
  String id,
) => _open(context, id, false);

Future<void> editSessionAlternatives(
  BuildContext context,
  WorkoutExercise exercise,
) async {
  await _open(context, exercise.stableId, true);
}

Future<WorkoutExercise?> _open(
  BuildContext context,
  String id,
  bool edit,
) async {
  Future<List<(WorkoutExercise, bool)>> load() async {
    final db = Supabase.instance.client;
    final rows = await db
        .from('trainer_exercise_alternatives')
        .select('alternative_id')
        .eq('exercise_id', id);
    final approved = rows.map((r) => r['alternative_id']).toSet();
    final catalog = await const ExerciseCatalogRepository().load();
    return [
      for (final e in catalog)
        if (e.stableId != id &&
            (edit || approved.contains(e.stableId)) &&
            e.mediaStatus == 'video' &&
            (e.mediaUrl?.isNotEmpty ?? false))
          (e, approved.contains(e.stableId)),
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
                                        'exercise_id': id,
                                        'alternative_id': e.stableId,
                                      }, ignoreDuplicates: true);
                                    } else {
                                      await table
                                          .delete()
                                          .eq('exercise_id', id)
                                          .eq('alternative_id', e.stableId);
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
