import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import '../models/workout_session.dart';
import 'exercise_catalog.dart';

String normalized(String value) => value
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .replaceAll('ñ', 'n')
    .replaceAll(RegExp(r'[\u0300-\u036f]'), '');

bool noLimitation(String value) => const {
  '',
  'ninguna',
  'ninguno',
  'ninguna indicada',
  'no',
  'sin lesiones',
  'sin limitaciones',
  'sin molestias',
  'sin dolor',
  'no tengo lesiones',
  'no tengo limitaciones',
  'no tengo molestias',
  'no tengo dolor',
  'no me duele nada',
}.contains(normalized(value).trim().replaceFirst(RegExp(r'[.!]+$'), ''));

// La persona confirma movimientos concretos. Nunca se infiere permiso de una lesión.
const kneeOptions = {
  'seated_hip_abduction_machine': 'Abducción sentada en máquina',
  'glute_extension_machine': 'Extensión de glúteo en máquina',
  'leg_press_calf_raise': 'Elevación de talones en prensa',
};

String kneeTag(String label) => 'Tolerado: $label';

const movementOptions = <String, Map<String, String>>{
  'Rodilla sensible': kneeOptions,
  'Espalda baja': {
    'seated_row': 'Remo sentado en polea',
    'pallof_press': 'Press Pallof',
    'cable_glute_kickback': 'Patada de glúteo en polea',
  },
  'Hombro sensible': {
    'seated_row': 'Remo sentado en polea',
    'preacher_curl_machine': 'Curl predicador bilateral en máquina',
    'tricep_extension_machine': 'Extensión de tríceps en máquina',
  },
  'Cuello': {
    'leg_curl': 'Curl femoral',
    'leg_extension_bilateral': 'Extensión de cuádriceps bilateral',
    'seated_hip_abduction_machine': 'Abducción sentada en máquina',
    'leg_press_calf_raise': 'Elevación de talones en prensa',
    'preacher_curl_machine': 'Curl predicador bilateral en máquina',
    'tricep_extension_machine': 'Extensión de tríceps en máquina',
  },
  'Muñeca': {
    'seated_row': 'Remo sentado en polea',
    'preacher_curl_machine': 'Curl predicador bilateral en máquina',
    'tricep_extension_machine': 'Extensión de tríceps en máquina',
    'pallof_press': 'Press Pallof',
  },
};

String movementTag(String zone, String label) => zone == 'Rodilla sensible'
    ? kneeTag(label)
    : 'Tolerado $zone: $label';

final movementTagOwners = {
  for (final entry in movementOptions.entries)
    for (final label in entry.value.values)
      normalized(movementTag(entry.key, label)): normalized(entry.key),
};

Set<String> limitationParts(String raw) => normalized(raw)
    .split(RegExp(r'[,;\n]+')).map((s) => s.trim()).toSet();

final optionsByZone = {
  for (final entry in movementOptions.entries)
    normalized(entry.key): {
      for (final item in entry.value.entries)
        item.key: normalized(movementTag(entry.key, item.value)),
    },
};

bool _isSquat(WorkoutExercise e) =>
    normalized(e.name).contains('sentadilla') ||
    RegExp(r'(^|_)squat($|_)').hasMatch(e.id) && !e.id.contains('calf');

bool _usesImpact(WorkoutExercise e) =>
    e.id == 'treadmill_run' ||
    RegExp(
      r'salto|jump|pliometr',
    ).hasMatch(normalized('${e.name} ${e.movementPattern}'));

const _needsApparatus = {
  'pull_ups',
  'parallel_dips',
  'hyperextension_45',
  'hyperextension_hip_extension',
  'elevated_push_ups',
};

class PlanIssue {
  const PlanIssue(this.code, this.path, this.message);
  final String code, path, message;
  @override
  String toString() => '$path: $message';
}

class WorkoutDurationEstimator {
  const WorkoutDurationEstimator();
  int exerciseSeconds(WorkoutExercise e) => e.type == 'cardio'
      ? e.minReps * 60
      : e.sets * (e.maxReps * 4 + 10) + (e.sets - 1) * e.restSeconds;
  int daySeconds(WorkoutDay day) {
    final warmupSeconds = (day.warmupMinutes != null && day.warmupMinutes! > 0)
        ? day.warmupMinutes! * 60
        : 300;
    return warmupSeconds +
        day.exercises.fold<int>(0, (sum, e) => sum + exerciseSeconds(e) + 45);
  }

  int minutes(WorkoutDay day) => (daySeconds(day) / 60).ceil();
}

RegExp negatedPreferencePattern(String targetPattern) => RegExp(
  r'\b(?:sin|no|evitar|nada de)\s+(?:(?:hacer|usar|quiero|me gusta\w*)\s+)*(?:el\s+|la\s+|los\s+|las\s+)?(?:' +
      targetPattern +
      r')\b',
);

bool hasNegatedPreference(String normalizedPreferences, String targetPattern) =>
    negatedPreferencePattern(targetPattern).hasMatch(normalizedPreferences);

bool painReport(String text) =>
    RegExp(
      r'\b(duele\w*|duelen|me duele|me dolio|esguince|desgarro|no puedo levantar|no puedo mover|no puedo cargar|me operaron|dolor\w*|molest\w*|lesion\w*|lastim\w*|pinchazo\w*|operad\w*|cirugia|fractura\w*|tendinitis|hernia\w*|inflam\w*|no puedo hacer|tengo prohibido)\b',
    ).hasMatch(
      normalized(text).replaceAll(
        RegExp(
          r'\b(?:(?:sin|no tengo) (?:dolor|molestias|lesiones)|no me duele nada|(?:ya )?no me duele(?:n)?(?=\s*(?:[.,;!?]|$)|\s+(?:el|la|los|las)\b))\b',
        ),
        '',
      ),
    );

bool allowedExercise(WorkoutExercise e, TrainingProfile profile) {
  if (ExerciseCatalog.isExcluded(
    id: e.id,
    catalogId: e.catalogId,
    name: e.name,
  )) {
    return false;
  }
  final limitations = normalized(profile.limitations).trim();
  final pattern = e.movementPattern ?? '';
  final muscles = normalized(
    [
      e.name,
      e.muscleGroup,
      ...e.primaryMuscles,
      ...e.secondaryMuscles,
    ].join(' '),
  );
  final upper =
      RegExp('push|pull|elbow|shoulder|shrug').hasMatch(pattern) ||
      RegExp(
        'pecho|brazo|biceps|triceps|hombro|deltoide|dorsal',
      ).hasMatch(muscles);
  final lower =
      RegExp(
        'squat|lunge|knee|hip_|hinge|plantar|cardio|ankle',
      ).hasMatch(pattern) ||
      RegExp('pierna|glute|cuadriceps|pantorrilla|isquio').hasMatch(muscles);
  if (!noLimitation(limitations)) {
    final parts = limitationParts(limitations);
    for (final part in parts) {
      if (noLimitation(part)) continue;
      final owner = movementTagOwners[part];
      if (owner != null) {
        if (!parts.contains(owner)) return false;
        continue;
      }
      if (part.startsWith('tolerado ')) return false;
      // Una confirmación solo resuelve su zona. Seguir comprobando el resto.
      final requiredTag = optionsByZone[part]?[e.id];
      if (requiredTag != null || part == 'cuello') {
        if (requiredTag == null || !parts.contains(requiredTag)) return false;
        continue;
      }
      if (RegExp(r'^(?:no puedo (?:hacer|realizar)|evitar|sin) (?:las )?sentadillas?[.!]?$').hasMatch(part)) {
        if (_isSquat(e) || pattern == 'squat' || pattern == 'belt_squat') return false;
        continue;
      }
      if (part == 'rodilla sensible' && lower) {
        final label = kneeOptions[e.id];
        if (label == null || !limitations.split(RegExp(r'[,;\n]+')).any(
          (v) => v.trim() == normalized(kneeTag(label)),
        )) {
          return false;
        }
        continue;
      }
      if (RegExp(r'^(?:evitar|sin) (?:saltos|impacto)$').hasMatch(part)) {
        if (_usesImpact(e)) return false;
        continue;
      }
      if (RegExp(
        'fractura|cirugia|operad|agud|intens|severo|hernia|desgarro|esguince|postoperatorio|prohibid|no puedo|evitar|cervical',
      ).hasMatch(part)) {
        return false;
      }
      final arm = RegExp(
        'hombro|manguito|codo|muneca|brazo|mano|clavicula|pectoral',
      ).hasMatch(part);
      final leg = RegExp(
        r'rodilla|menisco|rotula|tobillo|cadera|pierna|pie\b|talon|femoral|cuadriceps|gluteo|isquio',
      ).hasMatch(part);
      final spine = RegExp('lumbar|espalda|columna|lumbalgia').hasMatch(part);
      if ((!arm && !leg && !spine) ||
          (arm &&
              (upper ||
                  e.equipment == 'barbell' ||
                  e.equipment == 'dumbbell')) ||
          (leg && lower)) {
        return false;
      }
      if (spine &&
          (const {'barbell', 'smith', 'smith_machine'}.contains(normalized(e.equipment ?? '')) ||
           RegExp(
                'hinge|core_flexion|core_rotation|vertical_push|shrug',
              ).hasMatch(pattern) ||
              RegExp(
                'hiperextension|superman|barra|smith',
              ).hasMatch(muscles))) {
        return false;
      }
    }
  }
  if (limitations.contains('rodilla') &&
      [
        'squat',
        'lunge',
        'knee_flexion',
        'cardio',
      ].contains(e.movementPattern)) {
    return false;
  }
  if (limitations.contains('hombro') &&
      ['vertical_push', 'shoulder_abduction'].contains(e.movementPattern)) {
    return false;
  }
  if ((limitations.contains('lumbar') ||
          limitations.contains('espalda') ||
          limitations.contains('columna')) &&
      (e.movementPattern == 'hinge' ||
          e.movementPattern == 'hinge_pull' ||
          e.id == 'squat_barbell' ||
          e.id == 'front_squat_barbell' ||
          e.id == 'sumo_squat_barbell' ||
          e.id == 'barbell_split_squat' ||
          e.id == 'barbell_row' ||
          e.id == 'rack_pull' ||
          e.id == 'deadlift_conventional' ||
          e.id == 'deadlift_sumo')) {
    return false;
  }
  final equipment = normalized(profile.equipment);
  final place = normalized(profile.trainingLocation);
  final home = place.contains('casa') || place.contains('aire libre');
  final preferences = normalized(profile.preferences);
  if (hasNegatedPreference(preferences, r'sentadillas?|squats?') &&
      _isSquat(e)) {
    return false;
  }
  if (hasNegatedPreference(preferences, r'press (?:militar|de hombros)') &&
      pattern == 'vertical_push') {
    return false;
  }
  if (hasNegatedPreference(preferences, 'cardio') && e.type == 'cardio') {
    return false;
  }
  if (hasNegatedPreference(preferences, r'correr|impacto|saltos|trotar') &&
      _usesImpact(e)) {
    return false;
  }
  if (hasNegatedPreference(preferences, r'mancuernas?') &&
      e.equipment == 'dumbbell') {
    return false;
  }
  if (hasNegatedPreference(preferences, r'maquinas?') &&
      e.equipment == 'machine') {
    return false;
  }
  if (hasNegatedPreference(preferences, r'barras?') &&
      e.equipment == 'barbell') {
    return false;
  }
  if (hasNegatedPreference(preferences, r'poleas?|cables?') &&
      e.equipment == 'cable') {
    return false;
  }
  final bodyweightOnly =
      equipment.contains('sin equipo') || equipment.contains('peso corporal');
  if (!home && !bodyweightOnly && ExerciseCatalog.isHomeOnly(id: e.id)) {
    return false;
  }
  if (e.equipment == 'bodyweight') {
    if ((home || equipment.contains('sin equipo')) &&
        _needsApparatus.contains(e.id)) {
      return false;
    }
    return true;
  }
  if (equipment.contains('sin equipo') || equipment.contains('peso corporal')) {
    return false;
  }
  if (equipment.contains('mancuerna') &&
      !equipment.contains('maquina') &&
      !equipment.contains('completo')) {
    return e.equipment == 'dumbbell';
  }
  if (home) return equipment.contains('mancuerna') && e.equipment == 'dumbbell';
  return true;
}

class WorkoutPlanValidator {
  WorkoutPlanValidator(this.catalog);
  final List<WorkoutExercise> catalog;
  List<PlanIssue> validate(
    WorkoutPlan plan, {
    TrainingProfile? profile,
    int? expectedDays,
  }) {
    final issues = <PlanIssue>[];
    void issue(String code, String path, String message) =>
        issues.add(PlanIssue(code, path, message));
    if (plan.days.isEmpty || plan.days.length > 7) {
      issue('days', 'plan', 'Elige entre 1 y 7 días.');
    }
    if (plan.plannedMinutes < 15 || plan.plannedMinutes > 240) {
      issue(
        'duration',
        'plan',
        'La duración debe estar entre 15 y 240 minutos.',
      );
    }
    if (plan.version < 1 || plan.block < 1 || plan.week < 1) {
      issue('version', 'plan', 'Versión, bloque y semana deben ser positivos.');
    }
    final days = <int>{};
    final known = {for (final e in catalog) e.stableId: e};
    for (final day in plan.days) {
      final path = 'Día ${day.dayNumber}';
      if (day.dayNumber < 1 || day.dayNumber > 7 || !days.add(day.dayNumber)) {
        issue('days', path, 'Número de día inválido o repetido.');
      }
      if (day.exercises.isEmpty) {
        issue('empty', path, 'Añade al menos un ejercicio.');
      }
      if (day.recommendedRecoveryHours != null &&
          (day.recommendedRecoveryHours! < 12 ||
              day.recommendedRecoveryHours! > 168)) {
        issue(
          'recovery',
          path,
          'El tiempo de recuperación debe estar entre 12 y 168 horas.',
        );
      }
      final ids = <String>{};
      for (final e in day.exercises) {
        final location = '$path / ${e.name}';
        if (ExerciseCatalog.isExcluded(
          id: e.id,
          catalogId: e.catalogId,
          name: e.name,
        )) {
          issue(
            'excluded',
            location,
            'El ejercicio fue retirado del catálogo oficial.',
          );
        }
        final canonical = known[e.stableId];
        if (canonical == null) {
          issue(
            'unknown_id',
            location,
            'El ejercicio no pertenece al catálogo.',
          );
        }
        if (!ids.add(e.stableId)) {
          issue('duplicate', location, 'El ejercicio está repetido.');
        }
        if (e.sets < 1 || e.sets > 6) {
          issue('sets', location, 'Usa entre 1 y 6 series.');
        }
        if (e.restSeconds < 0 ||
            e.restSeconds > 300 ||
            e.type != 'cardio' && e.restSeconds < 15) {
          issue(
            'rest',
            location,
            'Descanso fuera de rango (15–300 s; cardio puede usar 0).',
          );
        }
        if (e.minReps < 1 ||
            e.maxReps < e.minReps ||
            e.maxReps > 50 ||
            e.targetRir < 0 ||
            e.targetRir > 4) {
          issue('range', location, 'Rango de repeticiones o RIR inválido.');
        }
        if (canonical != null &&
            profile != null &&
            !allowedExercise(canonical, profile)) {
          issue(
            'limitation',
            location,
            'No es compatible con tu equipo o limitaciones registradas.',
          );
        }
        if (canonical != null &&
            (e.type != canonical.type ||
                e.movementPattern != canonical.movementPattern ||
                e.equipment != canonical.equipment)) {
          issue(
            'metadata',
            location,
            'Los metadatos no coinciden con el catálogo.',
          );
        }
      }
      if (const WorkoutDurationEstimator().minutes(day) > plan.plannedMinutes ||
          profile != null &&
              const WorkoutDurationEstimator().minutes(day) >
                  profile.minutesPerSession) {
        issue('duration', path, 'La sesión supera el tiempo disponible.');
      }
      final dayTotalSets = day.exercises.fold<int>(0, (s, e) => s + e.sets);
      final expNorm = profile == null ? '' : normalized(profile.experience);
      if (profile != null && expNorm.contains('princip') && dayTotalSets > 12) {
        issue('volume', path, 'El volumen inicial supera 12 series.');
      } else if (profile != null &&
          expNorm.contains('inter') &&
          dayTotalSets > 24) {
        issue('volume', path, 'El volumen diario supera 24 series.');
      } else if (dayTotalSets > 28) {
        issue('volume', path, 'El volumen diario supera 28 series.');
      }
    }
    if (profile != null && plan.days.length > profile.daysPerWeek) {
      issue('frequency', 'plan', 'La frecuencia supera tus días disponibles.');
    }
    if (expectedDays != null && plan.days.length != expectedDays) {
      issue(
        'frequency',
        'plan',
        'La rutina tiene ${plan.days.length} días y se solicitaron $expectedDays.',
      );
    }
    return issues;
  }
}

enum ProgressionKind { increase, maintain, reduce, stop }

class ProgressionSuggestion {
  const ProgressionSuggestion(this.kind, this.message, {this.weightKg});
  final ProgressionKind kind;
  final String message;
  final double? weightKg;
}

class WorkoutProgression {
  const WorkoutProgression();
  ProgressionSuggestion suggest(
    WorkoutExercise prescription,
    ExerciseResult? previous,
  ) {
    if (previous?.discomfort ?? false) {
      return const ProgressionSuggestion(
        ProgressionKind.stop,
        'Detén el ejercicio si hay dolor. Consulta a un profesional si persiste o es intenso.',
      );
    }
    final sets =
        previous?.sets.where((s) => s.completed && !s.warmup).toList() ?? [];
    if (sets.isEmpty) {
      return const ProgressionSuggestion(
        ProgressionKind.maintain,
        'Empieza con una carga cómoda; deja 2–3 repeticiones posibles.',
      );
    }
    final weight = sets.last.weightKg;
    if (sets.any((s) => s.repetitions < prescription.minReps)) {
      return ProgressionSuggestion(
        ProgressionKind.reduce,
        'Reduce la carga aproximadamente un 10 % y revisa la técnica.',
        weightKg: (weight * .9 * 10).round() / 10,
      );
    }
    if (sets.length >= prescription.sets &&
        sets.every(
          (s) => s.repetitions >= prescription.maxReps && s.rir >= 2,
        )) {
      return ProgressionSuggestion(
        ProgressionKind.increase,
        'Puedes subir la carga un 2,5 %; conserva series y frecuencia.',
        weightKg: (weight * 1.025 * 10).round() / 10,
      );
    }
    return ProgressionSuggestion(
      ProgressionKind.maintain,
      'Mantén la carga y las series; completa el rango con control.',
      weightKg: weight,
    );
  }
}
