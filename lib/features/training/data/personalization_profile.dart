import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import '../models/workout_session.dart';
import 'split_planner.dart';
import 'training_rules.dart';

/// Estrategias principales diferenciadas según el objetivo del cliente
/// (ACSM, NSCA, ISSN, OMS).
enum GoalStrategy {
  hypertrophy,
  fatLoss,
  strength,
  conditioning,
  stayActive,
}

extension GoalStrategyInfo on GoalStrategy {
  String get displayName => switch (this) {
    GoalStrategy.hypertrophy => 'Ganar masa muscular',
    GoalStrategy.fatLoss => 'Bajar grasa',
    GoalStrategy.strength => 'Aumentar fuerza',
    GoalStrategy.conditioning => 'Mejorar condición física',
    GoalStrategy.stayActive => 'Mantenerme activo',
  };

  String get strategyLabel => switch (this) {
    GoalStrategy.hypertrophy => 'hipertrofia y volumen controlado',
    GoalStrategy.fatLoss => 'fuerza base para preservar músculo + gasto calórico',
    GoalStrategy.strength => 'fuerza progresiva en movimientos compuestos',
    GoalStrategy.conditioning => 'capacidad funcional y acondicionamiento',
    GoalStrategy.stayActive => 'salud articular, adherencia y constancia',
  };
}

GoalStrategy goalStrategyFromText(String goal) {
  final value = normalized(goal);
  if (RegExp(r'grasa|bajar peso|perder peso|definicion|quemar').hasMatch(value)) {
    return GoalStrategy.fatLoss;
  }
  if (RegExp(r'fuerza|potencia').hasMatch(value)) {
    return GoalStrategy.strength;
  }
  if (RegExp(r'condicion|resistencia|cardio|acondicion').hasMatch(value)) {
    return GoalStrategy.conditioning;
  }
  if (RegExp(r'activo|salud|bienestar|habito|mantener').hasMatch(value)) {
    return GoalStrategy.stayActive;
  }
  if (RegExp(r'masa|muscul|hipertrof|volumen').hasMatch(value)) {
    return GoalStrategy.hypertrophy;
  }
  return GoalStrategy.hypertrophy;
}

/// Nivel de experiencia normalizado.
enum ExperienceLevel {
  beginner,
  intermediate,
  advanced,
}

ExperienceLevel experienceLevelFromText(String experience) {
  final value = normalized(experience);
  if (value.contains('princip')) return ExperienceLevel.beginner;
  if (value.contains('avanz')) return ExperienceLevel.advanced;
  return ExperienceLevel.intermediate;
}

/// Tramo de edad para modular progresión, carga axial e impacto articular.
enum AgeBracket {
  adolescent,
  adult,
  matureAdult,
  olderAdult,
}

AgeBracket ageBracketFromYears(int age) {
  if (age > 0 && age < 18) return AgeBracket.adolescent;
  if (age >= 65) return AgeBracket.olderAdult;
  if (age >= 50) return AgeBracket.matureAdult;
  return AgeBracket.adult;
}

/// Proxy biomecánico de carga articular basado en peso y estatura (IMC).
/// No constituye un diagnóstico médico ni una valoración de composición corporal.
enum BmiImpactTier {
  lightweight,
  standard,
  elevatedLoad,
  highJointLoad,
}

BmiImpactTier bmiImpactTierFromMetrics(double weightKg, double heightCm) {
  if (!weightKg.isFinite || !heightCm.isFinite || weightKg <= 0 || heightCm <= 0) {
    return BmiImpactTier.standard;
  }
  final heightM = heightCm / 100.0;
  final bmi = weightKg / (heightM * heightM);
  if (bmi < 18.5) return BmiImpactTier.lightweight;
  if (bmi < 27.0) return BmiImpactTier.standard;
  if (bmi < 30.0) return BmiImpactTier.elevatedLoad;
  return BmiImpactTier.highJointLoad;
}

/// Nivel de actividad cotidiana fuera del gimnasio.
enum DailyActivityLevel {
  sedentary,
  lightlyActive,
  frequentlyWalking,
  physicallyDemanding,
}

DailyActivityLevel dailyActivityFromText(String dailyActivity) {
  final value = normalized(dailyActivity);
  if (RegExp(r'exigente|pesad|intensa').hasMatch(value)) {
    return DailyActivityLevel.physicallyDemanding;
  }
  if (RegExp(r'frecuencia|camino con frecuencia|de pie').hasMatch(value)) {
    return DailyActivityLevel.frequentlyWalking;
  }
  if (value.contains('sentado') && !value.contains('alterno')) {
    return DailyActivityLevel.sedentary;
  }
  return DailyActivityLevel.lightlyActive;
}

/// Categoría de recuperación estimada según horas promedio de sueño.
enum SleepRecoveryTier {
  unspecified,
  deprived,
  suboptimal,
  optimal,
}

SleepRecoveryTier sleepRecoveryFromHours(double? sleepHours) {
  if (sleepHours == null || !sleepHours.isFinite || sleepHours <= 0) {
    return SleepRecoveryTier.unspecified;
  }
  if (sleepHours < 6.0) return SleepRecoveryTier.deprived;
  if (sleepHours < 7.0) return SleepRecoveryTier.suboptimal;
  return SleepRecoveryTier.optimal;
}

/// Capacidad de recuperación sistémica derivada del sueño, edad, trabajo e historial.
enum RecoveryCapacity {
  optimal,
  moderate,
  compromised,
}

/// Señales extraídas del historial real de entrenamiento del cliente.
class TrainingHistoryContext {
  const TrainingHistoryContext({
    required this.totalSessions,
    required this.sessionsLast28Days,
    required this.daysSinceLastSession,
    required this.skippedExerciseRate,
    required this.averageRir,
    required this.averageDifficulty,
    required this.recentDiscomfortExerciseIds,
    required this.recentDiscomfortExerciseNames,
    required this.recentDiscomfortCount,
    required this.consistentlyCompletedIds,
    required this.isReentryAfterLayoff,
    required this.highSkipRate,
    required this.highFatigueSignal,
    required this.isHighConsistency,
  });

  final int totalSessions;
  final int sessionsLast28Days;
  final int? daysSinceLastSession;
  final double? skippedExerciseRate;
  final double? averageRir;
  final double? averageDifficulty;
  final Set<String> recentDiscomfortExerciseIds;
  final Set<String> recentDiscomfortExerciseNames;
  final int recentDiscomfortCount;
  final Set<String> consistentlyCompletedIds;
  final bool isReentryAfterLayoff;
  final bool highSkipRate;
  final bool highFatigueSignal;
  final bool isHighConsistency;

  bool hasRecentDiscomfort(WorkoutExercise e) =>
      recentDiscomfortExerciseIds.contains(e.id) ||
      recentDiscomfortExerciseIds.contains(e.stableId) ||
      recentDiscomfortExerciseNames.contains(normalized(e.name));

  static const empty = TrainingHistoryContext(
    totalSessions: 0,
    sessionsLast28Days: 0,
    daysSinceLastSession: null,
    skippedExerciseRate: null,
    averageRir: null,
    averageDifficulty: null,
    recentDiscomfortExerciseIds: {},
    recentDiscomfortExerciseNames: {},
    recentDiscomfortCount: 0,
    consistentlyCompletedIds: {},
    isReentryAfterLayoff: false,
    highSkipRate: false,
    highFatigueSignal: false,
    isHighConsistency: false,
  );

  factory TrainingHistoryContext.fromSessions(
    List<WorkoutSession> history, {
    required DateTime now,
    required TrainingProfile profile,
  }) {
    if (history.isEmpty) return empty;

    final ordered = List<WorkoutSession>.of(history)
      ..sort((a, b) => b.completedAt.compareTo(a.completedAt));
    final latest = ordered.first.completedAt;
    final rawDaysSince = now.difference(latest).inDays;
    final daysSinceLast = rawDaysSince < 0 ? 0 : rawDaysSince;

    final cutoff28 = now.subtract(const Duration(days: 28));
    final cutoff30 = now.subtract(const Duration(days: 30));
    final cutoff42 = now.subtract(const Duration(days: 42));

    final last28Sessions = ordered
        .where((s) => !s.completedAt.isBefore(cutoff28))
        .toList();
    final recentSessions = ordered
        .where((s) => !s.completedAt.isBefore(cutoff42))
        .take(6)
        .toList();

    var totalResults = 0;
    var skippedResults = 0;
    var rirSum = 0;
    var rirCount = 0;
    var difficultySum = 0;
    var difficultyCount = 0;

    for (final session in recentSessions) {
      for (final result in session.results) {
        totalResults++;
        if (!result.completed) {
          skippedResults++;
          continue;
        }
        difficultySum += result.difficulty;
        difficultyCount++;
        for (final set in result.sets) {
          if (set.completed && !set.warmup) {
            rirSum += set.rir;
            rirCount++;
          }
        }
      }
    }

    final discomfortIds = <String>{};
    final discomfortNames = <String>{};
    var discomfortCount = 0;
    for (final session in ordered) {
      if (session.completedAt.isBefore(cutoff30)) continue;
      for (final result in session.results) {
        if (result.discomfort) {
          discomfortCount++;
          discomfortIds.add(result.exerciseId);
          discomfortIds.add(normalized(result.exerciseId));
          final normName = normalized(result.exerciseName).trim();
          if (normName.isNotEmpty) discomfortNames.add(normName);
        }
      }
    }

    final completedCounts28 = <String, int>{};
    for (final session in last28Sessions) {
      final seenInSession = <String>{};
      for (final result in session.results) {
        if (result.completed &&
            !result.discomfort &&
            !discomfortIds.contains(result.exerciseId) &&
            seenInSession.add(result.exerciseId)) {
          completedCounts28[result.exerciseId] =
              (completedCounts28[result.exerciseId] ?? 0) + 1;
        }
      }
    }
    final consistentIds = completedCounts28.entries
        .where((e) => e.value >= 2)
        .map((e) => e.key)
        .toSet();

    final skipRate = totalResults > 0 ? skippedResults / totalResults : null;
    final avgRir = rirCount > 0 ? rirSum / rirCount : null;
    final avgDifficulty = difficultyCount > 0
        ? difficultySum / difficultyCount
        : null;

    final isReentry = daysSinceLast >= 14;
    final highSkip = recentSessions.length >= 2 && (skipRate ?? 0) >= 0.30;
    final highFatigue =
        recentSessions.length >= 3 &&
        ((avgRir != null && avgRir <= 1.0) ||
            (avgDifficulty != null && avgDifficulty >= 4.5));
    final minConsistentSessions = (profile.daysPerWeek * 2).clamp(3, 12);
    final highConsistency =
        last28Sessions.length >= minConsistentSessions &&
        (skipRate ?? 0) < 0.15 &&
        discomfortCount == 0;

    return TrainingHistoryContext(
      totalSessions: ordered.length,
      sessionsLast28Days: last28Sessions.length,
      daysSinceLastSession: daysSinceLast,
      skippedExerciseRate: skipRate,
      averageRir: avgRir,
      averageDifficulty: avgDifficulty,
      recentDiscomfortExerciseIds: discomfortIds,
      recentDiscomfortExerciseNames: discomfortNames,
      recentDiscomfortCount: discomfortCount,
      consistentlyCompletedIds: consistentIds,
      isReentryAfterLayoff: isReentry,
      highSkipRate: highSkip,
      highFatigueSignal: highFatigue,
      isHighConsistency: highConsistency,
    );
  }
}

/// Preferencias explícitas de equipo, cardio y estilo de entrenamiento.
class PreferenceSignals {
  const PreferenceSignals({
    required this.noCardio,
    required this.noRunningOrImpact,
    required this.noDumbbells,
    required this.noMachines,
    required this.noBarbell,
    required this.noCables,
    required this.noBodyweight,
    required this.prefersCardio,
    required this.prefersDumbbells,
    required this.prefersMachines,
    required this.prefersCables,
    required this.prefersBarbell,
    required this.prefersBodyweight,
    required this.basicGymEquipment,
    required this.preferredCardioIds,
  });

  final bool noCardio;
  final bool noRunningOrImpact;
  final bool noDumbbells;
  final bool noMachines;
  final bool noBarbell;
  final bool noCables;
  final bool noBodyweight;
  final bool prefersCardio;
  final bool prefersDumbbells;
  final bool prefersMachines;
  final bool prefersCables;
  final bool prefersBarbell;
  final bool prefersBodyweight;
  final bool basicGymEquipment;
  final Set<String> preferredCardioIds;

  factory PreferenceSignals.fromProfile(TrainingProfile profile) {
    final prefs = normalized(profile.preferences);
    final equip = normalized(profile.equipment);

    final noCardio = hasNegatedPreference(prefs, 'cardio');
    final noRunningOrImpact = hasNegatedPreference(
      prefs,
      r'correr|impacto|saltos|trotar',
    );
    final noDumbbells = hasNegatedPreference(prefs, r'mancuernas?');
    final noMachines = hasNegatedPreference(prefs, r'maquinas?');
    final noBarbell = hasNegatedPreference(prefs, r'barras?');
    final noCables = hasNegatedPreference(prefs, r'poleas?|cables?');
    final noBodyweight = hasNegatedPreference(
      prefs,
      r'peso corporal|calistenia',
    );

    final positivePrefs = prefs.replaceAll(
      negatedPreferencePattern(
        r'cardio|correr|impacto|saltos|trotar|mancuernas?|maquinas?|barras?|poleas?|cables?|peso corporal|calistenia',
      ),
      ' ',
    );

    final prefersCardio =
        !noCardio &&
        RegExp(
          r'cardio|resistencia|caminar|correr|bici|spinning|eliptica|escaladora',
        ).hasMatch(positivePrefs);
    final prefersDumbbells =
        !noDumbbells && positivePrefs.contains('mancuerna');
    final prefersMachines = !noMachines && positivePrefs.contains('maquina');
    final prefersCables =
        !noCables && RegExp(r'polea|cable').hasMatch(positivePrefs);
    final prefersBarbell =
        !noBarbell && RegExp(r'barra|peso libre').hasMatch(positivePrefs);
    final prefersBodyweight =
        !noBodyweight &&
        RegExp(r'peso corporal|calistenia').hasMatch(positivePrefs);
    final basicGymEquipment = equip.contains('basico');

    final preferredCardio = <String>{};
    if (!noCardio) {
      if (RegExp(r'bici|spinning').hasMatch(positivePrefs)) {
        preferredCardio.add('spinning_bike');
      }
      if (positivePrefs.contains('eliptica')) {
        preferredCardio.addAll(['elliptical_trainer', 'hybrid_climber_elliptical']);
      }
      if (RegExp(r'caminadora|caminar').hasMatch(positivePrefs)) {
        preferredCardio.add('treadmill_walk');
      }
      if (positivePrefs.contains('escaladora')) {
        preferredCardio.addAll(['stair_climber', 'hybrid_climber_elliptical']);
      }
      if (positivePrefs.contains('correr') && !noRunningOrImpact) {
        preferredCardio.add('treadmill_run');
      }
    }

    return PreferenceSignals(
      noCardio: noCardio,
      noRunningOrImpact: noRunningOrImpact,
      noDumbbells: noDumbbells,
      noMachines: noMachines,
      noBarbell: noBarbell,
      noCables: noCables,
      noBodyweight: noBodyweight,
      prefersCardio: prefersCardio,
      prefersDumbbells: prefersDumbbells,
      prefersMachines: prefersMachines,
      prefersCables: prefersCables,
      prefersBarbell: prefersBarbell,
      prefersBodyweight: prefersBodyweight,
      basicGymEquipment: basicGymEquipment,
      preferredCardioIds: preferredCardio,
    );
  }
}

/// Perfil de personalización integral (Punto 4) que transforma los datos
/// de evaluación e historial en decisiones concretas de programación.
class PersonalizationProfile {
  const PersonalizationProfile({
    required this.goalStrategy,
    required this.experience,
    required this.ageBracket,
    required this.bmi,
    required this.bmiTier,
    required this.dailyActivity,
    required this.sleepTier,
    required this.recoveryCapacity,
    required this.preferences,
    required this.history,
    required this.preferLowImpactCardio,
    required this.avoidHighImpactRunning,
    required this.avoidHeavyAxialSpinal,
    required this.avoidUnassistedHeavyBodyweight,
    required this.preferPosturalCounterbalance,
    required this.preferGuidedStability,
    required this.preferFreeWeightCompounds,
    required this.maxHighFatiguePerDay,
    required this.maxExercisesPerDay,
    required this.maxDirectSetsPerMusclePerDay,
    required this.setAdjustment,
    required this.minRirFloor,
  });

  final GoalStrategy goalStrategy;
  final ExperienceLevel experience;
  final AgeBracket ageBracket;
  final double? bmi;
  final BmiImpactTier bmiTier;
  final DailyActivityLevel dailyActivity;
  final SleepRecoveryTier sleepTier;
  final RecoveryCapacity recoveryCapacity;
  final PreferenceSignals preferences;
  final TrainingHistoryContext history;

  final bool preferLowImpactCardio;
  final bool avoidHighImpactRunning;
  final bool avoidHeavyAxialSpinal;
  final bool avoidUnassistedHeavyBodyweight;
  final bool preferPosturalCounterbalance;
  final bool preferGuidedStability;
  final bool preferFreeWeightCompounds;

  final int maxHighFatiguePerDay;
  final int maxExercisesPerDay;
  final int maxDirectSetsPerMusclePerDay;
  final int setAdjustment;
  final int minRirFloor;

  static const lowImpactCardioIds = {
    'treadmill_walk',
    'elliptical_trainer',
    'spinning_bike',
    'hybrid_climber_elliptical',
    'march_in_place',
  };

  static const heavyAxialSpinalIds = {
    'deadlift_conventional',
    'deadlift_sumo',
    'romanian_deadlift_barbell',
    'rack_pull',
    'squat_barbell',
    'front_squat_barbell',
    'sumo_squat_barbell',
    'smith_machine_squat',
    'military_press',
    'military_press_smith',
    'barbell_row',
    'barbell_split_squat',
  };

  static const unassistedHeavyBodyweightIds = {
    'pull_ups',
    'parallel_dips',
    'diamond_push_ups',
    'elevated_push_ups',
  };

  static const assistedBodyweightIds = {
    'assisted_pull_up_overhand',
    'assisted_pull_up_underhand',
    'assisted_pull_up_neutral',
    'assisted_dip',
  };

  static const basicGymSpecialtyPenaltyIds = {
    'belt_squat',
    'belt_squat_sumo',
    'belt_squat_calf_raise',
    'hybrid_climber_elliptical',
    'preacher_curl_unilateral_machine',
    'unilateral_tricep_extension_machine',
  };

  static const _conditioningFunctionalIds = {
    'goblet_squat',
    'dumbbell_lunge',
    'bulgarian_split_squat_smith',
  };

  static const _powerliftingGrinderIds = {
    'rack_pull',
    'deadlift_sumo',
    'deadlift_conventional',
  };

  factory PersonalizationProfile.fromProfile(
    TrainingProfile profile, {
    List<WorkoutSession> history = const [],
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final goalStrategy = goalStrategyFromText(profile.goal);
    final experience = experienceLevelFromText(profile.experience);
    final ageBracket = ageBracketFromYears(profile.age);
    final bmi =
        (profile.weightKg.isFinite &&
            profile.heightCm.isFinite &&
            profile.weightKg > 0 &&
            profile.heightCm > 0)
        ? profile.weightKg /
              ((profile.heightCm / 100.0) * (profile.heightCm / 100.0))
        : null;
    final bmiTier = bmiImpactTierFromMetrics(profile.weightKg, profile.heightCm);
    final dailyActivity = dailyActivityFromText(profile.dailyActivity);
    final sleepTier = sleepRecoveryFromHours(profile.sleepHours);
    final preferences = PreferenceSignals.fromProfile(profile);
    final historyCtx = TrainingHistoryContext.fromSessions(
      history,
      now: effectiveNow,
      profile: profile,
    );

    final RecoveryCapacity recoveryCapacity;
    if (sleepTier == SleepRecoveryTier.deprived ||
        (sleepTier == SleepRecoveryTier.suboptimal &&
            (dailyActivity == DailyActivityLevel.physicallyDemanding ||
                ageBracket == AgeBracket.olderAdult)) ||
        historyCtx.isReentryAfterLayoff ||
        historyCtx.recentDiscomfortCount >= 2 ||
        historyCtx.highFatigueSignal) {
      recoveryCapacity = RecoveryCapacity.compromised;
    } else if (sleepTier == SleepRecoveryTier.suboptimal ||
        dailyActivity == DailyActivityLevel.physicallyDemanding ||
        ageBracket == AgeBracket.olderAdult ||
        (ageBracket == AgeBracket.matureAdult &&
            experience == ExperienceLevel.beginner) ||
        historyCtx.highSkipRate) {
      recoveryCapacity = RecoveryCapacity.moderate;
    } else {
      recoveryCapacity = RecoveryCapacity.optimal;
    }

    final preferLowImpactCardio =
        bmiTier == BmiImpactTier.highJointLoad ||
        bmiTier == BmiImpactTier.elevatedLoad ||
        ageBracket == AgeBracket.olderAdult ||
        ageBracket == AgeBracket.matureAdult ||
        dailyActivity == DailyActivityLevel.frequentlyWalking ||
        dailyActivity == DailyActivityLevel.physicallyDemanding ||
        preferences.noRunningOrImpact ||
        goalStrategy == GoalStrategy.stayActive;

    final avoidHighImpactRunning =
        bmiTier == BmiImpactTier.highJointLoad ||
        ageBracket == AgeBracket.olderAdult ||
        preferences.noRunningOrImpact;

    final avoidHeavyAxialSpinal =
        ageBracket == AgeBracket.adolescent ||
        ageBracket == AgeBracket.olderAdult;

    final avoidUnassistedHeavyBodyweight =
        bmiTier == BmiImpactTier.highJointLoad ||
        (bmiTier == BmiImpactTier.elevatedLoad &&
            experience == ExperienceLevel.beginner);

    final preferPosturalCounterbalance =
        dailyActivity == DailyActivityLevel.sedentary;

    final preferGuidedStability =
        experience == ExperienceLevel.beginner ||
        ageBracket == AgeBracket.olderAdult ||
        ageBracket == AgeBracket.matureAdult ||
        ageBracket == AgeBracket.adolescent ||
        dailyActivity == DailyActivityLevel.physicallyDemanding ||
        recoveryCapacity == RecoveryCapacity.compromised;

    final preferFreeWeightCompounds =
        goalStrategy == GoalStrategy.strength &&
        experience != ExperienceLevel.beginner &&
        ageBracket == AgeBracket.adult &&
        recoveryCapacity != RecoveryCapacity.compromised &&
        !preferences.noBarbell &&
        !preferences.prefersMachines;

    final int maxHighFatiguePerDay;
    if (ageBracket == AgeBracket.olderAdult &&
        recoveryCapacity == RecoveryCapacity.compromised) {
      maxHighFatiguePerDay = 0;
    } else if (experience == ExperienceLevel.beginner ||
        ageBracket == AgeBracket.adolescent ||
        ageBracket == AgeBracket.olderAdult ||
        recoveryCapacity == RecoveryCapacity.compromised ||
        dailyActivity == DailyActivityLevel.physicallyDemanding ||
        goalStrategy == GoalStrategy.stayActive ||
        historyCtx.isReentryAfterLayoff ||
        historyCtx.highFatigueSignal) {
      maxHighFatiguePerDay = 1;
    } else {
      maxHighFatiguePerDay = 2;
    }

    var maxExercisesPerDay = experience == ExperienceLevel.beginner ? 5 : 7;
    if (goalStrategy == GoalStrategy.stayActive &&
        experience != ExperienceLevel.beginner) {
      maxExercisesPerDay = 6;
    }
    if (recoveryCapacity == RecoveryCapacity.compromised ||
        historyCtx.highSkipRate) {
      maxExercisesPerDay = (maxExercisesPerDay - 1).clamp(4, 7);
    }

    final int maxDirectSetsPerMusclePerDay;
    if (experience == ExperienceLevel.beginner ||
        ageBracket == AgeBracket.olderAdult ||
        recoveryCapacity == RecoveryCapacity.compromised) {
      maxDirectSetsPerMusclePerDay = 6;
    } else if (goalStrategy == GoalStrategy.stayActive ||
        recoveryCapacity == RecoveryCapacity.moderate) {
      maxDirectSetsPerMusclePerDay = 8;
    } else {
      maxDirectSetsPerMusclePerDay = 10;
    }

    final setAdjustment =
        (experience != ExperienceLevel.beginner &&
            (recoveryCapacity == RecoveryCapacity.compromised ||
                ageBracket == AgeBracket.olderAdult ||
                historyCtx.isReentryAfterLayoff))
        ? -1
        : 0;

    final minRirFloor =
        (experience == ExperienceLevel.beginner ||
            ageBracket == AgeBracket.adolescent ||
            ageBracket == AgeBracket.olderAdult ||
            recoveryCapacity == RecoveryCapacity.compromised ||
            historyCtx.isReentryAfterLayoff ||
            goalStrategy == GoalStrategy.stayActive)
        ? 3
        : (recoveryCapacity == RecoveryCapacity.moderate ? 2 : 1);

    return PersonalizationProfile(
      goalStrategy: goalStrategy,
      experience: experience,
      ageBracket: ageBracket,
      bmi: bmi,
      bmiTier: bmiTier,
      dailyActivity: dailyActivity,
      sleepTier: sleepTier,
      recoveryCapacity: recoveryCapacity,
      preferences: preferences,
      history: historyCtx,
      preferLowImpactCardio: preferLowImpactCardio,
      avoidHighImpactRunning: avoidHighImpactRunning,
      avoidHeavyAxialSpinal: avoidHeavyAxialSpinal,
      avoidUnassistedHeavyBodyweight: avoidUnassistedHeavyBodyweight,
      preferPosturalCounterbalance: preferPosturalCounterbalance,
      preferGuidedStability: preferGuidedStability,
      preferFreeWeightCompounds: preferFreeWeightCompounds,
      maxHighFatiguePerDay: maxHighFatiguePerDay,
      maxExercisesPerDay: maxExercisesPerDay,
      maxDirectSetsPerMusclePerDay: maxDirectSetsPerMusclePerDay,
      setAdjustment: setAdjustment,
      minRirFloor: minRirFloor,
    );
  }

  /// Determina si se añade un bloque cardiovascular complementario al final de
  /// la sesión. Nunca sustituye el entrenamiento de fuerza.
  bool includeCardioForDay(
    int dayIndex,
    int totalDays,
    int minutesPerSession,
  ) {
    if (preferences.noCardio) return false;
    return switch (goalStrategy) {
      GoalStrategy.hypertrophy || GoalStrategy.strength =>
        preferences.prefersCardio && minutesPerSession >= 30,
      GoalStrategy.fatLoss =>
        minutesPerSession >= 30 &&
            ((recoveryCapacity != RecoveryCapacity.compromised &&
                    dailyActivity != DailyActivityLevel.physicallyDemanding) ||
                dayIndex.isEven),
      GoalStrategy.conditioning => minutesPerSession >= 20,
      GoalStrategy.stayActive =>
        minutesPerSession >= 45 &&
            (preferences.prefersCardio ||
                (dailyActivity != DailyActivityLevel.physicallyDemanding &&
                    (dailyActivity == DailyActivityLevel.sedentary ||
                        dayIndex.isEven))),
    };
  }

  /// Duración sugerida (en minutos) para el bloque cardiovascular final.
  int cardioFinisherMinutes(int minutesPerSession) => switch (goalStrategy) {
    GoalStrategy.conditioning =>
      minutesPerSession >= 60 ? 10 : (minutesPerSession >= 45 ? 8 : 5),
    GoalStrategy.fatLoss ||
    GoalStrategy.stayActive => minutesPerSession >= 60 ? 8 : 5,
    GoalStrategy.hypertrophy || GoalStrategy.strength => 5,
  };

  /// Ajuste de puntuación determinista por objetivo, edad, IMC, actividad,
  /// sueño, preferencias e historial.
  int scoreExerciseAdjustment(
    WorkoutExercise e, {
    required MovementSlot slot,
    required bool isGym,
  }) {
    var score = 0;

    if (e.type == 'cardio') {
      final cardioWanted =
          goalStrategy == GoalStrategy.fatLoss ||
          goalStrategy == GoalStrategy.conditioning ||
          preferences.prefersCardio;
      if (cardioWanted) score += 20;
      if (avoidHighImpactRunning && e.id == 'treadmill_run') {
        score -= 60;
      } else if (preferLowImpactCardio && e.id == 'treadmill_run') {
        score -= 25;
      }
      if ((avoidHighImpactRunning || preferLowImpactCardio) &&
          lowImpactCardioIds.contains(e.id)) {
        score += 14;
      }
      if (preferences.preferredCardioIds.contains(e.id) &&
          !(avoidHighImpactRunning && e.id == 'treadmill_run')) {
        score += 24;
      }
      if (history.hasRecentDiscomfort(e)) {
        score -= 80;
      }
      if (history.consistentlyCompletedIds.contains(e.id) ||
          history.consistentlyCompletedIds.contains(e.stableId)) {
        score += 4;
      }
      return score;
    }

    // 1. Sesgo según estrategia de objetivo
    switch (goalStrategy) {
      case GoalStrategy.strength:
        score += e.compound ? 10 : -2;
        if (preferFreeWeightCompounds) {
          if (e.equipment == 'barbell') score += 12;
          if (e.equipment == 'dumbbell') score += 5;
          if (e.equipment == 'smith_machine') score += 4;
        }
      case GoalStrategy.hypertrophy:
        if (!preferences.prefersBarbell &&
            (e.equipment == 'machine' ||
                e.equipment == 'cable' ||
                e.equipment == 'dumbbell')) {
          score += 4;
        }
      case GoalStrategy.fatLoss:
        if (e.compound) score += 6;
      case GoalStrategy.conditioning:
        if (e.compound) score += 4;
        if (slot == MovementSlot.core ||
            e.movementPattern == 'lunge' ||
            _conditioningFunctionalIds.contains(e.id)) {
          score += 6;
        }
        if (_powerliftingGrinderIds.contains(e.id)) score -= 14;
      case GoalStrategy.stayActive:
        score += SplitPlanner.fatigueTier(e) == FatigueTier.high ? -10 : 5;
    }

    // 2. Alineación de dificultad según experiencia
    final diff = normalized(e.difficulty);
    if (experience == ExperienceLevel.beginner) {
      if (diff.contains('princip')) score += 4;
      if (diff.contains('avanz')) score -= 8;
    } else if (experience == ExperienceLevel.advanced) {
      if (e.compound && diff.contains('avanz')) score += 4;
    }

    // 3. Preferencias explícitas de equipo (prioridad alta sobre estabilidad genérica)
    if (preferences.prefersDumbbells && e.equipment == 'dumbbell') score += 20;
    if (preferences.prefersMachines && e.equipment == 'machine') score += 20;
    if (preferences.prefersCables && e.equipment == 'cable') score += 20;
    if (preferences.prefersBarbell && e.equipment == 'barbell') score += 20;
    if (preferences.prefersBodyweight && e.equipment == 'bodyweight') {
      score += 25;
    }

    // 4. Estabilidad, edad, carga articular (IMC) y actividad cotidiana
    final explicitFreePreference =
        preferences.prefersDumbbells ||
        preferences.prefersBarbell ||
        preferences.prefersBodyweight;
    if (preferGuidedStability &&
        !explicitFreePreference &&
        (e.equipment == 'machine' || e.equipment == 'cable')) {
      score += 5;
    }
    if (avoidHeavyAxialSpinal && heavyAxialSpinalIds.contains(e.id)) {
      score -= 35;
    }
    if (avoidUnassistedHeavyBodyweight) {
      if (unassistedHeavyBodyweightIds.contains(e.id)) score -= 35;
      if (assistedBodyweightIds.contains(e.id)) score += 10;
    }
    if (preferPosturalCounterbalance &&
        const {
          MovementSlot.rearDeltUpperBack,
          MovementSlot.horizontalPullCompound,
          MovementSlot.gluteThrust,
          MovementSlot.core,
        }.contains(slot)) {
      score += 7;
    }
    if (preferences.basicGymEquipment &&
        basicGymSpecialtyPenaltyIds.contains(e.id)) {
      score -= 8;
    }

    // 5. Historial real de entrenamiento
    if (history.hasRecentDiscomfort(e)) {
      score -= 80;
    }
    if (history.consistentlyCompletedIds.contains(e.id) ||
        history.consistentlyCompletedIds.contains(e.stableId)) {
      score += 4;
    }

    return score;
  }

  /// Etiquetas breves en español de las adaptaciones activas para transparencia.
  List<String> get activeAdaptations {
    final tags = <String>[];
    if (history.isReentryAfterLayoff) {
      tags.add('reincorporación progresiva');
    }
    if (history.recentDiscomfortCount > 0) {
      tags.add('evitando ejercicios con molestia previa');
    }
    if (sleepTier == SleepRecoveryTier.deprived) {
      tags.add('recuperación cuidada por sueño');
    } else if (history.highFatigueSignal) {
      tags.add('control de fatiga acumulada');
    }
    if (avoidHighImpactRunning ||
        (preferLowImpactCardio &&
            (bmiTier == BmiImpactTier.highJointLoad ||
                bmiTier == BmiImpactTier.elevatedLoad ||
                ageBracket == AgeBracket.olderAdult))) {
      tags.add('bajo impacto articular');
    }
    if (dailyActivity == DailyActivityLevel.physicallyDemanding) {
      tags.add('control de fatiga laboral');
    } else if (preferPosturalCounterbalance) {
      tags.add('enfoque postural');
    }
    if (ageBracket == AgeBracket.adolescent) {
      tags.add('progresión técnica juvenil');
    } else if (ageBracket == AgeBracket.olderAdult) {
      tags.add('estabilidad y salud articular');
    }
    if (history.highSkipRate) {
      tags.add('sesiones más enfocadas');
    }
    return tags;
  }

  /// Resumen breve y legible para mostrar en la tarjeta de propuesta.
  String buildChangeReason(SplitType splitType) {
    final tags = activeAdaptations.take(2).toList();
    final suffix = tags.isEmpty ? '' : ' · ${tags.join(', ')}';
    return 'Enfoque ${goalStrategy.strategyLabel} (${splitType.displayName})$suffix';
  }
}
