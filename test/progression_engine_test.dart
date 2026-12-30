import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/ai_chat/data/ai_chat_service.dart';
import 'package:fit_body_gym/features/ai_chat/models/ai_chat_response.dart';
import 'package:fit_body_gym/features/ai_chat/pages/ai_chat_page.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/progress/pages/progress_page.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/progression_engine.dart';
import 'package:fit_body_gym/features/training/data/workout_history_store.dart';
import 'package:fit_body_gym/features/training/data/workout_plan_store.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/training/models/workout_session.dart';
import 'package:fit_body_gym/features/training/pages/training_page.dart';
import 'package:fit_body_gym/features/training/pages/workout_session_page.dart';

class _CapturingAiChatService extends AiChatService {
  Map<String, dynamic>? lastProgressSummary;
  String? lastMessage;
  int callCount = 0;

  @override
  Future<AiChatResponse> reply({
    required String message,
    required List<Map<String, String>> history,
    Map<String, dynamic>? trainingProfile,
    Map<String, dynamic>? activeWorkout,
    Map<String, dynamic>? progressSummary,
  }) async {
    lastMessage = message;
    lastProgressSummary = progressSummary;
    callCount++;
    return const AiChatResponse(
      reply: 'Todo listo.',
      action: AiWorkoutAction(type: AiActionType.answer),
    );
  }
}

void main() {
  final now = DateTime(2026, 12, 30, 14);
  ProgressionEngine engine() => ProgressionEngine(now: now);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  WorkoutExercise makeEx(
    String id, {
    int sets = 3,
    int minReps = 8,
    int maxReps = 12,
    int targetRir = 2,
  }) => ExerciseCatalog.byId(id).copyWith(
    sets: sets,
    targetMin: minReps,
    targetMax: maxReps,
    targetRir: targetRir,
  );

  WorkoutSession makeSession({
    required int daysAgo,
    String planId = 'plan_1',
    String planName = 'Plan A',
    int dayNumber = 1,
    required List<ExerciseResult> results,
  }) => WorkoutSession(
    planId: planId,
    planName: planName,
    dayNumber: dayNumber,
    dayTitle: 'Día $dayNumber',
    completedAt: now.subtract(Duration(days: daysAgo)),
    durationSeconds: 3000,
    results: results,
  );

  ExerciseResult makeRes(
    WorkoutExercise ex, {
    required double kg,
    required int reps,
    int sets = 3,
    int rir = 2,
    int difficulty = 3,
    bool completed = true,
    bool discomfort = false,
    String notes = '',
  }) => ExerciseResult(
    exerciseId: ex.stableId,
    exerciseName: ex.name,
    difficulty: difficulty,
    discomfort: discomfort,
    notes: notes,
    sets: List.generate(
      sets,
      (_) => SetResult(
        weightKg: kg,
        repetitions: reps,
        rir: rir,
        completed: completed,
      ),
    ),
  );

  WorkoutPlan makePlan({
    int block = 1,
    int week = 1,
    int totalWeeks = 4,
    List<WorkoutDay>? days,
  }) => WorkoutPlan(
    id: 'plan_1',
    name: 'Plan A',
    goal: 'Ganar masa muscular',
    createdAt: now.subtract(const Duration(days: 28)),
    block: block,
    week: week,
    totalWeeks: totalWeeks,
    days: days ??
        [
          WorkoutDay(
            dayNumber: 1,
            title: 'Torso A',
            focus: 'Empuje y tirón',
            exercises: [
              makeEx('bench_press_barbell'),
              makeEx('seated_row'),
            ],
          ),
          WorkoutDay(
            dayNumber: 2,
            title: 'Pierna A',
            focus: 'Tren inferior',
            exercises: [
              makeEx('leg_press'),
              makeEx('leg_curl'),
            ],
          ),
        ],
  );

  group('Punto 7 · ProgressionEngine por ejercicio', () {
    test('sin historial devuelve Peso inicial', () {
      final rec = engine().evaluateExercise(makeEx('bench_press_barbell'), const []);
      expect(rec.action, ExerciseProgressionAction.maintain);
      expect(rec.badge, 'Peso inicial');
      expect(rec.sessionsAnalyzed, 0);
    });

    test('doble progresión: incrementos realistas por equipo y compuesto', () {
      final bench = makeEx('bench_press_barbell');
      final legPress = makeEx('leg_press');
      final dbPress = makeEx('dumbbell_press');
      final cable = makeEx('rope_tricep_pushdown');
      final dips = makeEx('parallel_dips');

      final rBench = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 60, reps: 12, rir: 2)]),
      ]);
      expect(rBench.action, ExerciseProgressionAction.increaseLoad);
      expect(rBench.recommendedWeightKg, 62.5);

      final rLeg = engine().evaluateExercise(legPress, [
        makeSession(daysAgo: 2, results: [makeRes(legPress, kg: 120, reps: 12, rir: 2)]),
      ]);
      expect(rLeg.action, ExerciseProgressionAction.increaseLoad);
      expect(rLeg.recommendedWeightKg, 125.0);

      final rDbLight = engine().evaluateExercise(dbPress, [
        makeSession(daysAgo: 2, results: [makeRes(dbPress, kg: 14, reps: 12, rir: 2)]),
      ]);
      expect(rDbLight.recommendedWeightKg, 15.0);

      final rDbHeavy = engine().evaluateExercise(dbPress, [
        makeSession(daysAgo: 2, results: [makeRes(dbPress, kg: 24, reps: 12, rir: 2)]),
      ]);
      expect(rDbHeavy.recommendedWeightKg, 26.0);

      final rCable = engine().evaluateExercise(cable, [
        makeSession(daysAgo: 2, results: [makeRes(cable, kg: 20, reps: 12, rir: 2)]),
      ]);
      expect(rCable.recommendedWeightKg, 21.25);

      final rDips = engine().evaluateExercise(dips, [
        makeSession(daysAgo: 2, results: [makeRes(dips, kg: 0, reps: 12, rir: 2)]),
      ]);
      expect(rDips.action, ExerciseProgressionAction.increaseLoad);
      expect(rDips.recommendedWeightKg, 2.5);
    });

    test('bloquea subida si faltan series, RIR bajo, dificultad alta o adherencia < 60 %', () {
      final bench = makeEx('bench_press_barbell');
      final incomplete = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 60, reps: 12, sets: 2, rir: 2)]),
      ]);
      expect(incomplete.action, ExerciseProgressionAction.maintain);

      final lowRir = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 60, reps: 12, rir: 0, difficulty: 5)]),
      ]);
      expect(lowRir.action, ExerciseProgressionAction.maintain);

      final lowAdherence = engine().evaluateExercise(
        bench,
        [makeSession(daysAgo: 2, results: [makeRes(bench, kg: 60, reps: 12, rir: 2)])],
        rollingAdherence: 0.45,
      );
      expect(lowAdherence.action, ExerciseProgressionAction.maintain);
      expect(lowAdherence.reason, contains('60 %'));
    });

    test('sube reps dentro del rango y reduce 10 % si cae bajo el mínimo', () {
      final bench = makeEx('bench_press_barbell', minReps: 8, maxReps: 12);
      final buildReps = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 60, reps: 10, rir: 2)]),
      ]);
      expect(buildReps.action, ExerciseProgressionAction.increaseReps);

      final reduce = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 60, reps: 6, rir: 1, difficulty: 4)]),
      ]);
      expect(reduce.action, ExerciseProgressionAction.reduceLoad);
      expect(reduce.recommendedWeightKg, lessThan(60));
    });

    test('estancamiento: 3 sesiones -> micro-descarga, 4 sesiones -> sustituir o revisar', () {
      final bench = makeEx('bench_press_barbell');
      final three = [
        makeSession(daysAgo: 18, results: [makeRes(bench, kg: 70, reps: 9, rir: 1, difficulty: 4)]),
        makeSession(daysAgo: 11, results: [makeRes(bench, kg: 70, reps: 9, rir: 1, difficulty: 4)]),
        makeSession(daysAgo: 4, results: [makeRes(bench, kg: 70, reps: 9, rir: 1, difficulty: 4)]),
      ];
      final rec3 = engine().evaluateExercise(bench, three);
      expect(rec3.isStagnated, isTrue);
      expect(rec3.stagnatedSessions, 3);
      expect(rec3.action, ExerciseProgressionAction.deload);

      final four = [
        makeSession(daysAgo: 25, results: [makeRes(bench, kg: 70, reps: 9, rir: 1, difficulty: 4)]),
        ...three,
      ];
      final rec4 = engine().evaluateExercise(bench, four);
      expect(rec4.isStagnated, isTrue);
      expect(rec4.stagnatedSessions, 4);
      expect(rec4.action, ExerciseProgressionAction.substituteOrReview);
    });

    test('omisiones repetidas y molestias escalan correctamente', () {
      final row = makeEx('seated_row');
      final skipped = engine().evaluateExercise(row, [
        makeSession(daysAgo: 10, results: [makeRes(row, kg: 40, reps: 0, completed: false)]),
        makeSession(daysAgo: 3, results: [makeRes(row, kg: 40, reps: 0, completed: false)]),
      ]);
      expect(skipped.action, ExerciseProgressionAction.substituteOrReview);
      expect(skipped.skippedCount, 2);

      final onePain = engine().evaluateExercise(row, [
        makeSession(daysAgo: 5, results: [makeRes(row, kg: 40, reps: 8, discomfort: true)]),
      ]);
      expect(onePain.action, ExerciseProgressionAction.stopAndConsult);
      expect(onePain.needsProfessionalReview, isFalse);

      final twoPain = engine().evaluateExercise(row, [
        makeSession(daysAgo: 12, results: [makeRes(row, kg: 40, reps: 8, discomfort: true)]),
        makeSession(daysAgo: 4, results: [makeRes(row, kg: 40, reps: 8, discomfort: true)]),
      ]);
      expect(twoPain.action, ExerciseProgressionAction.stopAndConsult);
      expect(twoPain.needsProfessionalReview, isTrue);
    });

    test('cardio progresa solo con esfuerzo bajo', () {
      final walk = ExerciseCatalog.byId('treadmill_walk').copyWith(
        sets: 1,
        targetMin: 10,
        targetMax: 15,
      );
      final easy = engine().evaluateExercise(walk, [
        makeSession(daysAgo: 2, results: [makeRes(walk, kg: 0, reps: 15, sets: 1, rir: 4, difficulty: 2)]),
      ]);
      expect(easy.action, ExerciseProgressionAction.increaseReps);

      final hard = engine().evaluateExercise(walk, [
        makeSession(daysAgo: 2, results: [makeRes(walk, kg: 0, reps: 8, sets: 1, rir: 1, difficulty: 4)]),
      ]);
      expect(hard.action, ExerciseProgressionAction.reduceLoad);
    });
  });

  group('Punto 7 · Bloques, fatiga sistémica y estabilidad de rutina', () {
    test('semanas 1–3 conservan la rutina sin cambiarla semanalmente', () {
      final plan = makePlan(block: 1, totalWeeks: 4);
      final bench = plan.days.first.exercises.first;
      final hist = [
        makeSession(daysAgo: 10, dayNumber: 1, results: [makeRes(bench, kg: 60, reps: 12, rir: 2)]),
        makeSession(daysAgo: 6, dayNumber: 2, results: [makeRes(plan.days[1].exercises.first, kg: 100, reps: 10, rir: 2)]),
        makeSession(daysAgo: 2, dayNumber: 1, results: [makeRes(bench, kg: 60, reps: 12, rir: 2)]),
      ];
      final a = engine().evaluatePlan(plan, history: hist);
      expect(a.decision, RoutineDecision.keepRoutine);
      expect(a.shouldKeepRoutine, isTrue);
      expect(a.currentWeek, 2);
      expect(a.phase, BlockPhase.accumulation);
    });

    test('fatiga sistémica activa semana de descarga manteniendo la rutina', () {
      final plan = makePlan(block: 1, totalWeeks: 4);
      final bench = plan.days.first.exercises.first;
      final hist = [
        makeSession(daysAgo: 10, dayNumber: 1, results: [makeRes(bench, kg: 70, reps: 8, rir: 0, difficulty: 5)]),
        makeSession(daysAgo: 6, dayNumber: 2, results: [makeRes(plan.days[1].exercises.first, kg: 120, reps: 8, rir: 0, difficulty: 5)]),
        makeSession(daysAgo: 2, dayNumber: 1, results: [makeRes(bench, kg: 70, reps: 8, rir: 0, difficulty: 5)]),
      ];
      final a = engine().evaluatePlan(plan, history: hist);
      expect(a.systemicFatigue, isTrue);
      expect(a.needsDeload, isTrue);
      expect(a.decision, RoutineDecision.applyDeloadWeek);
      expect(a.shouldKeepRoutine, isTrue);
      expect(a.exerciseRecommendations[bench.stableId]!.action, ExerciseProgressionAction.deload);
    });

    test('al completar las 4 semanas habilita revisión del siguiente bloque', () {
      final plan = makePlan(block: 1, totalWeeks: 4);
      final bench = plan.days.first.exercises.first;
      final hist = List.generate(
        8,
        (i) => makeSession(
          daysAgo: 26 - (i * 3),
          dayNumber: (i % 2) + 1,
          results: [makeRes(bench, kg: 60 + i * 2.5, reps: 10, rir: 2, difficulty: 3)],
        ),
      );
      final a = engine().evaluatePlan(plan, history: hist);
      expect(a.completedWeeks, 4);
      expect(a.decision, RoutineDecision.reviewNewBlock);
      expect(a.shouldKeepRoutine, isFalse);
      final summary = engine().buildAiProgressSummary(plan: plan, history: hist);
      expect(summary['decision'], 'reviewNewBlock');
      expect(summary['block'], 1);
      expect(summary['exercises'], isA<List>());
    });

    test('molestias en varios ejercicios disparan revisión profesional', () {
      final plan = makePlan(block: 1, totalWeeks: 4);
      final hist = [
        makeSession(
          daysAgo: 3,
          dayNumber: 1,
          results: [
            makeRes(plan.days[0].exercises[0], kg: 60, reps: 8, discomfort: true),
            makeRes(plan.days[0].exercises[1], kg: 45, reps: 8, discomfort: true),
          ],
        ),
      ];
      final a = engine().evaluatePlan(plan, history: hist);
      expect(a.needsProfessionalReview, isTrue);
      expect(a.decision, RoutineDecision.professionalReview);
    });
  });

  group('Punto 7 · Integración UI (Sesión, Progreso y Chat IA)', () {
    testWidgets('WorkoutSessionPage muestra recomendación inteligente y chips de esfuerzo/molestia', (
      tester,
    ) async {
      final bench = makeEx('bench_press_barbell');
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-session');
      await historyStore.add(
        makeSession(
          daysAgo: 2,
          results: [makeRes(bench, kg: 60, reps: 12, rir: 2, difficulty: 3)],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WorkoutSessionPage(
            planName: 'Plan A',
            storageUserId: 'p7-session',
            historyStore: historyStore,
            day: WorkoutDay(
              dayNumber: 1,
              title: 'Torso A',
              focus: 'Pecho',
              exercises: [bench],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Subir a 62.5 kg'), findsOneWidget);
      expect(find.text('Duro'), findsOneWidget);
      expect(find.text('Molestia'), findsOneWidget);

      await tester.ensureVisible(find.text('Molestia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Molestia'));
      await tester.pumpAndSettle();
      expect(
        find.text('Detén este ejercicio si hay dolor y usa Ver alternativa.'),
        findsOneWidget,
      );
    });

    testWidgets('ProgressPage muestra tarjeta Progresión inteligente y badge por ejercicio', (
      tester,
    ) async {
      final plan = makePlan(block: 1, totalWeeks: 4);
      final bench = plan.days.first.exercises.first;
      final planStore = WorkoutPlanStore(storageUserId: 'p7-progress');
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-progress');
      await planStore.save(plan);
      await historyStore.add(
        makeSession(
          daysAgo: 2,
          dayNumber: 2,
          results: [makeRes(plan.days[1].exercises.first, kg: 100, reps: 10, rir: 2, difficulty: 3)],
        ),
      );
      await historyStore.add(
        makeSession(
          daysAgo: 1,
          dayNumber: 1,
          results: [makeRes(bench, kg: 60, reps: 12, rir: 2, difficulty: 3)],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: ProgressPage(
              storageUserId: 'p7-progress',
              planStore: planStore,
              historyStore: historyStore,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Progresión inteligente'), findsOneWidget);
      expect(find.textContaining('Subir carga: 1'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Subir a 62.5 kg'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Subir a 62.5 kg'), findsOneWidget);
    });

    testWidgets('AiChatPage responde consultas de progresión y envía progressSummary a la IA', (
      tester,
    ) async {
      final plan = makePlan(block: 1, totalWeeks: 4);
      final bench = plan.days.first.exercises.first;
      final profileStore = TrainingProfileStore(storageUserId: 'p7-chat');
      final planStore = WorkoutPlanStore(storageUserId: 'p7-chat');
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-chat');
      await profileStore.save(
        const TrainingProfile(
          weightKg: 76,
          heightCm: 175,
          age: 28,
          goal: 'Ganar masa muscular',
          experience: 'Intermedio',
          daysPerWeek: 2,
          minutesPerSession: 60,
          preferences: '',
          limitations: '',
          equipment: 'Gimnasio completo',
        ),
      );
      await planStore.save(plan);
      await historyStore.add(
        makeSession(
          daysAgo: 2,
          dayNumber: 2,
          results: [makeRes(plan.days[1].exercises.first, kg: 100, reps: 10, rir: 2, difficulty: 3)],
        ),
      );
      await historyStore.add(
        makeSession(
          daysAgo: 1,
          dayNumber: 1,
          results: [makeRes(bench, kg: 60, reps: 12, rir: 2, difficulty: 3)],
        ),
      );
      final service = _CapturingAiChatService();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AiChatPage(
              storageUserId: 'p7-chat',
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

      await tester.enterText(find.byType(TextField), '¿Cómo voy con mi progreso?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cumplimiento semanal'), findsOneWidget);
      expect(find.textContaining('Subir a 62.5 kg'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Gracias coach');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(service.lastProgressSummary, isNotNull);
      expect(service.lastProgressSummary!['block'], 1);
      expect(service.lastProgressSummary!['readyToIncreaseCount'], 1);
    });
  });

  group('Punto 7 · Casos límite pulidos y estabilidad móvil', () {
    test('0 kg en ejercicio con equipo pide registrar peso; peso corporal sugiere lastre o reps', () {
      final bench = makeEx('bench_press_barbell');
      final benchZero = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 0, reps: 12, rir: 2)]),
      ]);
      expect(benchZero.action, ExerciseProgressionAction.maintain);
      expect(benchZero.badge, 'Anotar peso (kg)');
      expect(benchZero.recommendedWeightKg, isNull);

      final benchZeroDrop = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 0, reps: 6, rir: 1, difficulty: 4)]),
      ]);
      expect(benchZeroDrop.action, ExerciseProgressionAction.reduceLoad);
      expect(benchZeroDrop.badge, 'Bajar carga');
      expect(benchZeroDrop.recommendedWeightKg, isNull);

      final dips = makeEx('parallel_dips');
      final dipsMax = engine().evaluateExercise(dips, [
        makeSession(daysAgo: 2, results: [makeRes(dips, kg: 0, reps: 12, rir: 2)]),
      ]);
      expect(dipsMax.action, ExerciseProgressionAction.increaseLoad);
      expect(dipsMax.recommendedWeightKg, 2.5);

      final dipsBuild = engine().evaluateExercise(dips, [
        makeSession(daysAgo: 2, results: [makeRes(dips, kg: 0, reps: 10, rir: 2)]),
      ]);
      expect(dipsBuild.action, ExerciseProgressionAction.increaseReps);
      expect(dipsBuild.reason, isNot(contains('0 kg')));
      expect(dipsBuild.reason, contains('peso corporal'));
    });

    test('adherencia en semana 1 no bloquea subida; ventana >= 10 días con < 60 % sí bloquea', () {
      final fourDayPlan = WorkoutPlan(
        id: 'plan_4d',
        name: 'Torso / Pierna',
        goal: 'Ganar masa muscular',
        createdAt: now.subtract(const Duration(days: 2)),
        days: [
          WorkoutDay(dayNumber: 1, title: 'Torso A', focus: 'Empuje', exercises: [makeEx('bench_press_barbell')]),
          WorkoutDay(dayNumber: 2, title: 'Pierna A', focus: 'Cuádriceps', exercises: [makeEx('leg_press')]),
          WorkoutDay(dayNumber: 3, title: 'Torso B', focus: 'Tirón', exercises: [makeEx('seated_row')]),
          WorkoutDay(dayNumber: 4, title: 'Pierna B', focus: 'Posterior', exercises: [makeEx('leg_curl')]),
        ],
      );
      final bench = fourDayPlan.days.first.exercises.first;

      final dayOne = engine().evaluatePlan(fourDayPlan, history: [
        makeSession(daysAgo: 1, planId: 'plan_4d', dayNumber: 1, results: [makeRes(bench, kg: 60, reps: 12, rir: 2)]),
      ]);
      expect(dayOne.adherenceGateActive, isFalse);
      expect(dayOne.exerciseRecommendations[bench.stableId]!.action, ExerciseProgressionAction.increaseLoad);

      final lowAdh = engine().evaluatePlan(fourDayPlan, history: [
        makeSession(daysAgo: 21, planId: 'plan_4d', dayNumber: 2, results: [makeRes(fourDayPlan.days[1].exercises.first, kg: 100, reps: 10, rir: 2)]),
        makeSession(daysAgo: 2, planId: 'plan_4d', dayNumber: 1, results: [makeRes(bench, kg: 60, reps: 12, rir: 2)]),
      ]);
      expect(lowAdh.adherenceGateActive, isTrue);
      expect(lowAdh.rollingAdherence, lessThan(0.60));
      final benchLow = lowAdh.exerciseRecommendations[bench.stableId]!;
      expect(benchLow.action, ExerciseProgressionAction.maintain);
      expect(benchLow.reason, contains('60 %'));
    });

    test('series piramidales / back-off consolidan peso de trabajo en vez de bajar', () {
      final bench = makeEx('bench_press_barbell');
      final session = WorkoutSession(
        planId: 'plan_1',
        planName: 'Plan A',
        dayNumber: 1,
        dayTitle: 'Torso A',
        completedAt: now.subtract(const Duration(days: 2)),
        durationSeconds: 3000,
        results: [
          ExerciseResult(
            exerciseId: bench.stableId,
            exerciseName: bench.name,
            difficulty: 3,
            sets: const [
              SetResult(weightKg: 60, repetitions: 12, rir: 2, completed: true),
              SetResult(weightKg: 60, repetitions: 12, rir: 2, completed: true),
              SetResult(weightKg: 50, repetitions: 12, rir: 2, completed: true),
            ],
          ),
        ],
      );
      final rec = engine().evaluateExercise(bench, [session]);
      expect(rec.action, ExerciseProgressionAction.maintain);
      expect(rec.badge, 'Consolidar 60 kg');
      expect(rec.recommendedWeightKg, 60);
    });

    test('molestia resuelta, molestia expirada (>28d) y nota de dolor agudo', () {
      final bench = makeEx('bench_press_barbell');
      final row = makeEx('seated_row');
      final plan = makePlan();

      // Molestia resuelta en dos ejercicios -> no dispara revisión profesional
      final resolvedHist = [
        makeSession(daysAgo: 14, dayNumber: 1, results: [
          makeRes(bench, kg: 60, reps: 10, discomfort: true),
          makeRes(row, kg: 45, reps: 10, discomfort: true),
        ]),
        makeSession(daysAgo: 3, dayNumber: 1, results: [
          makeRes(bench, kg: 60, reps: 12, rir: 2, difficulty: 3, discomfort: false),
          makeRes(row, kg: 45, reps: 12, rir: 2, difficulty: 3, discomfort: false),
        ]),
      ];
      final benchResolved = engine().evaluateExercise(bench, resolvedHist);
      expect(benchResolved.action, ExerciseProgressionAction.increaseLoad);
      expect(benchResolved.discomfortCount, 0);

      final planResolved = engine().evaluatePlan(plan, history: resolvedHist);
      expect(planResolved.needsProfessionalReview, isFalse);
      expect(planResolved.discomfortCount, 0);

      // Molestia expirada (>28 días)
      final stale = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 35, results: [makeRes(bench, kg: 60, reps: 8, discomfort: true)]),
        makeSession(daysAgo: 2, results: [makeRes(bench, kg: 60, reps: 12, rir: 2, difficulty: 3)]),
      ]);
      expect(stale.action, ExerciseProgressionAction.increaseLoad);
      expect(stale.discomfortCount, 0);

      // Nota de dolor punzante escala a revisión profesional en 1 sola sesión
      final severe = engine().evaluateExercise(bench, [
        makeSession(daysAgo: 1, results: [
          makeRes(bench, kg: 60, reps: 8, discomfort: true, notes: 'Dolor punzante en el hombro'),
        ]),
      ]);
      expect(severe.action, ExerciseProgressionAction.stopAndConsult);
      expect(severe.needsProfessionalReview, isTrue);
    });

    testWidgets('WorkoutSessionPage persiste esfuerzo, RIR heredado al añadir serie y molestia', (
      tester,
    ) async {
      final bench = makeEx('bench_press_barbell', sets: 3, minReps: 8, maxReps: 12);
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-persist');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WorkoutSessionPage(
            planName: 'Plan A',
            planId: 'plan_1',
            storageUserId: 'p7-persist',
            historyStore: historyStore,
            day: WorkoutDay(
              dayNumber: 1,
              title: 'Torso A',
              focus: 'Pecho',
              exercises: [bench],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final weightFields = find.widgetWithText(TextField, 'Peso (kg)');
      final repFields = find.widgetWithText(TextField, 'Reps');
      for (var i = 0; i < 3; i++) {
        await tester.enterText(weightFields.at(i), '60');
        await tester.enterText(repFields.at(i), '12');
      }

      await tester.ensureVisible(find.text('Duro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Duro'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Añadir serie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Añadir serie'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Molestia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Molestia'));
      await tester.pumpAndSettle();

      final checkboxes = find.byType(Checkbox);
      expect(checkboxes, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(checkboxes.at(i));
        await tester.pumpAndSettle();
        await tester.tap(checkboxes.at(i));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Finalizar entrenamiento'));
      await tester.pumpAndSettle();

      final saved = await historyStore.load();
      expect(saved, hasLength(1));
      final res = saved.first.results.single;
      expect(res.difficulty, 4);
      expect(res.discomfort, isTrue);
      expect(res.sets, hasLength(4));
      for (final st in res.sets) {
        expect(st.completed, isTrue);
        expect(st.weightKg, 60);
        expect(st.repetitions, 12);
        expect(st.rir, 1);
      }
    });

    testWidgets('WorkoutSessionPage muestra banner de descarga por fatiga sistémica', (
      tester,
    ) async {
      final bench = makeEx('bench_press_barbell');
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-deload');
      await historyStore.add(makeSession(daysAgo: 10, results: [makeRes(bench, kg: 70, reps: 8, rir: 0, difficulty: 5)]));
      await historyStore.add(makeSession(daysAgo: 6, results: [makeRes(bench, kg: 70, reps: 8, rir: 0, difficulty: 5)]));
      await historyStore.add(makeSession(daysAgo: 2, results: [makeRes(bench, kg: 70, reps: 8, rir: 0, difficulty: 5)]));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WorkoutSessionPage(
            planName: 'Plan A',
            storageUserId: 'p7-deload',
            historyStore: historyStore,
            day: WorkoutDay(
              dayNumber: 1,
              title: 'Torso A',
              focus: 'Pecho',
              exercises: [bench],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Semana de descarga activa'), findsOneWidget);
      expect(find.textContaining('Descarga ·'), findsOneWidget);
    });

    testWidgets('AiChatPage distingue preguntas de descarga/bloque, dolor y solicitudes de cambio', (
      tester,
    ) async {
      final profileStore = TrainingProfileStore(storageUserId: 'p7-chat-edge');
      final planStore = WorkoutPlanStore(storageUserId: 'p7-chat-edge');
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-chat-edge');
      await profileStore.save(
        const TrainingProfile(
          weightKg: 76,
          heightCm: 175,
          age: 28,
          goal: 'Ganar masa muscular',
          experience: 'Intermedio',
          daysPerWeek: 2,
          minutesPerSession: 60,
          preferences: '',
          limitations: '',
          equipment: 'Gimnasio completo',
        ),
      );
      final plan = makePlan(block: 1, totalWeeks: 4);
      await planStore.save(plan);
      final service = _CapturingAiChatService();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AiChatPage(
              storageUserId: 'p7-chat-edge',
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

      // Sin historial + plan activo -> respuesta amigable sin "0 %"
      await tester.enterText(find.byType(TextField), '¿Cómo voy con mi progreso?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Completá tu primera sesión'), findsOneWidget);
      expect(find.textContaining('0 %'), findsNothing);

      // Con historial -> "¿Necesito semana de descarga?" y "¿Cuándo cambio mi rutina?"
      await historyStore.add(makeSession(daysAgo: 2, dayNumber: 1, results: [
        makeRes(plan.days.first.exercises.first, kg: 60, reps: 12, rir: 2, difficulty: 3),
      ]));
      await tester.enterText(find.byType(TextField), '¿Necesito semana de descarga?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cumplimiento semanal'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '¿Cuándo cambio mi rutina?');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bloque 1 · Semana 1'), findsWidgets);

      // Solicitud imperativa de cambio llega al servicio de IA
      final callsBefore = service.callCount;
      await tester.enterText(find.byType(TextField), 'Quiero cambiar mi rutina porque estoy estancado');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(service.callCount, callsBefore + 1);
      expect(service.lastMessage, 'Quiero cambiar mi rutina porque estoy estancado');

      // Dolor + estancamiento dispara protocolo de seguridad por dolor
      await tester.enterText(find.byType(TextField), 'Me duele el hombro y estoy estancado');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pausá el movimiento que provoca dolor'), findsOneWidget);
    });

    testWidgets('AiChatPage localProposal mantiene bloque a mitad y avanza al bloque 2 al completar', (
      tester,
    ) async {
      final profileStore = TrainingProfileStore(storageUserId: 'p7-block');
      final planStore = WorkoutPlanStore(storageUserId: 'p7-block');
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-block');
      await profileStore.save(
        const TrainingProfile(
          weightKg: 76,
          heightCm: 175,
          age: 28,
          goal: 'Ganar masa muscular',
          experience: 'Intermedio',
          daysPerWeek: 2,
          minutesPerSession: 60,
          preferences: '',
          limitations: '',
          equipment: 'Gimnasio completo',
        ),
      );
      final plan = makePlan(block: 1, week: 1, totalWeeks: 4);
      final bench = plan.days.first.exercises.first;
      await planStore.save(plan);
      await historyStore.add(makeSession(daysAgo: 6, dayNumber: 1, results: [makeRes(bench, kg: 60, reps: 10)]));
      await historyStore.add(makeSession(daysAgo: 2, dayNumber: 2, results: [makeRes(plan.days[1].exercises.first, kg: 100, reps: 10)]));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AiChatPage(
              storageUserId: 'p7-block',
              profileStore: profileStore,
              planStore: planStore,
              historyStore: historyStore,
              onOpenTraining: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Crear mi rutina'));
      await tester.pumpAndSettle();
      expect(find.textContaining('conviene sostener la misma rutina'), findsOneWidget);

      // Completar las 4 semanas del bloque 1
      for (var i = 0; i < 6; i++) {
        await historyStore.add(
          makeSession(
            daysAgo: 24 - (i * 3),
            dayNumber: (i % 2) + 1,
            results: [makeRes(bench, kg: 60 + i * 2.5, reps: 10)],
          ),
        );
      }
      await tester.tap(find.text('Crear mi rutina'));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      final appliedButtons = find.text('Aplicar');
      await tester.ensureVisible(appliedButtons.last);
      await tester.pumpAndSettle();
      await tester.tap(appliedButtons.last);
      await tester.pumpAndSettle();
      final saved = await planStore.load();
      expect(saved, isNotNull);
      expect(saved!.block, 2);
      expect(saved.week, 1);
    });

    testWidgets('Smoke móvil sin overflow (360×640, textScaler 1.2) en Sesión, Entrenar y Progreso', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final plan = makePlan(block: 1, totalWeeks: 4);
      final bench = plan.days.first.exercises.first;
      final planStore = WorkoutPlanStore(storageUserId: 'p7-mobile');
      final historyStore = WorkoutHistoryStore(storageUserId: 'p7-mobile');
      await planStore.save(plan);
      await historyStore.add(makeSession(daysAgo: 10, dayNumber: 1, results: [makeRes(bench, kg: 70, reps: 8, rir: 0, difficulty: 5)]));
      await historyStore.add(makeSession(daysAgo: 6, dayNumber: 2, results: [makeRes(plan.days[1].exercises.first, kg: 120, reps: 8, rir: 0, difficulty: 5)]));
      await historyStore.add(makeSession(daysAgo: 2, dayNumber: 1, results: [makeRes(bench, kg: 70, reps: 8, rir: 0, difficulty: 5)]));

      Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.2),
          ),
          child: child,
        ),
      );

      final prevOnError = FlutterError.onError;
      FlutterErrorDetails? captured;
      FlutterError.onError = (details) {
        captured ??= details;
        debugPrint(details.toString());
      };
      addTearDown(() => FlutterError.onError = prevOnError);

      await tester.pumpWidget(wrap(
        WorkoutSessionPage(
          planName: plan.name,
          storageUserId: 'p7-mobile',
          historyStore: historyStore,
          day: plan.days.first,
          deloadActive: true,
        ),
      ));
      await tester.pumpAndSettle();
      expect(captured, isNull, reason: 'WorkoutSessionPage overflow: $captured');

      await tester.pumpWidget(wrap(
        Scaffold(
          body: TrainingPage(
            storageUserId: 'p7-mobile',
            planStore: planStore,
            historyStore: historyStore,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(captured, isNull, reason: 'TrainingPage overflow: $captured');

      await tester.pumpWidget(wrap(
        Scaffold(
          body: ProgressPage(
            storageUserId: 'p7-mobile',
            planStore: planStore,
            historyStore: historyStore,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(captured, isNull, reason: 'ProgressPage overflow: $captured');
    });
  });
}
