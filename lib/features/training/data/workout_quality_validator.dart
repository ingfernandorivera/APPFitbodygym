import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import 'exercise_catalog.dart';
import 'split_planner.dart';
import 'training_rules.dart';

/// Reporte integral de validación automática previa a ofrecer o guardar
/// una rutina (Punto 10).
class WorkoutValidationReport {
  const WorkoutValidationReport({
    required this.issues,
    required this.analysis,
    required this.checks,
  });

  final List<PlanIssue> issues;
  final WeeklySplitAnalysis analysis;
  final Map<String, bool> checks;

  bool get isValid => issues.isEmpty;
}

/// Valida automáticamente los 9 criterios de calidad de una rutina más la
/// paridad exacta entre el contenido mostrado y el guardado (`matchesSavedContent`).
class WorkoutQualityValidator {
  const WorkoutQualityValidator(this.catalog);

  final List<WorkoutExercise> catalog;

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

  WorkoutValidationReport evaluate(
    WorkoutPlan plan, {
    TrainingProfile? profile,
    int? expectedDays,
    bool allowSingleMuscle = false,
    bool checkWholePlanDistribution = true,
  }) {
    final issues = WorkoutPlanValidator(
      catalog,
    ).validate(plan, profile: profile, expectedDays: expectedDays);
    final analysis = SplitPlanner.analyze(plan);

    final effectiveCatalog = catalog.where((e) {
      if (ExerciseCatalog.isExcluded(
        id: e.id,
        catalogId: e.catalogId,
        name: e.name,
      )) {
        return false;
      }
      return profile == null || allowedExercise(e, profile);
    }).toList();

    // 1. Distribución muscular coherente
    if (checkWholePlanDistribution && !allowSingleMuscle) {
      final hasStrengthAllowed = effectiveCatalog.any(
        (e) => e.type == 'strength',
      );
      final allExercises = plan.days.expand((d) => d.exercises).toList();
      final allCardio =
          allExercises.isNotEmpty && allExercises.every((e) => e.type == 'cardio');
      final goalNorm = profile == null ? '' : normalized(profile.goal);
      final cardioOnlyGoal =
          goalNorm.contains('solo cardio') || goalNorm.contains('aerobico puro');
      if (hasStrengthAllowed && allCardio && !cardioOnlyGoal) {
        issues.add(
          const PlanIssue(
            'distribution',
            'plan',
            'Una rutina no debe componerse únicamente de cardio cuando hay ejercicios de fuerza disponibles.',
          ),
        );
      }

      if (plan.days.length >= 2) {
        final upperAllowed = effectiveCatalog.any(
          (e) => SplitPlanner.primaryMuscleKeys(
            e,
          ).intersection(_upperMuscles).isNotEmpty,
        );
        final lowerAllowed = effectiveCatalog.any(
          (e) => SplitPlanner.primaryMuscleKeys(
            e,
          ).intersection(_lowerMuscles).isNotEmpty,
        );
        if (upperAllowed &&
            lowerAllowed &&
            (analysis.upperSets == 0 || analysis.lowerSets == 0)) {
          issues.add(
            const PlanIssue(
              'distribution',
              'plan',
              'La distribución semanal debe equilibrar tren superior e inferior.',
            ),
          );
        }

        final allowedMuscleGroups = <MuscleGroupKey>{
          for (final e in effectiveCatalog)
            ...SplitPlanner.primaryMuscleKeys(e),
        };
        final trainedMuscleGroups = analysis.directSetsByMuscle.entries
            .where((e) => e.value > 0)
            .map((e) => e.key)
            .toSet();
        if (allowedMuscleGroups.length >= 2 &&
            trainedMuscleGroups.length < 2) {
          issues.add(
            const PlanIssue(
              'distribution',
              'plan',
              'La rutina debe trabajar más de un grupo muscular cuando existen alternativas disponibles.',
            ),
          );
        }
      }

      final strength = allExercises.where((e) => e.type == 'strength').toList();
      final fullWeek = plan.days.length >= 2 && strength.length >= 8;
      bool hasSlot(Iterable<WorkoutExercise> pool, Set<MovementSlot> slots) =>
          pool.any((e) => slots.contains(SplitPlanner.classifySlot(e)));
      const pushes = {MovementSlot.chestHorizontalCompound, MovementSlot.chestInclineCompound, MovementSlot.verticalPushCompound};
      const pulls = {MovementSlot.verticalPullCompound, MovementSlot.horizontalPullCompound};
      if (fullWeek && hasSlot(effectiveCatalog, pushes) && hasSlot(effectiveCatalog, pulls) &&
          hasSlot(strength, pushes) != hasSlot(strength, pulls) &&
          strength.where((e) => {...pushes, ...pulls}.contains(SplitPlanner.classifySlot(e))).length >= 4) {
        issues.add(const PlanIssue('distribution', 'plan',
            'Distribuí empujes y tirones a lo largo de la semana.'));
      }

      // 2. Recuperación
      if (plan.days.length == 7) {
        final hasLightDay =
            analysis.recoveryDayNumbers.isNotEmpty ||
            plan.days.any(
              (d) => d.exercises.fold<int>(0, (s, e) => s + e.sets) <= 10,
            );
        if (!hasLightDay) {
          issues.add(
            const PlanIssue(
              'recovery',
              'plan',
              'Un plan de 7 días debe incluir al menos un día de recuperación o carga ligera.',
            ),
          );
        }
      }
      if (plan.days.length >= 4 &&
          analysis.consecutiveHeavyOverlaps.isNotEmpty) {
        issues.add(
          PlanIssue(
            'recovery',
            'plan',
            'Solapamiento consecutivo de alta demanda: ${analysis.consecutiveHeavyOverlaps.join(', ')}.',
          ),
        );
      }
    }

    if (!allowSingleMuscle) {
      for (final day in plan.days) {
        if (day.exercises.where(SplitPlanner.isChestPress).length > 2) {
          issues.add(PlanIssue('redundancy', 'Día ${day.dayNumber}',
              'Hay demasiadas variantes de press de pecho en la misma sesión.'));
        }
      }
    }

    // 3. Sin duplicaciones innecesarias
    if (!allowSingleMuscle && analysis.duplicateFamiliesByDay.isNotEmpty) {
      for (final entry in analysis.duplicateFamiliesByDay.entries) {
        issues.add(
          PlanIssue(
            'redundancy',
            'Día ${entry.key}',
            'Evita ejercicios casi idénticos el mismo día (${entry.value.join(', ')}).',
          ),
        );
      }
    }

    bool noIssue(Set<String> codes) =>
        !issues.any((i) => codes.contains(i.code));

    final equipmentOk =
        profile == null ||
        !plan.days.expand((d) => d.exercises).any((e) {
          final canonical = catalog
              .where((c) => c.stableId == e.stableId)
              .firstOrNull;
          if (canonical == null) return false;
          final noLimits = profile.copyWith(limitations: '');
          return !allowedExercise(canonical, noLimits);
        });
    final limitationOk =
        profile == null ||
        !plan.days.expand((d) => d.exercises).any((e) {
          final canonical = catalog
              .where((c) => c.stableId == e.stableId)
              .firstOrNull;
          if (canonical == null) return false;
          final noLimits = profile.copyWith(limitations: '');
          return allowedExercise(canonical, noLimits) &&
              !allowedExercise(canonical, profile);
        });

    final checks = <String, bool>{
      'exercisesExist': noIssue({'unknown_id', 'excluded', 'metadata'}),
      'respectsLimitations': limitationOk,
      'equipmentAvailable': equipmentOk,
      'matchesRequestedDays': noIssue({'days', 'frequency'}),
      'respectsTime': noIssue({'duration'}),
      'coherentDistribution': noIssue({'distribution'}),
      'appropriateVolume': noIssue({'volume', 'sets', 'range'}),
      'considersRecovery': noIssue({'recovery', 'rest'}),
      'noUnnecessaryDuplications': noIssue({'duplicate', 'redundancy'}),
    };

    return WorkoutValidationReport(
      issues: issues,
      analysis: analysis,
      checks: checks,
    );
  }

  /// Comprueba paridad exacta entre la rutina mostrada al usuario y la guardada.
  static bool matchesSavedContent(WorkoutPlan displayed, WorkoutPlan saved) {
    if (displayed.id != saved.id ||
        displayed.version != saved.version ||
        displayed.plannedMinutes != saved.plannedMinutes ||
        displayed.block != saved.block ||
        displayed.week != saved.week ||
        displayed.days.length != saved.days.length) {
      return false;
    }
    for (var di = 0; di < displayed.days.length; di++) {
      final d1 = displayed.days[di];
      final d2 = saved.days[di];
      if (d1.dayNumber != d2.dayNumber ||
          d1.title != d2.title ||
          d1.focus != d2.focus ||
          d1.exercises.length != d2.exercises.length) {
        return false;
      }
      for (var ei = 0; ei < d1.exercises.length; ei++) {
        final e1 = d1.exercises[ei];
        final e2 = d2.exercises[ei];
        if (e1.stableId != e2.stableId ||
            e1.name != e2.name ||
            e1.sets != e2.sets ||
            e1.minReps != e2.minReps ||
            e1.maxReps != e2.maxReps ||
            e1.restSeconds != e2.restSeconds ||
            e1.targetRir != e2.targetRir) {
          return false;
        }
      }
    }
    return true;
  }
}
