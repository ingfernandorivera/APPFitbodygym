import '../../assessment/models/training_profile.dart';
import '../models/workout_plan.dart';
import '../models/workout_session.dart';
import 'exercise_catalog.dart';
import 'split_planner.dart';
import 'training_rules.dart';

/// Nombre conservado para compatibilidad con los callers anteriores.
class DemoWorkoutGenerator {
  DemoWorkoutGenerator({
    List<WorkoutExercise>? exercises,
    DateTime Function()? clock,
  }) : catalog = exercises ?? ExerciseCatalog.exercises,
       clock = clock ?? DateTime.now;
  final List<WorkoutExercise> catalog;
  final DateTime Function() clock;

  WorkoutPlan generate(
    TrainingProfile profile, {
    WorkoutPlan? proposal,
    List<WorkoutSession> history = const [],
    Map<String, Set<String>> trainerAlternatives = const {},
  }) {
    if (proposal != null) {
      final issues = WorkoutPlanValidator(
        catalog,
      ).validate(proposal, profile: profile);
      if (issues.isNotEmpty || proposal.days.length != profile.daysPerWeek) {
        throw StateError("Propuesta incompatible");
      }
      return proposal;
    }
    return SplitPlanner(
      catalog: catalog,
      clock: clock,
    ).generate(
      profile,
      history: history,
      trainerAlternatives: trainerAlternatives,
    );
  }
}
