import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/ai_chat/data/ai_chat_service.dart';
import 'package:fit_body_gym/features/ai_chat/data/routine_chat_modifier.dart';
import 'package:fit_body_gym/features/ai_chat/data/workout_proposal_validator.dart';
import 'package:fit_body_gym/features/ai_chat/models/ai_chat_response.dart';
import 'package:fit_body_gym/features/ai_chat/pages/ai_chat_page.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/split_planner.dart';
import 'package:fit_body_gym/features/training/data/routine_profile.dart';
import 'package:fit_body_gym/features/training/data/training_rules.dart';
import 'package:fit_body_gym/features/training/data/workout_quality_validator.dart';
import 'package:fit_body_gym/features/profile/models/app_user_profile.dart';
import 'package:fit_body_gym/features/training/data/workout_history_store.dart';
import 'package:fit_body_gym/features/training/data/workout_plan_store.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/training/models/workout_session.dart';

class _RecordingAiChatService extends AiChatService {
  _RecordingAiChatService({this.replyBuilder});

  final AiChatResponse Function(String message)? replyBuilder;
  int callCount = 0;

  @override
  Future<AiChatResponse> reply({
    required String message,
    required List<Map<String, String>> history,
    Map<String, dynamic>? trainingProfile,
    Map<String, dynamic>? activeWorkout,
    Map<String, dynamic>? progressSummary,
  }) async {
    callCount++;
    if (replyBuilder != null) return replyBuilder!(message);
    return const AiChatResponse(
      reply: 'Respuesta remota.',
      action: AiWorkoutAction(type: AiActionType.answer),
    );
  }
}

void main() {
  final now = DateTime(2026, 12, 30, 14);
  RoutineChatModifier modifier() => RoutineChatModifier(clock: () => now);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  WorkoutExercise ex(
    String id, {
    int sets = 3,
    int minReps = 8,
    int maxReps = 12,
    int rest = 90,
    int rir = 2,
  }) => ExerciseCatalog.byId(id).copyWith(
    sets: sets,
    targetMin: minReps,
    targetMax: maxReps,
    restSeconds: rest,
    targetRir: rir,
  );

  const intermediateProfile = TrainingProfile(
    weightKg: 76,
    heightCm: 175,
    age: 28,
    goal: 'Ganar masa muscular',
    experience: 'Intermedio',
    daysPerWeek: 4,
    minutesPerSession: 75,
    preferences: '',
    limitations: '',
    equipment: 'Gimnasio completo',
  );

  WorkoutPlan basePlan() => WorkoutPlan(
    id: 'plan_p8',
    name: 'Torso / Pierna Base',
    goal: 'Ganar masa muscular',
    createdAt: now.subtract(const Duration(days: 14)),
    version: 1,
    block: 1,
    week: 2,
    totalWeeks: 4,
    plannedMinutes: 75,
    source: 'ai',
    changeReason: 'Plan base',
    days: [
      WorkoutDay(
        dayNumber: 1,
        title: 'Torso A',
        focus: 'Pecho y espalda',
        estimatedMinutes: 45,
        exercises: [
          ex('seated_row', sets: 3, minReps: 10, maxReps: 12, rest: 90),
          ex('bench_press_barbell', sets: 3, minReps: 8, maxReps: 10, rest: 120),
          ex('lat_pulldown', sets: 3, minReps: 10, maxReps: 12, rest: 90),
          ex('lateral_raise', sets: 3, minReps: 12, maxReps: 15, rest: 60),
          ex('rope_tricep_pushdown', sets: 3, minReps: 10, maxReps: 12, rest: 60),
        ],
      ),
      WorkoutDay(
        dayNumber: 2,
        title: 'Pierna A',
        focus: 'Tren inferior',
        estimatedMinutes: 45,
        exercises: [
          ex('squat_barbell', sets: 4, minReps: 6, maxReps: 8, rest: 150),
          ex('leg_press', sets: 3, minReps: 10, maxReps: 12, rest: 120),
          ex('leg_curl', sets: 3, minReps: 10, maxReps: 12, rest: 90),
          ex('machine_crunch', sets: 3, minReps: 12, maxReps: 15, rest: 60),
        ],
      ),
      WorkoutDay(
        dayNumber: 3,
        title: 'Torso B',
        focus: 'Hombros y brazos',
        estimatedMinutes: 40,
        exercises: [
          ex('incline_dumbbell_press', sets: 3, minReps: 8, maxReps: 12, rest: 90),
          ex('dumbbell_row', sets: 3, minReps: 10, maxReps: 12, rest: 90),
          ex('dumbbell_shoulder_press', sets: 3, minReps: 8, maxReps: 10, rest: 90),
          ex('dumbbell_curl', sets: 3, minReps: 10, maxReps: 12, rest: 60),
        ],
      ),
      WorkoutDay(
        dayNumber: 4,
        title: 'Pierna B',
        focus: 'Glúteos y femoral',
        estimatedMinutes: 40,
        exercises: [
          ex('hip_thrust_smith', sets: 4, minReps: 8, maxReps: 12, rest: 120),
          ex('romanian_deadlift_barbell', sets: 3, minReps: 8, maxReps: 10, rest: 120),
          ex('leg_press_calf_raise', sets: 3, minReps: 12, maxReps: 15, rest: 60),
        ],
      ),
    ],
  );

  group('Punto 8 · Clasificación de intenciones en lenguaje natural', () {
    test('distingue exactamente los 7 escenarios del usuario y deja pasar cambios amplios', () {
      final plan = basePlan();

      expect(
        RoutineChatModifier.classifyIntent('Quiero darle más prioridad al pecho', activePlan: plan).kind,
        ChatIntentKind.permanentBoostPriority,
      );
      expect(
        RoutineChatModifier.classifyIntent('Cambiame solamente el ejercicio de sentadilla', activePlan: plan).kind,
        ChatIntentKind.permanentReplaceExercise,
      );
      expect(
        RoutineChatModifier.classifyIntent('Esta semana solo puedo venir tres días', activePlan: plan).kind,
        ChatIntentKind.temporaryWeekDays,
      );
      expect(
        RoutineChatModifier.classifyIntent('Aplicar esta semana de 3 días', activePlan: plan).kind,
        ChatIntentKind.applyTemporaryWeekDays,
      );
      expect(
        RoutineChatModifier.classifyIntent('Hoy tengo únicamente 30 minutos', activePlan: plan).kind,
        ChatIntentKind.temporaryTodayTime,
      );
      expect(
        RoutineChatModifier.classifyIntent('La máquina está ocupada', activePlan: plan).kind,
        ChatIntentKind.temporaryMachineBusy,
      );
      expect(
        RoutineChatModifier.classifyIntent('Me está molestando la rodilla', activePlan: plan).kind,
        ChatIntentKind.painReport,
      );
      expect(
        RoutineChatModifier.classifyIntent('Quiero mantener mi rutina, pero cambiar los ejercicios de espalda', activePlan: plan).kind,
        ChatIntentKind.permanentReplaceMuscleGroup,
      );

      // Solicitudes amplias existentes NO deben interceptarse
      for (final wide in [
        'necesito cambiar mi rutina mas enfocada a pecho y piernas',
        'quiero una rutina de 3 dias pero enfocada solo en pecho',
        'dame una mejor rutina',
        'Quiero cambiar mi rutina porque estoy estancado',
      ]) {
        expect(
          RoutineChatModifier.classifyIntent(wide, activePlan: plan).kind,
          ChatIntentKind.other,
          reason: 'No debe interceptar: "$wide"',
        );
      }

      // Prioridad con plan vacío -> other
      final emptyPlan = plan.copyWith(days: const []);
      expect(
        RoutineChatModifier.classifyIntent('Quiero darle más prioridad al pecho', activePlan: emptyPlan).kind,
        ChatIntentKind.other,
      );
    });
  });

  group('Punto 8 · Modificaciones quirúrgicas y temporales', () {
    test('sustituir solamente sentadilla emite replace_exercise válido y conserva el resto intacto', () {
      final plan = basePlan();
      final squat = plan.days[1].exercises.first;
      final resp = modifier().replaceSingleExercise(
        text: 'Cambiame solamente el ejercicio de sentadilla',
        activePlan: plan,
        profile: intermediateProfile,
      );

      expect(resp.action.type, AiActionType.replaceExercise);
      expect(resp.action.dayNumber, 2);
      expect(resp.action.exerciseId, squat.stableId);

      // Round-trip de caché JSON
      final reparsed = AiChatResponse.parse(resp.toJson());
      expect(reparsed.action.type, AiActionType.replaceExercise);

      // Validar contra WorkoutProposalValidator
      final issues = WorkoutProposalValidator(ExerciseCatalog.exercises).validate(
        resp.action,
        current: plan,
        profile: intermediateProfile,
      );
      expect(issues, isEmpty);

      final proposed = resp.action.plan!;
      expect(proposed.id, plan.id);
      expect(proposed.version, plan.version + 1);
      expect(proposed.block, plan.block);
      expect(proposed.week, plan.week);

      // Otros días idénticos byte a byte
      for (final di in [0, 2, 3]) {
        expect(jsonEncode(proposed.days[di].toJson()), jsonEncode(plan.days[di].toJson()));
      }
      // Otros ejercicios del día 2 idénticos byte a byte
      for (var ei = 1; ei < plan.days[1].exercises.length; ei++) {
        expect(
          jsonEncode(proposed.days[1].exercises[ei].toJson()),
          jsonEncode(plan.days[1].exercises[ei].toJson()),
        );
      }
      // El reemplazo conserva series, reps, descanso y RIR
      final replaced = proposed.days[1].exercises.first;
      expect(replaced.stableId, isNot(squat.stableId));
      expect(replaced.sets, squat.sets);
      expect(replaced.minReps, squat.minReps);
      expect(replaced.maxReps, squat.maxReps);
      expect(replaced.restSeconds, squat.restSeconds);
      expect(replaced.targetRir, squat.targetRir);
    });

    test('reemplazo explícito compatible funciona e incompatible por lesión se rechaza', () {
      final plan = basePlan();
      final ok = modifier().replaceSingleExercise(
        text: 'Cambiame la sentadilla',
        activePlan: plan,
        profile: intermediateProfile,
        replacementQuery: 'sentadilla goblet',
      );
      expect(ok.action.type, AiActionType.replaceExercise);
      expect(ok.action.plan!.days[1].exercises.first.id, 'goblet_squat');

      final kneeProfile = intermediateProfile.copyWith(limitations: 'Rodilla');
      final blocked = modifier().replaceSingleExercise(
        text: 'Cambiame la sentadilla',
        activePlan: plan,
        profile: kneeProfile,
        replacementQuery: 'prensa inclinada',
      );
      expect(blocked.action.isProposal, isFalse);
      expect(blocked.reply, contains('no es compatible'));
    });

    test('cambiar solo los ejercicios de espalda conserva pecho, piernas, hombros, brazos y core', () {
      final plan = basePlan();
      final resp = modifier().replaceMuscleGroupExercises(
        muscles: const ['Espalda'],
        activePlan: plan,
        profile: intermediateProfile,
      );

      expect(resp.action.type, AiActionType.modifyWorkout);
      final issues = WorkoutProposalValidator(ExerciseCatalog.exercises).validate(
        resp.action,
        current: plan,
        profile: intermediateProfile,
      );
      expect(issues, isEmpty);

      final proposed = resp.action.plan!;
      var replacedCount = 0;
      for (var di = 0; di < plan.days.length; di++) {
        for (var ei = 0; ei < plan.days[di].exercises.length; ei++) {
          final before = plan.days[di].exercises[ei];
          final after = proposed.days[di].exercises[ei];
          final isBack = SplitPlanner.primaryMuscleKeys(before).contains(MuscleGroupKey.espalda);
          if (isBack) {
            expect(after.stableId, isNot(before.stableId));
            expect(after.sets, before.sets);
            expect(after.minReps, before.minReps);
            expect(after.maxReps, before.maxReps);
            expect(after.restSeconds, before.restSeconds);
            replacedCount++;
          } else {
            expect(jsonEncode(after.toJson()), jsonEncode(before.toJson()));
          }
        }
      }
      expect(replacedCount, 3);
    });

    test('priorizar pecho aumenta su protagonismo sin eliminar otros músculos y respeta límite principiante', () {
      final plan = basePlan();
      final resp = modifier().boostMusclePriority(
        muscles: const ['Pecho'],
        activePlan: plan,
        profile: intermediateProfile,
      );
      expect(resp.action.type, AiActionType.modifyWorkout);
      final issues = WorkoutProposalValidator(ExerciseCatalog.exercises).validate(
        resp.action,
        current: plan,
        profile: intermediateProfile,
      );
      expect(issues, isEmpty);

      final proposed = resp.action.plan!;
      final beforeChest = plan.days
          .expand((d) => d.exercises)
          .where((e) => SplitPlanner.primaryMuscleKeys(e).contains(MuscleGroupKey.pecho))
          .fold<int>(0, (s, e) => s + e.sets);
      final afterChest = proposed.days
          .expand((d) => d.exercises)
          .where((e) => SplitPlanner.primaryMuscleKeys(e).contains(MuscleGroupKey.pecho))
          .fold<int>(0, (s, e) => s + e.sets);
      expect(afterChest, greaterThan(beforeChest));
      // El pecho queda primero en el Día 1
      expect(
        SplitPlanner.primaryMuscleKeys(proposed.days.first.exercises.first),
        contains(MuscleGroupKey.pecho),
      );
      // Todos los demás ejercicios existentes se conservan
      for (final oldEx in plan.days.expand((d) => d.exercises)) {
        expect(
          proposed.days.expand((d) => d.exercises).any((e) => e.stableId == oldEx.stableId),
          isTrue,
        );
      }

      // Límite de 12 series para principiantes
      final beginnerProfile = intermediateProfile.copyWith(experience: 'Principiante');
      final beginnerPlan = basePlan().copyWith(
        days: [
          basePlan().days.first.copyWith(
            exercises: [
              ex('bench_press_barbell', sets: 3),
              ex('seated_row', sets: 3),
              ex('squat_barbell', sets: 3),
              ex('lateral_raise', sets: 3),
            ],
          ),
        ],
      );
      final begResp = modifier().boostMusclePriority(
        muscles: const ['Pecho'],
        activePlan: beginnerPlan,
        profile: beginnerProfile,
      );
      if (begResp.action.isProposal) {
        final totalSets = begResp.action.plan!.days.first.exercises.fold<int>(0, (s, e) => s + e.sets);
        expect(totalSets, lessThanOrEqualTo(12));
        expect(
          WorkoutProposalValidator(ExerciseCatalog.exercises).validate(
            begResp.action,
            current: beginnerPlan,
            profile: beginnerProfile,
          ),
          isEmpty,
        );
      }
    });

    test('hoy 30 minutos condensa temporalmente la sesión a <= 30 min sin tocar el plan', () {
      final plan = basePlan();
      final resp = modifier().buildTodayExpressPlan(
        activePlan: plan,
        availableMinutes: 30,
        profile: intermediateProfile,
        history: const [],
      );
      expect(resp.action.type, AiActionType.answer);
      expect(resp.reply, contains('Cambio temporal solo para hoy'));
      expect(resp.reply, contains('rutina guardada y tu historial siguen intactos'));
      final match = RegExp(r'~(\d+)\s*min').firstMatch(resp.reply);
      expect(match, isNotNull);
      expect(int.parse(match!.group(1)!), lessThanOrEqualTo(30));
    });

    test('solo propone alternativas del entrenador con otro equipo para el ejercicio de hoy', () {
      final curl = ex('low_pulley_bicep_curl');
      final day = basePlan().days.first.copyWith(exercises: [curl]);
      final plan = basePlan().copyWith(days: [day]);
      AiChatResponse ask(Set<String> approved) => modifier().buildMachineBusyGuidance(
        text: 'La polea del curl de bíceps en polea baja está ocupada',
        activePlan: plan,
        profile: intermediateProfile,
        history: const [],
        trainerAlternatives: {curl.id: approved},
      );
      expect(ask({}).reply, isNot(contains(ex('dumbbell_curl').name)));
      final result = ask({'dumbbell_curl'});
      expect(result.reply, contains(ex('dumbbell_curl').name));
      expect(result.reply, contains('3×8–12'));
      expect(result.action.type, AiActionType.answer);
      expect(plan.days.first.exercises.single.id, curl.id);
    });

    test('máquina ocupada específica y genérica no modifican la rutina', () {
      final plan = basePlan();
      final outsideToday = modifier().buildMachineBusyGuidance(
        text: 'La máquina de prensa está ocupada',
        activePlan: plan,
        profile: intermediateProfile,
        history: const [],
      );
      expect(outsideToday.action.type, AiActionType.requestMoreInformation);
      final specific = modifier().buildMachineBusyGuidance(
        text: 'La máquina de prensa está ocupada',
        activePlan: plan.copyWith(days: [plan.days[1]]),
        profile: intermediateProfile,
        history: const [],
      );
      expect(specific.action.type, AiActionType.answer);
      expect(specific.reply, contains('Alternativa temporal solo para hoy'));
      expect(specific.reply, contains('Prensa'));

      final generic = modifier().buildMachineBusyGuidance(
        text: 'La máquina está ocupada',
        activePlan: plan,
        profile: intermediateProfile,
        history: const [],
      );
      expect(generic.action.type, AiActionType.requestMoreInformation);
      expect(generic.reply, contains('¿Cuál máquina está ocupada'));
    });

    test('buildPainGuidance identifica los ejercicios afectados de rodilla en la rutina activa', () {
      final plan = basePlan();
      final guidance = modifier().buildPainGuidance(
        'Me está molestando la rodilla',
        activePlan: plan,
        profile: intermediateProfile,
      );
      expect(guidance, startsWith('Pausá el movimiento que provoca dolor.'));
      expect(guidance, contains('rodilla'));
      expect(guidance, contains('Sentadilla trasera con barra'));
      expect(guidance, contains('Editar evaluación'));
    });
  });

  group('Coherencia de evaluación, chat y entrenamiento', () {
    test('Las negaciones claras no anulan otras limitaciones ni dolor actual', () {
      for (final text in ['Sin molestias', 'No tengo lesiones', 'Sin dolor', 'No me duele nada']) {
        expect(combineLimitations(text, 'Rodilla'), 'Rodilla');
        expect(painReport(text), isFalse);
        final p = intermediateProfile.copyWith(limitations: text);
        expect(allowedExercise(ex('seated_row'), p), isTrue);
      }
      expect(painReport('No me duele nada, pero me molesta la rodilla'), isTrue);
      expect(painReport('No me duele mucho el hombro'), isTrue);
      expect(painReport('Ya no me duele el hombro'), isFalse);
      expect(allowedExercise(ex('seated_row'), intermediateProfile.copyWith(limitations: 'Muñeca')), isFalse);
      expect(allowedExercise(ex('leg_press'), intermediateProfile.copyWith(limitations: 'Muñeca')), isTrue);
    });

    test('El objetivo de la evaluación guía al chat y al plan', () {
      const app = AppUserProfile(fullName: '', birthDate: '', phone: '', goal: 'Bajar grasa', limitations: 'Sin molestias');
      final context = UserProfileContext(trainingProfile: intermediateProfile, appProfile: app);
      expect(context.toMergedMap()['goal'], intermediateProfile.goal);
      expect(UserProfileContext(appProfile: app).goal, app.goal);
    });

    test('Versión exprés revisa el perfil actual y no excede el tiempo', () {
      final plan = basePlan();
      final response = modifier().buildTodayExpressPlan(
        activePlan: plan, availableMinutes: 30, history: const [],
        profile: intermediateProfile.copyWith(limitations: 'Hombro'),
      );
      expect(response.reply, contains('evaluación'));
      for (final e in plan.days.first.exercises) {
        expect(response.reply, isNot(contains(e.name)));
      }
      for (final minutes in [5, 10]) {
        final short = modifier().buildTodayExpressPlan(
          activePlan: plan, availableMinutes: minutes, history: const [], profile: intermediateProfile,
        );
        expect(short.reply, contains('al menos 15 minutos'));
        expect(short.reply, isNot(contains('×')));
      }
    });

    test('Los cambios de equipo solo ofrecen alternativas del entrenador', () {
      final curl = ex('low_pulley_bicep_curl');
      final plan = basePlan().copyWith(days: [basePlan().days.first.copyWith(exercises: [curl])]);
      String reply(Map<String, Set<String>> approved) => modifier().buildMachineBusyGuidance(
        text: 'La polea del curl de bíceps en polea baja está ocupada',
        activePlan: plan, profile: intermediateProfile, history: const [],
        trainerAlternatives: approved,
      ).reply;
      final approved = reply({curl.id: {'dumbbell_curl'}});
      expect(approved, contains(ex('dumbbell_curl').name));
      expect(approved, isNot(contains('Curl predicador')));
      expect(reply({}), isNot(contains(ex('dumbbell_curl').name)));
    });

    test('Las limitaciones no dejan días consecutivos de alta demanda', () {
      for (final limitation in ['Hombro sensible','Codo','Rodilla sensible','Muñeca','Evitar saltos']) {
        final profile = intermediateProfile.copyWith(limitations: limitation, minutesPerSession: 45);
        final plan = SplitPlanner(clock: () => now).generate(profile);
        final report = const WorkoutQualityValidator(ExerciseCatalog.exercises)
            .evaluate(plan, profile: profile, expectedDays: 4);
        expect(report.issues, isEmpty, reason: limitation);
        expect(report.analysis.consecutiveHeavyOverlaps, isEmpty);
      }
    });

    test('Se excluyen sentadillas y press militar sin quitar los ejercicios de pantorrilla', () {
      final p = intermediateProfile.copyWith(preferences: 'no quiero hacer sentadillas, sin press militar');
      for (final id in ['squat_barbell','belt_squat','barbell_split_squat','military_press','dumbbell_shoulder_press']) {
        expect(allowedExercise(ex(id), p), isFalse, reason: id);
      }
      expect(allowedExercise(ex('belt_squat_calf_raise'), p), isTrue);
    });

    testWidgets('Frecuencia y preferencias se comprueban antes de llamar a la IA', (tester) async {
      const id = 'qa-limites';
      final store = TrainingProfileStore(storageUserId: id);
      final plans = WorkoutPlanStore(storageUserId: id);
      await store.save(intermediateProfile);
      final service = _RecordingAiChatService();
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: Scaffold(body:
        AiChatPage(storageUserId: id, profileStore: store, planStore: plans,
          historyStore: WorkoutHistoryStore(storageUserId: id), chatService: service,
          onOpenTraining: () {}),
      )));
      await tester.pumpAndSettle();
      for (final query in ['Creame una rutina de 5 días para ganar masa muscular', 'No quiero hacer sentadillas']) {
        await tester.enterText(find.byType(TextField), query);
        await tester.tap(find.byIcon(Icons.send_rounded));
        await tester.pumpAndSettle();
        expect(find.textContaining(query.startsWith('Creame') ? 'evaluación permite 4' : 'excluir las sentadillas'), findsOneWidget);
      }
      expect(service.callCount, 0);
      expect(await plans.load(), isNull);
    });

    testWidgets('Los pedidos de distribución de las capturas crean vistas previas', (tester) async {
      const id = 'qa-distribucion-captura';
      final store = TrainingProfileStore(storageUserId: id);
      final plans = WorkoutPlanStore(storageUserId: id);
      final service = _RecordingAiChatService();
      final profile = intermediateProfile.copyWith(
        limitations: 'Espalda baja, Rodilla sensible, Tolerado: Abducción sentada en máquina, Tolerado: Elevación de talones en prensa',
      );
      await store.save(profile);
      await plans.save(basePlan());
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: Scaffold(body:
        AiChatPage(storageUserId: id, profileStore: store, planStore: plans,
          historyStore: WorkoutHistoryStore(storageUserId: id), chatService: service,
          onOpenTraining: () {}),
      )));
      await tester.pumpAndSettle();
      for (final query in [
        'quiero una rutina nueva que lleve 2 músculos por día',
        'hola quiero una nueva rutina que involucre 2 músculos por día',
        'pero me gustaría una rutina donde hago tren superior adelante primero día y en el segundo día para descansar el tren superior solo me toque ejercicios del tren inferior',
      ]) {
        await tester.enterText(find.byType(TextField), query);
        await tester.tap(find.byIcon(Icons.send_rounded));
        await tester.pumpAndSettle();
        expect(service.callCount, 0);
        expect((await plans.load())!.version, 1);
      }
      expect(find.textContaining('Rutina de tren superior e inferior'), findsWidgets);
      expect(find.text('Aplicar').last, findsOneWidget);
      await tester.ensureVisible(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      final saved = (await plans.load())!;
      expect(saved.version, 2);
      expect(saved.days.map((d) => d.title), ['Tren superior','Tren inferior','Tren superior','Tren inferior']);
      expect(saved.days[1].exercises.map((e) => e.id), everyElement(isIn(['seated_hip_abduction_machine','leg_press_calf_raise'])));
      expect(saved.days.expand((d) => d.exercises).every((e) => allowedExercise(e,profile)), isTrue);
    });

    test('Dos músculos principales por día y bloqueo con tren sin opciones', () {
      final planner = SplitPlanner(clock: () => now);
      for (final profile in [
        intermediateProfile,
        intermediateProfile.copyWith(limitations: 'Espalda baja, Rodilla sensible'),
        intermediateProfile.copyWith(limitations: 'Espalda baja, Rodilla sensible, Tolerado: Abducción sentada en máquina'),
      ]) {
        final plan = planner.generate(profile, twoGroupsPerDay: true);
        expect(plan.days, hasLength(profile.daysPerWeek));
        for (final day in plan.days) {
          expect(day.exercises.expand(SplitPlanner.primaryMuscleKeys).toSet(), hasLength(2));
        }
      }
      final restricted = intermediateProfile.copyWith(limitations: 'Espalda baja, Rodilla sensible');
      expect(() => planner.generate(restricted, alternateUpperLower:true),
        throwsA(isA<StateError>().having((e) => e.message, 'causa', contains('tren inferior'))));
      final singleLower = restricted.copyWith(
        limitations: '${restricted.limitations}, Tolerado: Abducción sentada en máquina',
      );
      final plan=planner.generate(singleLower, alternateUpperLower: true);
      expect(plan.days[1].exercises.map((e) => e.id), ['seated_hip_abduction_machine']);
    });

    test('Distribuciones explícitas respetan frecuencia, orden y minutos', () {
      final planner = SplitPlanner(clock: () => now);
      for (final days in [2, 3, 4, 5, 6, 7]) {
        for (final minutes in [30, 75]) {
          final profile = intermediateProfile.copyWith(daysPerWeek: days, minutesPerSession: minutes);
          for (final two in [false, true]) {
            final plan = planner.generate(profile, alternateUpperLower: true,
              startsWithUpper: false, twoGroupsPerDay: two);
            expect(plan.days, hasLength(days));
            for (final day in plan.days) {
              expect(day.title, day.dayNumber.isOdd ? 'Tren inferior' : 'Tren superior');
              expect(day.estimatedMinutes, lessThanOrEqualTo(minutes));
              if (two) expect(day.exercises.expand(SplitPlanner.primaryMuscleKeys).toSet(), hasLength(2));
            }
          }
        }
      }
    });

    testWidgets('Una prueba de dolor pide confirmación y conserva la evaluación', (tester) async {
      const id = 'qa-retiro-prueba';
      final store = TrainingProfileStore(storageUserId: id);
      final plans = WorkoutPlanStore(storageUserId: id);
      final profile = intermediateProfile.copyWith(limitations: 'Rodilla sensible');
      await store.save(profile);
      final service = _RecordingAiChatService();
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: Scaffold(body:
        AiChatPage(storageUserId: id, profileStore: store, planStore: plans,
          historyStore: WorkoutHistoryStore(storageUserId: id), chatService: service,
          onOpenTraining: () {}),
      )));
      await tester.pumpAndSettle();
      Future<void> ask(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.byIcon(Icons.send_rounded));
        await tester.pumpAndSettle();
      }
      await ask('Me duele la rodilla');
      expect(await store.needsReview(), isTrue);
      await ask('olvídalo era mentira');
      expect(find.textContaining('Si el reporte de dolor fue solo una prueba'), findsOneWidget);
      expect(await store.needsReview(), isTrue);
      await ask('Confirmo que fue una prueba y no tengo dolor');
      expect(await store.needsReview(), isFalse);
      expect((await store.load())!.toJson(), profile.toJson());
      expect(await plans.load(), isNull);
      expect(service.callCount, 0);
    });

    testWidgets('Una propuesta de un día no se puede aplicar si se pidieron tres', (tester) async {
      const id = 'qa-frecuencia';
      final store = TrainingProfileStore(storageUserId: id);
      final plans = WorkoutPlanStore(storageUserId: id);
      await store.save(intermediateProfile.copyWith(daysPerWeek: 3));
      final service = _RecordingAiChatService(replyBuilder: (_) => AiChatResponse(
        reply: 'Propuesta breve.',
        action: AiWorkoutAction(type: AiActionType.proposeWorkout, expectedVersion: 0,
          plan: basePlan().copyWith(days: [basePlan().days.first])),
      ));
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: Scaffold(body:
        AiChatPage(storageUserId: id, profileStore: store, planStore: plans,
          historyStore: WorkoutHistoryStore(storageUserId: id), chatService: service,
          onOpenTraining: () {}),
      )));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Quiero una rutina de tres días');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(service.callCount, 1);
      expect(find.textContaining('días solicitados'), findsOneWidget);
      expect(find.text('Aplicar'), findsNothing);
      expect(await plans.load(), isNull);
    });
  });

  group('Punto 8 · Integración UI en AiChatPage y móvil estrecho', () {
    testWidgets('sustituir sentadilla, cancelar, aplicar, conservar historial y restaurar versión anterior', (
      tester,
    ) async {
      const userId = 'p8-replace';
      final profileStore = TrainingProfileStore(storageUserId: userId);
      final planStore = WorkoutPlanStore(storageUserId: userId);
      final historyStore = WorkoutHistoryStore(storageUserId: userId);
      await profileStore.save(intermediateProfile);
      await planStore.save(basePlan());
      await historyStore.add(
        WorkoutSession(
          planId: 'plan_p8',
          planName: 'Torso / Pierna Base',
          dayNumber: 2,
          dayTitle: 'Pierna A',
          completedAt: now.subtract(const Duration(days: 3)),
          durationSeconds: 2700,
          results: [
            ExerciseResult(
              exerciseId: ExerciseCatalog.byId('squat_barbell').stableId,
              exerciseName: 'Sentadilla trasera con barra',
              sets: const [SetResult(weightKg: 80, repetitions: 8, completed: true)],
            ),
          ],
        ),
      );
      final service = _RecordingAiChatService();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AiChatPage(
              storageUserId: userId,
              profileStore: profileStore,
              planStore: planStore,
              historyStore: historyStore,
              chatService: service,
              onOpenTraining: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Pedir cambio puntual y Cancelar
      await tester.enterText(find.byType(TextField), 'Cambiame solamente el ejercicio de sentadilla');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(service.callCount, 0);
      expect(find.textContaining('Sustitución puntual · Día 2'), findsOneWidget);

      await tester.ensureVisible(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect((await planStore.load())!.version, 1);

      // 2. Pedir de nuevo y Aplicar
      await tester.enterText(find.byType(TextField), 'Cambiame solamente el ejercicio de sentadilla');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar').last);
      await tester.pumpAndSettle();

      final applied = await planStore.load();
      expect(applied!.version, 2);
      expect(applied.days[1].exercises.first.id, isNot('squat_barbell'));
      // Historial intacto
      expect((await historyStore.load()).length, 1);

      // 3. Restaurar versión anterior
      await tester.tap(find.text('Restaurar versión anterior'));
      await tester.pumpAndSettle();
      final restored = await planStore.load();
      expect(restored!.version, 3);
      expect(restored.days[1].exercises.first.id, 'squat_barbell');
    });

    testWidgets('semana temporal no altera plan hasta pedir aplicar; dolor pausa y bloquea propuestas', (
      tester,
    ) async {
      const userId = 'p8-temp';
      final profileStore = TrainingProfileStore(storageUserId: userId);
      final planStore = WorkoutPlanStore(storageUserId: userId);
      final historyStore = WorkoutHistoryStore(storageUserId: userId);
      await profileStore.save(intermediateProfile);
      await planStore.save(basePlan());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AiChatPage(
              storageUserId: userId,
              profileStore: profileStore,
              planStore: planStore,
              historyStore: historyStore,
              chatService: _RecordingAiChatService(),
              onOpenTraining: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Temporal: 3 días esta semana -> solo texto, sin botón Aplicar
      await tester.enterText(find.byType(TextField), 'Esta semana solo puedo venir tres días');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cambio temporal solo para esta semana'), findsOneWidget);
      expect(find.text('Aplicar'), findsNothing);
      expect((await planStore.load())!.days.length, 4);

      // Aplicar esta semana -> muestra tarjeta, aplica 3 días, y permite restaurar 4 días
      await tester.enterText(find.byType(TextField), 'Aplicar esta semana de 3 días');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      expect((await planStore.load())!.days.length, 3);

      await tester.tap(find.text('Restaurar versión anterior'));
      await tester.pumpAndSettle();
      expect((await planStore.load())!.days.length, 4);

      // Reporte de dolor en rodilla -> activa revisión y lista ejercicio afectado
      await tester.enterText(find.byType(TextField), 'Me está molestando la rodilla');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(await profileStore.needsReview(), isTrue);
      expect(find.textContaining('Pausá el movimiento que provoca dolor'), findsOneWidget);
      expect(find.textContaining('Sentadilla trasera con barra'), findsWidgets);
    });

    testWidgets('Smoke móvil sin overflow (360×640, textScaler 1.2) con tarjeta replace_exercise', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const userId = 'p8-mobile';
      final profileStore = TrainingProfileStore(storageUserId: userId);
      final planStore = WorkoutPlanStore(storageUserId: userId);
      final historyStore = WorkoutHistoryStore(storageUserId: userId);
      await profileStore.save(intermediateProfile);
      await planStore.save(basePlan());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.2),
            ),
            child: Scaffold(
              body: AiChatPage(
                storageUserId: userId,
                profileStore: profileStore,
                planStore: planStore,
                historyStore: historyStore,
                chatService: _RecordingAiChatService(),
                onOpenTraining: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Cambiame solamente el ejercicio de sentadilla');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Punto 9: AiChatPage acepta y aplica acciones estructuradas remotas de Supabase', (
      tester,
    ) async {
      const userId = 'p9-structured';
      final profileStore = TrainingProfileStore(storageUserId: userId);
      final planStore = WorkoutPlanStore(storageUserId: userId);
      final historyStore = WorkoutHistoryStore(storageUserId: userId);
      await profileStore.save(intermediateProfile);

      final initial = basePlan().copyWith(
        id: 'plan_p9_remote',
        version: 1,
        days: [basePlan().days.first],
      );
      final modified = initial.copyWith(
        version: 2,
        changeReason: 'Ajuste remoto estructurado',
        days: [
          initial.days.first.copyWith(
            exercises: [
              initial.days.first.exercises.first,
              ex('dumbbell_press', sets: 3, minReps: 10, maxReps: 12, rest: 90),
              ...initial.days.first.exercises.skip(2),
            ],
          ),
        ],
      );
      final replaced = modified.copyWith(
        version: 3,
        changeReason: 'Reemplazo remoto puntual',
        days: [
          modified.days.first.copyWith(
            exercises: [
              modified.days.first.exercises.first,
              ex('incline_dumbbell_press', sets: 3, minReps: 10, maxReps: 12, rest: 90),
              ...modified.days.first.exercises.skip(2),
            ],
          ),
        ],
      );

      final service = _RecordingAiChatService(
        replyBuilder: (msg) {
          if (msg.contains('primera')) {
            return AiChatResponse(
              reply: 'Aquí tienes tu primera rutina estructurada.',
              action: AiWorkoutAction(
                type: AiActionType.proposeWorkout,
                plan: initial,
                expectedVersion: 0,
              ),
            );
          }
          if (msg.contains('ajusta')) {
            return AiChatResponse(
              reply: 'Ajusté el primer ejercicio manteniendo todo lo demás.',
              action: AiWorkoutAction(
                type: AiActionType.modifyWorkout,
                plan: modified,
                expectedVersion: 1,
                expectedPlanId: initial.id,
              ),
            );
          }
          if (msg.contains('alternativa remota')) {
            return AiChatResponse(
              reply: 'Cambié solo el ejercicio indicado.',
              action: AiWorkoutAction(
                type: AiActionType.replaceExercise,
                plan: replaced,
                expectedVersion: 2,
                expectedPlanId: initial.id,
                dayNumber: 1,
                exerciseId: modified.days.first.exercises[1].stableId,
              ),
            );
          }
          return const AiChatResponse(
            reply: '¿Prefieres entrenar por la mañana o por la tarde?',
            action: AiWorkoutAction(type: AiActionType.requestMoreInformation),
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AiChatPage(
              storageUserId: userId,
              profileStore: profileStore,
              planStore: planStore,
              historyStore: historyStore,
              chatService: service,
              onOpenTraining: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. request_more_information
      await tester.enterText(find.byType(TextField), 'Tengo una duda de horario');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('¿Prefieres entrenar por la mañana o por la tarde?'), findsOneWidget);
      expect(find.text('Aplicar'), findsNothing);

      // 2. propose_workout remoto
      await tester.enterText(find.byType(TextField), 'Arma mi primera rutina');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      expect((await planStore.load())!.version, 1);

      // 3. modify_workout remoto
      await tester.enterText(find.byType(TextField), 'Por favor ajusta el primer bloque de mi rutina');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      final v2 = await planStore.load();
      expect(v2!.version, 2);
      expect(v2.days.first.exercises[1].id, 'dumbbell_press');

      // 4. replace_exercise remoto
      await tester.enterText(find.byType(TextField), 'Cambia mi rutina con una alternativa remota');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar').last);
      await tester.pumpAndSettle();
      final v3 = await planStore.load();
      expect(v3!.version, 3);
      expect(v3.days.first.exercises[1].id, 'incline_dumbbell_press');
    });
  });
}
