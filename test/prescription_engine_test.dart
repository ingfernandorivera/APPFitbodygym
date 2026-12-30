import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/training/data/demo_workout_generator.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/personalization_profile.dart';
import 'package:fit_body_gym/features/training/data/prescription_engine.dart';
import 'package:fit_body_gym/features/training/data/split_planner.dart';
import 'package:fit_body_gym/features/training/data/training_rules.dart';
import 'package:fit_body_gym/features/training/data/workout_plan_store.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/training/pages/training_page.dart';
import 'package:fit_body_gym/features/training/pages/workout_result_page.dart';
import 'package:fit_body_gym/features/training/pages/workout_session_page.dart';

TrainingProfile makeProfile({
  int days = 4,
  int minutes = 75,
  int age = 28,
  String experience = 'Intermedio',
  String goal = 'Ganar masa muscular',
  String limitations = '',
  String preferences = '',
  double? sleepHours,
  List<String> priorities = const [],
}) => TrainingProfile(
  weightKg: 76,
  heightCm: 175,
  age: age,
  goal: goal,
  experience: experience,
  daysPerWeek: days,
  minutesPerSession: minutes,
  preferences: preferences,
  limitations: limitations,
  sleepHours: sleepHours,
  trainingLocation: 'Gimnasio',
  equipment: 'Gimnasio completo',
  priorityMuscles: priorities,
);

void main() {
  DateTime fixedClock() => DateTime(2026, 12, 29, 12);
  final validator = WorkoutPlanValidator(ExerciseCatalog.exercises);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Punto 5 · Prescripción diferenciada (series, reps, descanso, RIR)', () {
    test('no asigna prescripciones idénticas a todos los ejercicios de una sesión', () {
      for (final p in [
        makeProfile(goal: 'Ganar masa muscular', experience: 'Intermedio', days: 4, minutes: 75),
        makeProfile(goal: 'Aumentar fuerza', experience: 'Avanzado', days: 4, minutes: 90),
      ]) {
        final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
        expect(validator.validate(plan, profile: p), isEmpty);

        final firstDayStrength = plan.days.first.exercises
            .where((e) => e.type != 'cardio')
            .toList();
        final daySignatures = firstDayStrength
            .map((e) => '${e.sets}|${e.minReps}-${e.maxReps}|${e.restSeconds}|${e.targetRir}')
            .toSet();
        final planSignatures = plan.days
            .expand((d) => d.exercises)
            .where((e) => e.type != 'cardio')
            .map((e) => '${e.sets}|${e.minReps}-${e.maxReps}|${e.restSeconds}|${e.targetRir}')
            .toSet();
        expect(
          daySignatures.length,
          greaterThanOrEqualTo(2),
          reason: 'Todas las prescripciones del Día 1 son idénticas en ${p.goal}/${p.experience}',
        );
        expect(
          planSignatures.length,
          greaterThanOrEqualTo(3),
          reason: 'Esperaba al menos 3 perfiles de prescripción distintos en ${p.goal}/${p.experience}',
        );
      }
    });

    test('diferencia rangos de reps, descansos y RIR entre los 5 objetivos', () {
      final strengthPlan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Aumentar fuerza', experience: 'Avanzado', days: 4, minutes: 90),
      );
      final hyperPlan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Ganar masa muscular', experience: 'Intermedio', days: 4, minutes: 75),
      );
      final fatLossPlan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Bajar grasa', experience: 'Intermedio', days: 4, minutes: 60),
      );
      final condPlan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Mejorar condición física', experience: 'Intermedio', days: 4, minutes: 60),
      );
      final activePlan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Mantenerme activo', experience: 'Intermedio', days: 4, minutes: 60),
      );

      final sFirst = strengthPlan.days.first.exercises.first;
      expect(sFirst.minReps, lessThanOrEqualTo(4));
      expect(sFirst.maxReps, lessThanOrEqualTo(6));
      expect(sFirst.restSeconds, greaterThanOrEqualTo(150));
      expect(sFirst.targetRir, 2);

      final hCompounds = hyperPlan.days.first.exercises.where((e) => e.compound);
      final hIsos = hyperPlan.days.first.exercises.where((e) => !e.compound && e.type != 'cardio');
      expect(hCompounds.first.restSeconds, greaterThanOrEqualTo(90));
      expect(hIsos.first.minReps, greaterThanOrEqualTo(12));
      expect(hIsos.first.restSeconds, 60);

      final fFirst = fatLossPlan.days.first.exercises.first;
      expect(fFirst.minReps, inInclusiveRange(6, 10));
      expect(fFirst.restSeconds, inInclusiveRange(60, 90));

      final cFirst = condPlan.days.first.exercises.first;
      expect(cFirst.minReps, greaterThanOrEqualTo(8));
      expect(cFirst.restSeconds, lessThanOrEqualTo(75));

      expect(
        activePlan.days
            .expand((d) => d.exercises)
            .where((e) => e.type != 'cardio')
            .every((e) => e.targetRir >= 3 && e.sets <= 3),
        isTrue,
      );
    });

    test('experiencia y RIR siguen Robinson 2024 y NSCA', () {
      // Principiante 3d 60m hipertrofia: compuestos iniciales con 3 series, accesorios con 2 (total <= 12)
      final beg = makeProfile(
        goal: 'Ganar masa muscular',
        experience: 'Principiante',
        days: 3,
        minutes: 60,
      );
      final begPlan = DemoWorkoutGenerator(clock: fixedClock).generate(beg);
      expect(validator.validate(begPlan, profile: beg), isEmpty);
      expect(begPlan.days.first.exercises.first.sets, 3);
      expect(begPlan.days.first.exercises.last.sets, 2);
      expect(
        begPlan.days
            .expand((d) => d.exercises)
            .where((e) => e.type != 'cardio')
            .every((e) => e.targetRir == 3),
        isTrue,
      );

      // Intermedio vs Avanzado fuerza
      final intStr = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Aumentar fuerza', experience: 'Intermedio', days: 4, minutes: 90),
      );
      final advStr = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Aumentar fuerza', experience: 'Avanzado', days: 4, minutes: 90),
      );
      expect(intStr.days.first.exercises.first.minReps, 4);
      expect(advStr.days.first.exercises.first.minReps, 3);
      expect(advStr.days.first.exercises.first.restSeconds, 180);

      // Avanzado hipertrofia: aislamientos llegan a RIR 1 mientras compuestos pesados mantienen RIR 2
      final advHyp = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(goal: 'Ganar masa muscular', experience: 'Avanzado', days: 4, minutes: 90),
      );
      final advComp = advHyp.days.first.exercises.first;
      final advIso = advHyp.days.first.exercises.firstWhere(
        (e) =>
            !e.compound &&
            e.type != 'cardio' &&
            PrescriptionEngine.classifyRole(e, SplitPlanner.classifySlot(e)) ==
                ExerciseRole.isolation,
      );
      expect(advComp.targetRir, 2);
      expect(advIso.targetRir, 1);
      expect(
        PrescriptionEngine.intensityDescription(1, ExperienceLevel.advanced),
        contains('RIR 1 (~RPE 9)'),
      );
    });
  });

  group('Punto 5 · Volumen semanal, calentamiento, duración y recuperación', () {
    test('volumen semanal efectivo escala con experiencia, prioridades y recuperación (Pelland 2025)', () {
      final begTargets = SplitPlanner.weeklyVolumeTargets(
        makeProfile(experience: 'Principiante'),
        now: fixedClock(),
      );
      final intTargets = SplitPlanner.weeklyVolumeTargets(
        makeProfile(experience: 'Intermedio'),
        now: fixedClock(),
      );
      final advTargets = SplitPlanner.weeklyVolumeTargets(
        makeProfile(experience: 'Avanzado'),
        now: fixedClock(),
      );
      expect(begTargets[MuscleGroupKey.pecho]!.targetSets,
          lessThan(intTargets[MuscleGroupKey.pecho]!.targetSets));
      expect(intTargets[MuscleGroupKey.pecho]!.targetSets,
          lessThan(advTargets[MuscleGroupKey.pecho]!.targetSets));

      final prioTargets = SplitPlanner.weeklyVolumeTargets(
        makeProfile(experience: 'Intermedio', priorities: const ['Pecho']),
        now: fixedClock(),
      );
      expect(
        prioTargets[MuscleGroupKey.pecho]!.targetSets,
        greaterThan(intTargets[MuscleGroupKey.pecho]!.targetSets),
      );

      final sleepCompTargets = SplitPlanner.weeklyVolumeTargets(
        makeProfile(experience: 'Intermedio', sleepHours: 5.0),
        now: fixedClock(),
      );
      expect(
        sleepCompTargets[MuscleGroupKey.pecho]!.targetSets,
        lessThan(intTargets[MuscleGroupKey.pecho]!.targetSets),
      );
    });

    test('calentamiento RAMP y duración estimada se ajustan y respetan limitaciones', () {
      for (final (minutes, goal, expectedWarmup) in [
        (20, 'Ganar masa muscular', 3),
        (30, 'Ganar masa muscular', 4),
        (60, 'Ganar masa muscular', 5),
        (60, 'Aumentar fuerza', 6),
        (75, 'Aumentar fuerza', 7),
      ]) {
        final p = makeProfile(minutes: minutes, goal: goal, days: 3);
        final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
        final day = plan.days.first;
        expect(day.warmupMinutes, expectedWarmup);
        expect(day.warmupSummary, isNotEmpty);
        expect(
          day.estimatedMinutes,
          const WorkoutDurationEstimator().minutes(day),
        );
        expect(day.estimatedMinutes!, lessThanOrEqualTo(minutes));
      }

      final knee = makeProfile(limitations: 'Rodilla', preferences: 'sin cardio');
      final kneePlan = DemoWorkoutGenerator(clock: fixedClock).generate(knee);
      for (final day in kneePlan.days) {
        expect(day.warmupSummary.toLowerCase(), isNot(contains('correr')));
        expect(day.warmupSummary.toLowerCase(), isNot(contains('salt')));
      }
    });

    test('horas de recuperación por día y notas semanales se completan correctamente', () {
      final plan7 = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(days: 7, minutes: 60),
      );
      expect(plan7.days[3].recommendedRecoveryHours, 24);
      expect(plan7.recoveryNotes, contains('Día 4'));

      final heavyStr = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(days: 4, minutes: 90, goal: 'Aumentar fuerza'),
      );
      expect(
        heavyStr.days.any((d) => d.recommendedRecoveryHours == 72),
        isTrue,
      );
      expect(heavyStr.recoveryNotes, isNotEmpty);

      final sleepComp = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(days: 4, minutes: 75, sleepHours: 5.0),
      );
      expect(
        sleepComp.days.every((d) => d.recommendedRecoveryHours == 72),
        isTrue,
      );
      expect(sleepComp.recoveryNotes, contains('48–72 h'));
    });

    test('compatibilidad JSON legacy y round-trip de campos Punto 5', () {
      final cardioEx = ExerciseCatalog.byId('treadmill_walk').copyWith(
        sets: 1,
        targetMin: 8,
        targetMax: 8,
        restSeconds: 0,
      );
      expect(cardioEx.repetitions, '8 min');

      final plan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(days: 4, minutes: 60, goal: 'Bajar grasa'),
      );
      final encoded = jsonEncode(plan.toJson());
      final decoded = WorkoutPlan.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
      expect(decoded.recoveryNotes, plan.recoveryNotes);
      expect(decoded.days.first.warmupMinutes, plan.days.first.warmupMinutes);
      expect(decoded.days.first.warmupSummary, plan.days.first.warmupSummary);
      expect(decoded.days.first.estimatedMinutes, plan.days.first.estimatedMinutes);
      expect(
        decoded.days.first.recommendedRecoveryHours,
        plan.days.first.recommendedRecoveryHours,
      );
      final cardio = decoded.days
          .expand((d) => d.exercises)
          .firstWhere((e) => e.type == 'cardio');
      expect(cardio.repetitions, endsWith(' min'));

      // Legacy day sin warmupMinutes mantiene 505s en WorkoutDurationEstimator
      final legacyDay = WorkoutDay.fromJson({
        'dayNumber': 1,
        'title': 'Legacy',
        'focus': '',
        'exercises': [
          ExerciseCatalog.byId('dumbbell_row')
              .copyWith(sets: 2, targetMin: 10, targetMax: 10, restSeconds: 60)
              .toJson(),
        ],
      });
      expect(legacyDay.warmupMinutes, isNull);
      expect(const WorkoutDurationEstimator().daySeconds(legacyDay), 505);
    });
  });

  group('Punto 5 · Integración sutil en UI', () {
    testWidgets('TrainingPage muestra duración estimada real y no length*4+10', (
      tester,
    ) async {
      final plans = WorkoutPlanStore(storageUserId: 'p5-ui-training');
      final plan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(days: 2, minutes: 60, goal: 'Aumentar fuerza'),
      );
      await plans.save(plan);

      final realMin = plan.days.first.estimatedMinutes!;
      final oldFormula = plan.days.first.exercises.length * 4 + 10;
      expect(realMin, isNot(oldFormula));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: TrainingPage(
            planStore: plans,
            storageUserId: 'p5-ui-training',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('$realMin min ·'), findsWidgets);
    });

    testWidgets('WorkoutSessionPage muestra calentamiento solo cuando existe', (
      tester,
    ) async {
      final dayWithWarmup = WorkoutDay(
        dayNumber: 1,
        title: 'Torso A',
        focus: 'Pecho y espalda',
        warmupMinutes: 5,
        warmupSummary: '5 min: movilidad de hombros + 2 series de aproximación.',
        exercises: [ExerciseCatalog.byId('dumbbell_row').copyWith(sets: 2)],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WorkoutSessionPage(
            planName: 'Plan P5',
            day: dayWithWarmup,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Calentamiento: 5 min'), findsOneWidget);

      final dayWithoutWarmup = WorkoutDay(
        dayNumber: 1,
        title: 'Torso A',
        focus: 'Pecho y espalda',
        exercises: [ExerciseCatalog.byId('dumbbell_row').copyWith(sets: 2)],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WorkoutSessionPage(
            planName: 'Plan P5',
            day: dayWithoutWarmup,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Calentamiento:'), findsNothing);
    });

    testWidgets('WorkoutResultPage muestra RIR, recuperación, calentamiento y cardio en min', (
      tester,
    ) async {
      final plan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(days: 2, minutes: 60, goal: 'Bajar grasa'),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WorkoutResultPage(plan: plan),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Recup.'), findsWidgets);
      expect(find.textContaining('Calentamiento:'), findsOneWidget);
      expect(find.textContaining('RIR '), findsWidgets);
      expect(find.textContaining(' min'), findsWidgets);
    });
  });
}
