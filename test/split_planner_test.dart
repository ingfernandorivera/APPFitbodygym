import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/training/data/demo_workout_generator.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/split_planner.dart';
import 'package:fit_body_gym/features/training/data/training_rules.dart';

TrainingProfile makeProfile({
  int days = 4,
  int minutes = 60,
  String experience = 'Intermedio',
  String goal = 'Ganar masa muscular',
  String limitations = '',
  String preferences = '',
  List<String> priorities = const [],
}) => TrainingProfile(
  weightKg: 74,
  heightCm: 174,
  age: 28,
  goal: goal,
  experience: experience,
  daysPerWeek: days,
  minutesPerSession: minutes,
  preferences: preferences,
  limitations: limitations,
  trainingLocation: 'Gimnasio',
  equipment: 'Gimnasio completo',
  priorityMuscles: priorities,
);

void main() {
  DateTime fixedClock() => DateTime(2026, 12, 29);

  group('Punto 3 · Distribuciones semanales (1 a 7 días)', () {
    test('selecciona la distribución esperada según días, nivel, tiempo y meta', () {
      expect(
        SplitPlanner.selectSplitType(makeProfile(days: 1)),
        SplitType.fullBody1,
      );
      expect(
        SplitPlanner.selectSplitType(makeProfile(days: 2)),
        SplitType.fullBodyAB,
      );
      expect(
        SplitPlanner.selectSplitType(
          makeProfile(days: 3, experience: 'Principiante', minutes: 60),
        ),
        SplitType.fullBodyABC,
      );
      expect(
        SplitPlanner.selectSplitType(
          makeProfile(days: 3, experience: 'Intermedio', minutes: 45),
        ),
        SplitType.fullBodyABC,
      );
      expect(
        SplitPlanner.selectSplitType(
          makeProfile(
            days: 3,
            experience: 'Intermedio',
            minutes: 60,
            goal: 'Ganar masa muscular',
          ),
        ),
        SplitType.pushLegsPull,
      );
      expect(
        SplitPlanner.selectSplitType(
          makeProfile(
            days: 3,
            experience: 'Avanzado',
            minutes: 75,
            goal: 'Aumentar fuerza',
          ),
        ),
        SplitType.pushLegsPull,
      );
      expect(
        SplitPlanner.selectSplitType(makeProfile(days: 4)),
        SplitType.upperLower,
      );
      expect(
        SplitPlanner.selectSplitType(makeProfile(days: 5)),
        SplitType.pplUpperLower,
      );
      expect(
        SplitPlanner.selectSplitType(makeProfile(days: 6)),
        SplitType.pplX2,
      );
      expect(
        SplitPlanner.selectSplitType(makeProfile(days: 7)),
        SplitType.pplRecoveryPpl,
      );
    });

    test('asigna títulos coherentes para 1, 2, 3, 4, 5, 6 y 7 días', () {
      final p1 = SplitPlanner(clock: fixedClock).generate(makeProfile(days: 1));
      expect(p1.days.map((d) => d.title).toList(), ['Cuerpo completo']);

      final p2 = SplitPlanner(clock: fixedClock).generate(makeProfile(days: 2));
      expect(p2.days.map((d) => d.title).toList(), [
        'Cuerpo completo A',
        'Cuerpo completo B',
      ]);

      final p3Full = SplitPlanner(clock: fixedClock).generate(
        makeProfile(days: 3, experience: 'Principiante', minutes: 45),
      );
      expect(p3Full.days.map((d) => d.title).toList(), [
        'Cuerpo completo A',
        'Cuerpo completo B',
        'Cuerpo completo C',
      ]);

      final p3Ppl = SplitPlanner(clock: fixedClock).generate(
        makeProfile(days: 3, experience: 'Intermedio', minutes: 60),
      );
      expect(p3Ppl.days.map((d) => d.title).toList(), [
        'Empuje',
        'Pierna completa',
        'Tirón y core',
      ]);

      final p4 = SplitPlanner(clock: fixedClock).generate(makeProfile(days: 4));
      expect(p4.days.map((d) => d.title).toList(), [
        'Torso A',
        'Pierna A',
        'Torso B',
        'Pierna B',
      ]);

      final p5 = SplitPlanner(clock: fixedClock).generate(makeProfile(days: 5));
      expect(p5.days.map((d) => d.title).toList(), [
        'Empuje',
        'Tirón',
        'Pierna A',
        'Torso',
        'Pierna B',
      ]);

      final p6 = SplitPlanner(clock: fixedClock).generate(makeProfile(days: 6));
      expect(p6.days.map((d) => d.title).toList(), [
        'Empuje A',
        'Tirón A',
        'Pierna A',
        'Empuje B',
        'Tirón B',
        'Pierna B',
      ]);
      // Bloque B debe variar ejercicios respecto al Bloque A
      expect(
        p6.days[3].exercises.map((e) => e.stableId).toSet(),
        isNot(p6.days[0].exercises.map((e) => e.stableId).toSet()),
      );

      final p7 = SplitPlanner(clock: fixedClock).generate(makeProfile(days: 7));
      expect(p7.days.map((d) => d.title).toList(), [
        'Empuje A',
        'Tirón A',
        'Pierna A',
        'Recuperación activa y core',
        'Empuje B',
        'Tirón B',
        'Pierna B',
      ]);
    });

    test('7 días incluye Día 4 de recuperación activa sin alta fatiga y soporta sin cardio / rodilla', () {
      for (final p in [
        makeProfile(days: 7, minutes: 60),
        makeProfile(days: 7, minutes: 60, preferences: 'sin cardio'),
        makeProfile(days: 7, minutes: 60, limitations: 'Rodilla'),
      ]) {
        final plan = SplitPlanner(clock: fixedClock).generate(p);
        final analysis = SplitPlanner.analyze(plan);
        expect(analysis.recoveryDayNumbers, [4]);
        final recovery = plan.days[3];
        expect(recovery.title, 'Recuperación activa y core');
        expect(
          recovery.exercises.every(
            (e) => SplitPlanner.fatigueTier(e) != FatigueTier.high,
          ),
          isTrue,
        );
        expect(
          recovery.exercises.any((e) => e.type == 'cardio'),
          p.preferences.isEmpty && p.limitations.isEmpty,
        );
        expect(
          WorkoutPlanValidator(ExerciseCatalog.exercises)
              .validate(plan, profile: p),
          isEmpty,
        );
      }
    });
  });

  group('Punto 3 · Prioridades, recuperación y anti-redundancia', () {
    test('priorizar pecho y piernas les da protagonismo sin abandonar espalda, hombros, brazos y core', () {
      for (final days in [3, 4, 5, 6]) {
        final p = makeProfile(
          days: days,
          minutes: 75,
          experience: 'Intermedio',
          goal: 'Ganar masa muscular',
          priorities: const ['Pecho', 'Piernas'],
        );
        final plan = SplitPlanner(clock: fixedClock).generate(p);
        final analysis = SplitPlanner.analyze(plan);

        // Protagonismo: el primer ejercicio del día 1 es de pecho y el plan incluye pecho + piernas
        final firstDayMuscles =
            SplitPlanner.primaryMuscleKeys(plan.days.first.exercises.first);
        expect(firstDayMuscles, contains(MuscleGroupKey.pecho));
        expect(
          analysis.effectiveSetsByMuscle[MuscleGroupKey.pecho] ?? 0,
          greaterThan(0),
        );
        expect(
          analysis.effectiveSetsByMuscle[MuscleGroupKey.cuadriceps] ?? 0,
          greaterThan(0),
        );

        // Sin abandonar los demás grupos musculares
        for (final key in [
          MuscleGroupKey.espalda,
          MuscleGroupKey.hombros,
          MuscleGroupKey.biceps,
          MuscleGroupKey.triceps,
          MuscleGroupKey.core,
        ]) {
          expect(
            analysis.effectiveSetsByMuscle[key] ?? 0,
            greaterThan(0),
            reason: 'En $days días se abandonó $key',
          );
        }
      }
    });

    test('respeta anti-redundancia, límite de fatiga alta, frecuencia >= 2 y recuperación >= 48h en 4–7 días', () {
      for (final days in [4, 5, 6, 7]) {
        final p = makeProfile(
          days: days,
          minutes: 75,
          experience: 'Intermedio',
          goal: 'Ganar masa muscular',
        );
        final plan = SplitPlanner(clock: fixedClock).generate(p);
        final analysis = SplitPlanner.analyze(plan);

        expect(analysis.duplicateFamiliesByDay, isEmpty);
        expect(analysis.consecutiveHeavyOverlaps, isEmpty);
        for (final m in [
          MuscleGroupKey.pecho,
          MuscleGroupKey.espalda,
          MuscleGroupKey.cuadriceps,
        ]) {
          expect(
            analysis.frequencyByMuscle[m] ?? 0,
            greaterThanOrEqualTo(2),
            reason: 'Frecuencia < 2 para $m en $days días',
          );
        }
        for (final day in plan.days) {
          final highCount = day.exercises
              .where((e) => SplitPlanner.fatigueTier(e) == FatigueTier.high)
              .length;
          expect(highCount, lessThanOrEqualTo(2));
        }
      }
    });

    test('clasifica belt_squat como quadCompound y conserva split Torso/Pierna con molestia lumbar', () {
      final beltSquat = ExerciseCatalog.byId('belt_squat');
      expect(SplitPlanner.classifySlot(beltSquat), MovementSlot.quadCompound);
      expect(
        SplitPlanner.primaryMuscleKeys(beltSquat),
        contains(MuscleGroupKey.cuadriceps),
      );

      final lumbar = makeProfile(
        days: 4,
        minutes: 60,
        limitations: 'Molestia lumbar',
      );
      final plan = SplitPlanner(clock: fixedClock).generate(lumbar);
      expect(plan.days.map((d) => d.title).toList(), [
        'Torso A',
        'Pierna A',
        'Torso B',
        'Pierna B',
      ]);
      expect(
        plan.days.expand((d) => d.exercises).any(
          (e) => e.id == 'belt_squat' || e.id == 'leg_press',
        ),
        isTrue,
      );
      expect(
        plan.days
            .expand((d) => d.exercises)
            .every((e) => allowedExercise(e, lumbar)),
        isTrue,
      );
    });

    test('principiantes (2–7 días, 60 min) cubren todos los grupos musculares principales', () {
      for (var days = 2; days <= 7; days++) {
        final p = makeProfile(
          days: days,
          minutes: 60,
          experience: 'Principiante',
          goal: 'Ganar masa muscular',
        );
        final plan = SplitPlanner(clock: fixedClock).generate(p);
        final analysis = SplitPlanner.analyze(plan);
        expect(analysis.summary(), contains('Tren sup:'));
        for (final muscle in [
          MuscleGroupKey.pecho,
          MuscleGroupKey.espalda,
          MuscleGroupKey.hombros,
          MuscleGroupKey.biceps,
          MuscleGroupKey.triceps,
          MuscleGroupKey.cuadriceps,
          MuscleGroupKey.isquiotibiales,
          MuscleGroupKey.gluteos,
          MuscleGroupKey.core,
        ]) {
          expect(
            analysis.effectiveSetsByMuscle[muscle] ?? 0,
            greaterThan(0),
            reason: 'Principiante en $days días dejó en 0 a ${muscle.name}',
          );
        }
      }
    });

    test('prioridades pecho/piernas aumentan o mantienen énfasis frente a línea base y no desplazan compuestos en 30 min', () {
      for (final days in [4, 5, 6]) {
        final basePlan = SplitPlanner(clock: fixedClock).generate(
          makeProfile(days: days, minutes: 75),
        );
        final prioPlan = SplitPlanner(clock: fixedClock).generate(
          makeProfile(
            days: days,
            minutes: 75,
            priorities: const ['Pecho', 'Piernas'],
          ),
        );
        final baseA = SplitPlanner.analyze(basePlan);
        final prioA = SplitPlanner.analyze(prioPlan);
        expect(
          prioA.effectiveSetsByMuscle[MuscleGroupKey.pecho] ?? 0,
          greaterThanOrEqualTo(
            baseA.effectiveSetsByMuscle[MuscleGroupKey.pecho] ?? 0,
          ),
        );
        expect(
          prioA.lowerSets,
          greaterThanOrEqualTo(baseA.lowerSets),
        );
        for (final m in [
          MuscleGroupKey.espalda,
          MuscleGroupKey.hombros,
          MuscleGroupKey.biceps,
          MuscleGroupKey.triceps,
          MuscleGroupKey.core,
        ]) {
          expect(
            prioA.effectiveSetsByMuscle[m] ?? 0,
            greaterThan(0),
            reason: 'Con prioridad en $days días se abandonó ${m.name}',
          );
        }
      }

      // Sesiones cortas de 30 min con prioridad: espalda sigue presente
      final shortPlan = SplitPlanner(clock: fixedClock).generate(
        makeProfile(
          days: 3,
          minutes: 30,
          experience: 'Intermedio',
          priorities: const ['Pecho', 'Piernas'],
        ),
      );
      expect(
        SplitPlanner.analyze(shortPlan).effectiveSetsByMuscle[MuscleGroupKey.espalda] ?? 0,
        greaterThan(0),
      );
    });

    test('equilibrio tren superior / inferior en perfiles sanos (2–7 días, 60 min)', () {
      for (var days = 2; days <= 7; days++) {
        final plan = SplitPlanner(clock: fixedClock).generate(
          makeProfile(days: days, minutes: 60),
        );
        final analysis = SplitPlanner.analyze(plan);
        final total = analysis.upperSets + analysis.lowerSets;
        expect(analysis.upperSets, greaterThan(0));
        expect(analysis.lowerSets, greaterThan(0));
        expect(analysis.upperSets / total, lessThanOrEqualTo(0.75));
        expect(analysis.lowerSets / total, lessThanOrEqualTo(0.75));
      }
    });

    test('limitaciones físicas y casa (1–7 días) siempre generan planes válidos y seguros', () {
      final scenarios = <TrainingProfile>[
        for (var d = 1; d <= 7; d++) ...[
          makeProfile(days: d, minutes: 60, limitations: 'Molestia lumbar'),
          makeProfile(days: d, minutes: 60, limitations: 'Molestia de rodilla'),
          makeProfile(days: d, minutes: 60, limitations: 'Molestia de hombro'),
          TrainingProfile(
            weightKg: 74,
            heightCm: 174,
            age: 28,
            goal: 'Ganar masa muscular',
            experience: 'Intermedio',
            daysPerWeek: d,
            minutesPerSession: 60,
            preferences: '',
            limitations: '',
            trainingLocation: 'Casa',
            equipment: 'Mancuernas',
          ),
          TrainingProfile(
            weightKg: 74,
            heightCm: 174,
            age: 28,
            goal: 'Mejorar condición física',
            experience: 'Principiante',
            daysPerWeek: d,
            minutesPerSession: 45,
            preferences: '',
            limitations: '',
            trainingLocation: 'Casa',
            equipment: 'Sin equipo',
          ),
        ],
      ];
      final validator = WorkoutPlanValidator(ExerciseCatalog.exercises);
      for (final p in scenarios) {
        final plan = SplitPlanner(clock: fixedClock).generate(p);
        expect(
          validator.validate(plan, profile: p),
          isEmpty,
          reason:
              'Inválido: ${p.daysPerWeek}d ${p.trainingLocation}/${p.equipment} lim=${p.limitations}',
        );
        expect(plan.days.length, p.daysPerWeek);
        expect(
          plan.days
              .expand((d) => d.exercises)
              .every((e) => allowedExercise(e, p)),
          isTrue,
        );
        if (p.trainingLocation == 'Casa' && p.equipment == 'Mancuernas') {
          expect(
            plan.days
                .expand((d) => d.exercises)
                .every((e) => e.equipment == 'dumbbell' || e.equipment == 'bodyweight'),
            isTrue,
          );
        }
        if (p.trainingLocation == 'Casa' && p.equipment == 'Sin equipo') {
          expect(
            plan.days
                .expand((d) => d.exercises)
                .every((e) => e.equipment == 'bodyweight'),
            isTrue,
          );
        }
        for (var i = 1; i < plan.days.length; i++) {
          expect(
            plan.days[i].exercises.map((e) => e.stableId).toSet(),
            isNot(plan.days[i - 1].exercises.map((e) => e.stableId).toSet()),
          );
        }
      }
    });
  });

  group('Punto 3 · Matriz masiva de 315 configuraciones', () {
    test('1–7 días × 3 niveles × 5 objetivos × 3 duraciones pasan validador y anti-redundancia', () {
      var count = 0;
      for (var days = 1; days <= 7; days++) {
        for (final level in ['Principiante', 'Intermedio', 'Avanzado']) {
          for (final goal in [
            'Ganar masa muscular',
            'Aumentar fuerza',
            'Bajar grasa',
            'Mejorar condición física',
            'Mantenerme activo',
          ]) {
            for (final minutes in [30, 60, 90]) {
              final p = makeProfile(
                days: days,
                minutes: minutes,
                experience: level,
                goal: goal,
              );
              final plan = DemoWorkoutGenerator(clock: fixedClock).generate(p);
              final validator = WorkoutPlanValidator(ExerciseCatalog.exercises);
              expect(
                validator.validate(plan, profile: p),
                isEmpty,
                reason: 'Falló validador: $days d, $level, $goal, $minutes min',
              );
              expect(plan.days.length, days);

              // Determinismo
              final repeated =
                  DemoWorkoutGenerator(clock: fixedClock).generate(p);
              expect(jsonEncode(plan.toJson()), jsonEncode(repeated.toJson()));

              final analysis = SplitPlanner.analyze(plan);
              expect(
                analysis.duplicateFamiliesByDay,
                isEmpty,
                reason:
                    'Familias redundantes en $days d, $level, $goal, $minutes min: ${analysis.duplicateFamiliesByDay}',
              );

              for (var i = 0; i < plan.days.length; i++) {
                final day = plan.days[i];
                expect(
                  const WorkoutDurationEstimator().minutes(day),
                  lessThanOrEqualTo(minutes),
                );
                // Orden compound -> isolation -> cardio
                var lastOrder = -1;
                for (final e in day.exercises) {
                  final order =
                      e.type == 'cardio' ? 2 : (e.compound ? 0 : 1);
                  expect(order, greaterThanOrEqualTo(lastOrder));
                  lastOrder = order;
                }
                if (level == 'Principiante') {
                  expect(
                    day.exercises.fold<int>(0, (s, e) => s + e.sets),
                    lessThanOrEqualTo(12),
                  );
                }
                if (i > 0) {
                  expect(
                    day.exercises.map((e) => e.stableId).toSet(),
                    isNot(
                      plan.days[i - 1].exercises.map((e) => e.stableId).toSet(),
                    ),
                  );
                }
              }
              count++;
            }
          }
        }
      }
      expect(count, 315);
    });
  });
}
