import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import 'exercise_catalog.dart';
import 'exercise_catalog_repository.dart';
import 'split_planner.dart';
import 'training_rules.dart';

/// Opción de alternativa para mostrar dentro de una sesión en vivo.
class SessionAlternativeOption {
  const SessionAlternativeOption({
    required this.exercise,
    required this.isRecommended,
    required this.isTrainerApproved,
    this.otherRoutineDayNumber,
  });

  final WorkoutExercise exercise;
  final bool isRecommended;
  final bool isTrainerApproved;
  final int? otherRoutineDayNumber;
}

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

  /// Resuelve alternativas compatibles y con video para reemplazar un ejercicio
  /// en vivo durante la sesión.
  ///
  /// - Nunca incluye `target` ni ejercicios presentes en `excludedSessionIds`.
  /// - Prioriza ejercicios que NO aparezcan en otros días de la rutina
  ///   (`otherRoutineDaysByExerciseId`). Solo como respaldo extremo en grupos
  ///   con muy pocos ejercicios en sala permite opciones de otros días (nunca
  ///   de hoy), marcando `otherRoutineDayNumber`.
  /// - Orden por afinidad:
  ///   0. Aprobadas por el entrenador (`isRecommended = true`).
  ///   1. `alternativeIds` oficiales curados del catálogo.
  ///   2. Mismo `movementPattern` + músculo primario + mismo `compound`.
  ///   3. Mismo `movementPattern` + músculo primario.
  ///   4. Mismo músculo primario + mismo `compound`.
  ///   5. Mismo músculo primario.
  static List<SessionAlternativeOption> sessionAlternativesFor(
    WorkoutExercise target, {
    TrainingProfile? profile,
    List<WorkoutExercise>? catalog,
    Map<String, Set<String>> trainerApprovedByExercise = const {},
    Set<String> excludedSessionIds = const {},
    Map<String, int> otherRoutineDaysByExerciseId = const {},
    bool requireVideo = true,
    int maxResults = 12,
  }) {
    final effectiveCatalog = catalog ?? ExerciseCatalog.exercises;
    final byId = <String, WorkoutExercise>{};
    final activeCatalog = <WorkoutExercise>[];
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
      activeCatalog.add(e);
    }

    final targetNorm = ExerciseCatalogRepository.normalize(target.name);
    WorkoutExercise canonicalTarget =
        byId[target.stableId] ?? byId[target.id] ?? target;
    if (!byId.containsKey(target.stableId) && !byId.containsKey(target.id)) {
      final byName = activeCatalog
          .where((e) => ExerciseCatalogRepository.normalize(e.name) == targetNorm)
          .firstOrNull;
      if (byName != null) canonicalTarget = byName;
    }

    final alwaysExcluded = <String>{
      target.id,
      target.stableId,
      canonicalTarget.id,
      canonicalTarget.stableId,
      ...excludedSessionIds,
    };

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

    final targetMuscles = SplitPlanner.primaryMuscleKeys(canonicalTarget);
    final targetPattern = canonicalTarget.movementPattern;
    final targetFamily = SplitPlanner.redundancyFamily(canonicalTarget);
    final allowHomeOnly = profile?.trainingLocation == 'Casa';

    bool isEligible(WorkoutExercise e) {
      if (alwaysExcluded.contains(e.id) || alwaysExcluded.contains(e.stableId)) {
        return false;
      }
      if (!allowHomeOnly && ExerciseCatalog.isHomeOnly(id: e.id)) {
        return false;
      }
      if (e.type != canonicalTarget.type) return false;
      if (profile != null && !allowedExercise(e, profile)) return false;
      if (requireVideo &&
          (e.mediaStatus != 'video' || (e.mediaUrl?.isEmpty ?? true))) {
        return false;
      }
      return true;
    }

    int? otherDayFor(WorkoutExercise e) =>
        otherRoutineDaysByExerciseId[e.stableId] ??
        otherRoutineDaysByExerciseId[e.id];

    int tierOf(WorkoutExercise e) {
      final isTrainer =
          trainerIds.contains(e.id) || trainerIds.contains(e.stableId);
      if (isTrainer) return 0;
      final isCurated =
          catalogAltIds.contains(e.id) || catalogAltIds.contains(e.stableId);
      if (isCurated) return 1;
      final sharesPrimary =
          targetMuscles.isNotEmpty &&
          SplitPlanner.primaryMuscleKeys(
            e,
          ).intersection(targetMuscles).isNotEmpty;
      final samePattern =
          targetPattern != null &&
          targetPattern.isNotEmpty &&
          e.movementPattern == targetPattern;
      if (samePattern && sharesPrimary && e.compound == canonicalTarget.compound) {
        return 2;
      }
      if (samePattern && sharesPrimary) return 3;
      if (sharesPrimary && e.compound == canonicalTarget.compound) return 4;
      if (sharesPrimary) return 5;
      return 99;
    }

    int tieScore(WorkoutExercise e) {
      var score = 0;
      if (e.equipment != null &&
          canonicalTarget.equipment != null &&
          e.equipment != canonicalTarget.equipment) {
        score += 20;
      }
      if (e.catalogId != null && e.catalogId!.startsWith('ex_')) {
        score += 5;
      }
      if (SplitPlanner.redundancyFamily(e) != targetFamily) {
        score += 2;
      }
      return score;
    }

    List<SessionAlternativeOption> buildFromPool({
      required bool allowOtherRoutineDays,
    }) {
      final seen = <String>{};
      final ranked = <(WorkoutExercise exercise, int tier, int score, int? otherDay)>[];
      for (final e in activeCatalog) {
        if (!isEligible(e)) continue;
        final otherDay = otherDayFor(e);
        if (!allowOtherRoutineDays && otherDay != null) continue;
        final tier = tierOf(e);
        if (tier > 5) continue;
        if (!seen.add(e.stableId)) continue;
        ranked.add((e, tier, tieScore(e), otherDay));
      }

      ranked.sort((a, b) {
        final tDiff = a.$2.compareTo(b.$2);
        if (tDiff != 0) return tDiff;
        final sDiff = b.$3.compareTo(a.$3);
        if (sDiff != 0) return sDiff;
        return a.$1.name.compareTo(b.$1.name);
      });

      final limited = ranked.take(maxResults).toList();
      final hasTrainer = limited.any((item) => item.$2 == 0);
      final hasCurated = limited.any((item) => item.$2 == 1);
      var curatedRecommendedCount = 0;

      return [
        for (var i = 0; i < limited.length; i++)
          () {
            final item = limited[i];
            final isTrainer = item.$2 == 0;
            bool isRecommended = false;
            if (isTrainer) {
              isRecommended = true;
            } else if (!hasTrainer && hasCurated && item.$2 == 1) {
              if (curatedRecommendedCount < 2) {
                isRecommended = true;
                curatedRecommendedCount++;
              }
            } else if (!hasTrainer && !hasCurated && !allowOtherRoutineDays && i == 0) {
              isRecommended = true;
            }
            return SessionAlternativeOption(
              exercise: item.$1,
              isRecommended: isRecommended,
              isTrainerApproved: isTrainer,
              otherRoutineDayNumber: item.$4,
            );
          }(),
      ];
    }

    final primaryPool = buildFromPool(allowOtherRoutineDays: false);
    if (primaryPool.isNotEmpty || otherRoutineDaysByExerciseId.isEmpty) {
      return primaryPool;
    }
    return buildFromPool(allowOtherRoutineDays: true);
  }
}
