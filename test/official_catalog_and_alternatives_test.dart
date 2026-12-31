import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/assessment/models/training_profile.dart';
import 'package:fit_body_gym/features/training/data/demo_workout_generator.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog_repository.dart';
import 'package:fit_body_gym/features/training/data/trainer_alternatives.dart';
import 'package:fit_body_gym/features/training/data/training_rules.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/training/models/workout_session.dart';
import 'package:fit_body_gym/features/training/pages/exercise_library_page.dart';

void main() {
  DateTime fixedClock() => DateTime(2026, 12, 29, 12);

  const excludedNames = [
    'Press inclinado unilateral en máquina',
    'Apertura inversa en crossover',
    'Woodchop alto a bajo',
    'Buenos días con barra',
    'Isométrico de tronco en banco de hiperextensión',
    'Descenso escapular asistido',
    'Press de pecho en máquina',
    'Press de hombros en máquina',
    'Remo en barra T',
  ];

  const excludedIds = [
    'incline_chest_machine_unilateral',
    'ex_009_incline_chest_machine_unilateral',
    'reverse_cable_crossover',
    'ex_023_reverse_cable_crossover',
    'cable_woodchop',
    'ex_078_cable_woodchop',
    'good_mornings_barbell',
    'ex_092_good_mornings_barbell',
    'hyperextension_isometric_hold',
    'ex_094_hyperextension_isometric_hold',
    'assisted_scapular_depression',
    'ex_095_assisted_scapular_depression',
    'chest_press_machine',
    'shoulder_press_machine',
    't_bar_row',
  ];

  TrainingProfile makeProfile({
    int days = 4,
    int minutes = 75,
    String goal = 'Ganar masa muscular',
    String experience = 'Intermedio',
    String limitations = '',
    String preferences = '',
    String location = 'Gimnasio',
    String equipment = 'Gimnasio completo',
  }) => TrainingProfile(
    weightKg: 76,
    heightCm: 175,
    age: 28,
    goal: goal,
    experience: experience,
    daysPerWeek: days,
    minutesPerSession: minutes,
    preferences: preferences,
    limitations: limitations,
    trainingLocation: location,
    equipment: equipment,
  );

  group('Punto 6 · Integridad del catálogo oficial y exclusiones', () {
    test('ninguno de los 9 ejercicios retirados existe en catálogo, catalog.json, planes ni allowedExercise', () {
      for (final e in ExerciseCatalog.exercises) {
        expect(excludedIds, isNot(contains(e.id)));
        expect(excludedIds, isNot(contains(e.stableId)));
        expect(excludedNames, isNot(contains(e.name)));
      }

      final dummyProfile = makeProfile();
      for (final name in excludedNames) {
        final fake = WorkoutExercise(
          id: 'fake_id',
          name: name,
          muscleGroup: 'General',
          sets: 3,
          repetitions: '10-12',
          restSeconds: 60,
          instructions: '',
          commonMistakes: '',
          alternative: '',
          difficulty: 'Intermedio',
        );
        expect(allowedExercise(fake, dummyProfile), isFalse);
      }

      final jsonList =
          jsonDecode(
                File('supabase/functions/ai-chat/catalog.json')
                    .readAsStringSync(),
              )
              as List<dynamic>;
      expect(jsonList.length, 111);
      expect(jsonList.length, ExerciseCatalog.exercises.length);
      final officialCount = jsonList
          .where(
            (row) => ((row as Map<String, dynamic>)['catalogId'] as String?)
                ?.startsWith('ex_') == true,
          )
          .length;
      final videoCount = jsonList
          .where((row) => (row as Map<String, dynamic>)['mediaStatus'] == 'video')
          .length;
      expect(officialCount, 90);
      expect(videoCount, 100);

      for (final raw in jsonList) {
        final row = raw as Map<String, dynamic>;
        expect(excludedIds, isNot(contains(row['id'])));
        expect(excludedIds, isNot(contains(row['catalogId'])));
        expect(excludedNames, isNot(contains(row['name'])));
      }

      for (var days = 1; days <= 7; days++) {
        final plan = DemoWorkoutGenerator(clock: fixedClock).generate(
          makeProfile(days: days, minutes: 75),
        );
        for (final ex in plan.days.expand((d) => d.exercises)) {
          expect(excludedIds, isNot(contains(ex.id)));
          expect(excludedIds, isNot(contains(ex.stableId)));
          expect(excludedNames, isNot(contains(ex.name)));
        }
      }
    });

    test('sin IDs duplicados y todos los alternativeIds apuntan a ejercicios válidos y activos', () {
      final ids = <String>{};
      final stableIds = <String>{};
      for (final e in ExerciseCatalog.exercises) {
        expect(ids.add(e.id), isTrue, reason: 'ID duplicado: ${e.id}');
        expect(
          stableIds.add(e.stableId),
          isTrue,
          reason: 'stableId duplicado: ${e.stableId}',
        );
      }

      for (final e in ExerciseCatalog.exercises) {
        for (final altId in e.alternativeIds) {
          expect(
            ids.contains(altId) || stableIds.contains(altId),
            isTrue,
            reason: 'alternativeId inválido "$altId" en ${e.id}',
          );
          expect(
            ExerciseCatalog.isExcluded(id: altId, catalogId: altId),
            isFalse,
            reason: 'alternativeId excluido "$altId" en ${e.id}',
          );
        }
      }

      final enrichedCount = ExerciseCatalog.exercises
          .where((e) => e.alternativeIds.isNotEmpty)
          .length;
      expect(enrichedCount, greaterThanOrEqualTo(35));
    });

    test('ExerciseCatalogRepository filtra los 9 excluidos aunque vengan de Supabase', () async {
      final repo = ExerciseCatalogRepository(
        fetchRows: () async => [
          {
            'id': 'uuid-bad-1',
            'slug': 'good_mornings_barbell',
            'name': 'Buenos días con barra',
            'muscle_group': 'Piernas',
            'equipment': 'barbell',
            'media_type': 'image',
            'media_url': '',
          },
          {
            'id': 'uuid-bad-2',
            'name': 'Apertura inversa en crossover',
            'muscle_group': 'Hombros',
            'equipment': 'cable',
            'media_type': 'image',
            'media_url': '',
          },
          {
            'id': 'uuid-ok',
            'name': 'Press de banca plano con barra',
            'muscle_group': 'Pecho',
            'equipment': 'barbell',
            'media_type': 'video',
            'media_url':
                'https://iqlxotcjmvixnisetpiy.supabase.co/storage/v1/object/public/exercise-videos/Press%20de%20banca%20plano%20con%20barra.mp4',
          },
        ],
      );
      final result = await repo.loadResult();
      expect(result.source, CatalogSource.remote);
      expect(result.exercises.length, 111);
      for (final e in result.exercises) {
        expect(excludedIds, isNot(contains(e.id)));
        expect(excludedNames, isNot(contains(e.name)));
      }
    });

    testWidgets('ExerciseLibraryPage oculta los 9 ejercicios excluidos y los de casa, pero mantiene Fondos en paralelas', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const ExerciseLibraryPage(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(SearchBar), 'Buenos días');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Buenos días con barra'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'Woodchop');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Woodchop alto a bajo'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'inclinado unilateral');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Press inclinado unilateral en máquina'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'Press de pecho en máquina');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Press de pecho en máquina'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'Press de hombros en máquina');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Press de hombros en máquina'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'barra T');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Remo en barra T'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'Flexiones en pared');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Flexiones en pared'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'Bird dog');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Bird dog'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'Planchas abdominales');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Planchas abdominales'),
        ),
        findsNothing,
      );

      await tester.enterText(find.byType(SearchBar), 'Fondos en paralelas');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text('Fondos en paralelas'),
        ),
        findsOneWidget,
      );
    });

    test('Distingue el lugar de entrenamiento de los accesorios disponibles', () {
      final gymProfile = makeProfile(location: 'Gimnasio', equipment: 'Gimnasio completo');
      final homeProfile = makeProfile(location: 'Casa', equipment: 'Sin equipo');

      expect(ExerciseCatalog.homeOnlyIds.length, 11);
      for (final id in ExerciseCatalog.homeOnlyIds) {
        final ex = ExerciseCatalog.byId(id);
        expect(allowedExercise(ex, gymProfile), isFalse, reason: '$id no debe salir en Gimnasio');
        final needsSupport = {'pull_ups', 'elevated_push_ups'}.contains(id);
        expect(allowedExercise(ex, homeProfile), !needsSupport, reason: id);
      }

      final dips = ExerciseCatalog.byId('parallel_dips');
      expect(allowedExercise(dips, gymProfile), isTrue);
      for (final id in ['parallel_dips','pull_ups','hyperextension_45','hyperextension_hip_extension','elevated_push_ups']) {
        expect(allowedExercise(ExerciseCatalog.byId(id), homeProfile), isFalse, reason: id);
      }
    });

    test('los 100 ejercicios del gimnasio tienen video y archivo de miniatura .jpg local', () {
      final gymExercises = ExerciseCatalog.exercises
          .where((e) => !ExerciseCatalog.isHomeOnly(id: e.id))
          .toList();
      expect(gymExercises.length, 100);
      final urls = <String>{};
      for (final e in gymExercises) {
        expect(e.mediaStatus, 'video', reason: '${e.id} sin video');
        expect(e.mediaUrl, isNotEmpty, reason: '${e.id} sin mediaUrl');
        expect(urls.add(e.mediaUrl!), isTrue, reason: 'URL duplicada en ${e.id}');
        final asset = ExerciseLibraryPage.thumbnailAssetFor(e);
        expect(asset, isNotNull, reason: '${e.id} sin nombre de miniatura');
        final file = File('assets/images/exercise_thumbnails/$asset');
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Falta miniatura assets/images/exercise_thumbnails/$asset para ${e.id}',
        );
      }
    });
  });

  group('Punto 6 · Alternativas autorizadas y prioridad de videos oficiales', () {
    test('prioriza ejercicios oficiales con video en modo gimnasio', () {
      final plan = DemoWorkoutGenerator(clock: fixedClock).generate(
        makeProfile(days: 4, minutes: 75, goal: 'Ganar masa muscular'),
      );
      final exercises = plan.days.expand((d) => d.exercises).toList();
      final videoCount = exercises.where((e) => e.mediaStatus == 'video').length;
      final officialCount = exercises
          .where((e) => e.catalogId?.startsWith('ex_') == true)
          .length;

      expect(officialCount, exercises.length);
      expect(videoCount / exercises.length, greaterThanOrEqualTo(0.85));
    });

    test('TrainerAlternativesService ordena entrenador primero, luego video oficial y filtra lesiones/equipo', () {
      final squat = ExerciseCatalog.byId('squat_barbell');
      final spineProfile = makeProfile(limitations: 'Molestia lumbar');

      final alts = TrainerAlternativesService.authorizedAlternativesFor(
        squat,
        profile: spineProfile,
        trainerApprovedByExercise: {
          'squat_barbell': {'belt_squat', 'good_mornings_barbell'},
        },
        requireVideo: true,
      );

      expect(alts, isNotEmpty);
      expect(alts.first.id, 'belt_squat');
      expect(alts.first.mediaStatus, 'video');
      expect(alts.first.mediaUrl, isNotEmpty);
      expect(alts.any((e) => e.id == 'good_mornings_barbell'), isFalse);
      expect(alts.any((e) => e.id == 'squat_barbell'), isFalse);

      // Respeta filtro sin máquinas
      final noMachines = TrainerAlternativesService.authorizedAlternativesFor(
        squat,
        profile: makeProfile(preferences: 'sin maquinas'),
      );
      expect(noMachines.any((e) => e.equipment == 'machine'), isFalse);
    });

    test('SplitPlanner prioriza alternativa aprobada por entrenador ante molestia reciente', () {
      final profile = makeProfile(days: 4, minutes: 75);
      final discomfortHistory = [
        WorkoutSession(
          planName: 'Rutina',
          dayNumber: 1,
          dayTitle: 'Torso A',
          completedAt: fixedClock().subtract(const Duration(days: 3)),
          results: const [
            ExerciseResult(
              exerciseId: 'dumbbell_press',
              exerciseName: 'Press de banca plano con mancuernas',
              discomfort: true,
              sets: [
                SetResult(weightKg: 30, repetitions: 10, completed: true),
              ],
            ),
          ],
        ),
      ];

      final plan = DemoWorkoutGenerator(clock: fixedClock).generate(
        profile,
        history: discomfortHistory,
        trainerAlternatives: {
          'dumbbell_press': {'standing_cable_chest_press'},
        },
      );
      final usedIds = plan.days
          .expand((d) => d.exercises)
          .map((e) => e.id)
          .toSet();
      expect(usedIds.contains('dumbbell_press'), isFalse);
      expect(usedIds.contains('standing_cable_chest_press'), isTrue);
    });
  });
}
