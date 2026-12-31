import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fit_body_gym/features/training/data/exercise_catalog.dart';
import 'package:fit_body_gym/features/training/models/workout_plan.dart';
import 'package:fit_body_gym/features/training/pages/workout_session_page.dart';
import 'package:fit_body_gym/features/training/widgets/exercise_video_player.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'training_flow_test.dart' show app, tapVisible;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requestedCurl = false;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-key',
      httpClient: MockClient((request) async {
        final ids = request.url.queryParameters['exercise_id'] ?? '';
        requestedCurl =
            ids.contains('low_pulley_bicep_curl') &&
            RegExp(r'[(,]"?low_pulley_bicep_curl"?[,)]').hasMatch(ids);
        return http.Response(
          requestedCurl
              ? '[{"alternative_id":"dumbbell_curl"},{"alternative_id":"bicep_curl_short_bar"}]'
              : '[]',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        autoRefreshToken: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });
  testWidgets('Ver alternativa and Usar hoy keep the curl prescription', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final original = ExerciseCatalog.exercises
        .singleWhere((e) => e.id == 'low_pulley_bicep_curl')
        .copyWith(sets: 3, targetMin: 12, targetMax: 12);
    final replacement = ExerciseCatalog.exercises.singleWhere(
      (e) => e.id == 'dumbbell_curl',
    );
    final day = WorkoutDay(
      dayNumber: 1,
      title: 'Prueba',
      focus: 'Brazos',
      exercises: [original],
    );
    await tester.pumpWidget(
      app(
        WorkoutSessionPage(planName: 'Prueba', day: day, storageUserId: 'test'),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Ver alternativa');
    expect(requestedCurl, isTrue);
    expect(find.text(replacement.name), findsOneWidget);
    await tester.tap(find.text(replacement.name));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ExerciseVideoPlayer>(find.byType(ExerciseVideoPlayer).last)
          .url,
      replacement.mediaUrl,
    );
    await tester.tap(find.text('Usar hoy'));
    await tester.pumpAndSettle();
    expect(find.text(replacement.name), findsWidgets);
    expect(find.text('Usar hoy'), findsNothing);
    final reps = tester
        .widgetList<TextField>(find.byType(TextField))
        .where((field) => field.controller?.text == '12');
    expect(reps.length, 3);
    expect(day.exercises.single.id, original.id);
    await tester.pumpWidget(const SizedBox());
  });
}
