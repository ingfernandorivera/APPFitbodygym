import 'package:fit_body_gym/features/training/data/demo_workout_generator.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/assessment/models/assessment_step.dart';
import 'package:fit_body_gym/features/assessment/pages/training_assessment_page.dart';
import 'package:fit_body_gym/features/training/data/workout_plan_store.dart';
import 'package:fit_body_gym/features/training/data/workout_quality_validator.dart';
import 'package:fit_body_gym/features/training/data/training_rules.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'assessment_flow_test.dart' show completeAnswers, app, tapVisible;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const base = TrainingProfile(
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
  test('Movimientos individuales y restricciones simultáneas', () {
    for (final entry in kneeOptions.entries) {
      final ex = ExerciseCatalog.byId(entry.key);
      final p = base.copyWith(
        limitations: '${base.limitations}, ${kneeTag(entry.value)}',
      );
      expect(allowedExercise(ex, base), isFalse);
      expect(
        allowedExercise(ex, base.copyWith(limitations: kneeTag(entry.value))),
        isFalse,
      );
      expect(allowedExercise(ex, p), isTrue);
      for (final other in kneeOptions.keys.where((id) => id != entry.key)) {
        expect(allowedExercise(ExerciseCatalog.byId(other), p), isFalse);
      }
      for (final extra in [
        'Menisco',
        'Cirugía',
        'Dolor de rodilla',
        'Cadera',
      ]) {
        expect(
          allowedExercise(
            ex,
            p.copyWith(limitations: '${p.limitations}, $extra'),
          ),
          isFalse,
        );
      }
      expect(
        allowedExercise(ex, p.copyWith(preferences: 'sin máquinas')),
        isFalse,
      );
      final plan = DemoWorkoutGenerator().generate(p);
      expect(
        plan.days.expand((d) => d.exercises).any((e) => e.id == entry.key),
        isTrue,
      );
    }
  });
  test('Combinaciones de accesorios respetan tiempo y limitaciones', () {
    for (var mask = 1; mask < 8; mask++) {
      final selected = [
        for (var i = 0; i < 3; i++)
          if ((mask & (1 << i)) != 0) kneeOptions.keys.elementAt(i),
      ];
      for (final days in [2, 3, 4, 5, 6]) {
        for (final time in [30, 60]) {
          final p = base.copyWith(
            daysPerWeek: days,
            minutesPerSession: time,
            limitations: [
              base.limitations,
              for (final id in selected) kneeTag(kneeOptions[id]!),
            ].join(', '),
          );
          final plan = DemoWorkoutGenerator().generate(p);
          final legs = plan.days
              .expand((d) => d.exercises)
              .where((e) => kneeOptions.containsKey(e.id));
          expect(legs, isNotEmpty);
          expect(
            legs.every((e) => selected.contains(e.id) && e.sets <= 2),
            isTrue,
          );
          expect(plan.days.every((d) => d.estimatedMinutes! <= time), isTrue);
          expect(
            plan.days
                .expand((d) => d.exercises)
                .every((e) => allowedExercise(e, p)),
            isTrue,
          );
        }
      }
    }
  });
  test('Selección por zona y conflicto entre tres limitaciones', () {
    for (final zone in movementOptions.entries) {
      for (final entry in zone.value.entries) {
        final ex = ExerciseCatalog.byId(entry.key);
        final tag = movementTag(zone.key, entry.value);
        final plain = base.copyWith(limitations: zone.key);
        expect(allowedExercise(ex, plain), isFalse, reason: tag);
        final accepted = base.copyWith(limitations: '${zone.key}, $tag');
        expect(allowedExercise(ex, accepted), isTrue, reason: tag);
        expect(
          allowedExercise(
            ex,
            accepted.copyWith(limitations: '${accepted.limitations}, Cirugía'),
          ),
          isFalse,
        );
      }
    }
    const zones = ['Espalda baja', 'Muñeca', 'Hombro sensible'];
    for (var mask = 0; mask < 8; mask++) {
      final limitations = [
        ...zones,
        for (var i = 0; i < 3; i++)
          if (mask & (1 << i) != 0)
            movementTag(zones[i], 'Remo sentado en polea'),
      ].join(', ');
      expect(
        allowedExercise(
          ExerciseCatalog.byId('seated_row'),
          base.copyWith(limitations: limitations),
        ),
        mask == 7,
      );
    }
    final approved = movementOptions['Cuello']!.values.map(
      (v) => movementTag('Cuello', v),
    );
    final neck = base.copyWith(
      limitations: ['Cuello', ...approved].join(', '),
      daysPerWeek: 3,
    );
    final plan = DemoWorkoutGenerator().generate(neck);
    expect(
      plan.days
          .expand((d) => d.exercises)
          .every((e) => movementOptions['Cuello']!.containsKey(e.id)),
      isTrue,
    );
    expect(
      allowedExercise(
        ExerciseCatalog.byId('leg_curl'),
        neck.copyWith(limitations: '${neck.limitations}, Rodilla sensible'),
      ),
      isFalse,
    );
  });
  testWidgets('Guarda confirmaciones independientes para las cinco zonas', (
    tester,
  ) async {
    final labels = movementOptions.keys.toList();
    const id = 'nuevo-qa';
    final store = TrainingProfileStore(storageUserId: id);
    final step = assessmentSteps.indexWhere((s) => s.key == 'limitations');
    await store.saveDraft({
      'version': 1,
      'step': step,
      'answers': {
        ...completeAnswers(),
        'limitations': labels.join(', '),
        'experience': 'Intermedio',
        'goal': 'Ganar masa muscular',
        'priorityMuscles': <String>[],
        'daysPerWeek': '4',
      },
    });
    await tester.binding.setSurfaceSize(const Size(520, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TrainingAssessmentPage(store: store),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    for (final zone in labels) {
      final label = movementOptions[zone]!.values.first;
      final finder = find.byKey(ValueKey(movementTag(zone, label)));
      expect(tester.widget<CheckboxListTile>(finder).value, isFalse);
      await tapVisible(tester, finder);
      expect(tester.widget<CheckboxListTile>(finder).value, isTrue);
    }
    for (int i = step; i < assessmentSteps.length - 1; i++) {
      await tapVisible(tester, find.text('Continuar'));
    }
    await tapVisible(tester, find.text('Guardar mi evaluación'));
    final profile = (await store.load())!;
    for (final zone in labels) {
      expect(
        profile.limitations,
        contains(movementTag(zone, movementOptions[zone]!.values.first)),
      );
    }
    expect(allowedExercise(ExerciseCatalog.byId('leg_curl'), profile), isFalse);
  });

  testWidgets(
    'La evaluación permite confirmar y quitar ejercicios sin habilitar el resto',
    (tester) async {
      const limit = 'Rodilla sensible';
      const id = 'nuevo-qa';
      final store = TrainingProfileStore(storageUserId: id);
      final step = assessmentSteps.indexWhere((s) => s.key == 'limitations');
      await store.saveDraft({
        'version': 1,
        'step': step,
        'answers': {
          ...completeAnswers(),
          'limitations': '',
          'experience': 'Intermedio',
          'goal': 'Ganar masa muscular',
          'priorityMuscles': <String>[],
          'daysPerWeek': '4',
        },
      });
      await tester.binding.setSurfaceSize(const Size(520, 1300));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TrainingAssessmentPage(store: store),
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      {
        await tapVisible(tester, find.text(limit));

        await tapVisible(tester, find.text('Espalda baja'));
        for (final label in kneeOptions.values) {
          await tapVisible(tester, find.text(label));
        }
        await tapVisible(
          tester,
          find.text(kneeOptions['glute_extension_machine']!),
        );
        for (int i = step; i < assessmentSteps.length - 1; i++) {
          await tapVisible(tester, find.text('Continuar'));
        }
      }
      await tapVisible(tester, find.text('Guardar mi evaluación'));
      final p = (await store.load())!;
      final plan = await WorkoutPlanStore(storageUserId: id).load();
      final issues = plan == null
          ? null
          : const WorkoutQualityValidator(ExerciseCatalog.exercises)
                .evaluate(plan, profile: p, expectedDays: p.daysPerWeek)
                .issues
                .map((x) => x.toString())
                .toList();

      expect(p.limitations, contains('Espalda baja'));
      expect(issues, isEmpty);
      final ids = plan!.days.expand((d) => d.exercises).map((e) => e.id);
      expect(ids, contains('leg_press_calf_raise'));
      expect(ids, contains('seated_hip_abduction_machine'));
      expect(ids, isNot(contains('glute_extension_machine')));
      expect(ids, isNot(contains('leg_press')));
      expect(ids, isNot(contains('squat_barbell')));
    },
  );
}
