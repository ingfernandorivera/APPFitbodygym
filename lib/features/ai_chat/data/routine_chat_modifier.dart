import 'dart:convert';

import '../../assessment/models/training_profile.dart';
import '../../training/data/exercise_catalog.dart';
import '../../training/data/split_planner.dart';
import '../../training/data/trainer_alternatives.dart';
import '../../training/data/training_rules.dart';
import '../../training/models/workout_plan.dart';
import '../../training/models/workout_session.dart';
import '../models/ai_chat_response.dart';
import 'workout_proposal_validator.dart';

enum ChatIntentKind {
  painReport,
  temporaryTodayTime,
  temporaryWeekDays,
  applyTemporaryWeekDays,
  temporaryMachineBusy,
  permanentReplaceExercise,
  permanentReplaceMuscleGroup,
  permanentBoostPriority,
  other,
}

class ChatModificationIntent {
  const ChatModificationIntent({
    required this.kind,
    this.requestedMinutes,
    this.requestedDays,
    this.dayNumber,
    this.muscles = const [],
    this.targetQuery,
    this.replacementQuery,
  });

  final ChatIntentKind kind;
  final int? requestedMinutes;
  final int? requestedDays;
  final int? dayNumber;
  final List<String> muscles;
  final String? targetQuery;
  final String? replacementQuery;
}

/// Motor determinista para clasificar y ejecutar modificaciones inteligentes
/// mediante el chat (Punto 8), distinguiendo entre reportes de dolor, cambios
/// temporales, modificaciones permanentes quirúrgicas y consultas generales.
class RoutineChatModifier {
  RoutineChatModifier({
    List<WorkoutExercise>? catalog,
    DateTime Function()? clock,
  }) : catalog = catalog ?? ExerciseCatalog.exercises,
       clock = clock ?? DateTime.now;

  final List<WorkoutExercise> catalog;
  final DateTime Function() clock;

  static const _stopWords = <String>{
    'el',
    'la',
    'los',
    'las',
    'un',
    'una',
    'unos',
    'unas',
    'de',
    'del',
    'al',
    'en',
    'con',
    'sin',
    'por',
    'para',
    'mi',
    'mis',
    'tu',
    'su',
    'y',
    'o',
    'a',
    'que',
    'es',
    'esta',
    'este',
    'esto',
    'estan',
    'solo',
    'solamente',
    'unicamente',
    'quiero',
    'necesito',
    'puedo',
    'podemos',
    'puedes',
    'me',
    'se',
    'lo',
    'le',
    'cambia',
    'cambiame',
    'cambiar',
    'sustituye',
    'sustituime',
    'sustituir',
    'reemplaza',
    'reemplazame',
    'reemplazar',
    'quita',
    'quitame',
    'quitar',
    'saca',
    'sacame',
    'sacar',
    'rotar',
    'rota',
    'ejercicio',
    'ejercicios',
    'maquina',
    'equipo',
    'ocupada',
    'ocupado',
    'ocupadas',
    'ocupados',
    'dia',
    'rutina',
    'plan',
    'hoy',
    'otro',
    'otra',
    'diferente',
    'distinto',
    'distinta',
    'no',
    'hay',
    'libre',
    'tengo',
    'favor',
    'porfa',
  };

  static const _wordNumbers = <String, int>{
    'un': 1,
    'uno': 1,
    'una': 1,
    'dos': 2,
    'tres': 3,
    'cuatro': 4,
    'cinco': 5,
    'seis': 6,
    'siete': 7,
  };

  static bool _hasPlanExercises(WorkoutPlan? plan) =>
      plan != null && plan.days.any((d) => d.exercises.isNotEmpty);

  static int? requestedDays(String text) {
    final normText = normalized(text);
    final digitMatch = RegExp(r'\b([1-7])\s*dias?\b').firstMatch(normText);
    if (digitMatch != null) return int.tryParse(digitMatch.group(1)!);
    final wordMatch = RegExp(
      r'\b(un|uno|una|dos|tres|cuatro|cinco|seis|siete)\s*dias?\b',
    ).firstMatch(normText);
    if (wordMatch != null) return _wordNumbers[wordMatch.group(1)!];
    return null;
  }

  static int? _extractMinutes(String normText) {
    final minMatch = RegExp(
      r'\b(\d{1,3})\s*(?:min|mins|minuto|minutos)\b',
    ).firstMatch(normText);
    if (minMatch != null) {
      final value = int.tryParse(minMatch.group(1)!);
      if (value != null && value >= 0 && value <= 240) return value;
    }
    if (normText.contains('media hora')) return 30;
    if (normText.contains('una hora')) return 60;
    return null;
  }

  static int? _extractDayNumber(String normText) {
    final match = RegExp(r'\bdia\s+([1-7])\b').firstMatch(normText);
    if (match != null) return int.tryParse(match.group(1)!);
    return null;
  }

  static List<String> extractMuscles(String text) {
    final norm = normalized(text);
    final result = <String>[];
    void add(String label) {
      if (!result.contains(label)) result.add(label);
    }

    if (RegExp(r'\b(pecho|pectoral|pectorales)\b').hasMatch(norm)) {
      add('Pecho');
    }
    if (RegExp(
      r'\b(pierna|piernas|cuadriceps|isquio|isquios|isquiotibiales|femoral|femorales|pantorrilla|pantorrillas|gemelo|gemelos)\b',
    ).hasMatch(norm)) {
      add('Piernas');
    }
    if (RegExp(r'\b(espalda|dorsal|dorsales)\b').hasMatch(norm)) {
      add('Espalda');
    }
    if (RegExp(r'\b(hombro|hombros|deltoide|deltoides)\b').hasMatch(norm)) {
      add('Hombros');
    }
    if (RegExp(r'\b(brazo|brazos)\b').hasMatch(norm)) add('Brazos');
    if (RegExp(r'\bbiceps\b').hasMatch(norm)) add('Bíceps');
    if (RegExp(r'\btriceps\b').hasMatch(norm)) add('Tríceps');
    if (RegExp(r'\b(gluteo|gluteos)\b').hasMatch(norm)) add('Glúteos');
    if (RegExp(r'\b(abdomen|abdominales|core)\b').hasMatch(norm)) add('Core');
    return result;
  }

  static Set<MuscleGroupKey> _muscleKeysForLabels(List<String> labels) {
    final keys = <MuscleGroupKey>{};
    for (final label in labels) {
      switch (label) {
        case 'Pecho':
          keys.add(MuscleGroupKey.pecho);
        case 'Espalda':
          keys.add(MuscleGroupKey.espalda);
        case 'Piernas':
          keys.addAll(const [
            MuscleGroupKey.cuadriceps,
            MuscleGroupKey.isquiotibiales,
            MuscleGroupKey.gluteos,
            MuscleGroupKey.pantorrillas,
          ]);
        case 'Hombros':
          keys.add(MuscleGroupKey.hombros);
        case 'Bíceps':
          keys.add(MuscleGroupKey.biceps);
        case 'Tríceps':
          keys.add(MuscleGroupKey.triceps);
        case 'Brazos':
          keys.addAll(const [MuscleGroupKey.biceps, MuscleGroupKey.triceps]);
        case 'Glúteos':
          keys.add(MuscleGroupKey.gluteos);
        case 'Core':
          keys.add(MuscleGroupKey.core);
      }
    }
    return keys;
  }

  static List<String> _tokens(String value) => normalized(value)
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.length >= 2 && !_stopWords.contains(t))
      .toList();

  static int _matchScore(String query, WorkoutExercise ex) {
    final qNorm = normalized(
      query,
    ).replaceAll(RegExp(r'[^a-z0-9\s]'), ' ').trim();
    final eNorm = normalized(
      ex.name,
    ).replaceAll(RegExp(r'[^a-z0-9\s]'), ' ').trim();
    if (qNorm.isEmpty || eNorm.isEmpty) return 0;
    if (qNorm == eNorm) return 100;

    final qTokens = _tokens(query);
    if (qTokens.isEmpty) return 0;
    final eTokens = _tokens(ex.name).toSet();

    var score = 0;
    if (eNorm.contains(qNorm) && qNorm.length >= 4) score += 20;
    if (qNorm.contains(eNorm) && eNorm.length >= 4) score += 20;

    for (final qt in qTokens) {
      if (eTokens.contains(qt)) {
        score += 12;
      } else if (eTokens.any(
        (et) =>
            (et.length >= 4 && qt.length >= 4) &&
            (et.startsWith(qt) || qt.startsWith(et)),
      )) {
        score += 7;
      }
    }
    if (qTokens.length >= 2 &&
        qTokens.every((qt) => eTokens.any((et) => et == qt || et.startsWith(qt)))) {
      score += 10;
    }
    return score;
  }

  static ChatModificationIntent classifyIntent(
    String text, {
    WorkoutPlan? activePlan,
    List<String> previousUserTexts = const [],
  }) {
    final norm = normalized(text).trim();
    if (norm.isEmpty) {
      return const ChatModificationIntent(kind: ChatIntentKind.other);
    }

    // 1. Reporte de dolor (prioridad máxima de seguridad)
    if (painReport(text)) {
      return const ChatModificationIntent(kind: ChatIntentKind.painReport);
    }

    // 2. Máquina o equipo ocupado (cambio temporal)
    final machineBusy = RegExp(
      r'\b(maquina|equipo|polea|banco|prensa|smith|hack|pec deck|barra)\b.{0,35}\bocupad\w*|\b(esta|estan)\s+ocupad\w*|\bno\s+(?:esta|hay)\s+libre\b|\bocupad[oa]s?\b.{0,20}\b(maquina|equipo|polea|banco|prensa|smith)\b',
    ).hasMatch(norm);
    if (machineBusy) {
      return ChatModificationIntent(
        kind: ChatIntentKind.temporaryMachineBusy,
        targetQuery: text,
      );
    }

    // 3. Tiempo reducido solo para hoy (cambio temporal)
    final todayRef = RegExp(
      r'\b(hoy|solo hoy|unicamente hoy|esta sesion|sesion de hoy|express)\b',
    ).hasMatch(norm);
    final minutes = _extractMinutes(norm);
    if (todayRef && minutes != null) {
      return ChatModificationIntent(
        kind: ChatIntentKind.temporaryTodayTime,
        requestedMinutes: minutes,
      );
    }

    // 4. Aplicación explícita de semana temporal
    final applyWeek = RegExp(
      r'\b(aplicar|aplicala|aplicalo|guarda|guardar)\s+(?:para\s+)?esta\s+semana\b',
    ).hasMatch(norm);
    if (applyWeek) {
      var days = requestedDays(norm);
      if (days == null) {
        for (final prev in previousUserTexts.reversed) {
          final prevNorm = normalized(prev);
          if (prevNorm.contains('esta semana')) {
            days = requestedDays(prevNorm);
            if (days != null) break;
          }
        }
      }
      return ChatModificationIntent(
        kind: ChatIntentKind.applyTemporaryWeekDays,
        requestedDays: days,
      );
    }

    // 5. Días reducidos solo para esta semana (cambio temporal)
    final thisWeekRef = RegExp(
      r'\b(esta semana|por esta semana|solo esta semana|unicamente esta semana)\b',
    ).hasMatch(norm);
    final days = requestedDays(norm);
    if (thisWeekRef && days != null) {
      return ChatModificationIntent(
        kind: ChatIntentKind.temporaryWeekDays,
        requestedDays: days,
      );
    }

    final hasExercises = _hasPlanExercises(activePlan);
    final muscles = extractMuscles(text);

    // 6. Sustitución de ejercicios de un grupo muscular conservando el resto
    final replaceGroupPhrase = RegExp(
      r'\b(?:mantener|conservar)\s+(?:mi\s+|la\s+)?rutina\b.{0,45}\b(?:cambi\w*|sustit\w*|reemplaz\w*|rotar|rota)\b|\b(?:solo|solamente|unicamente)\s+los\s+ejercicios\s+de\b|\b(?:cambiar|cambiame|cambia|rotar|rota|sustituir|sustituye|sustituime|reemplazar|reemplaza|reemplazame)\s+(?:todos\s+)?los\s+ejercicios\s+de\b',
    ).hasMatch(norm);
    if (hasExercises && muscles.isNotEmpty && replaceGroupPhrase) {
      return ChatModificationIntent(
        kind: ChatIntentKind.permanentReplaceMuscleGroup,
        muscles: muscles,
      );
    }

    // 7. Sustitución puntual de un ejercicio
    final replaceVerb = RegExp(
      r'\b(cambiame|cambia|cambiar|sustituye|sustituime|sustituir|reemplaza|reemplazame|reemplazar|quitame|quita|quitar|sacame|saca|sacar)\b',
    ).hasMatch(norm);
    if (replaceVerb && hasExercises) {
      final isExplicitSingleExercise = RegExp(
        r'\b(el\s+ejercicio|solamente\s+el|solamente\s+la|solo\s+el|solo\s+la|unicamente\s+el|unicamente\s+la)\b',
      ).hasMatch(norm);
      final mentionsWholeRoutine = RegExp(
        r'\b(toda\s+la\s+rutina|mi\s+rutina|la\s+rutina|nueva\s+rutina)\b',
      ).hasMatch(norm);
      final isBroadFocusChange = RegExp(
        r'\b(enfocad[oa]|enfasis)\b',
      ).hasMatch(norm);

      String rawTarget = text;
      String? replacementQuery;
      final porMatch = RegExp(
        r'\bpor\b\s+(.+)$',
        caseSensitive: false,
      ).firstMatch(text);
      if (porMatch != null) {
        final tail = porMatch.group(1)!.replaceAll(RegExp(r'[.?!]+$'), '').trim();
        final tailNorm = normalized(tail);
        if (tail.isNotEmpty &&
            tailNorm != 'favor' &&
            tailNorm != 'esta semana' &&
            !RegExp(r'^(un|una|el|la)\s+(otro|otra)').hasMatch(tailNorm)) {
          replacementQuery = tail;
          rawTarget = text.substring(0, porMatch.start).trim();
        }
      }

      // Evitar capturar frases genéricas de reemplazo de grupo muscular ya tratadas o rediseño completo
      final hasMatchInPlan = activePlan!.days
          .expand((d) => d.exercises)
          .any((ex) => _matchScore(rawTarget, ex) >= 12);

      if ((isExplicitSingleExercise || (hasMatchInPlan && !mentionsWholeRoutine)) &&
          !isBroadFocusChange) {
        return ChatModificationIntent(
          kind: ChatIntentKind.permanentReplaceExercise,
          dayNumber: _extractDayNumber(norm),
          targetQuery: rawTarget,
          replacementQuery: replacementQuery,
        );
      }
    }

    // 8. Prioridad muscular conservando la rutina activa
    final boostPriority = RegExp(
      r'\b(prioridad|priorizar|priorice|priorices|mas\s+protagonismo)\b',
    ).hasMatch(norm);
    if (hasExercises && muscles.isNotEmpty && boostPriority) {
      return ChatModificationIntent(
        kind: ChatIntentKind.permanentBoostPriority,
        muscles: muscles,
      );
    }

    return const ChatModificationIntent(kind: ChatIntentKind.other);
  }

  /// Guía segura ante reportes de dolor indicando qué ejercicios de la rutina
  /// activa conviene pausar hoy sin generar propuestas automáticas.
  String buildPainGuidance(
    String text, {
    WorkoutPlan? activePlan,
    TrainingProfile? profile,
  }) {
    final norm = normalized(text);
    final zones = <String>[];
    void addZone(String label) {
      if (!zones.contains(label)) zones.add(label);
    }

    if (norm.contains('rodilla')) addZone('rodilla');
    if (norm.contains('hombro')) addZone('hombro');
    if (RegExp(r'\b(lumbar|espalda baja|columna|lumbalgia)\b').hasMatch(norm)) {
      addZone('lumbar');
    }
    if (norm.contains('codo')) addZone('codo');
    if (norm.contains('muneca')) addZone('muñeca');
    if (norm.contains('tobillo')) addZone('tobillo');
    if (norm.contains('cadera')) addZone('cadera');
    if (RegExp(r'\b(cuello|cervical)\b').hasMatch(norm)) addZone('cuello');

    final affected = <String>[];
    if (activePlan != null && zones.isNotEmpty) {
      final zoneProfile = (profile ??
              const TrainingProfile(
                weightKg: 70,
                heightCm: 170,
                age: 30,
                goal: 'Salud',
                experience: 'Intermedio',
                daysPerWeek: 3,
                minutesPerSession: 60,
                preferences: '',
                limitations: '',
                equipment: 'Gimnasio completo',
              ))
          .copyWith(limitations: zones.join(', '));
      final seen = <String>{};
      for (final ex in activePlan.days.expand((d) => d.exercises)) {
        if (!seen.add(ex.stableId)) continue;
        if (!allowedExercise(ex, zoneProfile)) {
          affected.add(ex.name);
        }
      }
    }

    final buffer = StringBuffer(
      'Pausá el movimiento que provoca dolor.',
    );
    if (affected.isNotEmpty) {
      final listed = affected.take(5).join(', ');
      buffer.write(
        '\n\nPor tu reporte${zones.isNotEmpty ? ' (${zones.join(', ')})' : ''}, conviene pausar hoy en tu rutina actual: $listed${affected.length > 5 ? ' y otros movimientos similares' : ''}.',
      );
    }
    buffer.write(
      '\n\nConsultá con un profesional de salud y actualizá las limitaciones de tu evaluación en Editar evaluación antes de cambiar la rutina. Tu plan actual no se modificó.',
    );
    return buffer.toString();
  }

  WorkoutDay _pendingDayForToday(
    WorkoutPlan plan,
    List<WorkoutSession> history,
  ) {
    if (plan.days.isEmpty) {
      return const WorkoutDay(
        dayNumber: 1,
        title: 'Día 1',
        focus: 'General',
        exercises: [],
      );
    }
    final now = clock();
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final completedThisWeek = history
        .where(
          (s) =>
              s.completedExercises > 0 &&
              !s.completedAt.isBefore(monday) &&
              (s.planId == plan.id ||
                  (s.planId == null && s.planName == plan.name)),
        )
        .map((s) => s.dayNumber)
        .toSet();
    return plan.days
            .where((d) => !completedThisWeek.contains(d.dayNumber))
            .firstOrNull ??
        plan.days.first;
  }

  /// Condensa temporalmente la sesión pendiente de hoy sin alterar la rutina guardada.
  AiChatResponse buildTodayExpressPlan({
    required WorkoutPlan activePlan,
    required int availableMinutes,
    required List<WorkoutSession> history,
    required TrainingProfile profile,
  }) {
    final targetMinutes = availableMinutes < profile.minutesPerSession
        ? availableMinutes
        : profile.minutesPerSession;
    if (targetMinutes < 15) {
      return const AiChatResponse(
        reply:
            'La versión exprés requiere al menos 15 minutos. Tu rutina sigue igual.',
        action: AiWorkoutAction(type: AiActionType.answer),
      );
    }
    final pending = _pendingDayForToday(activePlan, history);
    final compatible = <WorkoutExercise>[];
    for (final item in pending.exercises) {
      final canonical = catalog
          .where((e) => e.stableId == item.stableId && e.id == item.id)
          .firstOrNull;
      if (canonical != null && allowedExercise(canonical, profile)) {
        compatible.add(
          canonical.copyWith(
            sets: item.sets,
            targetMin: item.minReps,
            targetMax: item.maxReps,
            restSeconds: item.restSeconds,
            targetRir: item.targetRir,
          ),
        );
      }
    }
    if (compatible.isEmpty ||
        (compatible.length < pending.exercises.length &&
            compatible.every((e) => e.type == 'cardio'))) {
      return const AiChatResponse(
        reply:
            'La sesión pendiente ya no es compatible con tu evaluación. Revisá tus limitaciones con el entrenador antes de continuar. Tu rutina sigue igual.',
        action: AiWorkoutAction(type: AiActionType.answer),
      );
    }
    // Si el plan anterior acumulaba variantes del mismo movimiento, reconstruir
    // solo la sesión temporal desde el catálogo filtrado y la duración real.
    final rebuild = compatible.map(SplitPlanner.redundancyFamily).toSet().length != compatible.length ||
        compatible.where(SplitPlanner.isChestPress).length > 1 ||
        (compatible.length < 2 && pending.exercises.length >= 2);
    if (rebuild) {
      try {
        final replacement = SplitPlanner(catalog: catalog, clock: clock)
            .generate(profile.copyWith(minutesPerSession: targetMinutes), history: history);
        if (pending.dayNumber < 1 || pending.dayNumber > replacement.days.length) {
          throw StateError('Día fuera del plan');
        }
        final day = replacement.days[pending.dayNumber - 1];
        compatible
          ..clear()
          ..addAll(day.exercises);
      } on StateError {
        return const AiChatResponse(
          reply: 'No encontré una sesión variada compatible con tu evaluación. Revisá el plan con tu entrenador.',
          action: AiWorkoutAction(type: AiActionType.answer),
        );
      }
    }
    final families = <String>{};
    var hasPress = false;
    compatible.removeWhere((e) {
      if (!families.add(SplitPlanner.redundancyFamily(e))) return true;
      if (!SplitPlanner.isChestPress(e)) return false;
      if (hasPress) return true;
      hasPress = true;
      return false;
    });
    if (compatible.isEmpty || (rebuild && compatible.length < 2)) {
      return const AiChatResponse(
        reply: 'No hay suficientes ejercicios compatibles y distintos. Revisá tu evaluación con el entrenador.',
        action: AiWorkoutAction(type: AiActionType.answer),
      );
    }
    final sourceDay = pending.copyWith(
      exercises: compatible,
      title: !rebuild && compatible.length == pending.exercises.length
          ? pending.title
          : 'Sesión adaptada',
    );
    final estimator = const WorkoutDurationEstimator();
    final warmupMinutes = targetMinutes <= 25 ? 3 : 4;

    final ordered = [
      ...sourceDay.exercises.where((e) => e.compound),
      ...sourceDay.exercises.where((e) => !e.compound),
    ];
    final working = List<WorkoutExercise>.of(ordered);
    final omitted = <WorkoutExercise>[];

    WorkoutDay buildDay() {
      final candidate = sourceDay.copyWith(
        warmupMinutes: warmupMinutes,
        exercises: working,
      );
      return candidate.copyWith(estimatedMinutes: estimator.minutes(candidate));
    }

    // 1. Reducir descansos ligeramente si excede el tiempo
    if (estimator.minutes(buildDay()) > targetMinutes) {
      for (var i = 0; i < working.length; i++) {
        final e = working[i];
        if (e.type == 'cardio') continue;
        final cap = e.compound ? 75 : 45;
        if (e.restSeconds > cap) {
          working[i] = e.copyWith(restSeconds: cap);
        }
      }
    }

    // 2. Recortar series progresivamente (primero aislados, luego compuestos)
    while (estimator.minutes(buildDay()) > targetMinutes) {
      var reduced = false;
      for (var i = working.length - 1; i >= 0; i--) {
        final e = working[i];
        if (e.type == 'cardio') continue;
        final minSets = e.compound ? 2 : 1;
        if (e.sets > minSets) {
          working[i] = e.copyWith(sets: e.sets - 1);
          reduced = true;
          if (estimator.minutes(buildDay()) <= targetMinutes) break;
        }
      }
      if (!reduced) break;
    }

    // 3. Recortar ejercicios secundarios desde el final conservando al menos 2 clave
    while (estimator.minutes(buildDay()) > targetMinutes && working.length > 2) {
      omitted.add(working.removeLast());
    }

    // 4. Ajuste extra de series en caso extremo para caber en <= targetMinutes
    while (estimator.minutes(buildDay()) > targetMinutes) {
      var reduced = false;
      for (var i = working.length - 1; i >= 0; i--) {
        final e = working[i];
        if (e.type == 'cardio' && e.minReps > 5) {
          working[i] = e.copyWith(targetMin: 5, targetMax: 5);
          reduced = true;
          break;
        }
        if (e.sets > 1) {
          working[i] = e.copyWith(sets: e.sets - 1);
          reduced = true;
          break;
        }
      }
      if (!reduced) break;
    }

    final expressDay = buildDay();
    if (estimator.minutes(expressDay) > targetMinutes) {
      return const AiChatResponse(
        reply:
            'La sesión pendiente no cabe en el tiempo disponible. Tu rutina sigue igual.',
        action: AiWorkoutAction(type: AiActionType.answer),
      );
    }
    final lines = expressDay.exercises
        .map(
          (e) => e.type == 'cardio'
              ? '• ${e.name}: ${e.minReps} min'
              : '• ${e.name}: ${e.sets}×${e.minReps}–${e.maxReps} (descanso ${e.restSeconds}s)',
        )
        .join('\n');

    final adaptation = rebuild ? 'Reorganicé esta sesión según tu evaluación para evitar movimientos repetidos.\n' : '';
    final omittedText = omitted.isEmpty
        ? ''
        : '\n\nOmitidos solo por hoy: ${omitted.map((e) => e.name).join(', ')}.';

    final reply =
        '${adaptation}Versión exprés para hoy — Día ${sourceDay.dayNumber}: ${sourceDay.title} (~${expressDay.estimatedMinutes} min, calentamiento $warmupMinutes min):\n\n$lines$omittedText\n\nCambio temporal solo para hoy: tu rutina guardada y tu historial siguen intactos.';

    return AiChatResponse(
      reply: reply,
      action: const AiWorkoutAction(type: AiActionType.answer),
    );
  }

  /// Propone un ajuste semanal temporal (solo texto o como propuesta restaurable).
  AiChatResponse buildTemporaryWeekPlan({
    required WorkoutPlan activePlan,
    required TrainingProfile profile,
    required int availableDays,
    required List<WorkoutSession> history,
    bool asProposal = false,
  }) {
    if (availableDays < 1 || availableDays > 7) {
      return const AiChatResponse(
        reply: 'Indica entre 1 y 7 días disponibles para esta semana.',
        action: AiWorkoutAction(type: AiActionType.requestMoreInformation),
      );
    }

    if (availableDays > profile.daysPerWeek) {
      return AiChatResponse(
        reply: asProposal
            ? 'Tu evaluación actual permite hasta ${profile.daysPerWeek} días por semana. Si querés subir permanentemente a $availableDays días, actualizalo en Editar evaluación.'
            : 'Tu rutina fija es de ${activePlan.days.length} días. Esta semana podés mantener esos días y añadir recuperación activa ligera en los días extra sin cambiar tu rutina guardada.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    if (availableDays >= activePlan.days.length && !asProposal) {
      return AiChatResponse(
        reply:
            'Con $availableDays días disponibles podés completar normalmente tu rutina actual de ${activePlan.days.length} días sin hacer cambios.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    final WorkoutPlan tempPlan;
    try {
      tempPlan = SplitPlanner(catalog: catalog, clock: clock).generate(
        profile.copyWith(daysPerWeek: availableDays),
        history: history,
      );
    } on StateError {
      return AiChatResponse(
        reply:
            'No pude generar una distribución segura de $availableDays días con tu equipo o limitaciones actuales. Tu rutina guardada sigue igual.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    final daysSummary = tempPlan.days
        .map((d) {
          final exs = d.exercises
              .map(
                (e) => e.type == 'cardio'
                    ? '${e.name} (${e.minReps} min)'
                    : '${e.name} (${e.sets}×${e.minReps}–${e.maxReps})',
              )
              .join(' · ');
          return 'Día ${d.dayNumber} — ${d.title}: $exs';
        })
        .join('\n');

    if (!asProposal) {
      return AiChatResponse(
        reply:
            'Propuesta temporal de $availableDays días para esta semana:\n\n$daysSummary\n\nCambio temporal solo para esta semana: tu rutina permanente de ${activePlan.days.length} días sigue intacta en Entrenar.\n\nSi preferís guardarla temporalmente en Entrenar (y volver después con «Restaurar versión anterior»), escribí: «Aplicar esta semana de $availableDays días».',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    final proposalPlan = tempPlan.copyWith(
      id: activePlan.id,
      version: activePlan.version + 1,
      block: activePlan.block,
      week: activePlan.week,
      totalWeeks: activePlan.totalWeeks,
      source: 'ai',
      changeReason:
          'Ajuste temporal a $availableDays días para esta semana (restaurable con Restaurar versión anterior)',
    );
    final action = AiWorkoutAction(
      type: AiActionType.modifyWorkout,
      plan: proposalPlan,
      expectedVersion: activePlan.version,
      expectedPlanId: activePlan.id,
    );
    final issues = WorkoutProposalValidator(catalog).validate(
      action,
      current: activePlan,
      profile: profile,
    );
    if (issues.isNotEmpty) {
      return AiChatResponse(
        reply:
            'No pude validar el ajuste temporal: ${issues.join(' ')} Tu rutina sigue igual.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    return AiChatResponse(
      reply:
          'Aquí tenés el ajuste temporal a $availableDays días listo para aplicar en Entrenar. Cuando termine la semana podés volver a tu rutina de ${activePlan.days.length} días con «Restaurar versión anterior».',
      action: action,
    );
  }

  List<WorkoutExercise> _findAlternatives(
    WorkoutExercise target, {
    required TrainingProfile? profile,
    required Set<String> excludeIds,
    required Map<String, Set<String>> trainerAlternatives,
    bool preferDifferentEquipment = false,
    bool trainerOnly = false,
  }) {
    final seen = <String>{target.id, target.stableId, ...excludeIds};
    final result = <WorkoutExercise>[];

    void tryAdd(WorkoutExercise e) {
      if (ExerciseCatalog.isExcluded(
        id: e.id,
        catalogId: e.catalogId,
        name: e.name,
      )) {
        return;
      }
      if (seen.contains(e.id) || seen.contains(e.stableId)) return;
      if (profile != null && !allowedExercise(e, profile)) return;
      seen.add(e.id);
      seen.add(e.stableId);
      result.add(e);
    }

    // 1. Alternativas autorizadas por entrenador / catálogo
    final authorized = TrainerAlternativesService.authorizedAlternativesFor(
      target,
      profile: profile,
      catalog: catalog,
      trainerApprovedByExercise: trainerAlternatives,
      trainerOnly: trainerOnly,
      requireVideo: trainerOnly,
    );
    for (final e in authorized) {
      if (!preferDifferentEquipment || e.equipment != target.equipment) {
        tryAdd(e);
      }
    }
    if (preferDifferentEquipment) {
      for (final e in authorized) {
        tryAdd(e);
      }
    }

    if (trainerOnly) return result;

    // 2. Mismo patrón de movimiento y músculos primarios
    final targetMuscles = SplitPlanner.primaryMuscleKeys(target);
    int sortScore(WorkoutExercise e) {
      var score = 0;
      if (preferDifferentEquipment && e.equipment != target.equipment) {
        score += 20;
      }
      if (e.mediaStatus == 'video' && (e.mediaUrl?.isNotEmpty ?? false)) {
        score += 10;
      }
      if (e.catalogId != null && e.catalogId!.startsWith('ex_')) score += 5;
      if (e.compound == target.compound) score += 3;
      if (SplitPlanner.redundancyFamily(e) !=
          SplitPlanner.redundancyFamily(target)) {
        score += 2;
      }
      return -score;
    }

    final samePattern = catalog
        .where(
          (e) =>
              e.type == target.type &&
              target.movementPattern != null &&
              e.movementPattern == target.movementPattern &&
              SplitPlanner.primaryMuscleKeys(
                e,
              ).intersection(targetMuscles).isNotEmpty,
        )
        .toList()
      ..sort((a, b) => sortScore(a).compareTo(sortScore(b)));
    for (final e in samePattern) {
      tryAdd(e);
    }

    // 3. Mismo músculo primario y tipo (compuesto/aislado)
    final sameMuscle = catalog
        .where(
          (e) =>
              e.type == target.type &&
              e.compound == target.compound &&
              SplitPlanner.primaryMuscleKeys(
                e,
              ).intersection(targetMuscles).isNotEmpty,
        )
        .toList()
      ..sort((a, b) => sortScore(a).compareTo(sortScore(b)));
    for (final e in sameMuscle) {
      tryAdd(e);
    }

    // 4. Mismo músculo primario sin restricción compuesto/aislado
    final anySameMuscle = catalog
        .where(
          (e) =>
              e.type == target.type &&
              SplitPlanner.primaryMuscleKeys(
                e,
              ).intersection(targetMuscles).isNotEmpty,
        )
        .toList()
      ..sort((a, b) => sortScore(a).compareTo(sortScore(b)));
    for (final e in anySameMuscle) {
      tryAdd(e);
    }

    return result;
  }

  /// Sugiere alternativas inmediatas cuando una máquina está ocupada sin cambiar la rutina.
  AiChatResponse buildMachineBusyGuidance({
    required String text,
    required WorkoutPlan? activePlan,
    required TrainingProfile? profile,
    required List<WorkoutSession> history,
    Map<String, Set<String>> trainerAlternatives = const {},
  }) {
    if (profile == null) {
      return const AiChatResponse(
        reply:
            'Completá tu evaluación para consultar alternativas compatibles.',
        action: AiWorkoutAction(type: AiActionType.answer),
      );
    }
    final pendingDay = activePlan == null
        ? null
        : _pendingDayForToday(activePlan, history);
    final excludeIds = pendingDay == null
        ? <String>{}
        : {for (final e in pendingDay.exercises) e.stableId};

    final norm = normalized(text);
    final equipment = switch (norm) {
      _ when RegExp(r'\b(poleas?|cables?)\b').hasMatch(norm) => 'cable',
      _ when norm.contains('smith') => 'smith_machine',
      _ when norm.contains('mancuerna') => 'dumbbell',
      _ when RegExp(r'\bbarras?\b').hasMatch(norm) => 'barbell',
      _ when norm.contains('maquina') => 'machine',
      _ => null,
    };
    const clarify = AiChatResponse(
      reply: '¿Cuál máquina está ocupada? Indicá el nombre exacto del ejercicio de la sesión de hoy y el equipo para revisar las alternativas del entrenador.',
      action: AiWorkoutAction(type: AiActionType.requestMoreInformation),
    );
    if (pendingDay == null || pendingDay.exercises.isEmpty) return clarify;
    final words = _tokens(text).toSet();
    final meaningful = words.where((w) => !const {'polea','barra','mancuerna','mancuernas','smith','cable','banco'}.contains(w));
    if (meaningful.isEmpty) return clarify;
    final candidates = <WorkoutExercise>[];
    for (final item in pendingDay.exercises) {
      final canonical = catalog.where((e) => e.stableId == item.stableId && e.id == item.id).firstOrNull;
      if (canonical == null || (equipment != null && canonical.equipment != equipment)) continue;
      final name = normalized(canonical.name);
      final exact = norm.contains(name);
      if (!exact && !meaningful.every((word) => _tokens(name).contains(word))) continue;
      if (!allowedExercise(canonical, profile)) return clarify;
      candidates.add(item);
    }
    if (candidates.length != 1) return clarify;
    final target = candidates.single;
    final alts = _findAlternatives(
      target,
      profile: profile,
      excludeIds: excludeIds,
      trainerAlternatives: trainerAlternatives,
      preferDifferentEquipment: true,
      trainerOnly: true,
    ).where((e) => e.equipment != target.equipment).take(3).toList();

    if (alts.isEmpty) {
      return AiChatResponse(
        reply:
            'Alternativa temporal solo para hoy · ${target.name}\nNo pude confirmar una opción compatible aprobada por tu entrenador. Consultale antes de cambiar el ejercicio.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    final altLines = alts
        .map(
          (e) =>
              '• ${e.name} — ${target.sets}×${target.minReps}–${target.maxReps}, descanso ${target.restSeconds}s',
        )
        .join('\n');

    return AiChatResponse(
      reply:
          'Para reemplazar ${target.name} hoy, tu entrenador aprobó:\n\n$altLines\n\nAlternativa temporal solo para hoy: tu rutina guardada y tu historial siguen intactos. También podés cambiarlo en vivo con «Ver alternativa» dentro de tu sesión.',
      action: const AiWorkoutAction(type: AiActionType.answer),
    );
  }

  /// Sustituye quirúrgicamente un ejercicio puntual manteniendo intacto el resto.
  AiChatResponse replaceSingleExercise({
    required String text,
    required WorkoutPlan activePlan,
    required TrainingProfile profile,
    int? dayNumber,
    String? replacementQuery,
    Map<String, Set<String>> trainerAlternatives = const {},
  }) {
    final daysToSearch = dayNumber == null
        ? activePlan.days
        : activePlan.days.where((d) => d.dayNumber == dayNumber).toList();
    if (daysToSearch.isEmpty) {
      return AiChatResponse(
        reply:
            'Tu rutina actual no tiene el Día $dayNumber. Indícame un día válido entre 1 y ${activePlan.days.length}.',
        action: const AiWorkoutAction(type: AiActionType.requestMoreInformation),
      );
    }

    final scores = <String, ({int score, WorkoutExercise sample})>{};
    for (final day in daysToSearch) {
      for (final ex in day.exercises) {
        final sc = _matchScore(text, ex);
        if (sc >= 12) {
          final prev = scores[ex.stableId];
          if (prev == null || sc > prev.score) {
            scores[ex.stableId] = (score: sc, sample: ex);
          }
        }
      }
    }

    if (scores.isEmpty) {
      final list = activePlan.days
          .map(
            (d) =>
                'Día ${d.dayNumber}: ${d.exercises.map((e) => e.name).join(', ')}',
          )
          .join('\n');
      return AiChatResponse(
        reply:
            'No identifiqué con seguridad qué ejercicio querés cambiar. Estos son los ejercicios de tu rutina actual:\n\n$list\n\nDecime el nombre exacto del ejercicio que querés sustituir.',
        action: const AiWorkoutAction(type: AiActionType.requestMoreInformation),
      );
    }

    final bestScore = scores.values
        .map((e) => e.score)
        .reduce((a, b) => a > b ? a : b);
    final topMatches = scores.entries
        .where((e) => e.value.score == bestScore)
        .toList();
    if (topMatches.length > 1) {
      final options = topMatches
          .map((e) => '• ${e.value.sample.name}')
          .join('\n');
      return AiChatResponse(
        reply:
            'Encontré más de un ejercicio parecido en tu rutina:\n\n$options\n\nIndicame exactamente cuál querés cambiar (o de qué día).',
        action: const AiWorkoutAction(type: AiActionType.requestMoreInformation),
      );
    }

    final targetStableId = topMatches.first.key;
    final targetSample = topMatches.first.value.sample;

    // Resolver reemplazo explícito si el usuario lo indicó ("por ...")
    WorkoutExercise? explicitCandidate;
    if (replacementQuery != null && replacementQuery.trim().isNotEmpty) {
      var bestCandScore = 0;
      for (final cand in catalog) {
        final sc = _matchScore(replacementQuery, cand);
        if (sc >= 12 && sc > bestCandScore) {
          bestCandScore = sc;
          explicitCandidate = cand;
        }
      }
      if (explicitCandidate == null) {
        return AiChatResponse(
          reply:
              'No encontré "$replacementQuery" en el catálogo oficial de Fit Body Gym. Probá indicar otro ejercicio o decime "cambiame ${targetSample.name}" para sugerirte una alternativa compatible.',
          action: const AiWorkoutAction(type: AiActionType.requestMoreInformation),
        );
      }
      if (ExerciseCatalog.isExcluded(
            id: explicitCandidate.id,
            catalogId: explicitCandidate.catalogId,
            name: explicitCandidate.name,
          ) ||
          !allowedExercise(explicitCandidate, profile)) {
        final safeAlt = _findAlternatives(
          targetSample,
          profile: profile,
          excludeIds: {explicitCandidate.stableId},
          trainerAlternatives: trainerAlternatives,
        ).firstOrNull;
        return AiChatResponse(
          reply:
              '${explicitCandidate.name} no es compatible con tu equipo o limitaciones registradas.${safeAlt != null ? ' Una alternativa segura disponible sería **${safeAlt.name}**.' : ''} Tu rutina actual sigue igual.',
          action: const AiWorkoutAction(type: AiActionType.answer),
        );
      }
    }

    final occurrences = <(int dayIdx, int exIdx)>[];
    for (var di = 0; di < activePlan.days.length; di++) {
      final day = activePlan.days[di];
      if (dayNumber != null && day.dayNumber != dayNumber) continue;
      for (var ei = 0; ei < day.exercises.length; ei++) {
        if (day.exercises[ei].stableId == targetStableId) {
          occurrences.add((di, ei));
        }
      }
    }

    final estimator = const WorkoutDurationEstimator();
    final updatedDays = List<WorkoutDay>.of(activePlan.days);
    final changes = <String>[];

    for (final (di, ei) in occurrences) {
      final day = updatedDays[di];
      final target = day.exercises[ei];
      final excludeIds = {for (final e in day.exercises) e.stableId};

      final WorkoutExercise? chosen;
      if (explicitCandidate != null) {
        if (excludeIds.contains(explicitCandidate.stableId)) {
          return AiChatResponse(
            reply:
                '${explicitCandidate.name} ya está incluido en el Día ${day.dayNumber}. Elegí otra alternativa para evitar duplicados.',
            action: const AiWorkoutAction(type: AiActionType.answer),
          );
        }
        chosen = explicitCandidate;
      } else {
        chosen = _findAlternatives(
          target,
          profile: profile,
          excludeIds: excludeIds,
          trainerAlternatives: trainerAlternatives,
        ).firstOrNull;
      }

      if (chosen == null) {
        return AiChatResponse(
          reply:
              'No encontré una alternativa compatible en el catálogo para reemplazar **${target.name}** en el Día ${day.dayNumber}. Tu rutina sigue igual.',
          action: const AiWorkoutAction(type: AiActionType.answer),
        );
      }

      final replacement = chosen.copyWith(
        sets: target.sets,
        targetMin: target.minReps,
        targetMax: target.maxReps,
        restSeconds: target.restSeconds,
        targetRir: target.targetRir,
      );

      final updatedExercises = List<WorkoutExercise>.of(day.exercises);
      updatedExercises[ei] = replacement;
      final provisionalDay = day.copyWith(exercises: updatedExercises);
      updatedDays[di] = provisionalDay.copyWith(
        estimatedMinutes: estimator.minutes(provisionalDay),
      );
      changes.add(
        'Día ${day.dayNumber}: **${target.name}** → **${replacement.name}** (${replacement.sets}×${replacement.minReps}–${replacement.maxReps})',
      );
    }

    final singleReplacement = occurrences.length == 1;
    final proposedPlan = activePlan.copyWith(
      version: activePlan.version + 1,
      days: updatedDays,
      source: 'ai',
      changeReason: singleReplacement
          ? 'Sustitución puntual de ${targetSample.name} por ${updatedDays[occurrences.first.$1].exercises[occurrences.first.$2].name}'
          : 'Sustitución de ${targetSample.name} en ${occurrences.length} días',
    );

    final action = AiWorkoutAction(
      type: singleReplacement
          ? AiActionType.replaceExercise
          : AiActionType.modifyWorkout,
      plan: proposedPlan,
      expectedVersion: activePlan.version,
      expectedPlanId: activePlan.id,
      dayNumber: singleReplacement
          ? activePlan.days[occurrences.first.$1].dayNumber
          : null,
      exerciseId: singleReplacement ? targetStableId : null,
    );

    final issues = WorkoutProposalValidator(catalog).validate(
      action,
      current: activePlan,
      profile: profile,
    );
    if (issues.isNotEmpty) {
      return AiChatResponse(
        reply:
            'No pude validar la sustitución: ${issues.join(' ')} Tu rutina actual sigue igual.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    return AiChatResponse(
      reply:
          'Preparé el cambio puntual manteniendo intactos todos los demás ejercicios, series, repeticiones e historial:\n\n${changes.map((c) => '• $c').join('\n')}\n\nPresioná «Aplicar» para guardar o «Cancelar» para conservar tu versión actual.',
      action: action,
    );
  }

  /// Sustituye únicamente los ejercicios de uno o más grupos musculares conservando el resto.
  AiChatResponse replaceMuscleGroupExercises({
    required List<String> muscles,
    required WorkoutPlan activePlan,
    required TrainingProfile profile,
    Map<String, Set<String>> trainerAlternatives = const {},
  }) {
    final targetKeys = _muscleKeysForLabels(muscles);
    if (targetKeys.isEmpty) {
      return const AiChatResponse(
        reply:
            'Indícame qué grupo muscular querés renovar (por ejemplo: espalda, pecho o piernas).',
        action: AiWorkoutAction(type: AiActionType.requestMoreInformation),
      );
    }

    final estimator = const WorkoutDurationEstimator();
    final updatedDays = <WorkoutDay>[];
    final changes = <String>[];

    for (final day in activePlan.days) {
      final updatedExercises = List<WorkoutExercise>.of(day.exercises);
      final dayIds = {for (final e in day.exercises) e.stableId};
      final chosenFamilies = <String>{
        for (final e in day.exercises)
          if (SplitPlanner.primaryMuscleKeys(
            e,
          ).intersection(targetKeys).isEmpty)
            SplitPlanner.redundancyFamily(e),
      };
      var dayChanged = false;

      for (var i = 0; i < day.exercises.length; i++) {
        final ex = day.exercises[i];
        if (SplitPlanner.primaryMuscleKeys(ex).intersection(targetKeys).isEmpty) {
          continue;
        }
        final candidates = _findAlternatives(
          ex,
          profile: profile,
          excludeIds: dayIds,
          trainerAlternatives: trainerAlternatives,
        );
        final picked =
            candidates
                .where(
                  (c) => !chosenFamilies.contains(
                    SplitPlanner.redundancyFamily(c),
                  ),
                )
                .firstOrNull ??
            candidates.firstOrNull;
        if (picked == null) continue;

        final replacement = picked.copyWith(
          sets: ex.sets,
          targetMin: ex.minReps,
          targetMax: ex.maxReps,
          restSeconds: ex.restSeconds,
          targetRir: ex.targetRir,
        );
        updatedExercises[i] = replacement;
        dayIds.add(replacement.stableId);
        chosenFamilies.add(SplitPlanner.redundancyFamily(replacement));
        dayChanged = true;
        changes.add(
          'Día ${day.dayNumber}: **${ex.name}** → **${replacement.name}** (${replacement.sets}×${replacement.minReps}–${replacement.maxReps})',
        );
      }

      if (dayChanged) {
        final provisional = day.copyWith(exercises: updatedExercises);
        updatedDays.add(
          provisional.copyWith(estimatedMinutes: estimator.minutes(provisional)),
        );
      } else {
        updatedDays.add(day);
      }
    }

    if (changes.isEmpty) {
      return AiChatResponse(
        reply:
            'No encontré ejercicios de ${muscles.join(' y ')} para reemplazar (o no hay alternativas compatibles disponibles) en tu rutina actual. Tu plan sigue intacto.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    final proposedPlan = activePlan.copyWith(
      version: activePlan.version + 1,
      days: updatedDays,
      source: 'ai',
      changeReason:
          'Cambio de ejercicios de ${muscles.join(' y ')} conservando el resto de la rutina',
    );
    final action = AiWorkoutAction(
      type: AiActionType.modifyWorkout,
      plan: proposedPlan,
      expectedVersion: activePlan.version,
      expectedPlanId: activePlan.id,
    );
    final issues = WorkoutProposalValidator(catalog).validate(
      action,
      current: activePlan,
      profile: profile,
    );
    if (issues.isNotEmpty) {
      return AiChatResponse(
        reply:
            'No pude validar los cambios solicitados: ${issues.join(' ')} Tu rutina actual sigue igual.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    return AiChatResponse(
      reply:
          'Cambié únicamente los ejercicios de **${muscles.join(' y ')}** y conservé intactos todos los demás ejercicios, series, repeticiones e historial:\n\n${changes.map((c) => '• $c').join('\n')}\n\nPresioná «Aplicar» para guardar o «Cancelar» para mantener tu versión actual.',
      action: action,
    );
  }

  /// Aumenta la prioridad de uno o más grupos musculares sin abandonar el resto.
  AiChatResponse boostMusclePriority({
    required List<String> muscles,
    required WorkoutPlan activePlan,
    required TrainingProfile profile,
  }) {
    final targetKeys = _muscleKeysForLabels(muscles);
    if (targetKeys.isEmpty) {
      return const AiChatResponse(
        reply:
            'Indícame a qué grupo muscular querés darle más prioridad (por ejemplo: pecho, piernas o espalda).',
        action: AiWorkoutAction(type: AiActionType.requestMoreInformation),
      );
    }

    final estimator = const WorkoutDurationEstimator();
    final maxDayMinutes = activePlan.plannedMinutes < profile.minutesPerSession
        ? activePlan.plannedMinutes
        : profile.minutesPerSession;
    final isBeginner = normalized(profile.experience).contains('princip');
    final maxDaySets = isBeginner ? 12 : 99;

    int totalSetsOf(List<WorkoutExercise> exs) =>
        exs.fold<int>(0, (sum, e) => sum + e.sets);

    final updatedDays = <WorkoutDay>[];
    final adjustments = <String>[];

    bool matchesPriority(WorkoutExercise e) =>
        SplitPlanner.primaryMuscleKeys(e).intersection(targetKeys).isNotEmpty;

    WorkoutExercise? pickExtraExercise(
      List<WorkoutExercise> existing,
      WorkoutExercise? reference,
    ) {
      final existingIds = {for (final e in existing) e.stableId};
      final existingFamilies = {
        for (final e in existing) SplitPlanner.redundancyFamily(e),
      };
      final candidates = catalog.where((c) {
        if (c.type != 'strength') return false;
        if (existingIds.contains(c.stableId)) return false;
        if (existingFamilies.contains(SplitPlanner.redundancyFamily(c))) {
          return false;
        }
        if (ExerciseCatalog.isExcluded(
          id: c.id,
          catalogId: c.catalogId,
          name: c.name,
        )) {
          return false;
        }
        if (!allowedExercise(c, profile)) return false;
        return SplitPlanner.primaryMuscleKeys(
          c,
        ).intersection(targetKeys).isNotEmpty;
      }).toList()
        ..sort((a, b) {
          final aVid = a.mediaStatus == 'video' ? 0 : 1;
          final bVid = b.mediaStatus == 'video' ? 0 : 1;
          if (aVid != bVid) return aVid.compareTo(bVid);
          final aComp = a.compound ? 0 : 1;
          final bComp = b.compound ? 0 : 1;
          return aComp.compareTo(bComp);
        });
      final picked = candidates.firstOrNull;
      if (picked == null) return null;
      return picked.copyWith(
        sets: 2,
        targetMin: reference?.minReps ?? 10,
        targetMax: reference?.maxReps ?? 12,
        restSeconds: picked.compound ? 90 : 60,
        targetRir: reference?.targetRir ?? 2,
      );
    }

    var netVolumeAdded = false;
    var hadPriorityDays = false;

    for (final day in activePlan.days) {
      final list = List<WorkoutExercise>.of(day.exercises);
      final priorityIndices = <int>[
        for (var i = 0; i < list.length; i++)
          if (matchesPriority(list[i])) i,
      ];

      if (priorityIndices.isEmpty) {
        updatedDays.add(day);
        continue;
      }

      hadPriorityDays = true;
      var dayChanged = false;

      // 1. Mover el compuesto prioritario principal al inicio (índice 0)
      final mainIdx = priorityIndices.firstWhere(
        (i) => list[i].compound,
        orElse: () => priorityIndices.first,
      );
      if (mainIdx > 0) {
        final mainEx = list.removeAt(mainIdx);
        list.insert(0, mainEx);
        dayChanged = true;
      }

      // 2. Sumar +1 serie al compuesto principal si cabe en tiempo y límite de principiante
      final lead = list.first;
      if (lead.sets < 5 && totalSetsOf(list) + 1 <= maxDaySets) {
        final testList = List<WorkoutExercise>.of(list)
          ..[0] = lead.copyWith(sets: lead.sets + 1);
        final testDay = day.copyWith(exercises: testList);
        if (estimator.minutes(testDay) <= maxDayMinutes) {
          list[0] = testList[0];
          dayChanged = true;
          netVolumeAdded = true;
          adjustments.add(
            'Día ${day.dayNumber}: **${lead.name}** al inicio y +1 serie (${lead.sets} → ${lead.sets + 1} series)',
          );
        }
      }

      // 3. Si el día solo tenía 1 ejercicio del músculo prioritario, añadir 1 complementario si cabe
      final priorityCount = list.where(matchesPriority).length;
      if (priorityCount == 1 && totalSetsOf(list) + 2 <= maxDaySets) {
        final extra = pickExtraExercise(list, list.first);
        if (extra != null) {
          final testList = List<WorkoutExercise>.of(list)..add(extra);
          final testDay = day.copyWith(exercises: testList);
          if (estimator.minutes(testDay) <= maxDayMinutes) {
            list.add(extra);
            dayChanged = true;
            netVolumeAdded = true;
            adjustments.add(
              'Día ${day.dayNumber}: se añadió **${extra.name}** (${extra.sets}×${extra.minReps}–${extra.maxReps})',
            );
          }
        }
      }

      if (dayChanged) {
        final provisional = day.copyWith(exercises: list);
        updatedDays.add(
          provisional.copyWith(estimatedMinutes: estimator.minutes(provisional)),
        );
      } else {
        updatedDays.add(day);
      }
    }

    // 4. Si ningún día tenía margen para añadir, transferir 1 serie desde un aislado secundario
    if (hadPriorityDays && !netVolumeAdded) {
      for (var di = 0; di < updatedDays.length; di++) {
        final day = updatedDays[di];
        final list = List<WorkoutExercise>.of(day.exercises);
        final priIdx = list.indexWhere(matchesPriority);
        if (priIdx < 0 || list[priIdx].sets >= 5) continue;
        final donorIdx = list.indexWhere(
          (e) => !matchesPriority(e) && !e.compound && e.sets >= 3,
        );
        if (donorIdx < 0) continue;
        final pri = list[priIdx];
        final donor = list[donorIdx];
        final testList = List<WorkoutExercise>.of(list)
          ..[priIdx] = pri.copyWith(sets: pri.sets + 1)
          ..[donorIdx] = donor.copyWith(sets: donor.sets - 1);
        final testDay = day.copyWith(exercises: testList);
        if (estimator.minutes(testDay) <= maxDayMinutes) {
          updatedDays[di] = testDay.copyWith(
            estimatedMinutes: estimator.minutes(testDay),
          );
          netVolumeAdded = true;
          adjustments.add(
            'Día ${day.dayNumber}: +1 serie en **${pri.name}** (${pri.sets} → ${pri.sets + 1}) ajustando **${donor.name}** (${donor.sets} → ${donor.sets - 1})',
          );
          break;
        }
      }
    }

    // 5. Si ningún día incluía el músculo prioritario, añadir 1 ejercicio en hasta 2 días
    if (!hadPriorityDays) {
      var addedDays = 0;
      for (var di = 0; di < updatedDays.length && addedDays < 2; di++) {
        final day = updatedDays[di];
        final list = List<WorkoutExercise>.of(day.exercises);
        if (totalSetsOf(list) + 2 > maxDaySets) continue;
        final extra = pickExtraExercise(list, null);
        if (extra == null) break;
        final testList = List<WorkoutExercise>.of(list)..add(extra);
        final testDay = day.copyWith(exercises: testList);
        if (estimator.minutes(testDay) <= maxDayMinutes) {
          updatedDays[di] = testDay.copyWith(
            estimatedMinutes: estimator.minutes(testDay),
          );
          addedDays++;
          netVolumeAdded = true;
          adjustments.add(
            'Día ${day.dayNumber}: se añadió **${extra.name}** (${extra.sets}×${extra.minReps}–${extra.maxReps})',
          );
        }
      }
    }

    final changedAnything =
        jsonEncode(updatedDays.map((d) => d.toJson()).toList()) !=
        jsonEncode(activePlan.days.map((d) => d.toJson()).toList());
    if (!changedAnything) {
      return AiChatResponse(
        reply:
            'Tu rutina ya tiene la prioridad máxima posible para ${muscles.join(' y ')} dentro de tus $maxDayMinutes min por sesión${isBeginner ? ' y el límite inicial de 12 series' : ''}. No se hicieron cambios.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    final proposedPlan = activePlan.copyWith(
      version: activePlan.version + 1,
      days: updatedDays,
      source: 'ai',
      changeReason:
          'Mayor prioridad a ${muscles.join(' y ')} conservando el resto de la rutina',
    );
    final action = AiWorkoutAction(
      type: AiActionType.modifyWorkout,
      plan: proposedPlan,
      expectedVersion: activePlan.version,
      expectedPlanId: activePlan.id,
    );
    final issues = WorkoutProposalValidator(catalog).validate(
      action,
      current: activePlan,
      profile: profile,
    );
    if (issues.isNotEmpty) {
      return AiChatResponse(
        reply:
            'No pude validar el ajuste de prioridad: ${issues.join(' ')} Tu rutina actual sigue igual.',
        action: const AiWorkoutAction(type: AiActionType.answer),
      );
    }

    final details = adjustments.isEmpty
        ? '• Se reordenó el ejercicio principal de **${muscles.join(' y ')}** al inicio de su sesión.'
        : adjustments.map((a) => '• $a').join('\n');

    return AiChatResponse(
      reply:
          'Aumenté la prioridad de **${muscles.join(' y ')}** sin abandonar el resto de tus grupos musculares:\n\n$details\n\nPresioná «Aplicar» para guardar o «Cancelar» para conservar tu versión actual.',
      action: action,
    );
  }
}
