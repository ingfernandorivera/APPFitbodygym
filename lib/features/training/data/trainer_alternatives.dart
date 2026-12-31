import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import 'exercise_catalog.dart';
import 'training_rules.dart';

/// Resolución centralizada de alternativas autorizadas por entrenador
/// y alternativas oficiales del catálogo de Fit Body Gym (Punto 6).
class TrainerAlternativesService {
  const TrainerAlternativesService._();

  /// Carga el mapa `exercise_id -> Set<alternative_id>` desde Supabase.
  /// Devuelve un mapa vacío si no está configurado o falla la red.
  static Future<Map<String, Set<String>>> loadTrainerApprovedMap({
    Future<List<Map<String, dynamic>>> Function()? fetchRows,
  }) async {
    if (fetchRows == null && !SupabaseConfig.isConfigured) {
      return const {};
    }
    try {
      final rows = fetchRows != null
          ? await fetchRows()
          : await Supabase.instance.client
                .from('trainer_exercise_alternatives')
                .select('exercise_id, alternative_id');
      final result = <String, Set<String>>{};
      for (final row in rows) {
        final exerciseId = row['exercise_id'];
        final alternativeId = row['alternative_id'];
        if (exerciseId is String &&
            alternativeId is String &&
            exerciseId.isNotEmpty &&
            alternativeId.isNotEmpty &&
            exerciseId != alternativeId) {
          result.putIfAbsent(exerciseId, () => <String>{}).add(alternativeId);
        }
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  /// Devuelve las alternativas autorizadas, existentes en catálogo,
  /// no excluidas y compatibles con las restricciones del cliente.
  ///
  /// Orden:
  /// 1. Alternativas aprobadas por el entrenador.
  /// 2. Alternativas oficiales (`ex_*`) con video verificado.
  /// 3. Alternativas oficiales sin video.
  /// 4. Alternativas complementarias.
  static List<WorkoutExercise> authorizedAlternativesFor(
    WorkoutExercise target, {
    TrainingProfile? profile,
    List<WorkoutExercise>? catalog,
    Map<String, Set<String>> trainerApprovedByExercise = const {},
    bool requireVideo = false,
    bool trainerOnly = false,
  }) {
    final effectiveCatalog = catalog ?? ExerciseCatalog.exercises;
    final byId = <String, WorkoutExercise>{};
    for (final e in effectiveCatalog) {
      if (ExerciseCatalog.isExcluded(
        id: e.id,
        catalogId: e.stableId,
        name: e.name,
      )) {
        continue;
      }
      byId[e.id] = e;
      byId[e.stableId] = e;
    }

    final canonicalTarget = byId[target.stableId] ?? byId[target.id] ?? target;
    final trainerIds = <String>{
      ...?trainerApprovedByExercise[target.id],
      ...?trainerApprovedByExercise[target.stableId],
      ...?trainerApprovedByExercise[canonicalTarget.id],
      ...?trainerApprovedByExercise[canonicalTarget.stableId],
    };
    final catalogAltIds = <String>{
      ...target.alternativeIds,
      ...canonicalTarget.alternativeIds,
    };

    final seen = <String>{};
    final candidates = <(WorkoutExercise, bool)>[];

    void addCandidate(String rawId, {required bool isTrainerApproved}) {
      final candidate = byId[rawId];
      if (candidate == null) return;
      if (candidate.id == target.id ||
          candidate.stableId == target.stableId ||
          candidate.id == canonicalTarget.id ||
          candidate.stableId == canonicalTarget.stableId) {
        return;
      }
      if (!seen.add(candidate.stableId)) return;
      if (profile != null && !allowedExercise(candidate, profile)) return;
      if (requireVideo &&
          (candidate.mediaStatus != 'video' ||
              (candidate.mediaUrl?.isEmpty ?? true))) {
        return;
      }
      candidates.add((candidate, isTrainerApproved));
    }

    for (final id in trainerIds) {
      addCandidate(id, isTrainerApproved: true);
    }
    if (!trainerOnly) {
      for (final id in catalogAltIds) {
        addCandidate(id, isTrainerApproved: trainerIds.contains(id));
      }
    }

    int priority(WorkoutExercise e, bool trainerApproved) {
      if (trainerApproved) return 0;
      final isOfficial = e.catalogId != null && e.catalogId!.startsWith('ex_');
      if (isOfficial &&
          e.mediaStatus == 'video' &&
          (e.mediaUrl?.isNotEmpty ?? false)) {
        return 1;
      }
      if (isOfficial) return 2;
      return 3;
    }

    candidates.sort((a, b) {
      final pDiff = priority(a.$1, a.$2).compareTo(priority(b.$1, b.$2));
      if (pDiff != 0) return pDiff;
      final aHasVid = a.$1.mediaStatus == 'video' ? 0 : 1;
      final bHasVid = b.$1.mediaStatus == 'video' ? 0 : 1;
      if (aHasVid != bHasVid) return aHasVid.compareTo(bHasVid);
      return a.$1.name.compareTo(b.$1.name);
    });

    return candidates.map((pair) => pair.$1).toList();
  }
}
