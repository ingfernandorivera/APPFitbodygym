import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fit_body_gym/features/training/data/demo_workout_generator.dart';
import 'package:fit_body_gym/features/training/data/workout_quality_validator.dart';
import 'package:fit_body_gym/features/training/data/training_rules.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/training/data/routine_profile.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/ai_chat/data/routine_chat_modifier.dart';
import 'package:fit_body_gym/features/training/data/split_planner.dart';
import 'package:fit_body_gym/features/ai_chat/models/ai_chat_response.dart';

void main() {
  test(
    'Perfil de prueba con dos restricciones y selección de ejercicios de la versión 3',
    () async {
      SharedPreferences.setMockInitialValues({});
      const p = TrainingProfile(
        weightKg: 70,
        heightCm: 170,
        age: 30,
        goal: 'Ganar masa muscular',
        experience: 'Avanzado',
        daysPerWeek: 4,
        minutesPerSession: 90,
        preferences: '',
        limitations: 'Espalda baja, Rodilla sensible',
        equipment: 'Gimnasio completo',
        priorityMuscles: ['Pecho', 'Piernas', 'Glúteos', 'Espalda', 'Hombros'],
      );
      await TrainingProfileStore(storageUserId: 'qa_combinacion').save(p);
      final upper = [
        'bench_press_barbell',
        'dumbbell_press',
        'close_grip_bench_press',
        'incline_barbell_press',
        'incline_dumbbell_press',
        'incline_chest_machine',
        'standing_cable_chest_press',
      ];
      final lower = [
        'hip_thrust_smith',
        'glute_bridge_smith',
        'glute_extension_machine',
        'cable_glute_kickback',
        'leg_press_calf_raise',
        'standing_calf_raise_smith',
        'belt_squat_calf_raise',
      ];
      final now = DateTime(2026, 12, 30, 22);
      final plan = WorkoutPlan(
        id: 'qa_local',
        name: 'Rutina de prueba',
        goal: p.goal,
        createdAt: now,
        version: 3,
        block: 1,
        week: 1,
        totalWeeks: 4,
        plannedMinutes: 90,
        source: 'ai',
        changeReason: 'Prueba',
        days: [
          for (int i = 0; i < 4; i++)
            WorkoutDay(
              dayNumber: i + 1,
              title: 'Día ${i + 1}',
              focus: i.isEven ? 'Superior' : 'Inferior',
              estimatedMinutes: i.isEven ? 64 : 57,
              exercises: [
                for (final id in i.isEven ? upper : lower)
                  ExerciseCatalog.byId(id).copyWith(
                    sets: 4,
                    targetMin: 10,
                    targetMax: 12,
                    restSeconds: id.contains('calf') ? 45 : 75,
                    targetRir: 2,
                  ),
              ],
            ),
        ],
      );
      for (final d in plan.days) {
        expect(await sessionAllowed('qa_combinacion', d.exercises), isFalse);
      }
      final modifier = RoutineChatModifier(clock: () => now);
      final express = modifier.buildTodayExpressPlan(
        activePlan: plan,
        availableMinutes: 30,
        history: [],
        profile: p,
      );
      expect(express.reply, contains('Cambio temporal solo para hoy'));
      final visible = ExerciseCatalog.exercises
          .where((e) => express.reply.contains('${e.name}:'))
          .toList();
      expect(visible.length, greaterThan(1));
      expect(
        visible.where(SplitPlanner.isChestPress).length,
        lessThanOrEqualTo(1),
      );
      expect(await sessionAllowed('qa_combinacion', visible), isTrue);
      expect(visible.any((e) => e.equipment == 'barbell'), isFalse);
      final busy = modifier.buildMachineBusyGuidance(
        text: 'La máquina de curl de bíceps está ocupada',
        activePlan: plan,
        profile: p,
        history: [],
        trainerAlternatives: {
          'bicep_curl_short_bar': {'dumbbell_curl'},
          'low_pulley_bicep_curl': {'dumbbell_curl'},
        },
      );
      expect(busy.action.type, AiActionType.requestMoreInformation);
      expect(busy.reply, isNot(contains('barra corta')));
      const quality = WorkoutQualityValidator(ExerciseCatalog.exercises);
      expect(
        quality.evaluate(plan, profile: p, expectedDays: 4).issues,
        isNotEmpty,
      );
      for (final pref in ['', 'No quiero hacer sentadillas']) {
        final q = p.copyWith(preferences: pref);
        final generated = DemoWorkoutGenerator(clock: () => now).generate(q);
        expect(generated.days, hasLength(4));
        expect(generated.name, SplitPlanner.partialUpperName);
        expect(generated.changeReason, contains('Tren superior'));
        expect(generated.recoveryNotes, isNot(contains('tirón/pierna')));
        final all = generated.days.expand((d) => d.exercises).toList();
        expect(
          quality.evaluate(generated, profile: q, expectedDays: 4).issues,
          isEmpty,
        );
        expect(all.every((e) => allowedExercise(e, q)), isTrue);
        expect(
          all.any((e) => e.name.toLowerCase().contains("sentadilla")),
          isFalse,
        );
        expect(SplitPlanner.coverageNotice(generated, q), contains('piernas'));
        expect(all.any((e) => e.movementPattern?.contains('pull') == true), isTrue);
        expect(all.any(SplitPlanner.isChestPress), isTrue);
        for (final day in generated.days) {
          expect(
            day.exercises.where(SplitPlanner.isChestPress).length,
            lessThanOrEqualTo(1),
          );
        }
      }
      expect(plan.version, 3);
      expect(plan.days.first.exercises.map((e) => e.id), upper);
    },
  );
}
