import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import '../models/workout_session.dart';
import 'training_rules.dart';

enum ExerciseProgressionAction {
  increaseLoad,
  increaseReps,
  maintain,
  reduceLoad,
  deload,
  substituteOrReview,
  stopAndConsult,
}

enum BlockPhase {
  adaptation,
  accumulation,
  consolidation,
  deload,
  blockReview,
}

enum RoutineDecision {
  keepRoutine,
  applyDeloadWeek,
  adjustSpecificExercises,
  reviewNewBlock,
  professionalReview,
}

class ExerciseProgressionRecommendation {
  const ExerciseProgressionRecommendation({
    required this.exerciseId,
    required this.exerciseName,
    required this.action,
    required this.badge,
    required this.reason,
    this.lastWeightKg,
    this.recommendedWeightKg,
    this.deltaWeightKg,
    this.sessionsAnalyzed = 0,
    this.completedSetsLast = 0,
    this.prescribedSets = 0,
    this.lastAvgReps,
    this.lastAvgRir,
    this.lastDifficulty,
    this.isStagnated = false,
    this.stagnatedSessions = 0,
    this.skippedCount = 0,
    this.discomfortCount = 0,
    this.needsProfessionalReview = false,
  });

  final String exerciseId;
  final String exerciseName;
  final ExerciseProgressionAction action;
  final String badge;
  final String reason;
  final double? lastWeightKg;
  final double? recommendedWeightKg;
  final double? deltaWeightKg;
  final int sessionsAnalyzed;
  final int completedSetsLast;
  final int prescribedSets;
  final double? lastAvgReps;
  final double? lastAvgRir;
  final int? lastDifficulty;
  final bool isStagnated;
  final int stagnatedSessions;
  final int skippedCount;
  final int discomfortCount;
  final bool needsProfessionalReview;

  Map<String, dynamic> toJson() => {
    'exerciseId': exerciseId,
    'exerciseName': exerciseName,
    'action': action.name,
    'badge': badge,
    'reason': reason,
    if (lastWeightKg != null) 'lastWeightKg': lastWeightKg,
    if (recommendedWeightKg != null) 'recommendedWeightKg': recommendedWeightKg,
    if (deltaWeightKg != null) 'deltaWeightKg': deltaWeightKg,
    'sessionsAnalyzed': sessionsAnalyzed,
    'completedSetsLast': completedSetsLast,
    'prescribedSets': prescribedSets,
    if (lastAvgReps != null) 'lastAvgReps': lastAvgReps,
    if (lastAvgRir != null) 'lastAvgRir': lastAvgRir,
    if (lastDifficulty != null) 'lastDifficulty': lastDifficulty,
    'isStagnated': isStagnated,
    'stagnatedSessions': stagnatedSessions,
    'skippedCount': skippedCount,
    'discomfortCount': discomfortCount,
    'needsProfessionalReview': needsProfessionalReview,
  };
}

class BlockProgressionAssessment {
  const BlockProgressionAssessment({
    required this.block,
    required this.currentWeek,
    required this.totalWeeks,
    required this.completedWeeks,
    required this.phase,
    required this.decision,
    required this.weeklyAdherence,
    required this.rollingAdherence,
    required this.sessionsLast7Days,
    required this.sessionsLast28Days,
    required this.targetDaysPerWeek,
    required this.systemicFatigue,
    required this.needsDeload,
    required this.needsProfessionalReview,
    required this.shouldKeepRoutine,
    required this.readyToIncreaseCount,
    required this.stagnatedCount,
    required this.skippedExerciseCount,
    required this.discomfortCount,
    required this.headline,
    required this.summary,
    required this.exerciseRecommendations,
    this.adherenceGateActive = false,
  });

  final int block;
  final int currentWeek;
  final int totalWeeks;
  final int completedWeeks;
  final BlockPhase phase;
  final RoutineDecision decision;
  final double weeklyAdherence;
  final double rollingAdherence;
  final bool adherenceGateActive;
  final int sessionsLast7Days;
  final int sessionsLast28Days;
  final int targetDaysPerWeek;
  final bool systemicFatigue;
  final bool needsDeload;
  final bool needsProfessionalReview;
  final bool shouldKeepRoutine;
  final int readyToIncreaseCount;
  final int stagnatedCount;
  final int skippedExerciseCount;
  final int discomfortCount;
  final String headline;
  final String summary;
  final Map<String, ExerciseProgressionRecommendation> exerciseRecommendations;

  Map<String, dynamic> toAiSummaryJson() => {
    'block': block,
    'currentWeek': currentWeek,
    'totalWeeks': totalWeeks,
    'completedWeeks': completedWeeks,
    'phase': phase.name,
    'decision': decision.name,
    'weeklyAdherence': double.parse(weeklyAdherence.toStringAsFixed(2)),
    'rollingAdherence': double.parse(rollingAdherence.toStringAsFixed(2)),
    'adherenceGateActive': adherenceGateActive,
    'sessionsLast7Days': sessionsLast7Days,
    'sessionsLast28Days': sessionsLast28Days,
    'targetDaysPerWeek': targetDaysPerWeek,
    'systemicFatigue': systemicFatigue,
    'needsDeload': needsDeload,
    'needsProfessionalReview': needsProfessionalReview,
    'shouldKeepRoutine': shouldKeepRoutine,
    'readyToIncreaseCount': readyToIncreaseCount,
    'stagnatedCount': stagnatedCount,
    'skippedExerciseCount': skippedExerciseCount,
    'discomfortCount': discomfortCount,
    'headline': headline,
    'summary': summary,
    'exercises': exerciseRecommendations.values
        .map((r) => r.toJson())
        .toList(),
  };
}

class _MatchedEntry {
  const _MatchedEntry(this.session, this.result);
  final WorkoutSession session;
  final ExerciseResult result;
}

class _SessionMetrics {
  const _SessionMetrics({
    required this.completedAt,
    required this.setsCount,
    required this.maxWeightKg,
    required this.lastWeightKg,
    required this.totalReps,
    required this.avgReps,
    required this.avgRir,
    required this.difficulty,
    required this.bestE1rm,
    required this.sets,
  });

  final DateTime completedAt;
  final int setsCount;
  final double maxWeightKg;
  final double lastWeightKg;
  final int totalReps;
  final double avgReps;
  final double avgRir;
  final int difficulty;
  final double bestE1rm;
  final List<SetResult> sets;
}

class ProgressionEngine {
  const ProgressionEngine({this.now});

  final DateTime? now;

  DateTime get _clock => now ?? DateTime.now();

  static final _severePainPattern = RegExp(
    r'\b(agud|intens|punzante|lesion|crujido|no puedo|hernia|desgarro|fractur|inflamaci|hormigueo|adormecim)',
  );

  static bool _matchesExercise(ExerciseResult r, WorkoutExercise ex) {
    if (r.exerciseId == ex.stableId || r.exerciseId == ex.id) return true;
    final rn = normalized(r.exerciseName);
    final en = normalized(ex.name);
    return rn.isNotEmpty && rn == en;
  }

  static bool _hasDiscomfort(ExerciseResult r) =>
      r.discomfort || (r.notes.trim().isNotEmpty && painReport(r.notes));

  static bool _hasSeverePainNote(ExerciseResult r) {
    if (r.notes.trim().isEmpty) return false;
    return _severePainPattern.hasMatch(normalized(r.notes));
  }

  static String formatKg(double value) {
    final rounded = (value * 100).round() / 100;
    if (rounded == rounded.roundToDouble()) {
      return rounded.round().toString();
    }
    if ((rounded * 10) == (rounded * 10).roundToDouble()) {
      return rounded.toStringAsFixed(1);
    }
    return rounded.toStringAsFixed(2);
  }

  static bool _isLowerBodyCompound(WorkoutExercise ex) {
    if (!ex.compound) return false;
    final pattern = ex.movementPattern ?? '';
    return pattern == 'squat' ||
        pattern == 'hinge' ||
        pattern == 'lunge' ||
        pattern == 'hip_thrust' ||
        ex.id == 'leg_press' ||
        ex.id == 'leg_press_high_feet' ||
        ex.id == 'leg_press_low_feet' ||
        ex.id == 'leg_press_wide_stance' ||
        ex.id == 'belt_squat' ||
        ex.id == 'belt_squat_sumo';
  }

  static double _nextLoadIncrement(WorkoutExercise ex, double lastWeightKg) {
    if (lastWeightKg <= 0) return 2.5;
    if (ex.equipment == 'dumbbell') {
      return lastWeightKg < 20 ? 1.0 : 2.0;
    }
    if (ex.equipment == 'cable' || !ex.compound) {
      return lastWeightKg < 25 ? 1.25 : 2.5;
    }
    if (_isLowerBodyCompound(ex)) {
      if (lastWeightKg < 60) return 2.5;
      if (lastWeightKg >= 100) return 5.0;
      final pct = lastWeightKg * 0.035;
      final snapped = (pct / 2.5).round() * 2.5;
      return snapped < 2.5 ? 2.5 : snapped;
    }
    return lastWeightKg < 30 ? 1.25 : 2.5;
  }

  static double _roundDownWeight(WorkoutExercise ex, double targetKg) {
    if (targetKg <= 0) return 0;
    final double step;
    if (ex.equipment == 'dumbbell') {
      step = targetKg < 20 ? 1.0 : 2.0;
    } else if (ex.equipment == 'cable' || !ex.compound) {
      step = 1.25;
    } else {
      step = targetKg >= 60 ? 2.5 : 1.25;
    }
    final snapped = (targetKg / step).floor() * step;
    return snapped > 0 ? snapped : (targetKg * 10).round() / 10;
  }

  static double _roundToStep(double targetKg, double step) {
    if (targetKg <= 0) return 0;
    final snapped = (targetKg / step).round() * step;
    return snapped > 0 ? snapped : step;
  }

  static double _epley(double weightKg, int reps) {
    if (weightKg <= 0 || reps <= 0) return 0;
    return weightKg * (1 + reps / 30.0);
  }

  static _SessionMetrics? _metricsForEntry(_MatchedEntry entry) {
    final working = entry.result.sets
        .where((s) => s.completed && !s.warmup)
        .toList();
    if (working.isEmpty) return null;
    double maxWeight = 0;
    double bestE1rm = 0;
    int totalReps = 0;
    int totalRir = 0;
    for (final s in working) {
      if (s.weightKg > maxWeight) maxWeight = s.weightKg;
      final e1 = _epley(s.weightKg, s.repetitions);
      if (e1 > bestE1rm) bestE1rm = e1;
      totalReps += s.repetitions;
      totalRir += s.rir;
    }
    return _SessionMetrics(
      completedAt: entry.session.completedAt,
      setsCount: working.length,
      maxWeightKg: maxWeight,
      lastWeightKg: working.last.weightKg,
      totalReps: totalReps,
      avgReps: totalReps / working.length,
      avgRir: totalRir / working.length,
      difficulty: entry.result.difficulty,
      bestE1rm: bestE1rm,
      sets: working,
    );
  }

  ExerciseProgressionRecommendation evaluateExercise(
    WorkoutExercise prescription,
    List<WorkoutSession> history, {
    double? rollingAdherence,
    bool deloadActive = false,
  }) {
    final refNow = _clock;
    final matched = <_MatchedEntry>[];
    for (final session in history) {
      for (final result in session.results) {
        if (_matchesExercise(result, prescription)) {
          matched.add(_MatchedEntry(session, result));
        }
      }
    }
    matched.sort((a, b) => a.session.completedAt.compareTo(b.session.completedAt));

    final cutoff28 = refNow.subtract(const Duration(days: 28));
    final cutoff21 = refNow.subtract(const Duration(days: 21));
    final cutoff42 = refNow.subtract(const Duration(days: 42));

    // 1. Discomfort & professional review
    final discomfortRecent = matched
        .where(
          (m) =>
              !m.session.completedAt.isBefore(cutoff28) &&
              _hasDiscomfort(m.result),
        )
        .toList();
    final hasSeverePain = discomfortRecent.any(
      (m) => _hasSeverePainNote(m.result),
    );
    final discomfortCount = discomfortRecent.length;
    final latestDiscomfort = discomfortRecent.lastOrNull;
    final latestPainFreeCompleted = matched
        .where((m) => m.result.completed && !_hasDiscomfort(m.result))
        .lastOrNull;
    final hasResolvedSingleDiscomfort =
        discomfortCount == 1 &&
        !hasSeverePain &&
        latestDiscomfort != null &&
        latestPainFreeCompleted != null &&
        latestPainFreeCompleted.session.completedAt.isAfter(
          latestDiscomfort.session.completedAt,
        );
    final activeDiscomfortCount =
        hasResolvedSingleDiscomfort ? 0 : discomfortCount;

    if (discomfortCount >= 2 || hasSeverePain) {
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.stopAndConsult,
        badge: 'Revisión profesional',
        reason: hasSeverePain
            ? 'Reportaste dolor intenso o agudo en este ejercicio. Detenelo y consultá a un profesional antes de retomarlo.'
            : 'Reportaste molestia en $discomfortCount sesiones recientes. Detenelo, usá una alternativa sin dolor y revisalo con tu entrenador o profesional.',
        sessionsAnalyzed: matched.length,
        prescribedSets: prescription.sets,
        discomfortCount: discomfortCount,
        needsProfessionalReview: true,
      );
    }

    if (latestDiscomfort != null &&
        !latestDiscomfort.session.completedAt.isBefore(cutoff21) &&
        (latestPainFreeCompleted == null ||
            !latestPainFreeCompleted.session.completedAt.isAfter(
              latestDiscomfort.session.completedAt,
            ))) {
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.stopAndConsult,
        badge: 'Detener · molestia',
        reason:
            'Reportaste molestia en tu última sesión con este ejercicio. Pausalo hoy, no subas carga y probá una alternativa cómoda.',
        sessionsAnalyzed: matched.length,
        prescribedSets: prescription.sets,
        discomfortCount: discomfortCount,
      );
    }

    // 2. Repeated skips without a newer completed session
    final skipsRecent = matched
        .where(
          (m) =>
              !m.session.completedAt.isBefore(cutoff28) &&
              !m.result.completed &&
              !_hasDiscomfort(m.result),
        )
        .toList();
    final skippedCount = skipsRecent.length;
    final latestCompleted = matched
        .where((m) => m.result.completed)
        .lastOrNull;
    if (skippedCount >= 2 &&
        (latestCompleted == null ||
            latestCompleted.session.completedAt.isBefore(
              skipsRecent.last.session.completedAt,
            ))) {
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.substituteOrReview,
        badge: 'Omitido ($skippedCount×)',
        reason:
            'Omitiste este ejercicio $skippedCount veces en las últimas 4 semanas. Revisá si es por tiempo o equipo y sustituí solo este ejercicio si lo necesitás.',
        sessionsAnalyzed: matched.length,
        prescribedSets: prescription.sets,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // Completed working sessions in 42d (fallback to all completed if older)
    final allMetrics = matched
        .map(_metricsForEntry)
        .whereType<_SessionMetrics>()
        .toList();
    final recentMetrics = allMetrics
        .where((m) => !m.completedAt.isBefore(cutoff42))
        .toList();
    final analyzed = recentMetrics.isNotEmpty ? recentMetrics : allMetrics;

    // 3. No completed working sets yet
    if (analyzed.isEmpty) {
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.maintain,
        badge: 'Peso inicial',
        reason: prescription.type == 'cardio'
            ? 'Completá ${prescription.minReps} min a ritmo controlado y registrá el esfuerzo.'
            : 'Elegí una carga cómoda para ${prescription.minReps}–${prescription.maxReps} reps dejando RIR ${prescription.targetRir}–${(prescription.targetRir + 1).clamp(0, 4)}.',
        sessionsAnalyzed: 0,
        prescribedSets: prescription.sets,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    final latest = analyzed.last;
    final workingWeight = latest.maxWeightKg;
    final isBodyweight = prescription.equipment == 'bodyweight';

    // 4. Cardio progression
    if (prescription.type == 'cardio') {
      if (deloadActive) {
        return ExerciseProgressionRecommendation(
          exerciseId: prescription.stableId,
          exerciseName: prescription.name,
          action: ExerciseProgressionAction.deload,
          badge: 'Cardio suave',
          reason:
              'Semana de descarga: hacé ${prescription.minReps} min a intensidad ligera para favorecer la recuperación.',
          sessionsAnalyzed: analyzed.length,
          completedSetsLast: latest.setsCount,
          prescribedSets: prescription.sets,
          lastAvgReps: latest.avgReps,
          lastAvgRir: latest.avgRir,
          lastDifficulty: latest.difficulty,
          skippedCount: skippedCount,
          discomfortCount: activeDiscomfortCount,
        );
      }
      if (latest.avgReps >= prescription.maxReps &&
          latest.difficulty <= 2 &&
          latest.avgRir >= 3) {
        return ExerciseProgressionRecommendation(
          exerciseId: prescription.stableId,
          exerciseName: prescription.name,
          action: ExerciseProgressionAction.increaseReps,
          badge: '+3–5 min / ritmo',
          reason:
              'Completaste ${latest.avgReps.round()} min con esfuerzo bajo. Podés sumar 3–5 min o subir ligeramente la intensidad.',
          sessionsAnalyzed: analyzed.length,
          completedSetsLast: latest.setsCount,
          prescribedSets: prescription.sets,
          lastAvgReps: latest.avgReps,
          lastAvgRir: latest.avgRir,
          lastDifficulty: latest.difficulty,
          skippedCount: skippedCount,
          discomfortCount: activeDiscomfortCount,
        );
      }
      if (latest.avgReps < prescription.minReps || latest.difficulty >= 4) {
        return ExerciseProgressionRecommendation(
          exerciseId: prescription.stableId,
          exerciseName: prescription.name,
          action: ExerciseProgressionAction.reduceLoad,
          badge: 'Bajar intensidad',
          reason:
              'Costó sostener el tiempo o la intensidad. Reducí el ritmo ligeramente y priorizá completar ${prescription.minReps} min cómodos.',
          sessionsAnalyzed: analyzed.length,
          completedSetsLast: latest.setsCount,
          prescribedSets: prescription.sets,
          lastAvgReps: latest.avgReps,
          lastAvgRir: latest.avgRir,
          lastDifficulty: latest.difficulty,
          skippedCount: skippedCount,
          discomfortCount: activeDiscomfortCount,
        );
      }
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.maintain,
        badge: 'Mantener ritmo',
        reason:
            'Sostené ${prescription.minReps}–${prescription.maxReps} min a ritmo constante y controlado.',
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // 5. Deload override
    if (deloadActive) {
      final deloadWeight = workingWeight > 0
          ? _roundDownWeight(prescription, workingWeight * 0.9)
          : null;
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.deload,
        badge: deloadWeight != null
            ? 'Descarga · ${formatKg(deloadWeight)} kg'
            : 'Descarga -1 serie',
        reason:
            'Semana de descarga para disipar fatiga: reducí ~10 % la carga y trabajá lejos del fallo (RIR 3–4) manteniendo tu rutina.',
        lastWeightKg: workingWeight,
        recommendedWeightKg: deloadWeight,
        deltaWeightKg: deloadWeight != null ? deloadWeight - workingWeight : null,
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // 6. Load reduction (rep drop or extreme effort failure at floor)
    final droppedBelowMin = latest.sets.any(
      (s) => s.repetitions < prescription.minReps,
    );
    final struggledAtFloor =
        latest.difficulty >= 5 &&
        latest.avgRir <= 0.5 &&
        latest.sets.any((s) => s.repetitions <= prescription.minReps);
    if (droppedBelowMin || struggledAtFloor) {
      final reduced = workingWeight > 0
          ? _roundDownWeight(prescription, workingWeight * 0.9)
          : 0.0;
      final missingWeightedKg = workingWeight <= 0 && !isBodyweight;
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.reduceLoad,
        badge: workingWeight > 0
            ? 'Bajar a ${formatKg(reduced)} kg'
            : missingWeightedKg
            ? 'Bajar carga'
            : 'Bajar dificultad',
        reason: missingWeightedKg
            ? (droppedBelowMin
                  ? 'No alcanzaste las ${prescription.minReps} reps mínimas en alguna serie. Bajá la carga y anotá los kg reales para cuidar la técnica.'
                  : 'El esfuerzo llegó al límite con dificultad máxima. Bajá la carga y anotá los kg reales para recuperar margen técnico (RIR ${prescription.targetRir}).')
            : droppedBelowMin
            ? 'No alcanzaste las ${prescription.minReps} reps mínimas en alguna serie. Bajá ~10 % la carga y asegurá técnica limpia.'
            : 'El esfuerzo llegó al límite con dificultad máxima. Bajá ~10 % para recuperar margen técnico (RIR ${prescription.targetRir}).',
        lastWeightKg: workingWeight,
        recommendedWeightKg: workingWeight > 0 ? reduced : null,
        deltaWeightKg: workingWeight > 0 ? reduced - workingWeight : null,
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // 6b. Weighted exercise recorded with 0 kg: prompt user to log actual load
    if (workingWeight <= 0 && !isBodyweight) {
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.maintain,
        badge: 'Anotar peso (kg)',
        reason:
            'Registrá el peso real (kg) que usaste en este ejercicio para calcular tu próxima subida con precisión.',
        lastWeightKg: 0,
        recommendedWeightKg: null,
        deltaWeightKg: null,
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // 7. Stagnation / plateau detection (3+ recent weighted sessions)
    var stagnatedSessions = 0;
    if (recentMetrics.length >= 3 && workingWeight > 0) {
      for (var len = 3; len <= recentMetrics.length; len++) {
        final window = recentMetrics.sublist(recentMetrics.length - len);
        final first = window.first;
        final last = window.last;
        final highEffort = last.avgRir <= 1.5 || last.difficulty >= 4;
        final flatWeight = last.maxWeightKg <= first.maxWeightKg;
        final flatE1rm = last.bestE1rm <= first.bestE1rm * 1.01;
        final flatReps = last.totalReps <= first.totalReps;
        if (highEffort && flatWeight && flatE1rm && flatReps) {
          stagnatedSessions = len;
        } else {
          break;
        }
      }
    }

    if (stagnatedSessions >= 4) {
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.substituteOrReview,
        badge: 'Estancado ($stagnatedSessions ses.)',
        reason:
            'Llevás $stagnatedSessions sesiones sin mejorar peso ni repeticiones con esfuerzo alto. Considerá una micro-descarga o rotar solo este ejercicio al cerrar el bloque.',
        lastWeightKg: workingWeight,
        recommendedWeightKg: workingWeight,
        deltaWeightKg: 0,
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        isStagnated: true,
        stagnatedSessions: stagnatedSessions,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    if (stagnatedSessions == 3) {
      final micro = _roundToStep(
        workingWeight * 0.925,
        workingWeight >= 60 ? 2.5 : 1.25,
      );
      final target = micro < workingWeight
          ? micro
          : _roundDownWeight(prescription, workingWeight * 0.9);
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.deload,
        badge: 'Micro-descarga',
        reason:
            '3 sesiones iguales con esfuerzo alto. Hacé 1 semana de descarga (~${formatKg(target)} kg, RIR 3) o revisá descansos y sueño antes de subir carga.',
        lastWeightKg: workingWeight,
        recommendedWeightKg: target,
        deltaWeightKg: target - workingWeight,
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        isStagnated: true,
        stagnatedSessions: stagnatedSessions,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // 8. Double progression: load increase
    final allSetsDone = latest.setsCount >= prescription.sets;
    final allAtMaxReps = latest.sets.every(
      (s) => s.repetitions >= prescription.maxReps,
    );
    final allAtWorkingWeight =
        workingWeight <= 0 ||
        latest.sets.every((s) => s.weightKg >= workingWeight * 0.95);
    final goodRirMargin = latest.sets.every(
      (s) => s.rir >= prescription.targetRir,
    );
    final adherenceOk = rollingAdherence == null || rollingAdherence >= 0.60;

    if (allSetsDone &&
        allAtMaxReps &&
        allAtWorkingWeight &&
        goodRirMargin &&
        latest.difficulty <= 3 &&
        adherenceOk) {
      if (workingWeight <= 0) {
        return ExerciseProgressionRecommendation(
          exerciseId: prescription.stableId,
          exerciseName: prescription.name,
          action: ExerciseProgressionAction.increaseLoad,
          badge: 'Añadir +2.5 kg o +1 rep',
          reason:
              'Completaste todas las series en el tope (${prescription.maxReps} reps) con buen margen. Podés añadir +2.5 kg de lastre o buscar 1 rep extra controlada.',
          lastWeightKg: 0,
          recommendedWeightKg: 2.5,
          deltaWeightKg: 2.5,
          sessionsAnalyzed: analyzed.length,
          completedSetsLast: latest.setsCount,
          prescribedSets: prescription.sets,
          lastAvgReps: latest.avgReps,
          lastAvgRir: latest.avgRir,
          lastDifficulty: latest.difficulty,
          skippedCount: skippedCount,
          discomfortCount: activeDiscomfortCount,
        );
      }
      final inc = _nextLoadIncrement(prescription, workingWeight);
      final nextWeight = workingWeight + inc;
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.increaseLoad,
        badge: 'Subir a ${formatKg(nextWeight)} kg',
        reason:
            'Alcanzaste ${prescription.maxReps} reps en las ${latest.setsCount} series con buen RIR y esfuerzo controlado. Subí +${formatKg(inc)} kg y volvé a empezar desde ${prescription.minReps} reps.',
        lastWeightKg: workingWeight,
        recommendedWeightKg: nextWeight,
        deltaWeightKg: inc,
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // 9. Double progression: build reps before adding load
    final someBelowMax = latest.sets.any(
      (s) => s.repetitions < prescription.maxReps,
    );
    if (allSetsDone &&
        someBelowMax &&
        allAtWorkingWeight &&
        latest.avgRir >= prescription.targetRir &&
        latest.difficulty <= 3 &&
        adherenceOk) {
      return ExerciseProgressionRecommendation(
        exerciseId: prescription.stableId,
        exerciseName: prescription.name,
        action: ExerciseProgressionAction.increaseReps,
        badge: workingWeight > 0
            ? 'Subir reps (${formatKg(workingWeight)} kg)'
            : 'Subir reps',
        reason: workingWeight <= 0
            ? 'Buen control con peso corporal. Buscá sumar 1–2 reps en alguna serie hasta llegar a ${prescription.maxReps} antes de añadir lastre.'
            : 'Buen control con ${formatKg(workingWeight)} kg. Buscá sumar 1–2 reps en alguna serie hasta llegar a ${prescription.maxReps} antes de subir peso.',
        lastWeightKg: workingWeight,
        recommendedWeightKg: workingWeight > 0 ? workingWeight : null,
        deltaWeightKg: 0,
        sessionsAnalyzed: analyzed.length,
        completedSetsLast: latest.setsCount,
        prescribedSets: prescription.sets,
        lastAvgReps: latest.avgReps,
        lastAvgRir: latest.avgRir,
        lastDifficulty: latest.difficulty,
        skippedCount: skippedCount,
        discomfortCount: activeDiscomfortCount,
      );
    }

    // 10. Default: consolidate & maintain
    final String maintainBadge;
    final String maintainReason;
    if (!adherenceOk) {
      maintainBadge = workingWeight > 0
          ? 'Mantener ${formatKg(workingWeight)} kg'
          : 'Mantener';
      maintainReason =
          'Tu constancia semanal está por debajo del 60 %. Mantené la carga y recuperá el ritmo antes de progresar.';
    } else if (!allAtWorkingWeight) {
      maintainBadge = 'Consolidar ${formatKg(workingWeight)} kg';
      maintainReason =
          'Bajaste la carga en alguna serie. Mantené ${formatKg(workingWeight)} kg en todas las series antes de subir peso.';
    } else if (!allSetsDone) {
      maintainBadge = workingWeight > 0
          ? 'Mantener ${formatKg(workingWeight)} kg'
          : 'Mantener';
      maintainReason =
          'Completaste ${latest.setsCount} de ${prescription.sets} series prescritas. Mantené el peso hasta completar todas las series.';
    } else if (workingWeight <= 0) {
      maintainBadge = 'Mantener';
      maintainReason =
          'Mantené el ritmo con peso corporal y consolidá el rango con técnica firme dejando RIR ${prescription.targetRir}.';
    } else {
      maintainBadge = 'Mantener ${formatKg(workingWeight)} kg';
      maintainReason =
          'Mantené ${formatKg(workingWeight)} kg y consolidá el rango con técnica firme dejando RIR ${prescription.targetRir}.';
    }

    return ExerciseProgressionRecommendation(
      exerciseId: prescription.stableId,
      exerciseName: prescription.name,
      action: ExerciseProgressionAction.maintain,
      badge: maintainBadge,
      reason: maintainReason,
      lastWeightKg: workingWeight > 0 ? workingWeight : null,
      recommendedWeightKg: workingWeight > 0 ? workingWeight : null,
      deltaWeightKg: workingWeight > 0 ? 0 : null,
      sessionsAnalyzed: analyzed.length,
      completedSetsLast: latest.setsCount,
      prescribedSets: prescription.sets,
      lastAvgReps: latest.avgReps,
      lastAvgRir: latest.avgRir,
      lastDifficulty: latest.difficulty,
      skippedCount: skippedCount,
      discomfortCount: activeDiscomfortCount,
    );
  }

  bool detectSystemicFatigue(List<WorkoutSession> history) {
    final refNow = _clock;
    final cutoff14 = refNow.subtract(const Duration(days: 14));
    final sessions14 = history
        .where(
          (s) =>
              s.completedExercises > 0 &&
              !s.completedAt.isBefore(cutoff14) &&
              !s.completedAt.isAfter(refNow),
        )
        .toList();
    int highFatigueSessions = 0;
    for (final s in sessions14) {
      double sRirSum = 0;
      int sRirCount = 0;
      double sDiffSum = 0;
      int sDiffCount = 0;
      for (final r in s.results) {
        if (!r.completed) continue;
        sDiffSum += r.difficulty;
        sDiffCount++;
        for (final set in r.sets.where((st) => st.completed && !st.warmup)) {
          sRirSum += set.rir;
          sRirCount++;
        }
      }
      final avgDiff = sDiffCount > 0 ? sDiffSum / sDiffCount : 0;
      final avgRir = sRirCount > 0 ? sRirSum / sRirCount : 2;
      if (avgDiff >= 4.2 || (sRirCount > 0 && avgRir <= 0.8)) {
        highFatigueSessions++;
      }
    }
    return highFatigueSessions >= 3;
  }

  BlockProgressionAssessment evaluatePlan(
    WorkoutPlan plan, {
    required List<WorkoutSession> history,
    TrainingProfile? profile,
  }) {
    final refNow = _clock;
    final cutoff7 = refNow.subtract(const Duration(days: 7));
    final cutoff14 = refNow.subtract(const Duration(days: 14));
    final cutoff28 = refNow.subtract(const Duration(days: 28));

    final daysCount = plan.days.isEmpty ? 1 : plan.days.length;
    final planSessions = history
        .where(
          (s) =>
              s.completedExercises > 0 &&
              (s.planId == plan.id ||
                  (s.planId == null && s.planName == plan.name)),
        )
        .toList()
      ..sort((a, b) => a.completedAt.compareTo(b.completedAt));

    final totalCompleted = planSessions.length;
    final completedWeeks = totalCompleted ~/ daysCount;
    final currentWeek = (completedWeeks + 1).clamp(1, plan.totalWeeks);

    final sessions7 = history
        .where(
          (s) =>
              s.completedExercises > 0 &&
              !s.completedAt.isBefore(cutoff7) &&
              !s.completedAt.isAfter(refNow),
        )
        .toList();
    final coveredDays7 = sessions7
        .where(
          (s) =>
              s.planId == plan.id ||
              (s.planId == null && s.planName == plan.name),
        )
        .map((s) => s.dayNumber)
        .where((d) => plan.days.any((p) => p.dayNumber == d))
        .toSet()
        .length;
    final weeklyAdherence = (coveredDays7 / daysCount).clamp(0.0, 1.0);

    final sessions28 = history
        .where(
          (s) =>
              s.completedExercises > 0 &&
              !s.completedAt.isBefore(cutoff28) &&
              !s.completedAt.isAfter(refNow),
        )
        .toList();
    final first28 = sessions28.isEmpty
        ? null
        : sessions28
              .map((s) => s.completedAt)
              .reduce((a, b) => a.isBefore(b) ? a : b);
    final observedSpanDays = first28 == null
        ? 0
        : refNow.difference(first28).inDays + 1;
    final adherenceGateActive = sessions28.isNotEmpty && observedSpanDays >= 10;
    final weeksObserved = first28 == null
        ? 1.0
        : (observedSpanDays / 7.0).clamp(1.0, 4.0);
    final rollingAdherence = (sessions28.length / (daysCount * weeksObserved))
        .clamp(0.0, 1.0);

    // Fatigue & unresolved discomfort detection across last 14d
    final sessions14 = history
        .where(
          (s) =>
              s.completedExercises > 0 &&
              !s.completedAt.isBefore(cutoff14) &&
              !s.completedAt.isAfter(refNow),
        )
        .toList()
      ..sort((a, b) => a.completedAt.compareTo(b.completedAt));
    double difficultySum = 0;
    int difficultyCount = 0;
    final discomfortTracker14 =
        <String, ({int count, bool severe, bool latestHadDiscomfort})>{};

    for (final s in sessions14) {
      for (final r in s.results) {
        final hasDisc = _hasDiscomfort(r);
        final prev = discomfortTracker14[r.exerciseId];
        if (hasDisc) {
          discomfortTracker14[r.exerciseId] = (
            count: (prev?.count ?? 0) + 1,
            severe: (prev?.severe ?? false) || _hasSeverePainNote(r),
            latestHadDiscomfort: true,
          );
        } else if (prev != null && r.completed) {
          discomfortTracker14[r.exerciseId] = (
            count: prev.count,
            severe: prev.severe,
            latestHadDiscomfort: false,
          );
        }
        if (!r.completed) continue;
        difficultySum += r.difficulty;
        difficultyCount++;
      }
    }
    final unresolvedDiscomfortExercises14 = discomfortTracker14.entries
        .where(
          (e) =>
              e.value.count >= 2 ||
              e.value.severe ||
              e.value.latestHadDiscomfort,
        )
        .map((e) => e.key)
        .toSet();
    final recentAvgDifficulty =
        difficultyCount > 0 ? difficultySum / difficultyCount : 0.0;
    final gatedRollingAdherence =
        adherenceGateActive ? rollingAdherence : null;

    // First-pass exercise evaluation to measure stagnation / skips / discomfort
    final initialMap = <String, ExerciseProgressionRecommendation>{};
    for (final ex in plan.days.expand((d) => d.exercises)) {
      if (initialMap.containsKey(ex.stableId)) continue;
      initialMap[ex.stableId] = evaluateExercise(
        ex,
        history,
        rollingAdherence: gatedRollingAdherence,
      );
    }

    final stagnatedCount = initialMap.values.where((r) => r.isStagnated).length;
    final skippedExerciseCount =
        initialMap.values.where((r) => r.skippedCount >= 2).length;
    final discomfortCount = initialMap.values
        .where((r) => r.action == ExerciseProgressionAction.stopAndConsult)
        .length;
    final anyProfReview = initialMap.values.any(
      (r) => r.needsProfessionalReview,
    );

    final systemicFatigue =
        detectSystemicFatigue(history) ||
        (stagnatedCount >= 3 && rollingAdherence >= 0.70);
    final needsDeload =
        systemicFatigue ||
        (completedWeeks >= plan.totalWeeks &&
            rollingAdherence >= 0.75 &&
            recentAvgDifficulty >= 3.8);
    final needsProfessionalReview =
        anyProfReview || unresolvedDiscomfortExercises14.length >= 2;

    // Second pass if systemic deload applies
    final recs = needsDeload
        ? {
            for (final ex in plan.days.expand((d) => d.exercises))
              ex.stableId: evaluateExercise(
                ex,
                history,
                rollingAdherence: gatedRollingAdherence,
                deloadActive: true,
              ),
          }
        : initialMap;

    final readyToIncreaseCount = recs.values
        .where((r) => r.action == ExerciseProgressionAction.increaseLoad)
        .length;

    final BlockPhase phase;
    final RoutineDecision decision;
    final bool shouldKeepRoutine;
    final String headline;
    final String summary;

    if (needsProfessionalReview) {
      phase = BlockPhase.consolidation;
      decision = RoutineDecision.professionalReview;
      shouldKeepRoutine = true;
      headline = 'Revisión recomendada por molestias';
      summary =
          'Se registraron molestias repetidas o en varios ejercicios. Pausá esos movimientos y revisá tu caso con tu entrenador o un profesional antes de cambiar cargas.';
    } else if (needsDeload) {
      phase = BlockPhase.deload;
      decision = RoutineDecision.applyDeloadWeek;
      shouldKeepRoutine = true;
      headline = 'Semana de descarga sugerida';
      summary =
          'Hay señales de fatiga acumulada. Conservá tu rutina esta semana, bajá ~10 % la carga y dejá RIR 3–4 para recuperar el rendimiento.';
    } else if (completedWeeks >= plan.totalWeeks) {
      phase = BlockPhase.blockReview;
      decision = RoutineDecision.reviewNewBlock;
      shouldKeepRoutine = false;
      headline = 'Fin del bloque ${plan.block} · Revisión lista';
      summary =
          'Completaste las ${plan.totalWeeks} semanas del bloque ${plan.block}. Ya podés revisar tu progreso y pasar al bloque ${plan.block + 1} ajustando solo lo necesario.';
    } else if (skippedExerciseCount >= 2 || stagnatedCount >= 2) {
      phase = currentWeek <= 1
          ? BlockPhase.adaptation
          : currentWeek < plan.totalWeeks
          ? BlockPhase.accumulation
          : BlockPhase.consolidation;
      decision = RoutineDecision.adjustSpecificExercises;
      shouldKeepRoutine = true;
      headline = 'Ajustes puntuales recomendados';
      summary =
          'Tu estructura base funciona: no hace falta cambiar toda la rutina. Revisá únicamente los ejercicios estancados u omitidos.';
    } else {
      phase = currentWeek <= 1
          ? BlockPhase.adaptation
          : currentWeek < plan.totalWeeks
          ? BlockPhase.accumulation
          : BlockPhase.consolidation;
      decision = RoutineDecision.keepRoutine;
      shouldKeepRoutine = true;
      headline = switch (phase) {
        BlockPhase.adaptation =>
          'Bloque ${plan.block} · Semana $currentWeek (Adaptación)',
        BlockPhase.accumulation =>
          'Bloque ${plan.block} · Semana $currentWeek (Progresión)',
        _ => 'Bloque ${plan.block} · Semana $currentWeek (Consolidación)',
      };
      if (readyToIncreaseCount > 0) {
        summary =
            'Mantené esta rutina hasta cerrar el bloque: tenés $readyToIncreaseCount ejercicio(s) listos para subir carga.';
      } else {
        summary =
            'Mantené esta rutina durante el bloque de ${plan.totalWeeks} semanas y progresá paso a paso en reps, control o carga.';
      }
    }

    return BlockProgressionAssessment(
      block: plan.block,
      currentWeek: currentWeek,
      totalWeeks: plan.totalWeeks,
      completedWeeks: completedWeeks,
      phase: phase,
      decision: decision,
      weeklyAdherence: weeklyAdherence,
      rollingAdherence: rollingAdherence,
      adherenceGateActive: adherenceGateActive,
      sessionsLast7Days: sessions7.length,
      sessionsLast28Days: sessions28.length,
      targetDaysPerWeek: profile?.daysPerWeek ?? daysCount,
      systemicFatigue: systemicFatigue,
      needsDeload: needsDeload,
      needsProfessionalReview: needsProfessionalReview,
      shouldKeepRoutine: shouldKeepRoutine,
      readyToIncreaseCount: readyToIncreaseCount,
      stagnatedCount: stagnatedCount,
      skippedExerciseCount: skippedExerciseCount,
      discomfortCount: discomfortCount,
      headline: headline,
      summary: summary,
      exerciseRecommendations: recs,
    );
  }

  Map<String, dynamic> buildAiProgressSummary({
    WorkoutPlan? plan,
    required List<WorkoutSession> history,
    TrainingProfile? profile,
  }) {
    if (plan != null) {
      return evaluatePlan(plan, history: history, profile: profile)
          .toAiSummaryJson();
    }
    final cutoff7 = _clock.subtract(const Duration(days: 7));
    final sessions7 = history
        .where(
          (s) =>
              s.completedExercises > 0 &&
              !s.completedAt.isBefore(cutoff7) &&
              !s.completedAt.isAfter(_clock),
        )
        .length;
    return {
      'hasActivePlan': false,
      'totalSessions': history.length,
      'sessionsLast7Days': sessions7,
      'summary': history.isEmpty
          ? 'Sin sesiones registradas todavía.'
          : '${history.length} sesiones totales ($sessions7 en los últimos 7 días).',
    };
  }
}
