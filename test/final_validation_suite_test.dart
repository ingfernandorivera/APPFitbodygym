import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/ai_chat/data/ai_chat_service.dart';
import 'package:fit_body_gym/features/ai_chat/models/ai_chat_response.dart';
import 'package:fit_body_gym/features/ai_chat/pages/ai_chat_page.dart';
import 'package:fit_body_gym/features/assessment/data/training_profile_store.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/training/data/demo_workout_generator.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/workout_history_store.dart';
import 'package:fit_body_gym/features/training/data/workout_plan_store.dart';
import 'package:fit_body_gym/features/training/data/workout_quality_validator.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/training/pages/training_page.dart';

class _BadRemoteAiChatService extends AiChatService {
  _BadRemoteAiChatService(this.response);
  final AiChatResponse response;

  @override
  Future<AiChatResponse> reply({
    required String message,
    required List<Map<String, String>> history,
    Map<String, dynamic>? trainingProfile,
    Map<String, dynamic>? activeWorkout,
    Map<String, dynamic>? progressSummary,
  }) async => response;
}

void main() {
  final fixedClock = DateTime(2026, 12, 30, 14);
  const validator = WorkoutQualityValidator(ExerciseCatalog.exercises);
  final generator = DemoWorkoutGenerator(clock: () => fixedClock);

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

  const gymBase = TrainingProfile(
    weightKg: 76,
    heightCm: 175,
    age: 29,
    goal: 'Ganar masa muscular',
    experience: 'Intermedio',
    daysPerWeek: 3,
    minutesPerSession: 60,
    preferences: '',
    limitations: '',
    trainingLocation: 'Gimnasio',
    equipment: 'Gimnasio completo',
  );

  group('Punto 10 · Matriz multi-perfil validada por WorkoutQualityValidator', () {
    test('objetivos, niveles, días (1–7), duraciones, prioridades, sueño y preferencias', () {
      var checked = 0;
      const goals = [
        'Ganar masa muscular',
        'Bajar grasa',
        'Aumentar fuerza',
        'Mejorar condición física',
        'Mantenerme activo',
      ];
      const levels = ['Principiante', 'Intermedio', 'Avanzado'];

      for (final goal in goals) {
        for (final level in levels) {
          for (final days in [1, 2, 3, 4, 5, 6, 7]) {
            final p = gymBase.copyWith(
              goal: goal,
              experience: level,
              daysPerWeek: days,
              minutesPerSession: days <= 2 ? 60 : 45,
              priorityMuscles: checked.isEven
                  ? const ['Pecho', 'Piernas']
                  : const ['Glúteos', 'Espalda'],
              sleepHours: checked % 3 == 0 ? 5.5 : 7.5,
              dailyActivity: checked % 3 == 0 ? 'Intenso' : 'Moderado',
            );
            final plan = generator.generate(p);
            final report = validator.evaluate(
              plan,
              profile: p,
              expectedDays: days,
            );
            expect(
              report.isValid,
              isTrue,
              reason:
                  'Falló ($goal / $level / ${days}d): ${report.issues.join('; ')}',
            );
            expect(report.checks.values.every((v) => v), isTrue);
            checked++;
          }
        }
      }
      expect(checked, 105);
    });

    test('limitaciones físicas, ubicaciones, equipos y preferencias negadas', () {
      final variants = <TrainingProfile>[
        gymBase.copyWith(limitations: 'Rodilla'),
        gymBase.copyWith(limitations: 'Hombro'),
        gymBase.copyWith(limitations: 'Lumbar'),
        gymBase.copyWith(limitations: 'Codo'),
        gymBase.copyWith(equipment: 'Solo mancuernas', minutesPerSession: 45),
        gymBase.copyWith(
          trainingLocation: 'Casa',
          equipment: 'Mancuernas',
          daysPerWeek: 3,
          minutesPerSession: 45,
        ),
        gymBase.copyWith(
          trainingLocation: 'Casa',
          equipment: 'Sin equipo',
          daysPerWeek: 2,
          minutesPerSession: 45,
        ),
        gymBase.copyWith(preferences: 'sin cardio', goal: 'Bajar grasa'),
        gymBase.copyWith(preferences: 'sin barras'),
        gymBase.copyWith(preferences: 'sin máquinas'),
        gymBase.copyWith(preferences: 'sin poleas'),
      ];

      for (final p in variants) {
        final plan = generator.generate(p);
        final report = validator.evaluate(
          plan,
          profile: p,
          expectedDays: p.daysPerWeek,
        );
        expect(
          report.isValid,
          isTrue,
          reason:
              'Falló (${p.trainingLocation}/${p.equipment}/${p.limitations}/${p.preferences}): ${report.issues.join('; ')}',
        );
        expect(report.checks.values.every((v) => v), isTrue);
      }
    });
  });

  group('Punto 10 · Pruebas negativas del Quality Gate (9 checks)', () {
    test('detecta ejercicios inexistentes y retirados del catálogo', () {
      final fake = ex('bench_press_barbell').copyWith(name: 'Fantasma');
      final fakeJson = {...fake.toJson(), 'id': 'fake_ex', 'catalogId': 'fake_ex'};
      final excludedJson = {
        ...fake.toJson(),
        'id': 'chest_press_machine',
        'catalogId': 'chest_press_machine',
        'name': 'Press de pecho en máquina',
      };
      final bad = WorkoutPlan(
        name: 'Bad',
        goal: 'Fuerza',
        createdAt: fixedClock,
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'D1',
            focus: 'Pecho',
            exercises: [
              WorkoutExercise.fromJson(fakeJson),
              WorkoutExercise.fromJson(excludedJson),
            ],
          ),
        ],
      );
      final report = validator.evaluate(bad);
      expect(report.checks['exercisesExist'], isFalse);
      expect(report.issues.map((i) => i.code), containsAll(['unknown_id', 'excluded']));
    });

    test('detecta violación de restricciones físicas y equipo no disponible', () {
      final limitPlan = WorkoutPlan(
        name: 'Unsafe',
        goal: 'Fuerza',
        createdAt: fixedClock,
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'D1',
            focus: 'Pierna',
            exercises: [ex('squat_barbell')],
          ),
        ],
      );
      final kneeReport = validator.evaluate(
        limitPlan,
        profile: gymBase.copyWith(limitations: 'Rodilla'),
      );
      expect(kneeReport.checks['respectsLimitations'], isFalse);

      final lumbarReport = validator.evaluate(
        limitPlan.copyWith(
          days: [
            WorkoutDay(
              dayNumber: 1,
              title: 'D1',
              focus: 'Espalda',
              exercises: [ex('deadlift_conventional')],
            ),
          ],
        ),
        profile: gymBase.copyWith(limitations: 'Lumbar'),
      );
      expect(lumbarReport.checks['respectsLimitations'], isFalse);

      final homeEquipPlan = WorkoutPlan(
        name: 'BadEquip',
        goal: 'Hipertrofia',
        createdAt: fixedClock,
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'D1',
            focus: 'Pierna',
            exercises: [ex('leg_press')],
          ),
        ],
      );
      final homeReport = validator.evaluate(
        homeEquipPlan,
        profile: gymBase.copyWith(trainingLocation: 'Casa', equipment: 'Sin equipo'),
      );
      expect(homeReport.checks['equipmentAvailable'], isFalse);

      final gymHomeOnlyReport = validator.evaluate(
        homeEquipPlan.copyWith(
          days: [
            WorkoutDay(
              dayNumber: 1,
              title: 'D1',
              focus: 'Pecho',
              exercises: [ex('wall_pushup')],
            ),
          ],
        ),
        profile: gymBase,
      );
      expect(gymHomeOnlyReport.checks['equipmentAvailable'], isFalse);
    });

    test('detecta días incorrectos, exceso de tiempo y exceso de volumen por nivel', () {
      final base = generator.generate(gymBase);
      expect(
        validator.evaluate(base, profile: gymBase, expectedDays: 4).checks['matchesRequestedDays'],
        isFalse,
      );
      expect(
        validator.evaluate(base.copyWith(days: base.days.take(2).toList()), profile: gymBase.copyWith(daysPerWeek: 1)).checks['matchesRequestedDays'],
        isFalse,
      );
      expect(
        validator.evaluate(base, profile: gymBase.copyWith(minutesPerSession: 15)).checks['respectsTime'],
        isFalse,
      );

      final highVolBeginner = WorkoutPlan(
        name: 'Vol',
        goal: 'Hipertrofia',
        createdAt: fixedClock,
        plannedMinutes: 180,
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'D1',
            focus: 'Mix',
            exercises: [
              ex('bench_press_barbell', sets: 5),
              ex('seated_row', sets: 5),
              ex('leg_press', sets: 5),
            ],
          ),
        ],
      );
      expect(
        validator.evaluate(highVolBeginner, profile: gymBase.copyWith(experience: 'Principiante', minutesPerSession: 180)).checks['appropriateVolume'],
        isFalse,
      );

      final highVolInter = highVolBeginner.copyWith(
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'D1',
            focus: 'Mix',
            exercises: [
              ex('bench_press_barbell', sets: 6),
              ex('seated_row', sets: 6),
              ex('leg_press', sets: 6),
              ex('lateral_raise', sets: 4),
              ex('dumbbell_curl', sets: 4),
            ],
          ),
        ],
      );
      expect(
        validator.evaluate(highVolInter, profile: gymBase.copyWith(minutesPerSession: 180)).checks['appropriateVolume'],
        isFalse,
      );

      final highVolAdv = highVolBeginner.copyWith(
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'D1',
            focus: 'Mix',
            exercises: [
              ex('bench_press_barbell', sets: 6),
              ex('seated_row', sets: 6),
              ex('leg_press', sets: 6),
              ex('lateral_raise', sets: 6),
              ex('dumbbell_curl', sets: 6),
            ],
          ),
        ],
      );
      expect(
        validator.evaluate(highVolAdv, profile: gymBase.copyWith(experience: 'Avanzado', minutesPerSession: 180)).checks['appropriateVolume'],
        isFalse,
      );
    });

    test('detecta distribución incoherente, solo cardio para bajar grasa, falta de recuperación y duplicaciones', () {
      final chestOnly = WorkoutPlan(
        name: 'Solo Pecho',
        goal: 'Ganar masa muscular',
        createdAt: fixedClock,
        plannedMinutes: 60,
        days: [
          WorkoutDay(dayNumber: 1, title: 'D1', focus: 'Pecho', exercises: [ex('bench_press_barbell')]),
          WorkoutDay(dayNumber: 2, title: 'D2', focus: 'Pecho', exercises: [ex('incline_dumbbell_press')]),
        ],
      );
      expect(
        validator.evaluate(chestOnly, profile: gymBase).checks['coherentDistribution'],
        isFalse,
      );

      final cardioOnly = WorkoutPlan(
        name: 'Solo Cardio',
        goal: 'Bajar grasa',
        createdAt: fixedClock,
        plannedMinutes: 60,
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'Cardio',
            focus: 'Cardio',
            exercises: [ExerciseCatalog.byId('treadmill_walk').copyWith(sets: 1, targetMin: 20, targetMax: 20, restSeconds: 0)],
          ),
        ],
      );
      expect(
        validator.evaluate(cardioOnly, profile: gymBase.copyWith(goal: 'Bajar grasa')).checks['coherentDistribution'],
        isFalse,
      );

      // 7 días sin día ligero / recuperación + solapamiento pesado
      final sevenHeavy = WorkoutPlan(
        name: '7 Pesados',
        goal: 'Fuerza',
        createdAt: fixedClock,
        plannedMinutes: 90,
        days: List.generate(
          7,
          (i) => WorkoutDay(
            dayNumber: i + 1,
            title: 'D${i + 1}',
            focus: 'Mix',
            exercises: [
              ex('squat_barbell', sets: 4),
              ex('bench_press_barbell', sets: 4),
              ex('barbell_row', sets: 4),
            ],
          ),
        ),
      );
      final recReport = validator.evaluate(
        sevenHeavy,
        profile: gymBase.copyWith(daysPerWeek: 7, minutesPerSession: 90),
      );
      expect(recReport.checks['considersRecovery'], isFalse);

      // Duplicación redundante (dos presses planos equivalentes el mismo día)
      final redundant = WorkoutPlan(
        name: 'Redundante',
        goal: 'Hipertrofia',
        createdAt: fixedClock,
        plannedMinutes: 60,
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'D1',
            focus: 'Pecho',
            exercises: [
              ex('bench_press_barbell'),
              ex('dumbbell_press'),
            ],
          ),
        ],
      );
      expect(
        validator.evaluate(redundant, profile: gymBase).checks['noUnnecessaryDuplications'],
        isFalse,
      );
    });
  });

  group('Punto 10 · Paridad UI ↔ guardado y bloqueo de propuestas defectuosas', () {
    testWidgets('lo mostrado en AiChatPage coincide exactamente con lo guardado y mostrado en TrainingPage', (
      tester,
    ) async {
      const userId = 'p10-parity';
      final profileStore = TrainingProfileStore(storageUserId: userId);
      final planStore = WorkoutPlanStore(storageUserId: userId);
      final historyStore = WorkoutHistoryStore(storageUserId: userId);
      await profileStore.save(gymBase);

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

      final displayedExpected = generator.generate(gymBase);
      for (final day in displayedExpected.days) {
        expect(find.textContaining('Día ${day.dayNumber}: ${day.title}'), findsOneWidget);
        for (final exercise in day.exercises) {
          expect(find.textContaining(exercise.name), findsWidgets);
        }
      }

      await tester.ensureVisible(find.text('Aplicar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();

      final saved = await planStore.load();
      expect(saved, isNotNull);
      expect(
        WorkoutQualityValidator.matchesSavedContent(
          displayedExpected.copyWith(id: saved!.id, version: saved.version),
          saved,
        ),
        isTrue,
      );

      // Abrir TrainingPage y confirmar que renderiza exactamente los mismos días
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: TrainingPage(
              storageUserId: userId,
              planStore: planStore,
              historyStore: historyStore,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final day in saved.days) {
        expect(find.text(day.title), findsOneWidget);
      }
    });

    testWidgets('AiChatPage bloquea propuesta remota solo cardio para bajar grasa y conserva rutina activa', (
      tester,
    ) async {
      const userId = 'p10-block-bad-ai';
      final profileStore = TrainingProfileStore(storageUserId: userId);
      final planStore = WorkoutPlanStore(storageUserId: userId);
      final historyStore = WorkoutHistoryStore(storageUserId: userId);
      final fatLossProfile = gymBase.copyWith(goal: 'Bajar grasa');
      await profileStore.save(fatLossProfile);
      final existing = generator.generate(fatLossProfile);
      await planStore.save(existing);

      final badPlan = WorkoutPlan(
        id: existing.id,
        name: 'Solo Cardio',
        goal: 'Bajar grasa',
        version: 2,
        createdAt: fixedClock,
        plannedMinutes: 60,
        source: 'ai',
        changeReason: 'Test',
        days: [
          WorkoutDay(
            dayNumber: 1,
            title: 'Cardio',
            focus: 'Cardio',
            exercises: [
              ExerciseCatalog.byId('treadmill_walk').copyWith(
                sets: 1,
                targetMin: 25,
                targetMax: 25,
                restSeconds: 0,
              ),
            ],
          ),
        ],
      );

      final service = _BadRemoteAiChatService(
        AiChatResponse(
          reply: 'Te propongo solo cardio.',
          action: AiWorkoutAction(
            type: AiActionType.modifyWorkout,
            plan: badPlan,
            expectedVersion: 1,
            expectedPlanId: existing.id,
          ),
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
              chatService: service,
              onOpenTraining: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Quiero ajustar mi rutina para bajar grasa');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Aplicar'), findsNothing);
      expect(find.textContaining('únicamente de cardio'), findsOneWidget);
      expect((await planStore.load())!.version, 1);
    });
  });
}
