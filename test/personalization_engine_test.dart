import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/ai_chat/pages/ai_chat_page.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/training/data/demo_workout_generator.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/personalization_profile.dart';
import 'package:fit_body_gym/features/training/data/split_planner.dart';
import 'package:fit_body_gym/features/training/data/training_rules.dart';
import 'package:fit_body_gym/features/training/data/workout_history_store.dart';
import 'package:fit_body_gym/features/training/data/workout_plan_store.dart';
import 'package:fit_body_gym/features/training/models/workout_session.dart';

TrainingProfile baseProfile({
  double weightKg = 74,
  double heightCm = 174,
  int age = 28,
  String goal = 'Ganar masa muscular',
  String experience = 'Intermedio',
  int days = 4,
  int minutes = 60,
  String preferences = '',
  String limitations = '',
  String location = 'Gimnasio',
  String equipment = 'Gimnasio completo',
  String dailyActivity = 'Sin indicar',
  double? sleepHours,
  List<String> priorities = const [],
}) => TrainingProfile(
  weightKg: weightKg,
  heightCm: heightCm,
  age: age,
  goal: goal,
  experience: experience,
  daysPerWeek: days,
  minutesPerSession: minutes,
  preferences: preferences,
  limitations: limitations,
  trainingLocation: location,
  equipment: equipment,
  dailyActivity: dailyActivity,
  sleepHours: sleepHours,
  priorityMuscles: priorities,
);

WorkoutSession makeSession({
  required DateTime completedAt,
  required List<ExerciseResult> results,
  int dayNumber = 1,
}) => WorkoutSession(
  planName: 'Rutina personalizada inicial',
  dayNumber: dayNumber,
  dayTitle: 'Torso A',
  completedAt: completedAt,
  durationSeconds: 3000,
  results: results,
);

void main() {
  DateTime fixedClock() => DateTime(2026, 12, 29, 12);
  final validator = WorkoutPlanValidator(ExerciseCatalog.exercises);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Punto 4 · Estrategias diferenciadas por objetivo', () {
    test('las 5 metas producen estrategias, razones y prescripciones distintas', () {
      const goals = [
        'Ganar masa muscular',
        'Bajar grasa',
        'Aumentar fuerza',
        'Mejorar condición física',
        'Mantenerme activo',
      ];
      final strategies = <GoalStrategy>{};
      final reasons = <String>{};
      final plans = <GoalStrategy, int>{};

      for (final goal in goals) {
        final p = baseProfile(goal: goal, days: 4, minutes: 60);
        final pers = SplitPlanner.personalize(p, now: fixedClock());
        final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);

        expect(validator.validate(plan, profile: p), isEmpty);
        strategies.add(pers.goalStrategy);
        reasons.add(plan.changeReason);
        plans[pers.goalStrategy] = plan.days
            .expand((d) => d.exercises)
            .where((e) => e.type == 'cardio')
            .length;
      }

      expect(strategies.length, 5);
      expect(reasons.length, 5);
      expect(plans[GoalStrategy.hypertrophy], 0);
      expect(plans[GoalStrategy.strength], 0);
      expect(plans[GoalStrategy.fatLoss]!, greaterThan(0));
      expect(plans[GoalStrategy.conditioning]!, greaterThan(0));

      final strengthPlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(baseProfile(goal: 'Aumentar fuerza', days: 4, minutes: 75));
      final hyperPlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(baseProfile(goal: 'Ganar masa muscular', days: 4, minutes: 75));
      final activePlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(baseProfile(goal: 'Mantenerme activo', days: 4, minutes: 60));

      final strengthFirst = strengthPlan.days.first.exercises.first;
      final hyperFirst = hyperPlan.days.first.exercises.first;
      expect(strengthFirst.minReps, lessThan(hyperFirst.minReps));
      expect(strengthFirst.restSeconds, greaterThan(hyperFirst.restSeconds));
      expect(
        activePlan.days.expand((d) => d.exercises)
            .where((e) => e.type != 'cardio')
            .every((e) => e.targetRir >= 3 && e.sets <= 3),
        isTrue,
      );
    });

    test('bajar grasa NUNCA genera días compuestos únicamente por cardio (matriz 147)', () {
      var count = 0;
      for (var days = 1; days <= 7; days++) {
        for (final level in ['Principiante', 'Intermedio', 'Avanzado']) {
          for (final minutes in [15, 20, 30, 45, 60, 75, 90]) {
            final p = baseProfile(
              goal: 'Bajar grasa',
              experience: level,
              days: days,
              minutes: minutes,
            );
            final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
            expect(
              validator.validate(plan, profile: p),
              isEmpty,
              reason: 'Falló validador: $days d, $level, $minutes min',
            );

            for (final day in plan.days) {
              if (day.title.toLowerCase().contains('recuperación')) continue;
              final strengthCount = day.exercises
                  .where((e) => e.type != 'cardio')
                  .length;
              final cardioCount = day.exercises
                  .where((e) => e.type == 'cardio')
                  .length;
              final minExpectedStrength = minutes <= 20 ? 1 : 2;

              expect(
                strengthCount,
                greaterThanOrEqualTo(minExpectedStrength),
                reason:
                    'Poca fuerza en $days d, $level, $minutes min (Día ${day.dayNumber})',
              );
              expect(
                strengthCount,
                greaterThan(cardioCount),
                reason:
                    'Día dominado por cardio en $days d, $level, $minutes min',
              );
              expect(cardioCount, lessThanOrEqualTo(1));
            }
            count++;
          }
        }
      }
      expect(count, 147);
    });
  });

  group('Punto 4 · Edad, peso/estatura (IMC), actividad cotidiana y sueño', () {
    test('adolescente, adulto maduro y adulto mayor ajustan carga axial, RIR y cardio (1–7 días)', () {
      for (var days = 1; days <= 7; days++) {
        for (final age in [16, 56, 68]) {
          final p = baseProfile(
            age: age,
            days: days,
            minutes: 60,
            goal: 'Bajar grasa',
          );
          final pers = SplitPlanner.personalize(p, now: fixedClock());
          final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
          expect(validator.validate(plan, profile: p), isEmpty);

          if (age == 16) {
            expect(pers.ageBracket, AgeBracket.adolescent);
            expect(pers.avoidHeavyAxialSpinal, isTrue);
            expect(pers.minRirFloor, 3);
            for (final day in plan.days) {
              final highCount = day.exercises
                  .where((e) => SplitPlanner.fatigueTier(e) == FatigueTier.high)
                  .length;
              expect(highCount, lessThanOrEqualTo(1));
            }
          } else if (age == 56) {
            expect(pers.ageBracket, AgeBracket.matureAdult);
            expect(pers.preferLowImpactCardio, isTrue);
          } else {
            expect(pers.ageBracket, AgeBracket.olderAdult);
            expect(pers.avoidHighImpactRunning, isTrue);
            expect(pers.avoidHeavyAxialSpinal, isTrue);
            expect(pers.minRirFloor, 3);
            expect(
              plan.days
                  .expand((d) => d.exercises)
                  .any((e) => e.id == 'treadmill_run'),
              isFalse,
            );
            expect(
              plan.days
                  .expand((d) => d.exercises)
                  .where((e) => e.type != 'cardio')
                  .every((e) => e.targetRir >= 3 && e.sets <= 3),
              isTrue,
            );
          }
        }
      }
    });

    test('IMC alto evita carrera y calistenia pesada sin asistencia; IMC bajo en hipertrofia omite cardio no pedido', () {
      final highBmi = baseProfile(
        weightKg: 115,
        heightCm: 172,
        goal: 'Bajar grasa',
        days: 4,
        minutes: 60,
      );
      final highPers = SplitPlanner.personalize(highBmi, now: fixedClock());
      expect(highPers.bmiTier, BmiImpactTier.highJointLoad);
      expect(highPers.avoidHighImpactRunning, isTrue);
      expect(highPers.avoidUnassistedHeavyBodyweight, isTrue);
      expect(highPers.preferLowImpactCardio, isTrue);

      final highPlan = DemoWorkoutGenerator(clock: fixedClock).generate(highBmi);
      expect(validator.validate(highPlan, profile: highBmi), isEmpty);
      final highIds = highPlan.days
          .expand((d) => d.exercises)
          .map((e) => e.id)
          .toSet();
      expect(highIds.contains('treadmill_run'), isFalse);
      expect(
        highIds.intersection(
          PersonalizationProfile.unassistedHeavyBodyweightIds,
        ),
        isEmpty,
      );
      final cardioEx = highPlan.days
          .expand((d) => d.exercises)
          .where((e) => e.type == 'cardio')
          .toList();
      expect(cardioEx, isNotEmpty);
      expect(
        cardioEx.every(
          (e) => PersonalizationProfile.lowImpactCardioIds.contains(e.id),
        ),
        isTrue,
      );

      final lowBmi = baseProfile(
        weightKg: 52,
        heightCm: 178,
        goal: 'Ganar masa muscular',
        days: 4,
        minutes: 60,
      );
      final lowPers = SplitPlanner.personalize(lowBmi, now: fixedClock());
      final lowPlan = DemoWorkoutGenerator(clock: fixedClock).generate(lowBmi);
      expect(lowPers.bmiTier, BmiImpactTier.lightweight);
      expect(
        lowPlan.days
            .expand((d) => d.exercises)
            .any((e) => e.type == 'cardio'),
        isFalse,
      );
    });

    test('actividad cotidiana sedentaria vs exigente ajusta recuperación, fatiga y cardio', () {
      final sedentary = baseProfile(
        dailyActivity: 'Paso mucho tiempo sentado',
        goal: 'Mantenerme activo',
        days: 4,
        minutes: 60,
      );
      final sedPers = SplitPlanner.personalize(sedentary, now: fixedClock());
      expect(sedPers.dailyActivity, DailyActivityLevel.sedentary);
      expect(sedPers.preferPosturalCounterbalance, isTrue);
      expect(sedPers.includeCardioForDay(0, 4, 60), isTrue);
      expect(sedPers.includeCardioForDay(1, 4, 60), isTrue);

      final demanding = baseProfile(
        dailyActivity: 'Mi actividad es físicamente exigente',
        goal: 'Bajar grasa',
        days: 4,
        minutes: 60,
      );
      final demPers = SplitPlanner.personalize(demanding, now: fixedClock());
      expect(demPers.dailyActivity, DailyActivityLevel.physicallyDemanding);
      expect(demPers.recoveryCapacity, RecoveryCapacity.moderate);
      expect(demPers.maxHighFatiguePerDay, 1);
      expect(demPers.includeCardioForDay(0, 4, 60), isTrue);
      expect(demPers.includeCardioForDay(1, 4, 60), isFalse);

      final demPlan = DemoWorkoutGenerator(clock: fixedClock).generate(demanding);
      for (final day in demPlan.days) {
        final highCount = day.exercises
            .where((e) => SplitPlanner.fatigueTier(e) == FatigueTier.high)
            .length;
        expect(highCount, lessThanOrEqualTo(1));
      }
    });

    test('sueño < 6 h reduce capacidad de recuperación, series, fatiga y exige RIR >= 3', () {
      final wellRested = baseProfile(sleepHours: 8.0, days: 4, minutes: 75);
      final deprived = baseProfile(sleepHours: 5.0, days: 4, minutes: 75);

      final restPers = SplitPlanner.personalize(wellRested, now: fixedClock());
      final depPers = SplitPlanner.personalize(deprived, now: fixedClock());

      expect(restPers.recoveryCapacity, RecoveryCapacity.optimal);
      expect(depPers.sleepTier, SleepRecoveryTier.deprived);
      expect(depPers.recoveryCapacity, RecoveryCapacity.compromised);
      expect(depPers.maxHighFatiguePerDay, 1);
      expect(depPers.minRirFloor, 3);

      final restPlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(wellRested);
      final depPlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(deprived);

      final restSets = restPlan.days
          .expand((d) => d.exercises)
          .fold<int>(0, (s, e) => s + e.sets);
      final depSets = depPlan.days
          .expand((d) => d.exercises)
          .fold<int>(0, (s, e) => s + e.sets);

      expect(depSets, lessThan(restSets));
      expect(
        depPlan.days
            .expand((d) => d.exercises)
            .where((e) => e.type != 'cardio')
            .every((e) => e.targetRir >= 3),
        isTrue,
      );
      expect(depPlan.changeReason, contains('sueño'));
    });
  });

  group('Punto 4 · Preferencias explícitas y equipamiento', () {
    test('sin barra, sin poleas y sin correr/sin impacto se cumplen estrictamente', () {
      final noBarbell = baseProfile(preferences: 'sin barra', days: 4);
      final pBar = DemoWorkoutGenerator(clock: fixedClock).generate(noBarbell);
      expect(validator.validate(pBar, profile: noBarbell), isEmpty);
      expect(
        pBar.days
            .expand((d) => d.exercises)
            .any((e) => e.equipment == 'barbell'),
        isFalse,
      );

      final noCables = baseProfile(preferences: 'sin poleas', days: 4);
      final pCab = DemoWorkoutGenerator(clock: fixedClock).generate(noCables);
      expect(validator.validate(pCab, profile: noCables), isEmpty);
      expect(
        pCab.days
            .expand((d) => d.exercises)
            .any((e) => e.equipment == 'cable'),
        isFalse,
      );

      final noRun = baseProfile(
        goal: 'Mejorar condición física',
        preferences: 'sin correr',
        days: 4,
      );
      final pRun = DemoWorkoutGenerator(clock: fixedClock).generate(noRun);
      expect(validator.validate(pRun, profile: noRun), isEmpty);
      expect(
        pRun.days
            .expand((d) => d.exercises)
            .any((e) => e.id == 'treadmill_run'),
        isFalse,
      );
    });

    test('preferencias positivas de cardio y equipo priorizan opciones pedidas', () {
      final bike = baseProfile(
        goal: 'Mejorar condición física',
        preferences: 'prefiero bici spinning',
        days: 3,
        minutes: 60,
      );
      final bikePlan = DemoWorkoutGenerator(clock: fixedClock).generate(bike);
      expect(
        bikePlan.days
            .expand((d) => d.exercises)
            .any((e) => e.id == 'spinning_bike'),
        isTrue,
      );

      final elliptical = baseProfile(
        goal: 'Bajar grasa',
        preferences: 'eliptica',
        days: 3,
        minutes: 60,
      );
      final ellipPlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(elliptical);
      expect(
        ellipPlan.days
            .expand((d) => d.exercises)
            .any(
              (e) =>
                  e.id == 'elliptical_trainer' ||
                  e.id == 'hybrid_climber_elliptical',
            ),
        isTrue,
      );

      final cables = baseProfile(preferences: 'poleas', days: 4, minutes: 60);
      final cablesPlan = DemoWorkoutGenerator(clock: fixedClock).generate(cables);
      expect(
        cablesPlan.days
            .expand((d) => d.exercises)
            .any((e) => e.equipment == 'cable'),
        isTrue,
      );

      for (final equip in [
        'Gimnasio básico',
        'Mancuernas y bandas',
        'Solo peso corporal',
      ]) {
        final location = equip == 'Gimnasio básico' ? 'Gimnasio' : 'Casa';
        final p = baseProfile(
          equipment: equip,
          location: location,
          days: 3,
          minutes: 45,
        );
        final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
        expect(validator.validate(plan, profile: p), isEmpty);
      }
    });
  });

  group('Punto 4 · Historial real de entrenamiento', () {
    test('reincorporación tras >=14 días reduce series, fatiga y fija RIR >= 3', () {
      final p = baseProfile(days: 4, minutes: 75);
      final oldHistory = [
        makeSession(
          completedAt: fixedClock().subtract(const Duration(days: 20)),
          results: const [
            ExerciseResult(
              exerciseId: 'bench_press_barbell',
              exerciseName: 'Press de banca plano con barra',
              sets: [SetResult(weightKg: 60, repetitions: 10, completed: true)],
            ),
          ],
        ),
      ];

      final pers = SplitPlanner.personalize(
        p,
        history: oldHistory,
        now: fixedClock(),
      );
      expect(pers.history.isReentryAfterLayoff, isTrue);
      expect(pers.recoveryCapacity, RecoveryCapacity.compromised);
      expect(pers.maxHighFatiguePerDay, 1);
      expect(pers.minRirFloor, 3);
      expect(pers.setAdjustment, -1);

      final plan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(p, history: oldHistory);
      expect(
        plan.days
            .expand((d) => d.exercises)
            .where((e) => e.type != 'cardio')
            .every((e) => e.targetRir >= 3),
        isTrue,
      );
      expect(plan.changeReason, contains('reincorporación'));
    });

    test('molestia reciente en un ejercicio lo sustituye por una alternativa segura', () {
      final p = baseProfile(days: 4, minutes: 75);
      final basePlan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
      final targetExercise = basePlan.days.first.exercises.first;

      final discomfortHistory = [
        makeSession(
          completedAt: fixedClock().subtract(const Duration(days: 4)),
          results: [
            ExerciseResult(
              exerciseId: targetExercise.id,
              exerciseName: targetExercise.name,
              discomfort: true,
              sets: const [
                SetResult(weightKg: 50, repetitions: 8, completed: true),
              ],
            ),
          ],
        ),
      ];

      final adaptedPlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(p, history: discomfortHistory);
      expect(validator.validate(adaptedPlan, profile: p), isEmpty);
      expect(
        adaptedPlan.days
            .expand((d) => d.exercises)
            .any((e) => e.id == targetExercise.id),
        isFalse,
      );
      expect(adaptedPlan.changeReason, contains('molestia previa'));
    });

    test('alta tasa de ejercicios omitidos reduce maxExercisesPerDay', () {
      final p = baseProfile(days: 4, minutes: 60);
      final skipHistory = [
        makeSession(
          completedAt: fixedClock().subtract(const Duration(days: 2)),
          results: const [
            ExerciseResult(
              exerciseId: 'bench_press_barbell',
              exerciseName: 'Press plano',
              sets: [SetResult(weightKg: 60, repetitions: 10, completed: true)],
            ),
            ExerciseResult(
              exerciseId: 'lat_pulldown',
              exerciseName: 'Jalón',
              sets: [SetResult(repetitions: 0, completed: false)],
            ),
          ],
        ),
        makeSession(
          completedAt: fixedClock().subtract(const Duration(days: 4)),
          results: const [
            ExerciseResult(
              exerciseId: 'leg_press',
              exerciseName: 'Prensa',
              sets: [SetResult(weightKg: 100, repetitions: 10, completed: true)],
            ),
            ExerciseResult(
              exerciseId: 'leg_curl',
              exerciseName: 'Curl femoral',
              sets: [SetResult(repetitions: 0, completed: false)],
            ),
          ],
        ),
      ];
      final pers = SplitPlanner.personalize(
        p,
        history: skipHistory,
        now: fixedClock(),
      );
      expect(pers.history.highSkipRate, isTrue);
      expect(pers.maxExercisesPerDay, 6);
    });

    test('señal de fatiga acumulada (RIR bajo / dificultad alta) limita carga sistémica', () {
      final p = baseProfile(days: 4, minutes: 75);
      final fatigueHistory = List.generate(
        3,
        (i) => makeSession(
          completedAt: fixedClock().subtract(Duration(days: i * 2 + 1)),
          results: const [
            ExerciseResult(
              exerciseId: 'squat_barbell',
              exerciseName: 'Sentadilla',
              difficulty: 5,
              sets: [
                SetResult(
                  weightKg: 100,
                  repetitions: 6,
                  rir: 0,
                  completed: true,
                ),
              ],
            ),
          ],
        ),
      );
      final pers = SplitPlanner.personalize(
        p,
        history: fatigueHistory,
        now: fixedClock(),
      );
      expect(pers.history.highFatigueSignal, isTrue);
      expect(pers.recoveryCapacity, RecoveryCapacity.compromised);
      expect(pers.maxHighFatiguePerDay, 1);
    });

    test('alta constancia detecta isHighConsistency y mantiene carga completa', () {
      final p = baseProfile(days: 4, minutes: 75);
      final consistentHistory = List.generate(
        8,
        (i) => makeSession(
          completedAt: fixedClock().subtract(Duration(days: i * 2 + 1)),
          results: const [
            ExerciseResult(
              exerciseId: 'dumbbell_row',
              exerciseName: 'Remo con mancuerna',
              difficulty: 3,
              sets: [
                SetResult(
                  weightKg: 24,
                  repetitions: 10,
                  rir: 2,
                  completed: true,
                ),
              ],
            ),
          ],
        ),
      );
      final pers = SplitPlanner.personalize(
        p,
        history: consistentHistory,
        now: fixedClock(),
      );
      expect(pers.history.isHighConsistency, isTrue);
      expect(pers.recoveryCapacity, RecoveryCapacity.optimal);
      expect(pers.setAdjustment, 0);
      expect(pers.maxExercisesPerDay, 7);
    });
  });

  group('Punto 4 · Integración con Chat IA', () {
    testWidgets('Crear mi rutina usa WorkoutHistoryStore para adaptar molestias y reincorporación', (
      tester,
    ) async {
      const userId = 'personalization-chat-test';
      final profileStore = TrainingProfileStore(storageUserId: userId);
      final planStore = WorkoutPlanStore(storageUserId: userId);
      final historyStore = WorkoutHistoryStore(storageUserId: userId);

      final profile = baseProfile(
        days: 4,
        minutes: 75,
        goal: 'Ganar masa muscular',
      );
      await profileStore.save(profile);

      final baseline = DemoWorkoutGenerator().generate(profile);
      final discomfortExercise = baseline.days.first.exercises.first;

      await historyStore.add(
        makeSession(
          completedAt: DateTime.now().subtract(const Duration(days: 18)),
          results: [
            ExerciseResult(
              exerciseId: discomfortExercise.id,
              exerciseName: discomfortExercise.name,
              discomfort: true,
              sets: const [
                SetResult(weightKg: 50, repetitions: 8, completed: true),
              ],
            ),
          ],
        ),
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
              onOpenTraining: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Crear mi rutina'));
      await tester.pumpAndSettle();

      expect(find.textContaining('reincorporación progresiva'), findsOneWidget);
      expect(
        find.textContaining('molestia previa'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Aplicar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      final saved = await planStore.load();
      expect(saved, isNotNull);
      expect(
        saved!.days
            .expand((d) => d.exercises)
            .any((e) => e.id == discomfortExercise.id),
        isFalse,
      );
    });
  });

  group('Punto 4 · Pulido y pruebas de estrés / casos límite', () {
    test('principiante IMC alto en bajar grasa (4d, 60m) conserva fuerza completa, core y añade cardio de bajo impacto', () {
      final p = baseProfile(
        weightKg: 115,
        heightCm: 172,
        age: 34,
        goal: 'Bajar grasa',
        experience: 'Principiante',
        days: 4,
        minutes: 60,
        dailyActivity: 'Paso mucho tiempo sentado',
        sleepHours: 7,
      );
      final pers = SplitPlanner.personalize(p, now: fixedClock());
      expect(pers.bmi, isNotNull);
      expect(pers.bmi!, closeTo(38.87, 0.05));
      expect(pers.bmiTier, BmiImpactTier.highJointLoad);

      final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
      expect(validator.validate(plan, profile: p), isEmpty);
      final analysis = SplitPlanner.analyze(plan);
      expect(analysis.upperSets, greaterThan(0));
      expect(analysis.lowerSets, greaterThan(0));
      expect(analysis.effectiveSetsByMuscle[MuscleGroupKey.core] ?? 0, greaterThan(0));

      for (final day in plan.days) {
        final strength = day.exercises.where((e) => e.type != 'cardio').toList();
        final cardio = day.exercises.where((e) => e.type == 'cardio').toList();
        final totalSets = day.exercises.fold<int>(0, (s, e) => s + e.sets);
        expect(strength.length, 5);
        expect(cardio.length, 1);
        expect(totalSets, lessThanOrEqualTo(12));
        expect(
          PersonalizationProfile.lowImpactCardioIds.contains(cardio.single.id),
          isTrue,
        );
      }
    });

    test('adolescente (16) y adulto mayor (68) evitan carga axial pesada en barra y Smith', () {
      const restrictedIds = {
        'military_press',
        'military_press_smith',
        'smith_machine_squat',
        'squat_barbell',
        'front_squat_barbell',
        'sumo_squat_barbell',
        'deadlift_conventional',
        'deadlift_sumo',
        'romanian_deadlift_barbell',
        'rack_pull',
      };
      for (final age in [16, 68]) {
        for (final goal in [
          'Mejorar condición física',
          'Ganar masa muscular',
          'Mantenerme activo',
        ]) {
          final p = baseProfile(age: age, goal: goal, days: 3, minutes: 60);
          final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
          expect(validator.validate(plan, profile: p), isEmpty);
          final usedIds = plan.days
              .expand((d) => d.exercises)
              .map((e) => e.id)
              .toSet();
          expect(
            usedIds.intersection(restrictedIds),
            isEmpty,
            reason: 'Edad $age / $goal usó carga axial pesada: ${usedIds.intersection(restrictedIds)}',
          );
        }
      }
    });

    test('negaciones naturales en español excluyen sin activar afinidad falsa', () {
      final noCardio = baseProfile(
        goal: 'Bajar grasa',
        preferences: 'no quiero cardio',
        days: 4,
      );
      final noCardioPers = SplitPlanner.personalize(noCardio, now: fixedClock());
      expect(noCardioPers.preferences.noCardio, isTrue);
      expect(noCardioPers.preferences.prefersCardio, isFalse);
      final noCardioPlan = DemoWorkoutGenerator(clock: fixedClock).generate(noCardio);
      expect(validator.validate(noCardioPlan, profile: noCardio), isEmpty);
      expect(
        noCardioPlan.days.expand((d) => d.exercises).any((e) => e.type == 'cardio'),
        isFalse,
      );

      final noBarbell = baseProfile(
        goal: 'Aumentar fuerza',
        preferences: 'no me gustan las barras',
        days: 4,
      );
      final noBarbellPers = SplitPlanner.personalize(noBarbell, now: fixedClock());
      expect(noBarbellPers.preferences.noBarbell, isTrue);
      expect(noBarbellPers.preferences.prefersBarbell, isFalse);
      final noBarbellPlan = DemoWorkoutGenerator(clock: fixedClock).generate(noBarbell);
      expect(validator.validate(noBarbellPlan, profile: noBarbell), isEmpty);
      expect(
        noBarbellPlan.days.expand((d) => d.exercises).any((e) => e.equipment == 'barbell'),
        isFalse,
      );

      final avoidDumbbell = baseProfile(preferences: 'evitar mancuernas', days: 4);
      final avoidDbPers = SplitPlanner.personalize(avoidDumbbell, now: fixedClock());
      expect(avoidDbPers.preferences.noDumbbells, isTrue);
      expect(avoidDbPers.preferences.prefersDumbbells, isFalse);
      final avoidDbPlan = DemoWorkoutGenerator(clock: fixedClock).generate(avoidDumbbell);
      expect(validator.validate(avoidDbPlan, profile: avoidDumbbell), isEmpty);
      expect(
        avoidDbPlan.days.expand((d) => d.exercises).any((e) => e.equipment == 'dumbbell'),
        isFalse,
      );

      final noMachine = baseProfile(preferences: 'sin maquina', days: 4);
      final noMachPers = SplitPlanner.personalize(noMachine, now: fixedClock());
      expect(noMachPers.preferences.noMachines, isTrue);
      expect(noMachPers.preferences.prefersMachines, isFalse);
      final noMachPlan = DemoWorkoutGenerator(clock: fixedClock).generate(noMachine);
      expect(validator.validate(noMachPlan, profile: noMachine), isEmpty);
      expect(
        noMachPlan.days.expand((d) => d.exercises).any((e) => e.equipment == 'machine'),
        isFalse,
      );

      final bikeNotRun = baseProfile(
        goal: 'Mejorar condición física',
        preferences: 'no quiero correr, prefiero bici',
        days: 3,
        minutes: 60,
      );
      final bikePers = SplitPlanner.personalize(bikeNotRun, now: fixedClock());
      expect(bikePers.preferences.noRunningOrImpact, isTrue);
      expect(bikePers.preferences.noCardio, isFalse);
      expect(bikePers.preferences.prefersCardio, isTrue);
      expect(bikePers.preferences.preferredCardioIds, contains('spinning_bike'));
      final bikePlan = DemoWorkoutGenerator(clock: fixedClock).generate(bikeNotRun);
      expect(validator.validate(bikePlan, profile: bikeNotRun), isEmpty);
      final bikeIds = bikePlan.days.expand((d) => d.exercises).map((e) => e.id).toSet();
      expect(bikeIds.contains('treadmill_run'), isFalse);
      expect(bikeIds.contains('spinning_bike'), isTrue);
    });

    test('historial antiguo (>42 días) no contamina fatiga ni omisiones; molestia por nombre o stableId sustituye el ejercicio', () {
      final p = baseProfile(days: 4, minutes: 75);
      final mixedHistory = [
        // 3 sesiones antiguas (>42 días) con alta fatiga y omisiones
        for (var i = 0; i < 3; i++)
          makeSession(
            completedAt: fixedClock().subtract(Duration(days: 60 + i * 2)),
            results: const [
              ExerciseResult(
                exerciseId: 'squat_barbell',
                exerciseName: 'Sentadilla trasera con barra',
                difficulty: 5,
                sets: [
                  SetResult(
                    weightKg: 100,
                    repetitions: 5,
                    rir: 0,
                    completed: true,
                  ),
                ],
              ),
              ExerciseResult(
                exerciseId: 'leg_curl',
                exerciseName: 'Curl femoral',
                sets: [SetResult(repetitions: 0, completed: false)],
              ),
            ],
          ),
        // 3 sesiones recientes saludables
        for (var i = 0; i < 3; i++)
          makeSession(
            completedAt: fixedClock().subtract(Duration(days: 2 + i * 2)),
            results: const [
              ExerciseResult(
                exerciseId: 'dumbbell_row',
                exerciseName: 'Remo con mancuerna',
                difficulty: 3,
                sets: [
                  SetResult(
                    weightKg: 22,
                    repetitions: 10,
                    rir: 2,
                    completed: true,
                  ),
                ],
              ),
            ],
          ),
      ];

      final pers = SplitPlanner.personalize(
        p,
        history: mixedHistory,
        now: fixedClock(),
      );
      expect(pers.history.highFatigueSignal, isFalse);
      expect(pers.history.highSkipRate, isFalse);
      expect(pers.recoveryCapacity, RecoveryCapacity.optimal);

      // Molestia identificada únicamente por nombre (ID heredado/distinto)
      final basePlan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
      final firstEx = basePlan.days.first.exercises.first;
      final byNameHistory = [
        makeSession(
          completedAt: fixedClock().subtract(const Duration(days: 5)),
          results: [
            ExerciseResult(
              exerciseId: 'legacy_custom_id',
              exerciseName: firstEx.name,
              discomfort: true,
              sets: const [
                SetResult(weightKg: 40, repetitions: 10, completed: true),
              ],
            ),
          ],
        ),
      ];
      final byNamePlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(p, history: byNameHistory);
      expect(validator.validate(byNamePlan, profile: p), isEmpty);
      expect(
        byNamePlan.days
            .expand((d) => d.exercises)
            .any((e) => e.id == firstEx.id),
        isFalse,
      );

      // Molestia identificada por stableId (catalogId)
      final byStableHistory = [
        makeSession(
          completedAt: fixedClock().subtract(const Duration(days: 5)),
          results: [
            ExerciseResult(
              exerciseId: firstEx.stableId,
              exerciseName: 'Registro por ID estable',
              discomfort: true,
              sets: const [
                SetResult(weightKg: 40, repetitions: 10, completed: true),
              ],
            ),
          ],
        ),
      ];
      final byStablePlan = DemoWorkoutGenerator(
        clock: fixedClock,
      ).generate(p, history: byStableHistory);
      expect(validator.validate(byStablePlan, profile: p), isEmpty);
      expect(
        byStablePlan.days
            .expand((d) => d.exercises)
            .any((e) => e.stableId == firstEx.stableId),
        isFalse,
      );
    });

    test('matriz extrema combinada (adulto mayor+sueño 5h+lumbar, IMC alto en casa, 15/20 min en 5 metas)', () {
      // 1. Adulto mayor 68 años + sueño 5h (maxHighFatigue == 0) + con y sin lumbar (1–7 días)
      for (var d = 1; d <= 7; d++) {
        for (final lim in ['', 'Molestia lumbar']) {
          final p = baseProfile(
            age: 68,
            sleepHours: 5.0,
            days: d,
            minutes: 60,
            goal: 'Mantenerme activo',
            limitations: lim,
          );
          final pers = SplitPlanner.personalize(p, now: fixedClock());
          expect(pers.maxHighFatiguePerDay, 0);
          final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
          expect(
            validator.validate(plan, profile: p),
            isEmpty,
            reason: 'Inválido 68yo/5h/lim="$lim"/$d d',
          );
          expect(
            plan.days
                .expand((day) => day.exercises)
                .every((e) => SplitPlanner.fatigueTier(e) != FatigueTier.high),
            isTrue,
          );
        }
      }

      // 2. IMC alto en Casa (Solo peso corporal y Mancuernas y bandas) para Bajar grasa (1–7 días)
      for (var d = 1; d <= 7; d++) {
        for (final equip in ['Solo peso corporal', 'Mancuernas y bandas']) {
          final p = baseProfile(
            weightKg: 115,
            heightCm: 172,
            goal: 'Bajar grasa',
            location: 'Casa',
            equipment: equip,
            days: d,
            minutes: 45,
          );
          final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
          expect(
            validator.validate(plan, profile: p),
            isEmpty,
            reason: 'Inválido IMC alto Casa/$equip/$d d',
          );
          for (final day in plan.days) {
            if (day.title.toLowerCase().contains('recuperación')) continue;
            final strengthCount = day.exercises
                .where((e) => e.type != 'cardio')
                .length;
            final cardioCount = day.exercises
                .where((e) => e.type == 'cardio')
                .length;
            expect(strengthCount, greaterThan(cardioCount));
          }
        }
      }

      // 3. Sesiones muy cortas (15 y 20 min) en las 5 metas (1–7 días)
      for (var d = 1; d <= 7; d++) {
        for (final minutes in [15, 20]) {
          for (final goal in [
            'Ganar masa muscular',
            'Bajar grasa',
            'Aumentar fuerza',
            'Mejorar condición física',
            'Mantenerme activo',
          ]) {
            final p = baseProfile(
              goal: goal,
              days: d,
              minutes: minutes,
            );
            final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
            expect(
              validator.validate(plan, profile: p),
              isEmpty,
              reason: 'Inválido sesión corta $minutes min/$goal/$d d',
            );
            for (final day in plan.days) {
              if (day.title.toLowerCase().contains('recuperación')) continue;
              expect(
                day.exercises.any((e) => e.type != 'cardio'),
                isTrue,
                reason: 'Día solo cardio en $minutes min/$goal/$d d',
              );
            }
          }
        }
      }
    });
  });
}
