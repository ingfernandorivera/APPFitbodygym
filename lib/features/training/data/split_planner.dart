import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import '../models/workout_session.dart';
import 'exercise_catalog.dart';
import 'personalization_profile.dart';
import 'prescription_engine.dart';
import 'trainer_alternatives.dart';
import 'training_rules.dart';
import 'workout_quality_validator.dart';

/// Grupos musculares normalizados para planificación semanal y balance de volumen.
enum MuscleGroupKey {
  pecho,
  espalda,
  hombros,
  biceps,
  triceps,
  cuadriceps,
  isquiotibiales,
  gluteos,
  pantorrillas,
  core,
  cardio,
}

/// Ranuras biomecánicas usadas para construir sesiones coherentes y evitar redundancias.
enum MovementSlot {
  quadCompound,
  quadIsolation,
  hingeCompound,
  gluteThrust,
  posteriorIsolation,
  calves,
  chestHorizontalCompound,
  chestInclineCompound,
  chestIsolation,
  verticalPullCompound,
  horizontalPullCompound,
  backIsolation,
  rearDeltUpperBack,
  verticalPushCompound,
  lateralDelt,
  anteriorDelt,
  biceps,
  triceps,
  core,
  cardio,
}

/// Nivel de demanda neuromuscular y fatiga sistémica del ejercicio.
enum FatigueTier { high, moderate, low }

/// Estructuras semanales basadas en evidencia (NSCA, ACSM, Schoenfeld, Pelland 2025).
enum SplitType {
  fullBody1,
  fullBodyAB,
  fullBodyABC,
  pushLegsPull,
  upperLower,
  pplUpperLower,
  pplX2,
  pplRecoveryPpl,
}

extension SplitTypeLabel on SplitType {
  String get displayName => switch (this) {
    SplitType.fullBody1 => 'Cuerpo completo (1 día)',
    SplitType.fullBodyAB => 'Cuerpo completo A/B (2 días)',
    SplitType.fullBodyABC => 'Cuerpo completo A/B/C (3 días)',
    SplitType.pushLegsPull => 'Empuje / Pierna / Tirón (3 días)',
    SplitType.upperLower => 'Torso / Pierna (4 días)',
    SplitType.pplUpperLower => 'Empuje / Tirón / Pierna / Torso / Pierna (5 días)',
    SplitType.pplX2 => 'Empuje / Tirón / Pierna ×2 (6 días)',
    SplitType.pplRecoveryPpl =>
      'Empuje / Tirón / Pierna + Recuperación activa (7 días)',
  };
}

class _SlotSpec {
  const _SlotSpec(
    this.accepted, {
    this.preferred,
    this.targetMuscles = const {},
    this.isCoreRegion = true,
    this.isCompoundSlot = false,
    this.preferSquatPattern = false,
  });

  final Set<MovementSlot> accepted;
  final MovementSlot? preferred;
  final Set<MuscleGroupKey> targetMuscles;
  final bool isCoreRegion;
  final bool isCompoundSlot;
  final bool preferSquatPattern;

  bool matches(MovementSlot slot) => accepted.contains(slot);
}

class _DayBlueprint {
  const _DayBlueprint({
    required this.title,
    required this.focus,
    required this.regionMuscles,
    required this.slots,
    this.isRecoveryDay = false,
    this.extraPrioritySlots = const {},
  });

  final String title;
  final String focus;
  final Set<MuscleGroupKey> regionMuscles;
  final List<_SlotSpec> slots;
  final bool isRecoveryDay;
  final Map<MuscleGroupKey, List<_SlotSpec>> extraPrioritySlots;
}

/// Diagnóstico semanal generado por [SplitPlanner.analyze] para verificar
/// equilibrio muscular, volumen fraccional, recuperación y redundancias.
class WeeklySplitAnalysis {
  const WeeklySplitAnalysis({
    required this.directSetsByMuscle,
    required this.effectiveSetsByMuscle,
    required this.frequencyByMuscle,
    required this.upperSets,
    required this.lowerSets,
    required this.duplicateFamiliesByDay,
    required this.consecutiveHeavyOverlaps,
    required this.recoveryDayNumbers,
  });

  final Map<MuscleGroupKey, int> directSetsByMuscle;
  final Map<MuscleGroupKey, double> effectiveSetsByMuscle;
  final Map<MuscleGroupKey, int> frequencyByMuscle;
  final int upperSets;
  final int lowerSets;
  final Map<int, List<String>> duplicateFamiliesByDay;
  final List<String> consecutiveHeavyOverlaps;
  final List<int> recoveryDayNumbers;

  String summary() {
    final muscles = directSetsByMuscle.entries
        .map((e) {
          final eff = effectiveSetsByMuscle[e.key] ?? 0;
          final freq = frequencyByMuscle[e.key] ?? 0;
          return '${e.key.name}: ${e.value} dir / ${eff.toStringAsFixed(1)} ef ($freq×/sem)';
        })
        .join(', ');
    return 'Tren sup: $upperSets series · Tren inf: $lowerSets series | $muscles';
  }
}

/// Motor determinista de distribución muscular inteligente (Punto 3).
class SplitPlanner {
  SplitPlanner({List<WorkoutExercise>? catalog, DateTime Function()? clock})
    : catalog = catalog ?? ExerciseCatalog.exercises,
      clock = clock ?? DateTime.now;

  final List<WorkoutExercise> catalog;
  final DateTime Function() clock;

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

  static const _highFatigueIds = {
    'squat_barbell',
    'front_squat_barbell',
    'sumo_squat_barbell',
    'smith_machine_squat',
    'deadlift_conventional',
    'deadlift_sumo',
    'romanian_deadlift_barbell',
    'rack_pull',
    'barbell_row',
    'barbell_split_squat',
    'military_press',
    'bench_press_barbell',
    'incline_barbell_press',
  };

  static const _gentleCardioIds = {
    'treadmill_walk',
    'elliptical_trainer',
    'spinning_bike',
    'march_in_place',
  };

  static const _redundancyFamilies = <String, String>{
    // Pecho
    'bench_press_barbell': 'flat_chest_press',
    'dumbbell_press': 'flat_chest_press',
    'standing_cable_chest_press': 'flat_chest_press',
    'decline_dumbbell_press': 'flat_chest_press',
    'wall_pushup': 'flat_chest_press',
    'diamond_push_ups': 'flat_chest_press',
    'close_grip_bench_press': 'flat_chest_press',
    'parallel_dips': 'chest_dips',
    'incline_barbell_press': 'incline_chest_press',
    'incline_dumbbell_press': 'incline_chest_press',
    'incline_chest_machine': 'incline_chest_press',
    'close_grip_incline_bench_press': 'incline_chest_press',
    'elevated_push_ups': 'incline_chest_press',
    'dumbbell_flyes': 'chest_fly',
    'incline_dumbbell_flyes': 'chest_fly',
    'pec_deck': 'chest_fly',
    'cable_crossover_high_to_low': 'chest_fly',
    'cable_crossover_mid': 'chest_fly',
    'cable_crossover_low_to_high': 'chest_fly',
    // Espalda
    'lat_pulldown': 'lat_pulldown',
    'lat_pulldown_close_neutral': 'lat_pulldown',
    'lat_pulldown_underhand': 'lat_pulldown',
    'assisted_pull_up_overhand': 'pull_up',
    'assisted_pull_up_underhand': 'pull_up',
    'assisted_pull_up_neutral': 'pull_up',
    'pull_ups': 'pull_up',
    'seated_row': 'cable_row',
    'cable_row_unilateral': 'cable_row',
    'low_pulley_row': 'cable_row',
    'barbell_row': 'free_row',
    'dumbbell_row': 'free_row',
    'incline_bench_dumbbell_row': 'free_row',
    'inverted_row_smith': 'free_row',
    'cable_straight_arm_pullover': 'lat_pullover',
    'dumbbell_pullover': 'lat_pullover',
    'face_pull': 'rear_delt',
    'reverse_pec_deck': 'rear_delt',
    'dumbbell_shrugs': 'shrugs',
    'cable_shrugs': 'shrugs',
    // Hombros
    'military_press': 'overhead_press',
    'military_press_smith': 'overhead_press',
    'dumbbell_shoulder_press': 'overhead_press',
    'lateral_raise': 'lateral_raise',
    'cable_lateral_raise': 'lateral_raise',
    'cable_front_raise': 'front_raise',
    // Bíceps y tríceps
    'preacher_curl_machine': 'bicep_preacher',
    'preacher_curl_unilateral_machine': 'bicep_preacher',
    'bicep_curl_short_bar': 'bicep_supinated',
    'bicep_curl_barbell': 'bicep_supinated',
    'dumbbell_curl': 'bicep_supinated',
    'low_pulley_bicep_curl': 'bicep_supinated',
    'hammer_curl_dumbbell': 'bicep_hammer',
    'cable_hammer_curl': 'bicep_hammer',
    'rope_tricep_pushdown': 'tricep_pushdown',
    'bar_tricep_pushdown': 'tricep_pushdown',
    'tricep_extension_machine': 'tricep_machine',
    'unilateral_tricep_extension_machine': 'tricep_machine',
    'overhead_cable_tricep_extension': 'tricep_overhead',
    'tricep_extension_dumbbell': 'tricep_overhead',
    'assisted_dip': 'tricep_dip',
    // Piernas, glúteos y pantorrillas
    'leg_press': 'leg_press',
    'leg_press_high_feet': 'leg_press',
    'leg_press_wide_stance': 'leg_press',
    'leg_press_low_feet': 'leg_press',
    'belt_squat': 'belt_squat',
    'belt_squat_sumo': 'belt_squat',
    'squat_barbell': 'bilateral_squat',
    'front_squat_barbell': 'bilateral_squat',
    'sumo_squat_barbell': 'bilateral_squat',
    'smith_machine_squat': 'bilateral_squat',
    'goblet_squat': 'bilateral_squat',
    'bulgarian_split_squat_smith': 'unilateral_lunge',
    'dumbbell_lunge': 'unilateral_lunge',
    'barbell_split_squat': 'unilateral_lunge',
    'leg_extension_bilateral': 'leg_extension',
    'leg_extension_unilateral': 'leg_extension',
    'deadlift_conventional': 'heavy_hinge',
    'deadlift_sumo': 'heavy_hinge',
    'romanian_deadlift_barbell': 'heavy_hinge',
    'dumbbell_rdl': 'heavy_hinge',
    'rack_pull': 'heavy_hinge',
    'hip_thrust_smith': 'hip_thrust',
    'glute_bridge_smith': 'hip_thrust',
    'glute_bridge': 'hip_thrust',
    'glute_extension_machine': 'glute_extension',
    'cable_glute_kickback': 'glute_extension',
    'hyperextension_45': 'hyperextension',
    'hyperextension_hip_extension': 'hyperextension',
    'seated_hip_abduction_machine': 'hip_abduction',
    'cable_hip_abduction': 'hip_abduction',
    'cable_hip_adduction': 'hip_adduction',
    'leg_curl': 'leg_curl',
    'cable_pull_through': 'pull_through',
    'leg_press_calf_raise': 'calf_raise',
    'standing_calf_raise_smith': 'calf_raise',
    'belt_squat_calf_raise': 'calf_raise',
    'calf_raise': 'calf_raise',
    // Core y cardio
    'machine_crunch': 'crunch',
    'kneeling_cable_crunch': 'crunch',
    'pallof_press': 'anti_rotation',
    'plank_hold': 'core_stability',
    'bird_dog': 'core_stability',
    'dead_bug': 'core_stability',
    'superman_extension': 'core_stability',
    'treadmill_walk': 'cardio_treadmill',
    'treadmill_run': 'cardio_treadmill',
  };

  /// Clasifica un ejercicio en su ranura biomecánica exacta.
  static MovementSlot classifySlot(WorkoutExercise e) {
    if (e.type == 'cardio') return MovementSlot.cardio;
    if (e.id == 'assisted_dip') return MovementSlot.triceps;
    return switch (e.movementPattern) {
      'belt_squat' || 'squat' || 'lunge' => MovementSlot.quadCompound,
      'knee_extension' => MovementSlot.quadIsolation,
      'hinge' =>
        e.compound
            ? MovementSlot.hingeCompound
            : MovementSlot.posteriorIsolation,
      'hip_thrust' => MovementSlot.gluteThrust,
      'knee_flexion' ||
      'hip_extension' ||
      'hip_abduction' ||
      'hip_adduction' => MovementSlot.posteriorIsolation,
      'plantar_flexion' => MovementSlot.calves,
      'horizontal_push' =>
        e.compound
            ? MovementSlot.chestHorizontalCompound
            : MovementSlot.chestIsolation,
      'incline_push' =>
        e.compound
            ? MovementSlot.chestInclineCompound
            : MovementSlot.chestIsolation,
      'vertical_push' =>
        e.compound
            ? MovementSlot.verticalPushCompound
            : MovementSlot.anteriorDelt,
      'shoulder_abduction' => MovementSlot.lateralDelt,
      'vertical_pull' =>
        e.compound
            ? MovementSlot.verticalPullCompound
            : MovementSlot.backIsolation,
      'hinge_pull' => MovementSlot.horizontalPullCompound,
      'horizontal_pull' =>
        e.compound
            ? MovementSlot.horizontalPullCompound
            : MovementSlot.rearDeltUpperBack,
      'shrug' => MovementSlot.rearDeltUpperBack,
      'elbow_flexion' => MovementSlot.biceps,
      'elbow_extension' => MovementSlot.triceps,
      _ => MovementSlot.core,
    };
  }

  /// Familia biomecánica usada para impedir ejercicios casi idénticos el mismo día.
  static String redundancyFamily(WorkoutExercise e) =>
      _redundancyFamilies[e.id] ?? _redundancyFamilies[e.stableId] ?? e.id;

  static const partialUpperName = 'Rutina parcial de tren superior';
  static const partialUpperRecovery =
      'Respetá la recuperación entre sesiones de los mismos músculos. Revisá con el entrenador cómo incorporar el tren inferior.';

  static bool isChestPress(WorkoutExercise e) =>
      const {MovementSlot.chestHorizontalCompound, MovementSlot.chestInclineCompound}.contains(classifySlot(e));

  static String? coverageNotice(WorkoutPlan plan, TrainingProfile profile) {
    final trained = plan.days.expand((d) => d.exercises).expand(primaryMuscleKeys).toSet();
    final missing = <String>{
      for (final label in profile.priorityMuscles)
        if (parsePriorityMuscles([label]).isNotEmpty &&
            !parsePriorityMuscles([label]).any(trained.contains)) label.toLowerCase(),
    };
    if (!trained.any(_lowerMuscles.contains) && trained.any(_upperMuscles.contains)) {
      missing.add('piernas');
    }
    if (!trained.any(_upperMuscles.contains) && trained.any(_lowerMuscles.contains)) {
      missing.add('tren superior');
    }
    if (normalized(profile.limitations).contains('rodilla sensible') &&
        trained.any(_lowerMuscles.contains) &&
        !trained.contains(MuscleGroupKey.cuadriceps) &&
        !trained.contains(MuscleGroupKey.isquiotibiales)) {
      missing.remove('piernas');
      missing.add('cuádriceps e isquiotibiales');
    }
    if (missing.isEmpty) return null;
    return 'Cobertura parcial. Consultá con tu entrenador cómo incorporar ${missing.join(' y ')}.';
  }

  /// Nivel de demanda neuromuscular y fatiga sistémica.
  static FatigueTier fatigueTier(WorkoutExercise e) {
    if (e.type == 'cardio') return FatigueTier.low;
    if (_highFatigueIds.contains(e.id) ||
        _highFatigueIds.contains(e.stableId)) {
      return FatigueTier.high;
    }
    return e.compound ? FatigueTier.moderate : FatigueTier.low;
  }

  /// Músculos primarios normalizados del ejercicio.
  static Set<MuscleGroupKey> primaryMuscleKeys(WorkoutExercise e) {
    final keys = _parseMuscleNames(e.primaryMuscles);
    if (keys.isNotEmpty) return keys;
    return _fallbackMusclesForSlot(classifySlot(e));
  }

  /// Músculos secundarios (conteo fraccional 0.5) normalizados del ejercicio.
  static Set<MuscleGroupKey> secondaryMuscleKeys(WorkoutExercise e) {
    final primary = primaryMuscleKeys(e);
    return _parseMuscleNames(e.secondaryMuscles)..removeAll(primary);
  }

  /// Convierte etiquetas textuales de prioridad del perfil en claves musculares.
  static Set<MuscleGroupKey> parsePriorityMuscles(
    List<String> priorityMuscles,
  ) {
    final result = <MuscleGroupKey>{};
    for (final raw in priorityMuscles) {
      final value = normalized(raw);
      if (value.contains('pecho') || value.contains('pectoral')) {
        result.add(MuscleGroupKey.pecho);
      }
      if (value.contains('espalda') ||
          value.contains('dorsal') ||
          value.contains('trapecio')) {
        result.add(MuscleGroupKey.espalda);
      }
      if (value.contains('hombro') || value.contains('deltoide')) {
        result.add(MuscleGroupKey.hombros);
      }
      if (value.contains('brazo')) {
        result.addAll([MuscleGroupKey.biceps, MuscleGroupKey.triceps]);
      }
      if (value.contains('bicep')) result.add(MuscleGroupKey.biceps);
      if (value.contains('tricep')) result.add(MuscleGroupKey.triceps);
      if (value.contains('pierna')) {
        result.addAll([
          MuscleGroupKey.cuadriceps,
          MuscleGroupKey.isquiotibiales,
          MuscleGroupKey.gluteos,
        ]);
      }
      if (value.contains('cuadricep')) result.add(MuscleGroupKey.cuadriceps);
      if (value.contains('isquio') || value.contains('femoral')) {
        result.add(MuscleGroupKey.isquiotibiales);
      }
      if (value.contains('gluteo')) result.add(MuscleGroupKey.gluteos);
      if (value.contains('pantorrilla') || value.contains('gemelo')) {
        result.add(MuscleGroupKey.pantorrillas);
      }
      if (value.contains('abdomen') || value.contains('core')) {
        result.add(MuscleGroupKey.core);
      }
    }
    return result;
  }

  static Set<MuscleGroupKey> _parseMuscleNames(List<String> names) {
    final result = <MuscleGroupKey>{};
    for (final raw in names) {
      final value = normalized(raw);
      if (value.contains('cardio')) result.add(MuscleGroupKey.cardio);
      if (value.contains('pecho') || value.contains('pectoral')) {
        result.add(MuscleGroupKey.pecho);
      }
      if (value.contains('espalda') ||
          value.contains('dorsal') ||
          value.contains('trapecio') ||
          value.contains('escapul')) {
        result.add(MuscleGroupKey.espalda);
      }
      if (value.contains('hombro') || value.contains('deltoide')) {
        result.add(MuscleGroupKey.hombros);
      }
      if (value.contains('bicep')) result.add(MuscleGroupKey.biceps);
      if (value.contains('tricep')) result.add(MuscleGroupKey.triceps);
      if (value.contains('cuadricep')) result.add(MuscleGroupKey.cuadriceps);
      if (value.contains('isquio') || value.contains('femoral')) {
        result.add(MuscleGroupKey.isquiotibiales);
      }
      if (value.contains('gluteo') || value.contains('aductor')) {
        result.add(MuscleGroupKey.gluteos);
      }
      if (value.contains('pantorrilla') || value.contains('gemelo')) {
        result.add(MuscleGroupKey.pantorrillas);
      }
      if (value.contains('abdomen') ||
          value.contains('core') ||
          value.contains('oblicuo') ||
          value.contains('lumbar')) {
        result.add(MuscleGroupKey.core);
      }
      if (value.contains('pierna') &&
          !value.contains('cuadricep') &&
          !value.contains('isquio') &&
          !value.contains('gluteo') &&
          !value.contains('pantorrilla')) {
        result.addAll([
          MuscleGroupKey.cuadriceps,
          MuscleGroupKey.isquiotibiales,
        ]);
      }
    }
    return result;
  }

  static Set<MuscleGroupKey> _fallbackMusclesForSlot(MovementSlot slot) =>
      switch (slot) {
        MovementSlot.quadCompound ||
        MovementSlot.quadIsolation => {MuscleGroupKey.cuadriceps},
        MovementSlot.hingeCompound ||
        MovementSlot.posteriorIsolation => {
          MuscleGroupKey.isquiotibiales,
          MuscleGroupKey.gluteos,
        },
        MovementSlot.gluteThrust => {MuscleGroupKey.gluteos},
        MovementSlot.calves => {MuscleGroupKey.pantorrillas},
        MovementSlot.chestHorizontalCompound ||
        MovementSlot.chestInclineCompound ||
        MovementSlot.chestIsolation => {MuscleGroupKey.pecho},
        MovementSlot.verticalPullCompound ||
        MovementSlot.horizontalPullCompound ||
        MovementSlot.backIsolation => {MuscleGroupKey.espalda},
        MovementSlot.rearDeltUpperBack ||
        MovementSlot.verticalPushCompound ||
        MovementSlot.lateralDelt ||
        MovementSlot.anteriorDelt => {MuscleGroupKey.hombros},
        MovementSlot.biceps => {MuscleGroupKey.biceps},
        MovementSlot.triceps => {MuscleGroupKey.triceps},
        MovementSlot.core => {MuscleGroupKey.core},
        MovementSlot.cardio => {MuscleGroupKey.cardio},
      };

  /// Selecciona la distribución semanal óptima según días, nivel, tiempo y objetivo.
  static SplitType selectSplitType(TrainingProfile profile) {
    final beginner = normalized(profile.experience).contains('princip');
    final goal = normalized(profile.goal);
    final hypertrophyOrStrength =
        goal.contains('masa') ||
        goal.contains('hipertrof') ||
        goal.contains('muscul') ||
        goal.contains('fuerza');
    return switch (profile.daysPerWeek) {
      1 => SplitType.fullBody1,
      2 => SplitType.fullBodyAB,
      3 =>
        (!beginner && profile.minutesPerSession >= 60 && hypertrophyOrStrength)
            ? SplitType.pushLegsPull
            : SplitType.fullBodyABC,
      4 => SplitType.upperLower,
      5 => SplitType.pplUpperLower,
      6 => SplitType.pplX2,
      _ => SplitType.pplRecoveryPpl,
    };
  }

  /// Analiza un plan semanal completo para auditoría y pruebas automatizadas.
  static WeeklySplitAnalysis analyze(WorkoutPlan plan) {
    final direct = <MuscleGroupKey, int>{};
    final effective = <MuscleGroupKey, double>{};
    final frequency = <MuscleGroupKey, int>{};
    final duplicatesByDay = <int, List<String>>{};
    final heavyOverlaps = <String>[];
    final recoveryDays = <int>[];
    var upperSets = 0;
    var lowerSets = 0;

    Map<MuscleGroupKey, int>? previousDayDirect;
    Set<MuscleGroupKey>? previousDayHeavy;
    int? previousDayNumber;

    for (final day in plan.days) {
      final titleNorm = normalized(day.title);
      if (titleNorm.contains('recuperacion')) {
        recoveryDays.add(day.dayNumber);
      }

      final seenFamilies = <String>{};
      final duplicateFamilies = <String>[];
      final dayDirect = <MuscleGroupKey, int>{};
      final dayOverlapSets = <MuscleGroupKey, int>{};
      final dayHeavy = <MuscleGroupKey>{};

      for (final e in day.exercises) {
        final family = redundancyFamily(e);
        if (!seenFamilies.add(family)) {
          duplicateFamilies.add(family);
        }
        if (e.type == 'cardio') continue;

        final primaries = primaryMuscleKeys(e);
        final secondaries = secondaryMuscleKeys(e);
        final tier = fatigueTier(e);
        final slot = classifySlot(e);

        for (final m in primaries) {
          direct[m] = (direct[m] ?? 0) + e.sets;
          dayDirect[m] = (dayDirect[m] ?? 0) + e.sets;
          if (!(m == MuscleGroupKey.hombros &&
              slot == MovementSlot.rearDeltUpperBack)) {
            dayOverlapSets[m] = (dayOverlapSets[m] ?? 0) + e.sets;
          }
          effective[m] = (effective[m] ?? 0) + e.sets;
          if (tier == FatigueTier.high) dayHeavy.add(m);
        }
        for (final m in secondaries) {
          effective[m] = (effective[m] ?? 0) + e.sets * 0.5;
        }
        if (primaries.any(_upperMuscles.contains)) upperSets += e.sets;
        if (primaries.any(_lowerMuscles.contains)) lowerSets += e.sets;
      }

      for (final m in dayDirect.keys) {
        frequency[m] = (frequency[m] ?? 0) + 1;
      }

      if (duplicateFamilies.isNotEmpty) {
        duplicatesByDay[day.dayNumber] = duplicateFamilies;
      }

      if (previousDayDirect != null &&
          previousDayHeavy != null &&
          previousDayNumber != null &&
          day.dayNumber == previousDayNumber + 1) {
        for (final m in dayOverlapSets.keys) {
          if (m == MuscleGroupKey.core || m == MuscleGroupKey.pantorrillas) {
            continue;
          }
          final prevSets = previousDayDirect[m] ?? 0;
          final currSets = dayOverlapSets[m] ?? 0;
          final bothHigh = previousDayHeavy.contains(m) && dayHeavy.contains(m);
          final bothHeavyVolume = prevSets >= 3 && currSets >= 3;
          if (bothHigh || bothHeavyVolume) {
            heavyOverlaps.add('Día $previousDayNumber → Día ${day.dayNumber}: ${m.name}');
          }
        }
      }

      previousDayDirect = dayOverlapSets;
      previousDayHeavy = dayHeavy;
      previousDayNumber = day.dayNumber;
    }

    return WeeklySplitAnalysis(
      directSetsByMuscle: direct,
      effectiveSetsByMuscle: effective,
      frequencyByMuscle: frequency,
      upperSets: upperSets,
      lowerSets: lowerSets,
      duplicateFamiliesByDay: duplicatesByDay,
      consecutiveHeavyOverlaps: heavyOverlaps,
      recoveryDayNumbers: recoveryDays,
    );
  }

  /// Devuelve el perfil de personalización calculado a partir de la evaluación
  /// e historial (Punto 4).
  static PersonalizationProfile personalize(
    TrainingProfile profile, {
    List<WorkoutSession> history = const [],
    DateTime? now,
  }) => PersonalizationProfile.fromProfile(profile, history: history, now: now);

  /// Devuelve los rangos objetivo de volumen semanal efectivo (Punto 5).
  static Map<MuscleGroupKey, WeeklyVolumeTarget> weeklyVolumeTargets(
    TrainingProfile profile, {
    List<WorkoutSession> history = const [],
    DateTime? now,
  }) {
    final personalization = PersonalizationProfile.fromProfile(
      profile,
      history: history,
      now: now,
    );
    final priorities = parsePriorityMuscles(profile.priorityMuscles);
    return PrescriptionEngine.weeklyVolumeTargets(personalization, priorities);
  }

  /// Genera el plan semanal completo respetando todas las reglas de Punto 1–5.
  static String muscleLabel(MuscleGroupKey muscle) => switch (muscle) {
    MuscleGroupKey.biceps => 'Bíceps',
    MuscleGroupKey.triceps => 'Tríceps',
    MuscleGroupKey.cuadriceps => 'Cuádriceps',
    MuscleGroupKey.gluteos => 'Glúteos',
    MuscleGroupKey.core => 'Abdomen',
    _ => '${muscle.name[0].toUpperCase()}${muscle.name.substring(1)}',
  };

  WorkoutPlan generate(
    TrainingProfile profile, {
    bool twoGroupsPerDay = false,
    bool alternateUpperLower = false,
    bool startsWithUpper = true,
    List<WorkoutSession> history = const [],
    Map<String, Set<String>> trainerAlternatives = const {},
  }) {
    if (profile.daysPerWeek < 1 ||
        profile.daysPerWeek > 7 ||
        profile.minutesPerSession < 15) {
      throw ArgumentError('Disponibilidad inválida.');
    }

    final now = clock();
    final personalization = PersonalizationProfile.fromProfile(
      profile,
      history: history,
      now: now,
    );
    final beginner =
        personalization.experience == ExperienceLevel.beginner;
    final noCardio = personalization.preferences.noCardio;

    final pool = catalog
        .where((e) => allowedExercise(e, profile))
        .where((e) => !(noCardio && e.type == 'cardio'))
        .toList();
    if (pool.length < 2) {
      throw StateError(
        'No hay suficientes ejercicios compatibles. Revisa el equipo y las limitaciones con tu entrenador.',
      );
    }

    final splitType = selectSplitType(profile);
    final usual = _blueprintsFor(splitType);
    final available = pool.expand(primaryMuscleKeys).toSet();
    final parts = limitationParts(profile.limitations);
    final confirmedIds = {
      for (final zone in parts)
        for (final item in optionsByZone[zone]?.entries ?? const <MapEntry<String, String>>[])
          if (parts.contains(item.value)) item.key,
    };
    final neck = parts.contains('cuello');
    final limitedLower = pool.where((e) => kneeOptions.containsKey(e.id)).toList();
    final mixed = normalized(profile.limitations).contains('rodilla sensible') &&
        limitedLower.isNotEmpty && available.contains(MuscleGroupKey.pecho) &&
        available.contains(MuscleGroupKey.espalda);
    final upperOnly = available.contains(MuscleGroupKey.pecho) &&
        available.contains(MuscleGroupKey.espalda) && !available.any(_lowerMuscles.contains);
    // No rellenar un día de piernas con ejercicios arbitrarios de torso.
    final structured = alternateUpperLower || twoGroupsPerDay;
    final compatibleStrength = structured
        ? pool.where((e) => e.type == 'strength' &&
            !personalization.history.hasRecentDiscomfort(e)).toList()
        : const <WorkoutExercise>[];
    List<WorkoutExercise> forRegion(Set<MuscleGroupKey> region) =>
        compatibleStrength.where((e) => primaryMuscleKeys(e).isNotEmpty &&
            primaryMuscleKeys(e).every(region.contains)).toList();
    final upperExercises = forRegion(_upperMuscles);
    final lowerExercises = forRegion(_lowerMuscles);
    if (alternateUpperLower) {
      if (profile.daysPerWeek < 2) {
        throw StateError('La división de tren superior e inferior necesita al menos dos días disponibles en tu evaluación.');
      }
      if (upperExercises.isEmpty || lowerExercises.isEmpty) {
        final region = lowerExercises.isEmpty ? 'inferior' : 'superior';
        throw StateError('Con tu equipo y tus limitaciones actuales no hay ejercicios compatibles para un día de tren $region. Revisá esa zona con tu entrenador.');
      }
    }
    final templates = _blueprintsFor(SplitType.upperLower);
    final blueprints = alternateUpperLower
        ? List.generate(profile.daysPerWeek, (i) => templates[(i + (startsWithUpper ? 0 : 1)) % templates.length])
        : (upperOnly || mixed) && usual.length > 1
        ? _upperOnlyDays(usual)
        : usual;
    final priorities = parsePriorityMuscles(profile.priorityMuscles);
    final volumeTargets = PrescriptionEngine.weeklyVolumeTargets(
      personalization,
      priorities,
    );
    final maxDirectSetsPerMuscle = personalization.maxDirectSetsPerMusclePerDay;
    final maxExercisesPerDay = personalization.maxExercisesPerDay;
    final maxSetsPerDay = beginner ? 12 : 99;
    final estimator = const WorkoutDurationEstimator();
    final isGym = normalized(profile.trainingLocation).contains('gimnasio');

    final preferredSafeReplacementIds = <String>{};
    if (personalization.history.recentDiscomfortExerciseIds.isNotEmpty ||
        personalization.history.recentDiscomfortExerciseNames.isNotEmpty) {
      for (final item in pool) {
        if (personalization.history.hasRecentDiscomfort(item)) {
          final alts = TrainerAlternativesService.authorizedAlternativesFor(
            item,
            profile: profile,
            catalog: pool,
            trainerApprovedByExercise: trainerAlternatives,
          );
          for (final alt in alts) {
            preferredSafeReplacementIds.add(alt.id);
            preferredSafeReplacementIds.add(alt.stableId);
          }
        }
      }
      // Si el ejercicio con molestia fue filtrado fuera del pool, revisar catálogo completo.
      for (final item in catalog) {
        if (personalization.history.hasRecentDiscomfort(item)) {
          final alts = TrainerAlternativesService.authorizedAlternativesFor(
            item,
            profile: profile,
            catalog: pool,
            trainerApprovedByExercise: trainerAlternatives,
          );
          for (final alt in alts) {
            preferredSafeReplacementIds.add(alt.id);
            preferredSafeReplacementIds.add(alt.stableId);
          }
        }
      }
    }

    final weeklyExerciseCount = <String, int>{};
    final weeklyFamilyCount = <String, int>{};
    final weeklyEffectiveSets = <MuscleGroupKey, double>{};
    final days = <WorkoutDay>[];

    for (var dayIndex = 0; dayIndex < blueprints.length; dayIndex++) {
      final bp = blueprints[dayIndex];
      final isUpperDay = dayIndex.isEven == startsWithUpper;
      final regionExercises = isUpperDay ? upperExercises : lowerExercises;
      var dayPool = alternateUpperLower ? regionExercises : pool;
      final groups = <MuscleGroupKey>[];
      if (twoGroupsPerDay) {
        // Elegir grupos con ejercicios propios, reservando espacio para ambos.
        Set<MuscleGroupKey> distinctGroups(List<WorkoutExercise> exercises) => {
          for (final e in exercises)
            if (primaryMuscleKeys(e).length == 1) primaryMuscleKeys(e).single,
        };
        final regionalGroups = distinctGroups(regionExercises);
        final candidates = alternateUpperLower || regionalGroups.length >= 2
            ? regionalGroups : distinctGroups(compatibleStrength);
        final ranked = candidates.toList()..sort((a, b) {
          final aVolume = weeklyEffectiveSets[a] ?? 0;
          final bVolume = weeklyEffectiveSets[b] ?? 0;
          final volume = aVolume.compareTo(bVolume);
          if (volume != 0) return volume;
          final priority = (priorities.contains(b) ? 1 : 0) - (priorities.contains(a) ? 1 : 0);
          return priority == 0 ? a.index.compareTo(b.index) : priority;
        });
        if (ranked.length < 2) {
          throw StateError('Para el día ${dayIndex + 1} no encontré dos grupos musculares con ejercicios compatibles. Revisá el equipo y las limitaciones de esa sesión con tu entrenador.');
        }
        // Si ese tren solo tiene un grupo, combinarlo cuando se pidió dos
        // músculos por día sin exigir una división estricta de los trenes.
        if (regionalGroups.length == 1) groups.add(regionalGroups.single);
        groups.addAll(ranked.where((m) => !groups.contains(m)).take(2 - groups.length).toList());
        dayPool = (alternateUpperLower ? regionExercises : compatibleStrength)
            .where((e) => primaryMuscleKeys(e).isNotEmpty &&
                primaryMuscleKeys(e).every(groups.contains)).toList();
      }
      final previousIds = days.isEmpty
          ? const <String>{}
          : days.last.exercises.map((e) => e.stableId).toSet();
      final previousDayOverlapSets = <MuscleGroupKey, int>{};
      final previousDayHeavyMuscles = <MuscleGroupKey>{};
      if (days.isNotEmpty) {
        for (final prev in days.last.exercises) {
          if (prev.type == 'cardio') continue;
          final prevSlot = classifySlot(prev);
          final prevTier = fatigueTier(prev);
          for (final m in primaryMuscleKeys(prev)) {
            if (m == MuscleGroupKey.core || m == MuscleGroupKey.pantorrillas) {
              continue;
            }
            if (m == MuscleGroupKey.hombros &&
                prevSlot == MovementSlot.rearDeltUpperBack) {
              continue;
            }
            previousDayOverlapSets[m] =
                (previousDayOverlapSets[m] ?? 0) + prev.sets;
            if (prevTier == FatigueTier.high) {
              previousDayHeavyMuscles.add(m);
            }
          }
        }
      }

      // La penalización del puntaje no basta si hay pocos ejercicios disponibles.
      // Comprobar también las series acumuladas en la sesión que se está armando.
      bool permitsRecovery(Iterable<WorkoutExercise> selected, WorkoutExercise candidate) {
        if (blueprints.length < 4 || days.isEmpty || candidate.type == 'cardio') return true;
        for (final m in primaryMuscleKeys(candidate)) {
          if (m == MuscleGroupKey.core || m == MuscleGroupKey.pantorrillas ||
              (m == MuscleGroupKey.hombros && classifySlot(candidate) == MovementSlot.rearDeltUpperBack)) {
            continue;
          }
          if (previousDayHeavyMuscles.contains(m) && fatigueTier(candidate) == FatigueTier.high) {
            return false;
          }
          if ((previousDayOverlapSets[m] ?? 0) < 3) continue;
          var total = candidate.sets;
          for (final e in selected) {
            if (e.type == 'cardio' ||
                (m == MuscleGroupKey.hombros && classifySlot(e) == MovementSlot.rearDeltUpperBack)) {
              continue;
            }
            if (primaryMuscleKeys(e).contains(m)) total += e.sets;
          }
          if (total >= 3) return false;
        }
        return true;
      }

      if (bp.isRecoveryDay && !structured) {
        final recoveryDay = _buildRecoveryDay(
          dayNumber: dayIndex + 1,
          blueprint: bp,
          pool: pool,
          profile: profile,
          personalization: personalization,
          noCardio: noCardio,
          previousIds: previousIds,
          permitsRecovery: permitsRecovery,
          estimator: estimator,
          isGym: isGym,
        );
        days.add(recoveryDay);
        for (final e in recoveryDay.exercises) {
          weeklyExerciseCount[e.stableId] =
              (weeklyExerciseCount[e.stableId] ?? 0) + 1;
          final fam = redundancyFamily(e);
          weeklyFamilyCount[fam] = (weeklyFamilyCount[fam] ?? 0) + 1;
          if (e.type != 'cardio') {
            for (final m in primaryMuscleKeys(e)) {
              weeklyEffectiveSets[m] = (weeklyEffectiveSets[m] ?? 0) + e.sets;
            }
            for (final m in secondaryMuscleKeys(e)) {
              weeklyEffectiveSets[m] =
                  (weeklyEffectiveSets[m] ?? 0) + e.sets * 0.5;
            }
          }
        }
        continue;
      }

      final dayWarmup = PrescriptionEngine.buildWarmup(
        profile: profile,
        personalization: personalization,
        regionMuscles: groups.isNotEmpty ? groups.toSet() : bp.regionMuscles,
        isRecoveryDay: false,
        hasHighFatiguePotential: personalization.maxHighFatiguePerDay > 0,
      );

      // 1. Ordenar ranuras en 4 niveles limpios (compuestos prioritarios → compuestos →
      //    aislamientos prioritarios → resto) para que una prioridad de aislamiento
      //    nunca desplace un compuesto básico en sesiones cortas.
      final priorityCompounds = <_SlotSpec>[];
      final regularCompounds = <_SlotSpec>[];
      final priorityIsolations = <_SlotSpec>[];
      final regularIsolations = <_SlotSpec>[];
      for (final slot in bp.slots) {
        final hitsPriority = slot.targetMuscles.any(priorities.contains);
        if (slot.isCompoundSlot) {
          if (hitsPriority) {
            priorityCompounds.add(slot);
          } else {
            regularCompounds.add(slot);
          }
        } else if (hitsPriority && slot.isCoreRegion) {
          priorityIsolations.add(slot);
        } else {
          regularIsolations.add(slot);
        }
      }
      final daySlots = [
        ...priorityCompounds,
        ...regularCompounds,
        ...priorityIsolations,
        ...regularIsolations,
      ];

      // Intercalar accesorios confirmados sin inventar dos jornadas de pierna.
      if (mixed && !structured) {
        final slots = limitedLower.map(classifySlot).toSet().toList();
        if (dayIndex % 2 == 0 || slots.length > 1) {
          final slot = slots[dayIndex % slots.length];
          daySlots.insert(1, _SlotSpec({slot}, isCoreRegion: false));
        }
      }

      // Agregar hasta 1 ranura complementaria de músculo prioritario al final de fuerza
      // (solo entra si hay margen de tiempo y volumen, sin desplazar grupos esenciales).
      final bonusSlots = <_SlotSpec>[];
      for (final m in priorities) {
        final extras = bp.extraPrioritySlots[m];
        if (extras != null && extras.isNotEmpty) {
          bonusSlots.add(extras.first);
          break;
        }
      }
      if (bonusSlots.isNotEmpty) {
        daySlots.addAll(bonusSlots);
      }

      // Añadir cardio opcional al final de la selección (nunca desplaza fuerza).
      final hasCardioInPool = dayPool.any((e) => e.type == 'cardio');
      final shouldTryCardio =
          hasCardioInPool &&
          personalization.includeCardioForDay(
            dayIndex,
            blueprints.length,
            profile.minutesPerSession,
          );
      if (shouldTryCardio) {
        daySlots.add(
          const _SlotSpec({MovementSlot.cardio}, isCoreRegion: false),
        );
      }
      final maxStrengthExercises = shouldTryCardio
          ? (beginner
                ? maxExercisesPerDay
                : (maxExercisesPerDay >= 4
                      ? maxExercisesPerDay - 1
                      : maxExercisesPerDay))
          : maxExercisesPerDay;
      final lightDay = structured && blueprints.length == 7 && dayIndex == 6;
      final maxTotalItems = lightDay ? 3 : (shouldTryCardio && beginner)
          ? maxExercisesPerDay + 1
          : maxExercisesPerDay;

      final selected = <WorkoutExercise>[];
      final usedIds = <String>{};
      final usedFamilies = <String>{};
      final directSetsThisDay = <MuscleGroupKey, int>{};
      var highFatigueCount = 0;
      var matchedCoreSlots = 0;
      final totalCoreSlots = bp.slots.where((s) => s.isCoreRegion).length;

      int scoreCandidate(
        WorkoutExercise e,
        _SlotSpec? slot, {
        required int seedOffset,
      }) {
        var value = 0;
        final isOfficial =
            e.catalogId != null && e.catalogId!.startsWith('ex_');
        if (isOfficial) value += isGym ? 7 : 5;
        final slotType = classifySlot(e);
        if (isGym &&
            e.equipment == 'bodyweight' &&
            !personalization.preferences.prefersBodyweight) {
          value -= 40;
        }

        if (slot != null) {
          if (slot.preferred != null && slotType == slot.preferred) {
            value += 6;
          }
          if (slot.preferSquatPattern && e.movementPattern == 'squat') {
            value += 8;
          }
        }

        final prims = primaryMuscleKeys(e);
        if (prims.any(priorities.contains)) {
          value += 18;
        }
        value += personalization.scoreExerciseAdjustment(
          e,
          slot: slotType,
          isGym: isGym,
        );
        if (e.compound) value += 10;
        if (e.mediaStatus == 'video') value += isGym ? 6 : 3;
        if (preferredSafeReplacementIds.contains(e.id) ||
            preferredSafeReplacementIds.contains(e.stableId)) {
          value += 14;
        }

        // Rotación semanal para variedad y recuperación articular.
        if (previousIds.contains(e.stableId)) value -= 50;
        if (blueprints.length >= 4 && e.type != 'cardio') {
          final candTier = fatigueTier(e);
          final overlapsHeavyPrev = prims.any((m) {
            if (m == MuscleGroupKey.core || m == MuscleGroupKey.pantorrillas) {
              return false;
            }
            if (m == MuscleGroupKey.hombros &&
                slotType == MovementSlot.rearDeltUpperBack) {
              return false;
            }
            return (previousDayOverlapSets[m] ?? 0) >= 3 ||
                (previousDayHeavyMuscles.contains(m) &&
                    candTier == FatigueTier.high);
          });
          if (overlapsHeavyPrev) value -= 120;
        }
        final usedWeeks = weeklyExerciseCount[e.stableId] ?? 0;
        if (usedWeeks > 0) value -= 24 * usedWeeks;
        final famWeeks = weeklyFamilyCount[redundancyFamily(e)] ?? 0;
        if (famWeeks > 0) value -= 14 * famWeeks;

        // Desempate determinista estable.
        final idx = pool.indexOf(e);
        return value * 1000 - ((idx + seedOffset) % pool.length);
      }

      WorkoutExercise prescribe(
        WorkoutExercise e, {
        int? setsOverride,
        int? cardioMinutesOverride,
      }) => PrescriptionEngine.prescribeExercise(
        e,
        profile: profile,
        personalization: personalization,
        slot: classifySlot(e),
        dayStrengthIndex: selected.where((x) => x.type != 'cardio').length,
        shouldTryCardio: shouldTryCardio,
        priorities: priorities,
        volumeTargets: volumeTargets,
        weeklyEffectiveSoFar: weeklyEffectiveSets,
        setsOverride: lightDay || confirmedIds.contains(e.id)
            ? (setsOverride ?? 2).clamp(1, 2)
            : setsOverride,
        cardioMinutesOverride: cardioMinutesOverride,
      );

      bool canAdd(
        WorkoutExercise prescribed, {
        required bool enforceFamily,
        required bool enforceFatigue,
        required bool enforceMuscleCap,
      }) {
        if (usedIds.contains(prescribed.stableId)) return false;
        if (isChestPress(prescribed) && selected.where(isChestPress).length >= 2) return false;
        if (selected.length >= maxTotalItems) return false;
        if (!permitsRecovery(selected, prescribed)) return false;
        if (prescribed.type == 'cardio') {
          if (selected.any((x) => x.type == 'cardio')) return false;
          final minStrength = profile.minutesPerSession <= 20 ? 1 : 2;
          if (selected.where((x) => x.type != 'cardio').length < minStrength) {
            return false;
          }
        } else {
          if (selected.where((x) => x.type != 'cardio').length >=
              maxStrengthExercises) {
            return false;
          }
        }
        if (enforceFamily &&
            usedFamilies.contains(redundancyFamily(prescribed))) {
          return false;
        }
        if (enforceFatigue &&
            fatigueTier(prescribed) == FatigueTier.high &&
            highFatigueCount >= personalization.maxHighFatiguePerDay) {
          return false;
        }
        if (prescribed.type != 'cardio' && enforceMuscleCap) {
          final capMuscles = classifySlot(prescribed) ==
                  MovementSlot.rearDeltUpperBack
              ? {MuscleGroupKey.hombros}
              : primaryMuscleKeys(prescribed);
          for (final m in capMuscles) {
            if ((directSetsThisDay[m] ?? 0) + prescribed.sets >
                maxDirectSetsPerMuscle) {
              return false;
            }
          }
        }
        final totalSets =
            selected.fold<int>(0, (s, e) => s + e.sets) + prescribed.sets;
        if (beginner && totalSets > maxSetsPerDay) return false;
        final trial = WorkoutDay(
          dayNumber: dayIndex + 1,
          title: bp.title,
          focus: bp.focus,
          warmupMinutes: dayWarmup.minutes,
          warmupSummary: dayWarmup.summary,
          exercises: [...selected, prescribed],
        );
        return estimator.minutes(trial) <= profile.minutesPerSession;
      }

      void addExercise(WorkoutExercise prescribed, {required bool isCoreSlot}) {
        selected.add(prescribed);
        usedIds.add(prescribed.stableId);
        usedFamilies.add(redundancyFamily(prescribed));
        if (fatigueTier(prescribed) == FatigueTier.high) highFatigueCount++;
        if (prescribed.type != 'cardio') {
          for (final m in primaryMuscleKeys(prescribed)) {
            directSetsThisDay[m] = (directSetsThisDay[m] ?? 0) + prescribed.sets;
          }
        }
        if (isCoreSlot) matchedCoreSlots++;
      }

      for (final group in groups) {
        final choices = dayPool.where((e) =>
            primaryMuscleKeys(e).length == 1 && primaryMuscleKeys(e).contains(group)).toList()
          ..sort((a, b) => scoreCandidate(b, null, seedOffset: dayIndex)
              .compareTo(scoreCandidate(a, null, seedOffset: dayIndex)));
        for (final e in choices) {
          final prescribed = prescribe(e, setsOverride: 2);
          if (canAdd(prescribed, enforceFamily: true, enforceFatigue: true, enforceMuscleCap: true)) {
            addExercise(prescribed, isCoreSlot: true);
            break;
          }
        }
      }

      // 2. Rellenar ranuras del blueprint con anti-redundancia y límites de fatiga.
      for (var s = 0; s < daySlots.length; s++) {
        final spec = daySlots[s];
        final isCardioSlot =
            spec.accepted.length == 1 &&
            spec.accepted.contains(MovementSlot.cardio);
        final candidates = dayPool.where((e) => spec.matches(classifySlot(e))).toList()
          ..sort(
            (a, b) => scoreCandidate(b, spec, seedOffset: dayIndex + s)
                .compareTo(scoreCandidate(a, spec, seedOffset: dayIndex + s)),
          );
        var placed = false;
        for (final candidate in candidates) {
          final prescribed = prescribe(candidate);
          if (canAdd(
            prescribed,
            enforceFamily: true,
            enforceFatigue: true,
            enforceMuscleCap: true,
          )) {
            addExercise(prescribed, isCoreSlot: spec.isCoreRegion);
            placed = true;
            break;
          }
          if (prescribed.type != 'cardio' && prescribed.sets > 2) {
            for (var sTry = prescribed.sets - 1; sTry >= 2; sTry--) {
              final reduced = prescribe(candidate, setsOverride: sTry);
              if (canAdd(
                reduced,
                enforceFamily: true,
                enforceFatigue: true,
                enforceMuscleCap: true,
              )) {
                addExercise(reduced, isCoreSlot: spec.isCoreRegion);
                placed = true;
                break;
              }
            }
            if (placed) break;
          }
        }
        if (!placed && isCardioSlot) {
          for (final candidate in candidates) {
            final shortened = prescribe(candidate, cardioMinutesOverride: 5);
            if (canAdd(
              shortened,
              enforceFamily: true,
              enforceFatigue: true,
              enforceMuscleCap: true,
            )) {
              addExercise(shortened, isCoreSlot: spec.isCoreRegion);
              break;
            }
          }
        }
      }

      // 3. Respaldo si las limitaciones o un catálogo pequeño dejaron la sesión muy corta.
      final hasNonCardioInPool = dayPool.any((e) => e.type != 'cardio');
      final fallbackTarget = beginner ? 3 : 4;
      if (selected.length < fallbackTarget) {
        final fallback = List<WorkoutExercise>.of(dayPool)
          ..sort((a, b) {
            final aStrength = a.type != 'cardio';
            final bStrength = b.type != 'cardio';
            if (aStrength != bStrength) return aStrength ? -1 : 1;
            final aRegion = primaryMuscleKeys(a).any(bp.regionMuscles.contains);
            final bRegion = primaryMuscleKeys(b).any(bp.regionMuscles.contains);
            if (aRegion != bRegion) return aRegion ? -1 : 1;
            return scoreCandidate(b, null, seedOffset: dayIndex)
                .compareTo(scoreCandidate(a, null, seedOffset: dayIndex));
          });
        for (final candidate in fallback) {
          if (selected.length >= fallbackTarget) break;
          if (!shouldTryCardio &&
              hasNonCardioInPool &&
              candidate.type == 'cardio') {
            continue;
          }
          final prescribed = prescribe(candidate);
          if (canAdd(
            prescribed,
            enforceFamily: true,
            enforceFatigue: true,
            enforceMuscleCap: true,
          )) {
            addExercise(prescribed, isCoreSlot: false);
            continue;
          }
          if (prescribed.type != 'cardio' && prescribed.sets > 2) {
            for (var sTry = prescribed.sets - 1; sTry >= 2; sTry--) {
              final reduced = prescribe(candidate, setsOverride: sTry);
              if (canAdd(
                reduced,
                enforceFamily: true,
                enforceFatigue: true,
                enforceMuscleCap: true,
              )) {
                addExercise(reduced, isCoreSlot: false);
                break;
              }
            }
          }
        }
      }

      // Degradación controlada extrema (solo para catálogos mínimos inyectados).
      if (selected.length < 2) {
        final lastResort = List<WorkoutExercise>.of(dayPool)
          ..sort((a, b) {
            final aStrength = a.type != 'cardio';
            final bStrength = b.type != 'cardio';
            if (aStrength != bStrength) return aStrength ? -1 : 1;
            return scoreCandidate(b, null, seedOffset: dayIndex)
                .compareTo(scoreCandidate(a, null, seedOffset: dayIndex));
          });
        for (final candidate in lastResort) {
          if (selected.length >= 2) break;
          if (!shouldTryCardio &&
              hasNonCardioInPool &&
              candidate.type == 'cardio') {
            continue;
          }
          final prescribed = prescribe(candidate);
          if (canAdd(
            prescribed,
            enforceFamily: true,
            enforceFatigue: false,
            enforceMuscleCap: false,
          )) {
            addExercise(prescribed, isCoreSlot: false);
          }
        }
      }

      // Evitar exactamente el mismo conjunto de ejercicios que el día anterior.
      if (!structured && previousIds.isNotEmpty &&
          selected.length > 1 &&
          selected.map((e) => e.stableId).toSet().length == previousIds.length &&
          selected.every((e) => previousIds.contains(e.stableId))) {
        final minStrength = profile.minutesPerSession <= 20 ? 1 : 2;
        final swapCandidates = pool
            .where((e) => !usedIds.contains(e.stableId))
            .where((e) => !usedFamilies.contains(redundancyFamily(e)))
            .where((e) => !personalization.history.hasRecentDiscomfort(e))
            .where((e) {
              if (e.type != 'cardio') return true;
              if (!shouldTryCardio) return false;
              final prefix = selected.take(selected.length - 1).toList();
              final hasCardio = prefix.any((x) => x.type == 'cardio');
              final strengthCount = prefix
                  .where((x) => x.type != 'cardio')
                  .length;
              return !hasCardio && strengthCount >= minStrength;
            })
            .toList()
          ..sort((a, b) {
            final aStrength = a.type != 'cardio';
            final bStrength = b.type != 'cardio';
            if (aStrength != bStrength) return aStrength ? -1 : 1;
            return scoreCandidate(b, null, seedOffset: dayIndex)
                .compareTo(scoreCandidate(a, null, seedOffset: dayIndex));
          });
        final alt = swapCandidates
            .map(prescribe)
            .where((e) {
              final trial = WorkoutDay(
                dayNumber: dayIndex + 1,
                title: bp.title,
                focus: bp.focus,
                warmupMinutes: dayWarmup.minutes,
                warmupSummary: dayWarmup.summary,
                exercises: [...selected.take(selected.length - 1), e],
              );
              return permitsRecovery(selected.take(selected.length - 1), e) &&
                  estimator.minutes(trial) <= profile.minutesPerSession &&
                  (!beginner ||
                      trial.exercises.fold<int>(0, (s, x) => s + x.sets) <=
                          maxSetsPerDay);
            })
            .firstOrNull;
        if (alt != null) {
          selected[selected.length - 1] = alt;
        } else {
          selected.removeLast();
        }
      }

      // 4. Orden intra-sesión (NSCA / ACSM):
      //    compuestos (prioritario → alta fatiga → moderada) → aislamientos → cardio.
      selected.sort((a, b) {
        final orderA = a.type == 'cardio' ? 2 : (a.compound ? 0 : 1);
        final orderB = b.type == 'cardio' ? 2 : (b.compound ? 0 : 1);
        if (orderA != orderB) return orderA.compareTo(orderB);

        final aPrio = primaryMuscleKeys(a).any(priorities.contains);
        final bPrio = primaryMuscleKeys(b).any(priorities.contains);
        if (orderA < 2 && aPrio != bPrio) return aPrio ? -1 : 1;

        if (orderA == 0) {
          final fatA = fatigueTier(a) == FatigueTier.high ? 0 : 1;
          final fatB = fatigueTier(b) == FatigueTier.high ? 0 : 1;
          if (fatA != fatB) return fatA.compareTo(fatB);
        }
        return 0;
      });

      if (selected.isEmpty) {
        throw StateError(
          'El tiempo disponible no permite una sesión compatible.',
        );
      }

      // Solo etiquetar como "Sesión adaptada" si las limitaciones dejaron sin cubrir la región central.
      final useAdaptedTitle =
          profile.limitations.trim().isNotEmpty &&
          totalCoreSlots > 0 &&
          matchedCoreSlots == 0;
      if (twoGroupsPerDay && selected.expand(primaryMuscleKeys).toSet().length != 2) {
        throw StateError('El día ${dayIndex + 1} no admite dos grupos con tus minutos y tus limitaciones actuales.');
      }
      final title = alternateUpperLower
          ? (isUpperDay ? 'Tren superior' : 'Tren inferior')
          : twoGroupsPerDay ? 'Día ${dayIndex + 1}'
          : neck ? 'Sesión adaptada ${dayIndex + 1}' : useAdaptedTitle
          ? 'Sesión adaptada ${dayIndex + 1}'
          : bp.title;
      final baseFocus = useAdaptedTitle ? profile.goal : bp.focus;
      final accessories = selected.where((e) => kneeOptions.containsKey(e.id));
      final focusedMuscles = structured
          ? selected.expand(primaryMuscleKeys).toSet().map(muscleLabel).join(' y ')
          : '';
      final focus = structured
          ? (lightDay ? '$focusedMuscles · carga ligera' : focusedMuscles)
          : neck
          ? selected.expand((e) => e.primaryMuscles).toSet().join(' · ')
          : mixed && accessories.isNotEmpty
          ? [baseFocus, ...accessories.expand((e) => e.primaryMuscles).toSet()].join(' · ')
          : baseFocus;

      final draftDay = WorkoutDay(
        dayNumber: dayIndex + 1,
        title: title,
        focus: focus,
        exercises: selected,
        warmupMinutes: dayWarmup.minutes,
        warmupSummary: dayWarmup.summary,
        recommendedRecoveryHours: PrescriptionEngine.recommendedDayRecoveryHours(
          isRecoveryDay: false,
          exercises: selected,
          personalization: personalization,
        ),
      );
      days.add(
        draftDay.copyWith(estimatedMinutes: estimator.minutes(draftDay)),
      );

      for (final e in selected) {
        weeklyExerciseCount[e.stableId] =
            (weeklyExerciseCount[e.stableId] ?? 0) + 1;
        final fam = redundancyFamily(e);
        weeklyFamilyCount[fam] = (weeklyFamilyCount[fam] ?? 0) + 1;
        if (e.type != 'cardio') {
          for (final m in primaryMuscleKeys(e)) {
            weeklyEffectiveSets[m] = (weeklyEffectiveSets[m] ?? 0) + e.sets;
          }
          for (final m in secondaryMuscleKeys(e)) {
            weeklyEffectiveSets[m] =
                (weeklyEffectiveSets[m] ?? 0) + e.sets * 0.5;
          }
        }
      }
    }

    final plan = WorkoutPlan(
      name: alternateUpperLower ? 'Rutina de tren superior e inferior'
          : twoGroupsPerDay ? 'Rutina de dos grupos musculares por día'
          : neck ? 'Rutina de movimientos confirmados' : upperOnly ? partialUpperName : mixed ? 'Rutina con tren inferior adaptado' : 'Rutina personalizada inicial',
      goal: profile.goal,
      createdAt: now,
      startDate: now,
      days: days,
      plannedMinutes: profile.minutesPerSession,
      source: 'rules',
      isDemo: false,
      changeReason: structured
          ? 'Distribución solicitada en el chat con ejercicios compatibles con tu evaluación.'
          : neck
          ? 'Selección limitada a los movimientos confirmados para cuello y compatibles con las demás zonas.'
          : mixed
          ? 'Tren inferior limitado a los movimientos confirmados en tu evaluación.'
          : upperOnly
          ? 'Tren superior adaptado a tu evaluación · ${days.length} ${days.length == 1 ? "día" : "días"}'
          : personalization.buildChangeReason(splitType),
      recoveryNotes: structured
          ? 'Dejá tiempo de recuperación entre sesiones que trabajan los mismos grupos musculares.'
          : neck || mixed
          ? 'Si aparece dolor, detené el ejercicio y revisá la evaluación con un profesional.'
          : upperOnly
          ? partialUpperRecovery
          : PrescriptionEngine.weeklyRecoveryNotes(
              splitType: splitType,
              profile: profile,
              personalization: personalization,
            ),
    );
    final report = WorkoutQualityValidator(catalog).evaluate(
      plan, profile: profile, expectedDays: profile.daysPerWeek,
    );
    if (!report.isValid) throw StateError(report.issues.join('\n'));
    return plan;
  }

  WorkoutDay _buildRecoveryDay({
    required int dayNumber,
    required _DayBlueprint blueprint,
    required List<WorkoutExercise> pool,
    required TrainingProfile profile,
    required PersonalizationProfile personalization,
    required bool noCardio,
    required Set<String> previousIds,
    required bool Function(Iterable<WorkoutExercise>, WorkoutExercise) permitsRecovery,
    required WorkoutDurationEstimator estimator,
    required bool isGym,
  }) {
    final selected = <WorkoutExercise>[];
    final usedIds = <String>{};
    final usedFamilies = <String>{};

    final recoveryWarmup = PrescriptionEngine.buildWarmup(
      profile: profile,
      personalization: personalization,
      regionMuscles: blueprint.regionMuscles,
      isRecoveryDay: true,
      hasHighFatiguePotential: false,
    );

    WorkoutExercise prescribeRecovery(WorkoutExercise e) =>
        PrescriptionEngine.prescribeRecoveryExercise(e, profile: profile);

    bool fits(WorkoutExercise prescribed) {
      if (!permitsRecovery(selected, prescribed)) return false;
      if (usedIds.contains(prescribed.stableId)) return false;
      if (usedFamilies.contains(redundancyFamily(prescribed))) return false;
      final trial = WorkoutDay(
        dayNumber: dayNumber,
        title: blueprint.title,
        focus: blueprint.focus,
        warmupMinutes: recoveryWarmup.minutes,
        warmupSummary: recoveryWarmup.summary,
        exercises: [...selected, prescribed],
      );
      return estimator.minutes(trial) <= profile.minutesPerSession;
    }

    void add(WorkoutExercise prescribed) {
      selected.add(prescribed);
      usedIds.add(prescribed.stableId);
      usedFamilies.add(redundancyFamily(prescribed));
    }

    int scoreLowFatigue(WorkoutExercise e) {
      var score = 0;
      if (e.catalogId != null && e.catalogId!.startsWith('ex_')) score += 6;
      if (e.mediaStatus == 'video') score += 4;
      if (e.type == 'cardio') {
        if (_gentleCardioIds.contains(e.id)) score += 30;
        if (e.id == 'treadmill_run') {
          score -=
              (personalization.avoidHighImpactRunning ||
                  personalization.preferLowImpactCardio)
              ? 60
              : 25;
        }
        if (personalization.preferences.preferredCardioIds.contains(e.id) &&
            !(personalization.avoidHighImpactRunning &&
                e.id == 'treadmill_run')) {
          score += 24;
        }
      } else {
        if (isGym &&
            e.equipment == 'bodyweight' &&
            !personalization.preferences.prefersBodyweight) {
          score -= 12;
        }
        if (classifySlot(e) == MovementSlot.core) score += 20;
        if (classifySlot(e) == MovementSlot.rearDeltUpperBack) score += 10;
      }
      if (personalization.history.hasRecentDiscomfort(e)) {
        score -= 80;
      }
      if (previousIds.contains(e.stableId)) score -= 30;
      return score;
    }

    // 1. Hasta 2 ejercicios suaves de core / movilidad / estabilidad.
    final mobilityPool =
        pool
            .where((e) => e.type != 'cardio' && fatigueTier(e) == FatigueTier.low)
            .where(
              (e) => {
                MovementSlot.core,
                MovementSlot.rearDeltUpperBack,
                MovementSlot.calves,
                MovementSlot.backIsolation,
              }.contains(classifySlot(e)),
            )
            .toList()
          ..sort((a, b) {
            final diff = scoreLowFatigue(b).compareTo(scoreLowFatigue(a));
            return diff != 0 ? diff : pool.indexOf(a).compareTo(pool.indexOf(b));
          });

    for (final candidate in mobilityPool) {
      if (selected.length >= 2) break;
      final prescribed = prescribeRecovery(candidate);
      if (fits(prescribed)) add(prescribed);
    }

    // 2. Actividad cardiovascular ligera (si está permitida y hay espacio).
    if (!noCardio) {
      final cardioPool = pool.where((e) => e.type == 'cardio').toList()
        ..sort((a, b) {
          final diff = scoreLowFatigue(b).compareTo(scoreLowFatigue(a));
          return diff != 0 ? diff : pool.indexOf(a).compareTo(pool.indexOf(b));
        });
      for (final candidate in cardioPool) {
        final prescribed = prescribeRecovery(candidate);
        if (fits(prescribed)) {
          add(prescribed);
          break;
        }
      }
    }

    // 3. Respaldo de baja fatiga si el pool (por ejemplo, por lesión o catálogo mínimo) es muy reducido.
    if (selected.isEmpty) {
      final safeFallback = pool.where((e) => fatigueTier(e) == FatigueTier.low).toList()
        ..sort((a, b) => scoreLowFatigue(b).compareTo(scoreLowFatigue(a)));
      final list = safeFallback.isNotEmpty ? safeFallback : pool;
      for (final candidate in list) {
        final prescribed = prescribeRecovery(candidate);
        if (fits(prescribed)) {
          add(prescribed);
          if (selected.length >= 2) break;
        }
      }
    }

    if (selected.isEmpty) {
      throw StateError(
        'El tiempo disponible no permite una sesión de recuperación compatible.',
      );
    }

    // Asegurar orden compound -> isolation -> cardio también en el día de recuperación.
    selected.sort(
      (a, b) => (a.type == 'cardio' ? 2 : (a.compound ? 0 : 1)).compareTo(
        b.type == 'cardio' ? 2 : (b.compound ? 0 : 1),
      ),
    );

    final draft = WorkoutDay(
      dayNumber: dayNumber,
      title: blueprint.title,
      focus: blueprint.focus,
      exercises: selected,
      warmupMinutes: recoveryWarmup.minutes,
      warmupSummary: recoveryWarmup.summary,
      recommendedRecoveryHours: 24,
    );
    return draft.copyWith(estimatedMinutes: estimator.minutes(draft));
  }

  static List<_DayBlueprint> _upperOnlyDays(List<_DayBlueprint> usual) {
    final patterns = _blueprintsFor(SplitType.pplUpperLower);
    var index = 0;
    return usual.map((day) {
      if (day.isRecoveryDay) return day;
      final i = index++;
      final template = patterns[i % 2];
      final slots = [...template.slots];
      if (i.isEven) {
        // Alternar el ángulo de press y dejar espacio a hombro y tríceps.
        slots.removeAt((i ~/ 2).isEven ? 1 : 0);
      } else if ((i ~/ 2).isOdd) {
        final first = slots.first;
        slots[0] = slots[1];
        slots[1] = first;
      }
      return _DayBlueprint(
        title: '${template.title} · torso ${i ~/ 2 + 1}',
        focus: template.focus,
        slots: slots,
        regionMuscles: template.regionMuscles,
      );
    }).toList();
  }

  static List<_DayBlueprint> _blueprintsFor(SplitType type) {
    const quadComp = _SlotSpec(
      {MovementSlot.quadCompound},
      targetMuscles: {MuscleGroupKey.cuadriceps, MuscleGroupKey.gluteos},
      isCompoundSlot: true,
      preferSquatPattern: true,
    );
    const hingeComp = _SlotSpec(
      {MovementSlot.hingeCompound, MovementSlot.gluteThrust},
      targetMuscles: {MuscleGroupKey.isquiotibiales, MuscleGroupKey.gluteos},
      isCompoundSlot: true,
    );
    const gluteOrHinge = _SlotSpec(
      {MovementSlot.gluteThrust, MovementSlot.hingeCompound},
      targetMuscles: {MuscleGroupKey.gluteos, MuscleGroupKey.isquiotibiales},
      isCompoundSlot: true,
    );
    const quadIso = _SlotSpec(
      {MovementSlot.quadIsolation},
      targetMuscles: {MuscleGroupKey.cuadriceps},
    );
    const postIso = _SlotSpec(
      {MovementSlot.posteriorIsolation},
      targetMuscles: {MuscleGroupKey.isquiotibiales, MuscleGroupKey.gluteos},
    );
    const calvesSlot = _SlotSpec(
      {MovementSlot.calves},
      targetMuscles: {MuscleGroupKey.pantorrillas},
      isCoreRegion: false,
    );
    const chestFlat = _SlotSpec(
      {MovementSlot.chestHorizontalCompound},
      targetMuscles: {MuscleGroupKey.pecho},
      isCompoundSlot: true,
    );
    const chestIncline = _SlotSpec(
      {MovementSlot.chestInclineCompound},
      targetMuscles: {MuscleGroupKey.pecho},
      isCompoundSlot: true,
    );
    const chestIso = _SlotSpec(
      {MovementSlot.chestIsolation},
      targetMuscles: {MuscleGroupKey.pecho},
    );
    const anyChestComp = _SlotSpec(
      {
        MovementSlot.chestHorizontalCompound,
        MovementSlot.chestInclineCompound,
      },
      preferred: MovementSlot.chestHorizontalCompound,
      targetMuscles: {MuscleGroupKey.pecho},
      isCompoundSlot: true,
    );
    const vertPull = _SlotSpec(
      {MovementSlot.verticalPullCompound},
      targetMuscles: {MuscleGroupKey.espalda},
      isCompoundSlot: true,
    );
    const horizPull = _SlotSpec(
      {MovementSlot.horizontalPullCompound},
      targetMuscles: {MuscleGroupKey.espalda},
      isCompoundSlot: true,
    );
    const backIso = _SlotSpec(
      {MovementSlot.backIsolation},
      targetMuscles: {MuscleGroupKey.espalda},
    );
    const anyBackCompVertPref = _SlotSpec(
      {MovementSlot.verticalPullCompound, MovementSlot.horizontalPullCompound},
      preferred: MovementSlot.verticalPullCompound,
      targetMuscles: {MuscleGroupKey.espalda},
      isCompoundSlot: true,
    );
    const anyBackCompHorizPref = _SlotSpec(
      {MovementSlot.horizontalPullCompound, MovementSlot.verticalPullCompound},
      preferred: MovementSlot.horizontalPullCompound,
      targetMuscles: {MuscleGroupKey.espalda},
      isCompoundSlot: true,
    );
    const rearDelt = _SlotSpec(
      {MovementSlot.rearDeltUpperBack},
      targetMuscles: {MuscleGroupKey.hombros, MuscleGroupKey.espalda},
    );
    const vertPush = _SlotSpec(
      {MovementSlot.verticalPushCompound},
      targetMuscles: {MuscleGroupKey.hombros},
      isCompoundSlot: true,
    );
    const latDelt = _SlotSpec(
      {MovementSlot.lateralDelt},
      targetMuscles: {MuscleGroupKey.hombros},
    );
    const anyShoulder = _SlotSpec(
      {
        MovementSlot.lateralDelt,
        MovementSlot.verticalPushCompound,
      },
      preferred: MovementSlot.lateralDelt,
      targetMuscles: {MuscleGroupKey.hombros},
    );
    const bicepsSlot = _SlotSpec(
      {MovementSlot.biceps},
      targetMuscles: {MuscleGroupKey.biceps},
    );
    const tricepsSlot = _SlotSpec(
      {MovementSlot.triceps},
      targetMuscles: {MuscleGroupKey.triceps},
    );
    const coreSlot = _SlotSpec(
      {MovementSlot.core},
      targetMuscles: {MuscleGroupKey.core},
      isCoreRegion: false,
    );

    const upperExtras = <MuscleGroupKey, List<_SlotSpec>>{
      MuscleGroupKey.pecho: [chestIso],
      MuscleGroupKey.espalda: [backIso],
      MuscleGroupKey.hombros: [latDelt],
      MuscleGroupKey.biceps: [bicepsSlot],
      MuscleGroupKey.triceps: [tricepsSlot],
    };

    const lowerExtras = <MuscleGroupKey, List<_SlotSpec>>{
      MuscleGroupKey.cuadriceps: [quadIso],
      MuscleGroupKey.isquiotibiales: [postIso],
      MuscleGroupKey.gluteos: [gluteOrHinge, postIso],
      MuscleGroupKey.pantorrillas: [calvesSlot],
    };

    const fullBodyExtras = <MuscleGroupKey, List<_SlotSpec>>{
      ...upperExtras,
      ...lowerExtras,
      MuscleGroupKey.core: [coreSlot],
    };

    return switch (type) {
      SplitType.fullBody1 => const [
        _DayBlueprint(
          title: 'Cuerpo completo',
          focus: 'Cuádriceps, espalda, pecho, cadena posterior y core',
          regionMuscles: {
            MuscleGroupKey.cuadriceps,
            MuscleGroupKey.espalda,
            MuscleGroupKey.pecho,
            MuscleGroupKey.isquiotibiales,
            MuscleGroupKey.gluteos,
            MuscleGroupKey.hombros,
            MuscleGroupKey.core,
          },
          slots: [
            quadComp,
            anyBackCompVertPref,
            anyChestComp,
            hingeComp,
            latDelt,
            coreSlot,
          ],
          extraPrioritySlots: fullBodyExtras,
        ),
      ],
      SplitType.fullBodyAB => const [
        _DayBlueprint(
          title: 'Cuerpo completo A',
          focus: 'Rodilla dominante, empuje horizontal, tracción y core',
          regionMuscles: {
            MuscleGroupKey.cuadriceps,
            MuscleGroupKey.pecho,
            MuscleGroupKey.espalda,
            MuscleGroupKey.gluteos,
            MuscleGroupKey.hombros,
            MuscleGroupKey.triceps,
            MuscleGroupKey.core,
          },
          slots: [
            quadComp,
            chestFlat,
            anyBackCompVertPref,
            postIso,
            coreSlot,
            latDelt,
            tricepsSlot,
          ],
          extraPrioritySlots: fullBodyExtras,
        ),
        _DayBlueprint(
          title: 'Cuerpo completo B',
          focus: 'Cadena posterior, empuje inclinado, tracción horizontal y bíceps',
          regionMuscles: {
            MuscleGroupKey.isquiotibiales,
            MuscleGroupKey.gluteos,
            MuscleGroupKey.pecho,
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
            MuscleGroupKey.pantorrillas,
          },
          slots: [
            hingeComp,
            anyBackCompHorizPref,
            chestIncline,
            quadIso,
            latDelt,
            bicepsSlot,
            calvesSlot,
          ],
          extraPrioritySlots: fullBodyExtras,
        ),
      ],
      SplitType.fullBodyABC => const [
        _DayBlueprint(
          title: 'Cuerpo completo A',
          focus: 'Cuádriceps, empuje horizontal, tracción vertical y core',
          regionMuscles: {
            MuscleGroupKey.cuadriceps,
            MuscleGroupKey.pecho,
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.core,
          },
          slots: [
            quadComp,
            anyBackCompVertPref,
            chestFlat,
            postIso,
            coreSlot,
            latDelt,
            tricepsSlot,
          ],
          extraPrioritySlots: fullBodyExtras,
        ),
        _DayBlueprint(
          title: 'Cuerpo completo B',
          focus: 'Cadena posterior, tracción horizontal, empuje vertical y bíceps',
          regionMuscles: {
            MuscleGroupKey.isquiotibiales,
            MuscleGroupKey.gluteos,
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
            MuscleGroupKey.pantorrillas,
          },
          slots: [
            hingeComp,
            anyBackCompHorizPref,
            vertPush,
            quadIso,
            bicepsSlot,
            calvesSlot,
            coreSlot,
          ],
          extraPrioritySlots: fullBodyExtras,
        ),
        _DayBlueprint(
          title: 'Cuerpo completo C',
          focus: 'Glúteos, empuje inclinado, espalda alta y brazos',
          regionMuscles: {
            MuscleGroupKey.gluteos,
            MuscleGroupKey.cuadriceps,
            MuscleGroupKey.pecho,
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
            MuscleGroupKey.triceps,
          },
          slots: [
            quadComp,
            chestIncline,
            anyBackCompVertPref,
            rearDelt,
            tricepsSlot,
            bicepsSlot,
            coreSlot,
          ],
          extraPrioritySlots: fullBodyExtras,
        ),
      ],
      SplitType.pushLegsPull => const [
        _DayBlueprint(
          title: 'Empuje',
          focus: 'Pecho, hombros y tríceps',
          regionMuscles: {
            MuscleGroupKey.pecho,
            MuscleGroupKey.hombros,
            MuscleGroupKey.triceps,
          },
          slots: [
            chestFlat,
            chestIncline,
            vertPush,
            latDelt,
            tricepsSlot,
            chestIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.pecho: [chestIso],
            MuscleGroupKey.hombros: [latDelt],
            MuscleGroupKey.triceps: [tricepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Pierna completa',
          focus: 'Cuádriceps, isquiotibiales, glúteos y pantorrillas',
          regionMuscles: _lowerMuscles,
          slots: [
            quadComp,
            hingeComp,
            quadIso,
            postIso,
            calvesSlot,
            coreSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
        _DayBlueprint(
          title: 'Tirón y core',
          focus: 'Espalda, deltoide posterior, bíceps y abdomen',
          regionMuscles: {
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
            MuscleGroupKey.core,
          },
          slots: [
            vertPull,
            horizPull,
            rearDelt,
            bicepsSlot,
            coreSlot,
            backIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.espalda: [backIso],
            MuscleGroupKey.biceps: [bicepsSlot],
            MuscleGroupKey.core: [coreSlot],
          },
        ),
      ],
      SplitType.upperLower => const [
        _DayBlueprint(
          title: 'Torso A',
          focus: 'Pecho, espalda, hombros y tríceps',
          regionMuscles: _upperMuscles,
          slots: [
            chestFlat,
            vertPull,
            vertPush,
            horizPull,
            tricepsSlot,
            latDelt,
          ],
          extraPrioritySlots: upperExtras,
        ),
        _DayBlueprint(
          title: 'Pierna A',
          focus: 'Cuádriceps, cadena posterior y pantorrillas',
          regionMuscles: _lowerMuscles,
          slots: [
            quadComp,
            hingeComp,
            quadIso,
            postIso,
            calvesSlot,
            coreSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
        _DayBlueprint(
          title: 'Torso B',
          focus: 'Espalda, pecho inclinado, deltoide posterior y bíceps',
          regionMuscles: _upperMuscles,
          slots: [
            horizPull,
            chestIncline,
            vertPull,
            rearDelt,
            bicepsSlot,
            chestIso,
          ],
          extraPrioritySlots: upperExtras,
        ),
        _DayBlueprint(
          title: 'Pierna B',
          focus: 'Glúteos, isquiotibiales, cuádriceps y abdomen',
          regionMuscles: {
            ..._lowerMuscles,
            MuscleGroupKey.core,
          },
          slots: [
            gluteOrHinge,
            quadComp,
            postIso,
            quadIso,
            coreSlot,
            calvesSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
      ],
      SplitType.pplUpperLower => const [
        _DayBlueprint(
          title: 'Empuje',
          focus: 'Pecho, hombros y tríceps',
          regionMuscles: {
            MuscleGroupKey.pecho,
            MuscleGroupKey.hombros,
            MuscleGroupKey.triceps,
          },
          slots: [
            chestFlat,
            chestIncline,
            vertPush,
            latDelt,
            tricepsSlot,
            chestIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.pecho: [chestIso],
            MuscleGroupKey.hombros: [latDelt],
            MuscleGroupKey.triceps: [tricepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Tirón',
          focus: 'Espalda, deltoide posterior y bíceps',
          regionMuscles: {
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
          },
          slots: [
            horizPull,
            vertPull,
            rearDelt,
            bicepsSlot,
            coreSlot,
            backIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.espalda: [backIso],
            MuscleGroupKey.biceps: [bicepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Pierna A',
          focus: 'Cuádriceps, cadena posterior y pantorrillas',
          regionMuscles: _lowerMuscles,
          slots: [
            quadComp,
            hingeComp,
            quadIso,
            postIso,
            calvesSlot,
            coreSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
        _DayBlueprint(
          title: 'Torso',
          focus: 'Tren superior equilibrado (fuerza e hipertrofia)',
          regionMuscles: _upperMuscles,
          slots: [
            chestIncline,
            horizPull,
            vertPull,
            anyShoulder,
            tricepsSlot,
            bicepsSlot,
          ],
          extraPrioritySlots: upperExtras,
        ),
        _DayBlueprint(
          title: 'Pierna B',
          focus: 'Glúteos, isquiotibiales, cuádriceps y abdomen',
          regionMuscles: {
            ..._lowerMuscles,
            MuscleGroupKey.core,
          },
          slots: [
            gluteOrHinge,
            quadComp,
            postIso,
            quadIso,
            coreSlot,
            calvesSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
      ],
      SplitType.pplX2 => const [
        _DayBlueprint(
          title: 'Empuje A',
          focus: 'Pecho plano, hombro y tríceps',
          regionMuscles: {
            MuscleGroupKey.pecho,
            MuscleGroupKey.hombros,
            MuscleGroupKey.triceps,
          },
          slots: [
            chestFlat,
            chestIncline,
            vertPush,
            latDelt,
            tricepsSlot,
            chestIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.pecho: [chestIso],
            MuscleGroupKey.hombros: [latDelt],
            MuscleGroupKey.triceps: [tricepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Tirón A',
          focus: 'Espalda (amplitud y densidad), deltoide posterior y bíceps',
          regionMuscles: {
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
          },
          slots: [
            vertPull,
            horizPull,
            rearDelt,
            bicepsSlot,
            coreSlot,
            backIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.espalda: [backIso],
            MuscleGroupKey.biceps: [bicepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Pierna A',
          focus: 'Cuádriceps, cadena posterior y pantorrillas',
          regionMuscles: _lowerMuscles,
          slots: [
            quadComp,
            hingeComp,
            quadIso,
            postIso,
            calvesSlot,
            coreSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
        _DayBlueprint(
          title: 'Empuje B',
          focus: 'Pecho inclinado, deltoide lateral y tríceps',
          regionMuscles: {
            MuscleGroupKey.pecho,
            MuscleGroupKey.hombros,
            MuscleGroupKey.triceps,
          },
          slots: [
            chestIncline,
            chestFlat,
            latDelt,
            chestIso,
            tricepsSlot,
            vertPush,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.pecho: [chestIso],
            MuscleGroupKey.hombros: [latDelt],
            MuscleGroupKey.triceps: [tricepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Tirón B',
          focus: 'Espalda (grosor), trapecio/posterior y bíceps',
          regionMuscles: {
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
          },
          slots: [
            horizPull,
            vertPull,
            rearDelt,
            bicepsSlot,
            coreSlot,
            backIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.espalda: [backIso],
            MuscleGroupKey.biceps: [bicepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Pierna B',
          focus: 'Glúteos, isquiotibiales, cuádriceps y abdomen',
          regionMuscles: {
            ..._lowerMuscles,
            MuscleGroupKey.core,
          },
          slots: [
            gluteOrHinge,
            quadComp,
            postIso,
            quadIso,
            coreSlot,
            calvesSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
      ],
      SplitType.pplRecoveryPpl => const [
        _DayBlueprint(
          title: 'Empuje A',
          focus: 'Pecho plano, hombro y tríceps',
          regionMuscles: {
            MuscleGroupKey.pecho,
            MuscleGroupKey.hombros,
            MuscleGroupKey.triceps,
          },
          slots: [
            chestFlat,
            chestIncline,
            vertPush,
            latDelt,
            tricepsSlot,
            chestIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.pecho: [chestIso],
            MuscleGroupKey.hombros: [latDelt],
            MuscleGroupKey.triceps: [tricepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Tirón A',
          focus: 'Espalda (amplitud y densidad), deltoide posterior y bíceps',
          regionMuscles: {
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
          },
          slots: [
            vertPull,
            horizPull,
            rearDelt,
            bicepsSlot,
            coreSlot,
            backIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.espalda: [backIso],
            MuscleGroupKey.biceps: [bicepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Pierna A',
          focus: 'Cuádriceps, cadena posterior y pantorrillas',
          regionMuscles: _lowerMuscles,
          slots: [
            quadComp,
            hingeComp,
            quadIso,
            postIso,
            calvesSlot,
            coreSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
        _DayBlueprint(
          title: 'Recuperación activa y core',
          focus: 'Movilidad, estabilidad de core y actividad ligera',
          regionMuscles: {MuscleGroupKey.core, MuscleGroupKey.cardio},
          slots: [coreSlot],
          isRecoveryDay: true,
        ),
        _DayBlueprint(
          title: 'Empuje B',
          focus: 'Pecho inclinado, deltoide lateral y tríceps',
          regionMuscles: {
            MuscleGroupKey.pecho,
            MuscleGroupKey.hombros,
            MuscleGroupKey.triceps,
          },
          slots: [
            chestIncline,
            chestFlat,
            latDelt,
            chestIso,
            tricepsSlot,
            vertPush,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.pecho: [chestIso],
            MuscleGroupKey.hombros: [latDelt],
            MuscleGroupKey.triceps: [tricepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Tirón B',
          focus: 'Espalda (grosor), trapecio/posterior y bíceps',
          regionMuscles: {
            MuscleGroupKey.espalda,
            MuscleGroupKey.hombros,
            MuscleGroupKey.biceps,
          },
          slots: [
            horizPull,
            vertPull,
            rearDelt,
            bicepsSlot,
            coreSlot,
            backIso,
          ],
          extraPrioritySlots: {
            MuscleGroupKey.espalda: [backIso],
            MuscleGroupKey.biceps: [bicepsSlot],
          },
        ),
        _DayBlueprint(
          title: 'Pierna B',
          focus: 'Glúteos, isquiotibiales, cuádriceps y abdomen',
          regionMuscles: {
            ..._lowerMuscles,
            MuscleGroupKey.core,
          },
          slots: [
            gluteOrHinge,
            quadComp,
            postIso,
            quadIso,
            coreSlot,
            calvesSlot,
          ],
          extraPrioritySlots: lowerExtras,
        ),
      ],
    };
  }
}
