import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import 'personalization_profile.dart';
import 'split_planner.dart';
import 'training_rules.dart';

/// Rol funcional del ejercicio dentro de la sesión para prescribir
/// series, repeticiones, RIR y descansos diferenciados.
enum ExerciseRole {
  primaryCompound,
  secondaryCompound,
  isolation,
  coreOrCalves,
  cardio,
}

/// Rango objetivo de volumen semanal efectivo (series directas + 0.5 indirectas)
/// basado en Pelland et al. (2025) y recomendaciones ACSM.
class WeeklyVolumeTarget {
  const WeeklyVolumeTarget({
    required this.minSets,
    required this.targetSets,
    required this.maxSets,
  });

  final int minSets;
  final int targetSets;
  final int maxSets;

  @override
  String toString() => '$minSets–$maxSets series/sem (meta $targetSets)';
}

/// Protocolo breve de calentamiento estructurado según NSCA RAMP.
class WarmupProtocol {
  const WarmupProtocol({
    required this.minutes,
    required this.summary,
  });

  final int minutes;
  final String summary;
}

/// Motor científico de prescripción (Punto 5):
/// series, repeticiones, RIR, descansos, volumen semanal, calentamiento
/// y recuperación entre sesiones basados en Pelland et al. (2025),
/// Robinson et al. (2024), Singer et al. (2024), NSCA y ACSM.
class PrescriptionEngine {
  const PrescriptionEngine._();

  static const _majorMuscles = {
    MuscleGroupKey.pecho,
    MuscleGroupKey.espalda,
    MuscleGroupKey.cuadriceps,
    MuscleGroupKey.isquiotibiales,
    MuscleGroupKey.gluteos,
    MuscleGroupKey.hombros,
  };

  static const _allStrengthMuscles = [
    MuscleGroupKey.pecho,
    MuscleGroupKey.espalda,
    MuscleGroupKey.hombros,
    MuscleGroupKey.biceps,
    MuscleGroupKey.triceps,
    MuscleGroupKey.cuadriceps,
    MuscleGroupKey.isquiotibiales,
    MuscleGroupKey.gluteos,
    MuscleGroupKey.pantorrillas,
    MuscleGroupKey.core,
  ];

  static const _upperMuscles = {
    MuscleGroupKey.pecho,
    MuscleGroupKey.espalda,
    MuscleGroupKey.hombros,
    MuscleGroupKey.biceps,
    MuscleGroupKey.triceps,
  };

  static const _lowerMuscles = {
    MuscleGroupKey.cuadriceps,
    MuscleGroupKey.isquiotibiales,
    MuscleGroupKey.gluteos,
    MuscleGroupKey.pantorrillas,
  };

  /// Clasifica un ejercicio según su rol biomecánico y demanda sistémica.
  static ExerciseRole classifyRole(WorkoutExercise e, MovementSlot slot) {
    if (e.type == 'cardio') return ExerciseRole.cardio;
    if (slot == MovementSlot.core || slot == MovementSlot.calves) {
      return ExerciseRole.coreOrCalves;
    }
    if (e.compound && SplitPlanner.fatigueTier(e) == FatigueTier.high) {
      return ExerciseRole.primaryCompound;
    }
    if (e.compound) return ExerciseRole.secondaryCompound;
    return ExerciseRole.isolation;
  }

  /// Calcula rangos de volumen semanal efectivo por grupo muscular.
  static Map<MuscleGroupKey, WeeklyVolumeTarget> weeklyVolumeTargets(
    PersonalizationProfile personalization,
    Set<MuscleGroupKey> priorities,
  ) {
    final (int majMin, int majTarget, int majMax, int minMin, int minTarget, int minMax) =
        switch (personalization.experience) {
          ExperienceLevel.beginner => (6, 8, 10, 4, 6, 8),
          ExperienceLevel.intermediate => switch (personalization.goalStrategy) {
            GoalStrategy.hypertrophy ||
            GoalStrategy.fatLoss => (10, 13, 16, 6, 9, 12),
            GoalStrategy.strength ||
            GoalStrategy.conditioning => (8, 10, 13, 6, 8, 10),
            GoalStrategy.stayActive => (6, 8, 10, 4, 6, 8),
          },
          ExperienceLevel.advanced => switch (personalization.goalStrategy) {
            GoalStrategy.hypertrophy => (12, 16, 20, 8, 11, 14),
            GoalStrategy.strength ||
            GoalStrategy.fatLoss => (10, 13, 16, 6, 9, 12),
            GoalStrategy.conditioning => (8, 11, 14, 6, 8, 11),
            GoalStrategy.stayActive => (8, 10, 12, 6, 7, 10),
          },
        };

    final scale =
        (personalization.recoveryCapacity == RecoveryCapacity.compromised ||
            personalization.ageBracket == AgeBracket.olderAdult ||
            personalization.history.isReentryAfterLayoff)
        ? 0.72
        : (personalization.recoveryCapacity == RecoveryCapacity.moderate
              ? 0.85
              : 1.0);

    final targets = <MuscleGroupKey, WeeklyVolumeTarget>{};
    for (final m in _allStrengthMuscles) {
      final isMajor = _majorMuscles.contains(m);
      var low = isMajor ? majMin : minMin;
      var mid = isMajor ? majTarget : minTarget;
      var high = isMajor ? majMax : minMax;

      if (priorities.contains(m) &&
          personalization.recoveryCapacity != RecoveryCapacity.compromised) {
        mid += 2;
        high += 2;
      }

      if (scale < 1.0) {
        low = (low * scale).round();
        mid = (mid * scale).round();
        high = (high * scale).round();
      }
      if (low < 4) low = 4;
      if (mid < low) mid = low;
      if (high < mid + 2) high = mid + 2;

      targets[m] = WeeklyVolumeTarget(
        minSets: low,
        targetSets: mid,
        maxSets: high,
      );
    }
    return targets;
  }

  /// Construye el protocolo de calentamiento RAMP (duración + resumen breve y seguro).
  static WarmupProtocol buildWarmup({
    required TrainingProfile profile,
    required PersonalizationProfile personalization,
    required Set<MuscleGroupKey> regionMuscles,
    required bool isRecoveryDay,
    required bool hasHighFatiguePotential,
  }) {
    final int minutes;
    if (isRecoveryDay) {
      minutes = profile.minutesPerSession <= 20 ? 3 : 4;
    } else if (profile.minutesPerSession <= 20) {
      minutes = 3;
    } else if (profile.minutesPerSession <= 30) {
      minutes = 4;
    } else if (personalization.goalStrategy == GoalStrategy.strength &&
        profile.minutesPerSession >= 75) {
      minutes = 7;
    } else if (personalization.goalStrategy == GoalStrategy.strength ||
        personalization.ageBracket == AgeBracket.olderAdult ||
        (profile.minutesPerSession >= 75 && hasHighFatiguePotential)) {
      minutes = 6;
    } else {
      minutes = 5;
    }

    if (isRecoveryDay) {
      return WarmupProtocol(
        minutes: minutes,
        summary:
            '$minutes min: movilidad articular suave y activación progresiva del core.',
      );
    }

    final hasUpper = regionMuscles.any(_upperMuscles.contains);
    final hasLower = regionMuscles.any(_lowerMuscles.contains);
    final limitations = normalized(profile.limitations);
    final gentleCardio =
        personalization.preferLowImpactCardio ||
        personalization.preferences.noCardio ||
        limitations.contains('rodilla') ||
        limitations.contains('lumbar');

    final rampSets = personalization.goalStrategy == GoalStrategy.strength
        ? 'series de aproximación (50 % × 8, 75 % × 4 y 85 % × 2)'
        : '2 series de aproximación (50 % × 8 y 75 % × 4)';

    final activation = hasUpper && hasLower
        ? (gentleCardio
              ? 'activación de cadera, escápulas y core'
              : 'activación general de cadera, escápulas y core')
        : hasUpper
        ? 'movilidad de hombros, escápulas y columna torácica'
        : 'movilidad de cadera y tobillos con activación de glúteos y core';

    return WarmupProtocol(
      minutes: minutes,
      summary: '$minutes min: $activation + $rampSets en el primer compuesto.',
    );
  }

  /// Prescripción científica por ejercicio: series, reps, descanso y RIR.
  static WorkoutExercise prescribeExercise(
    WorkoutExercise e, {
    required TrainingProfile profile,
    required PersonalizationProfile personalization,
    required MovementSlot slot,
    required int dayStrengthIndex,
    required bool shouldTryCardio,
    required Set<MuscleGroupKey> priorities,
    required Map<MuscleGroupKey, WeeklyVolumeTarget> volumeTargets,
    required Map<MuscleGroupKey, double> weeklyEffectiveSoFar,
    int? setsOverride,
    int? cardioMinutesOverride,
  }) {
    if (e.type == 'cardio') {
      final mins =
          cardioMinutesOverride ??
          personalization.cardioFinisherMinutes(profile.minutesPerSession);
      return e.copyWith(
        sets: 1,
        targetMin: mins,
        targetMax: mins,
        restSeconds: 0,
      );
    }

    final role = classifyRole(e, slot);
    final primaries = SplitPlanner.primaryMuscleKeys(e);
    final hitsPriority = primaries.any(priorities.contains);
    final beginner = personalization.experience == ExperienceLevel.beginner;

    // 1. Repeticiones según objetivo, rol, experiencia y edad.
    var (int minReps, int maxReps) = _repsRange(
      goal: personalization.goalStrategy,
      experience: personalization.experience,
      ageBracket: personalization.ageBracket,
      role: role,
      minutesPerSession: profile.minutesPerSession,
    );
    if (profile.minutesPerSession <= 20 && maxReps > 12) {
      maxReps = 12;
      if (minReps > maxReps) minReps = 8;
    }

    // 2. Descanso entre series (Singer et al. 2024 + NSCA).
    final restSeconds = _restSeconds(
      goal: personalization.goalStrategy,
      experience: personalization.experience,
      ageBracket: personalization.ageBracket,
      recovery: personalization.recoveryCapacity,
      role: role,
      minutesPerSession: profile.minutesPerSession,
    );

    // 3. RIR objetivo (Robinson et al. 2024).
    final baseRir = _baseRir(
      goal: personalization.goalStrategy,
      experience: personalization.experience,
      recovery: personalization.recoveryCapacity,
      role: role,
      highFatigueHistory: personalization.history.highFatigueSignal,
    );
    final targetRir = (baseRir < personalization.minRirFloor
            ? personalization.minRirFloor
            : baseRir)
        .clamp(0, 4);

    // 4. Series por ejercicio (Pelland et al. 2025 + límites de recuperación/volumen).
    final int sets;
    if (setsOverride != null) {
      sets = setsOverride.clamp(1, 6);
    } else {
      sets = _targetSets(
        profile: profile,
        personalization: personalization,
        role: role,
        dayStrengthIndex: dayStrengthIndex,
        shouldTryCardio: shouldTryCardio,
        hitsPriority: hitsPriority,
        primaries: primaries,
        volumeTargets: volumeTargets,
        weeklyEffectiveSoFar: weeklyEffectiveSoFar,
        beginner: beginner,
      );
    }

    return e.copyWith(
      sets: sets,
      targetMin: minReps,
      targetMax: maxReps,
      targetRir: targetRir,
      restSeconds: restSeconds,
    );
  }

  static (int, int) _repsRange({
    required GoalStrategy goal,
    required ExperienceLevel experience,
    required AgeBracket ageBracket,
    required ExerciseRole role,
    required int minutesPerSession,
  }) {
    final safeCompound =
        ageBracket == AgeBracket.adolescent ||
        ageBracket == AgeBracket.olderAdult;

    if (ageBracket == AgeBracket.olderAdult && goal != GoalStrategy.strength) {
      return switch (role) {
        ExerciseRole.primaryCompound ||
        ExerciseRole.secondaryCompound => (10, 15),
        _ => (12, 15),
      };
    }

    return switch (goal) {
      GoalStrategy.strength => switch (experience) {
        ExperienceLevel.beginner => switch (role) {
          ExerciseRole.primaryCompound ||
          ExerciseRole.secondaryCompound => (6, 8),
          ExerciseRole.isolation => (10, 12),
          _ => (10, 15),
        },
        ExperienceLevel.intermediate => switch (role) {
          ExerciseRole.primaryCompound =>
            safeCompound ? (6, 8) : (4, 6),
          ExerciseRole.secondaryCompound =>
            ageBracket == AgeBracket.olderAdult ? (8, 12) : (6, 8),
          ExerciseRole.isolation => (8, 12),
          _ => (10, 15),
        },
        ExperienceLevel.advanced => switch (role) {
          ExerciseRole.primaryCompound =>
            safeCompound ? (6, 8) : (3, 5),
          ExerciseRole.secondaryCompound =>
            ageBracket == AgeBracket.olderAdult ? (8, 12) : (5, 8),
          ExerciseRole.isolation => (8, 10),
          _ => (10, 15),
        },
      },
      GoalStrategy.hypertrophy => switch (role) {
        ExerciseRole.primaryCompound => switch (experience) {
          ExperienceLevel.beginner => (8, 10),
          ExperienceLevel.intermediate => (6, 10),
          ExperienceLevel.advanced => (6, 8),
        },
        ExerciseRole.secondaryCompound => (8, 12),
        _ => (12, 15),
      },
      GoalStrategy.fatLoss => switch (role) {
        ExerciseRole.primaryCompound =>
          experience == ExperienceLevel.beginner ? (8, 10) : (6, 10),
        ExerciseRole.secondaryCompound => (8, 12),
        _ => (12, 15),
      },
      GoalStrategy.conditioning => switch (role) {
        ExerciseRole.primaryCompound => (8, 12),
        ExerciseRole.secondaryCompound =>
          minutesPerSession <= 30 ? (10, 12) : (10, 15),
        _ => (12, 15),
      },
      GoalStrategy.stayActive => switch (role) {
        ExerciseRole.primaryCompound => (8, 12),
        ExerciseRole.secondaryCompound => (10, 12),
        _ => (12, 15),
      },
    };
  }

  static int _restSeconds({
    required GoalStrategy goal,
    required ExperienceLevel experience,
    required AgeBracket ageBracket,
    required RecoveryCapacity recovery,
    required ExerciseRole role,
    required int minutesPerSession,
  }) {
    final beginner = experience == ExperienceLevel.beginner;
    final advanced = experience == ExperienceLevel.advanced;

    var rest = switch (goal) {
      GoalStrategy.strength => switch (role) {
        ExerciseRole.primaryCompound =>
          advanced ? 180 : (beginner ? 120 : 150),
        ExerciseRole.secondaryCompound => beginner ? 90 : 120,
        ExerciseRole.isolation => beginner ? 60 : 75,
        _ => 60,
      },
      GoalStrategy.hypertrophy => switch (role) {
        ExerciseRole.primaryCompound => beginner ? 90 : 120,
        ExerciseRole.secondaryCompound => beginner ? 75 : 90,
        ExerciseRole.isolation => 60,
        _ => minutesPerSession <= 30 ? 45 : 60,
      },
      GoalStrategy.fatLoss => switch (role) {
        ExerciseRole.primaryCompound => 90,
        ExerciseRole.secondaryCompound => 75,
        ExerciseRole.isolation => 60,
        _ => 45,
      },
      GoalStrategy.conditioning => switch (role) {
        ExerciseRole.primaryCompound => 75,
        ExerciseRole.secondaryCompound => 60,
        _ => 45,
      },
      GoalStrategy.stayActive => switch (role) {
        ExerciseRole.primaryCompound => 90,
        ExerciseRole.secondaryCompound => 75,
        ExerciseRole.isolation => 60,
        _ => 45,
      },
    };

    if ((recovery == RecoveryCapacity.compromised ||
            ageBracket == AgeBracket.olderAdult) &&
        minutesPerSession >= 45 &&
        (role == ExerciseRole.primaryCompound ||
            role == ExerciseRole.secondaryCompound)) {
      final cap = goal == GoalStrategy.strength ? 210 : 180;
      rest = (rest + 15).clamp(45, cap);
    }

    if (minutesPerSession <= 20) {
      rest = switch (role) {
        ExerciseRole.primaryCompound => goal == GoalStrategy.strength ? 90 : 75,
        ExerciseRole.secondaryCompound => 60,
        _ => 45,
      };
    } else if (minutesPerSession <= 30 &&
        (role == ExerciseRole.primaryCompound ||
            role == ExerciseRole.secondaryCompound)) {
      final floor =
          (goal == GoalStrategy.strength &&
              role == ExerciseRole.primaryCompound)
          ? 90
          : 60;
      rest = (rest - 15).clamp(floor, 180);
    }

    return rest;
  }

  static int _baseRir({
    required GoalStrategy goal,
    required ExperienceLevel experience,
    required RecoveryCapacity recovery,
    required ExerciseRole role,
    required bool highFatigueHistory,
  }) {
    if (experience == ExperienceLevel.beginner ||
        goal == GoalStrategy.stayActive) {
      return 3;
    }
    return switch (goal) {
      GoalStrategy.hypertrophy =>
        (experience == ExperienceLevel.advanced &&
                (role == ExerciseRole.isolation ||
                    role == ExerciseRole.coreOrCalves))
            ? 1
            : (experience == ExperienceLevel.intermediate &&
                      role == ExerciseRole.isolation &&
                      recovery == RecoveryCapacity.optimal &&
                      !highFatigueHistory
                  ? 1
                  : 2),
      GoalStrategy.fatLoss =>
        (experience == ExperienceLevel.advanced &&
                role == ExerciseRole.isolation &&
                recovery == RecoveryCapacity.optimal)
            ? 1
            : 2,
      GoalStrategy.strength => 2,
      GoalStrategy.conditioning =>
        (role == ExerciseRole.primaryCompound &&
                recovery != RecoveryCapacity.optimal)
            ? 3
            : 2,
      GoalStrategy.stayActive => 3,
    };
  }

  static int _targetSets({
    required TrainingProfile profile,
    required PersonalizationProfile personalization,
    required ExerciseRole role,
    required int dayStrengthIndex,
    required bool shouldTryCardio,
    required bool hitsPriority,
    required Set<MuscleGroupKey> primaries,
    required Map<MuscleGroupKey, WeeklyVolumeTarget> volumeTargets,
    required Map<MuscleGroupKey, double> weeklyEffectiveSoFar,
    required bool beginner,
  }) {
    if (beginner) {
      if (!shouldTryCardio &&
          profile.daysPerWeek <= 3 &&
          profile.minutesPerSession >= 45 &&
          dayStrengthIndex < 2 &&
          (role == ExerciseRole.primaryCompound ||
              role == ExerciseRole.secondaryCompound)) {
        return 3;
      }
      return 2;
    }

    var sets = switch (personalization.experience) {
      ExperienceLevel.intermediate => switch (role) {
        ExerciseRole.primaryCompound => profile.daysPerWeek >= 5 ? 3 : 4,
        ExerciseRole.secondaryCompound =>
          (hitsPriority && profile.daysPerWeek <= 3) ? 4 : 3,
        ExerciseRole.isolation =>
          (profile.daysPerWeek >= 5 || profile.minutesPerSession <= 45)
              ? 2
              : 3,
        _ => profile.minutesPerSession <= 45 ? 2 : 3,
      },
      ExperienceLevel.advanced => switch (role) {
        ExerciseRole.primaryCompound =>
          (hitsPriority &&
                  profile.daysPerWeek <= 4 &&
                  profile.minutesPerSession >= 75 &&
                  personalization.recoveryCapacity ==
                      RecoveryCapacity.optimal &&
                  dayStrengthIndex == 0)
              ? 5
              : (profile.daysPerWeek >= 5 ? 3 : 4),
        ExerciseRole.secondaryCompound =>
          (profile.daysPerWeek <= 4 &&
                  (personalization.goalStrategy == GoalStrategy.hypertrophy ||
                      hitsPriority))
              ? 4
              : 3,
        ExerciseRole.isolation =>
          (hitsPriority &&
                  profile.minutesPerSession >= 75 &&
                  personalization.recoveryCapacity == RecoveryCapacity.optimal)
              ? 4
              : (profile.minutesPerSession <= 45 ? 2 : 3),
        _ => profile.minutesPerSession <= 45 ? 2 : 3,
      },
      ExperienceLevel.beginner => 2,
    };

    if (profile.minutesPerSession <= 30) {
      sets = 2;
    }
    sets = (sets + personalization.setAdjustment).clamp(2, 5);
    if (personalization.ageBracket == AgeBracket.olderAdult ||
        personalization.goalStrategy == GoalStrategy.stayActive) {
      sets = sets.clamp(2, 3);
    }

    // Ajuste al presupuesto semanal de volumen efectivo (Pelland et al. 2025).
    if (primaries.isNotEmpty && sets > 2) {
      final allNearMax = primaries.every((m) {
        final target = volumeTargets[m];
        if (target == null) return false;
        return (weeklyEffectiveSoFar[m] ?? 0) >= target.maxSets - 1;
      });
      if (allNearMax) {
        sets = (sets - 1).clamp(2, 5);
      }
    }

    return sets;
  }

  /// Prescripción para el día de recuperación activa (7 días).
  static WorkoutExercise prescribeRecoveryExercise(
    WorkoutExercise e, {
    required TrainingProfile profile,
  }) {
    if (e.type == 'cardio') {
      final targetMinutes = profile.minutesPerSession >= 45 ? 10 : 5;
      return e.copyWith(
        sets: 1,
        targetMin: targetMinutes,
        targetMax: targetMinutes,
        restSeconds: 0,
      );
    }
    return e.copyWith(
      sets: 2,
      targetMin: 12,
      targetMax: 15,
      targetRir: 3,
      restSeconds: 45,
    );
  }

  /// Horas sugeridas de recuperación antes de repetir los mismos grupos musculares.
  static int recommendedDayRecoveryHours({
    required bool isRecoveryDay,
    required List<WorkoutExercise> exercises,
    required PersonalizationProfile personalization,
  }) {
    if (isRecoveryDay) return 24;
    final highFatigueCount = exercises
        .where((e) => SplitPlanner.fatigueTier(e) == FatigueTier.high)
        .length;
    final hasLowerCompound = exercises.any(
      (e) =>
          e.compound &&
          SplitPlanner.primaryMuscleKeys(e).any(_lowerMuscles.contains),
    );
    if (personalization.recoveryCapacity == RecoveryCapacity.compromised ||
        personalization.ageBracket == AgeBracket.olderAdult ||
        (highFatigueCount >= 2 &&
            (personalization.goalStrategy == GoalStrategy.strength ||
                hasLowerCompound))) {
      return 72;
    }
    return 48;
  }

  /// Nota breve en español sobre recuperación semanal entre sesiones.
  static String weeklyRecoveryNotes({
    required SplitType splitType,
    required TrainingProfile profile,
    required PersonalizationProfile personalization,
  }) {
    if (splitType == SplitType.pplRecoveryPpl) {
      return 'Incluye recuperación activa el Día 4; deja al menos 48 h entre sesiones de los mismos grupos musculares.';
    }
    if (personalization.recoveryCapacity == RecoveryCapacity.compromised ||
        personalization.ageBracket == AgeBracket.olderAdult) {
      return 'Prioriza 48–72 h de recuperación por grupo muscular, buen descanso nocturno y técnica controlada.';
    }
    if (profile.daysPerWeek <= 3) {
      return 'Deja al menos 48 h entre sesiones (ej. días alternos) para favorecer la recuperación muscular.';
    }
    return 'Alterna los días de tren superior/inferior o empuje/tirón/pierna para sostener 48–72 h de recuperación por músculo.';
  }

  /// Descripción corta de intensidad basada en RIR (~RPE).
  static String intensityDescription(
    int targetRir,
    ExperienceLevel experience,
  ) {
    final approxRpe = (10 - targetRir).clamp(6, 10);
    final label = switch (targetRir) {
      0 => 'al fallo técnico',
      1 => 'cerca del fallo',
      2 => 'esfuerzo exigente controlado',
      3 => 'esfuerzo moderado con margen técnico',
      _ => 'técnica y activación suave',
    };
    return 'RIR $targetRir (~RPE $approxRpe) · $label';
  }
}
