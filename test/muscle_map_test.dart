import 'package:fit_body_gym/core/theme/app_theme.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog_repository.dart';
import 'package:fit_body_gym/features/training/pages/exercise_library_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Map combines muscle and equipment, then clears only the muscle',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: ExerciseLibraryPage(
            repository: ExerciseCatalogRepository(
              fetchRows: () async => [
                {
                  'name': 'Curl alterno con mancuernas',
                  'slug': 'dumbbell_curl',
                },
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tap(String text) async {
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      Future<void> selectMuscle(double x, double y) async {
        final rect = tester.getRect(
          find.byKey(const ValueKey('muscle-figure')),
        );
        await tester.tapAt(
          rect.topLeft + Offset(x * rect.width / 220, y * rect.height / 416),
        );
        await tester.pumpAndSettle();
      }

      await tap('Todos los equipos');
      await tap('Mancuernas');
      await tap('Mapa corporal');
      await selectMuscle(169, 116);
      expect(find.text('Mapa corporal · Bíceps'), findsOneWidget);
      expect(find.text('Curl alterno con mancuernas'), findsOneWidget);
      expect(find.text('Curl de bíceps con barra corta'), findsNothing);
      expect(find.byType(Image), findsNWidgets(2));
      await tap('Mapa corporal · Bíceps');
      await tap('De espaldas');
      await selectMuscle(51, 116);
      expect(find.text('Mapa corporal · Tríceps'), findsOneWidget);
      expect(find.text('Extensión de tríceps con mancuerna'), findsOneWidget);
      expect(find.text('Curl alterno con mancuernas'), findsNothing);
      await tester.tap(find.byTooltip('Quitar filtro muscular'));
      await tester.pumpAndSettle();
      expect(find.text('Mapa corporal'), findsOneWidget);
      expect(find.text('Press de banca plano con mancuernas'), findsOneWidget);
      expect(find.text('Press de banca plano con barra'), findsNothing);
    },
  );
}
