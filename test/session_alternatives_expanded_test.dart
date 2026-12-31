import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/trainer_alternatives.dart';
import 'package:fit_body_gym/features/training/data/workout_plan_store.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/training/pages/workout_session_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

TrainingProfile _makeProfile({
  String limitations = '',
  String preferences = '',
  String equipment = 'Gimnasio completo',
  String location = 'Gimnasio',
}) => TrainingProfile(
  weightKg: 76,
  heightCm: 175,
  age: 28,
  goal: 'Ganar masa muscular',
  experience: 'Intermedio',
  daysPerWeek: 4,
  minutesPerSession: 60,
  preferences: preferences,
  limitations: limitations,
  equipment: equipment,
  trainingLocation: location,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('TrainerAlternativesService.sessionAlternativesFor', () {
    test(
      'ejercicios sin filas en Supabase devuelven varias alternativas con video y marcan solo la recomendada',
      () {
        final profile = _makeProfile();
        for (final id in [
          'dumbbell_flyes',
          'leg_curl',
          'cable_crossover_mid',
        ]) {
          final target = ExerciseCatalog.byId(id);
          final options = TrainerAlternativesService.sessionAlternativesFor(
            target,
            profile: profile,
            trainerApprovedByExercise: const {},
          );
          expect(
            options.length,
            greaterThanOrEqualTo(2),
            reason: '$id debe mostrar múltiples alternativas',
          );
          expect(
            options.every(
              (o) =>
                  o.exercise.mediaStatus == 'video' &&
                  (o.exercise.mediaUrl?.isNotEmpty ?? false),
            ),
            isTrue,
          );
          expect(
            options.any((o) => o.exercise.id == target.id),
            isFalse,
            reason: 'No debe sugerir el mismo ejercicio',
          );
          final recommended = options.where((o) => o.isRecommended).toList();
          final nonRecommended = options
              .where((o) => !o.isRecommended)
              .toList();
          expect(
            recommended,
            isNotEmpty,
            reason: '$id debe marcar al menos una alternativa recomendada',
          );
          expect(
            recommended.length,
            lessThanOrEqualTo(2),
            reason: '$id no debe marcar todas como recomendadas',
          );
          expect(
            nonRecommended,
            isNotEmpty,
            reason: '$id debe mostrar alternativas adicionales sin badge',
          );
          expect(options.first.isRecommended, isTrue);
        }
      },
    );

    test(
      'excluye ejercicios de la sesión actual y de otros días de la rutina cuando hay opciones libres',
      () {
        final profile = _makeProfile();
        final target = ExerciseCatalog.byId('dumbbell_press');
        final sameDaySibling = ExerciseCatalog.byId('dumbbell_flyes');
        final otherDayExercise = ExerciseCatalog.byId('barbell_bench_press');

        final options = TrainerAlternativesService.sessionAlternativesFor(
          target,
          profile: profile,
          excludedSessionIds: {
            target.id,
            target.stableId,
            sameDaySibling.id,
            sameDaySibling.stableId,
          },
          otherRoutineDaysByExerciseId: {
            otherDayExercise.id: 3,
            otherDayExercise.stableId: 3,
          },
        );

        expect(options, isNotEmpty);
        expect(
          options.any((o) => o.exercise.id == target.id),
          isFalse,
        );
        expect(
          options.any((o) => o.exercise.id == sameDaySibling.id),
          isFalse,
        );
        expect(
          options.any((o) => o.exercise.id == otherDayExercise.id),
          isFalse,
        );
        expect(
          options.every((o) => o.otherRoutineDayNumber == null),
          isTrue,
        );
      },
    );

    test(
      'respaldo extremo en grupo pequeño muestra solo ejercicios de otros días con día marcado y nunca los de hoy',
      () {
        final profile = _makeProfile();
        final calves = ExerciseCatalog.exercises
            .where(
              (e) =>
                  e.movementPattern == 'plantar_flexion' &&
                  !ExerciseCatalog.isHomeOnly(id: e.id),
            )
            .toList();
        expect(calves.length, 3);
        final target = calves[0];
        final todaySibling = calves[1];
        final otherDayCalf = calves[2];

        // Also mark any other leg exercises that share primaryMuscles out of pool?
        // Actually leg_press_calf_raise shares Cuádriceps/Pantorrillas — check exact target muscles.
        final options = TrainerAlternativesService.sessionAlternativesFor(
          target,
          profile: profile,
          catalog: calves,
          excludedSessionIds: {
            target.id,
            target.stableId,
            todaySibling.id,
            todaySibling.stableId,
          },
          otherRoutineDaysByExerciseId: {
            otherDayCalf.id: 4,
            otherDayCalf.stableId: 4,
          },
        );

        expect(options.length, 1);
        expect(options.single.exercise.id, otherDayCalf.id);
        expect(options.single.otherRoutineDayNumber, 4);
        expect(options.any((o) => o.exercise.id == todaySibling.id), isFalse);
      },
    );

    test('respeta estrictamente molestias lumbares y preferencia sin máquinas', () {
      final squat = ExerciseCatalog.byId('squat_barbell');
      final spineProfile = _makeProfile(limitations: 'Molestia lumbar');
      final spineOptions = TrainerAlternativesService.sessionAlternativesFor(
        squat,
        profile: spineProfile,
      );
      expect(spineOptions, isNotEmpty);
      expect(
        spineOptions.any(
          (o) => const {
            'squat_barbell',
            'front_squat_barbell',
            'sumo_squat_barbell',
            'barbell_split_squat',
            'deadlift_conventional',
            'deadlift_sumo',
            'barbell_row',
            'rack_pull',
          }.contains(o.exercise.id),
        ),
        isFalse,
      );

      final noMachines = TrainerAlternativesService.sessionAlternativesFor(
        squat,
        profile: _makeProfile(preferences: 'sin maquinas'),
      );
      expect(noMachines, isNotEmpty);
      expect(noMachines.any((o) => o.exercise.equipment == 'machine'), isFalse);
    });

    test('prioriza aprobadas por entrenador como Alternativa recomendada', () {
      final target = ExerciseCatalog.byId('barbell_bench_press');
      final approved = ExerciseCatalog.byId('standing_cable_chest_press');
      final options = TrainerAlternativesService.sessionAlternativesFor(
        target,
        profile: _makeProfile(),
        trainerApprovedByExercise: {
          target.id: {approved.id},
        },
      );
      expect(options.first.exercise.id, approved.id);
      expect(options.first.isRecommended, isTrue);
      expect(options.first.isTrainerApproved, isTrue);
      expect(
        options.skip(1).any((o) => o.isRecommended),
        isFalse,
        reason: 'Cuando el entrenador aprobó opciones, solo esas llevan recomendada',
      );
    });
  });

  testWidgets(
    'WorkoutSessionPage muestra botón destacado Ver alternativa con ícono y abre modal con Alternativa recomendada',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const userId = 'alt_ui_test';
      final profile = _makeProfile();
      await TrainingProfileStore(storageUserId: userId).save(profile);

      final flyes = ExerciseCatalog.byId('dumbbell_flyes');
      final benchPress = ExerciseCatalog.byId('dumbbell_press');
      final otherDayBench = ExerciseCatalog.byId('barbell_bench_press');
      final activePlan = WorkoutPlan(
        id: 'plan_alt_test',
        name: 'Plan prueba',
        goal: profile.goal,
        createdAt: DateTime(2026, 12, 28),
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'Torso A',
            focus: 'Pecho',
            exercises: [flyes, benchPress],
          ),
          WorkoutDay(
            dayNumber: 2,
            title: 'Torso B',
            focus: 'Pecho',
            exercises: [otherDayBench],
          ),
        ],
      );
      await WorkoutPlanStore(storageUserId: userId).save(activePlan);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: WorkoutSessionPage(
            planId: activePlan.id,
            planName: activePlan.name,
            day: activePlan.days.first,
            storageUserId: userId,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('Ver alternativa'), findsOneWidget);
      expect(find.byIcon(Icons.swap_horiz_rounded), findsWidgets);

      await tester.tap(find.text('Ver alternativa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(tester.takeException(), isNull);
      expect(find.text('Alternativas disponibles'), findsOneWidget);
      expect(find.text('Alternativa recomendada'), findsWidgets);
      // No debe mostrar ejercicios ya presentes hoy ni en Día 2
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text(benchPress.name),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text(otherDayBench.name),
        ),
        findsNothing,
      );

      // Clean unmount to cancel timers
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
