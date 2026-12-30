import '../../assessment/data/training_profile_store.dart';
import '../../assessment/models/training_profile.dart';
import '../../profile/data/app_user_profile_store.dart';
import '../models/workout_plan.dart';
import 'training_rules.dart';
import 'exercise_catalog.dart';

String combineLimitations(String a, String b) => {a.trim(), b.trim()}
    .where(
      (v) =>
          v.isNotEmpty &&
          ![
            'ninguna',
            'ninguno',
            'no',
            'sin lesiones',
            'sin limitaciones',
            'ninguna indicada',
          ].contains(normalized(v)),
    )
    .join(', ');

Future<TrainingProfile?> routineProfile(TrainingProfileStore store) async {
  if (await store.needsReview()) {
    throw StateError("Actualizá tu evaluación antes de continuar.");
  }
  final training = await store.load();
  final app = await AppUserProfileStore(storageUserId: store.userId).load();
  return training?.copyWith(
    limitations: combineLimitations(app.limitations, training.limitations),
  );
}

Future<bool> sessionAllowed(
  String? userId,
  Iterable<WorkoutExercise> exercises,
) async {
  final store = TrainingProfileStore(storageUserId: userId);
  if (store.userId == null) return true;
  try {
    final profile = await routineProfile(store);
    if (profile == null) {
      return (await AppUserProfileStore(
        storageUserId: store.userId,
      ).load()).limitations.trim().isEmpty;
    }
    return exercises.every((e) {
      final canonical = ExerciseCatalog.exercises
          .where((x) => x.stableId == e.stableId || x.id == e.id)
          .firstOrNull;
      return canonical != null
          ? allowedExercise(canonical, profile)
          : profile.limitations.isEmpty;
    });
  } catch (_) {
    return false;
  }
}
