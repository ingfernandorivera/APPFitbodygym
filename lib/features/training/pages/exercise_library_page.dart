import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../data/exercise_catalog_repository.dart';
import '../models/workout_plan.dart';
import '../widgets/exercise_video_player.dart';
import '../widgets/muscle_map.dart';
import 'session_alternatives.dart';

class ExerciseLibraryPage extends StatefulWidget {
  const ExerciseLibraryPage({
    super.key,
    this.repository = const ExerciseCatalogRepository(),
  });
  final ExerciseCatalogRepository repository;

  @override
  State<ExerciseLibraryPage> createState() => _ExerciseLibraryPageState();
}

class _ExerciseLibraryPageState extends State<ExerciseLibraryPage> {
  String query = '';
  String group = 'Todos';
  String equipment = 'all';
  static const equipmentLabels = {
    'all': 'Todos los equipos',
    'dumbbell': 'Mancuernas',
    'barbell': 'Barra',
    'cable': 'Polea',
    'machine': 'Máquina',
    'smith_machine': 'Máquina Smith',
    'bodyweight': 'Peso corporal',
  };
  static const muscleGroups = {
    'Brazos': {'Bíceps', 'Tríceps', 'Antebrazos'},
    'Pecho': {'Pecho'},
    'Espalda': {'Espalda', 'Trapecio', 'Escápulas', 'Zona lumbar'},
    'Hombros': {'Hombros'},
    'Piernas': {
      'Piernas',
      'Cuádriceps',
      'Isquiotibiales',
      'Aductores',
      'Pantorrillas',
    },
    'Glúteos': {'Glúteos'},
    'Abdomen': {'Abdomen', 'Core', 'Oblicuos'},
    'Cardio': {'Cardio'},
  };
  late Future<CatalogResult> exercisesFuture;

  Future<void> openMuscleMap() async {
    FocusScope.of(context).unfocus();
    final selection = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 480),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => SafeArea(child: MuscleMap(selected: group)),
    );
    if (mounted && selection != null) {
      setState(() => group = selection);
    }
  }

  @override
  void initState() {
    super.initState();
    exercisesFuture = widget.repository.loadResult();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Biblioteca de ejercicios')),
      body: FutureBuilder<CatalogResult>(
        future: exercisesFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final normalized = query.trim().toLowerCase();
          final selected = group == 'Todos'
              ? null
              : muscleGroups[group] ?? {group};
          final exercises = snapshot.data!.exercises.where((exercise) {
            if (equipment != 'all' && exercise.equipment != equipment) {
              return false;
            }
            if (selected != null &&
                !exercise.primaryMuscles.any(selected.contains)) {
              return false;
            }
            return normalized.isEmpty ||
                exercise.primaryMuscles.any(
                  (m) => m.toLowerCase().contains(normalized),
                ) ||
                exercise.name.toLowerCase().contains(normalized) ||
                exercise.muscleGroup.toLowerCase().contains(normalized);
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (snapshot.data!.source != CatalogSource.remote)
                ListTile(
                  title: Text(snapshot.data!.message ?? 'Catálogo local'),
                  trailing: TextButton(
                    onPressed: () => setState(
                      () => exercisesFuture = widget.repository.loadResult(),
                    ),
                    child: const Text('Reintentar'),
                  ),
                ),
              SearchBar(
                hintText: 'Buscar ejercicio o músculo',
                leading: const Icon(Icons.search),
                onChanged: (value) => setState(() => query = value),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(
                        Icons.accessibility_new_rounded,
                        color: AppColors.brand,
                      ),
                      label: Text(
                        group == 'Todos'
                            ? 'Mapa corporal'
                            : 'Mapa corporal · $group',
                      ),
                      onPressed: openMuscleMap,
                    ),
                  ),
                  if (group != 'Todos')
                    IconButton(
                      tooltip: 'Quitar filtro muscular',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => group = 'Todos'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final label in ['Todos', ...muscleGroups.keys])
                    ChoiceChip(
                      label: Text(label),
                      selected: group == label,
                      onSelected: (_) => setState(() => group = label),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: equipment,
                decoration: const InputDecoration(labelText: 'Equipo'),
                items: [
                  for (final item in equipmentLabels.entries)
                    DropdownMenuItem(value: item.key, child: Text(item.value)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => equipment = value);
                },
              ),
              const SizedBox(height: 12),
              ...exercises.map(
                (exercise) => _ExerciseCard(
                  key: ValueKey(exercise.stableId),
                  exercise: exercise,
                ),
              ),
              if (exercises.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: Text('No se encontraron ejercicios.')),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({super.key, required this.exercise});

  final WorkoutExercise exercise;

  @override
  Widget build(BuildContext context) {
    final filename =
        Uri.tryParse(exercise.mediaUrl ?? '')?.pathSegments.lastOrNull ?? '';
    final thumbnail = filename.toLowerCase().replaceAll(
      RegExp('[^a-z0-9]+'),
      '_',
    );
    const fallback = Icon(Icons.fitness_center, size: 24);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        leading: SizedBox(
          width: 68,
          height: 52,
          child: thumbnail.isEmpty || exercise.mediaStatus != 'video'
              ? fallback
              : ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/exercise_thumbnails/$thumbnail.jpg',
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                    errorBuilder: (context, error, stackTrace) => fallback,
                  ),
                ),
        ),

        title: Text(exercise.name),
        subtitle: Text('${exercise.muscleGroup} · ${exercise.difficulty}'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (exercise.mediaStatus == 'video' && exercise.mediaUrl != null) ...[
            ExerciseVideoPlayer(
              key: ValueKey(exercise.mediaUrl),
              url: exercise.mediaUrl!,
            ),
            const SizedBox(height: 12),
          ],
          Text(
            '${exercise.sets} series · ${exercise.repetitions} reps · '
            '${exercise.restSeconds}s descanso',
          ),
          const SizedBox(height: 12),
          const Text('Técnica', style: TextStyle(fontWeight: FontWeight.w700)),
          Text(exercise.instructions),
          const SizedBox(height: 10),
          const Text(
            'Errores comunes',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(exercise.commonMistakes),
          const SizedBox(height: 10),
          if (canChooseAlternatives)
            TextButton(
              onPressed: () => editSessionAlternatives(context, exercise),
              child: const Text('Elegir alternativas'),
            ),
          const Text(
            'Alternativa',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(exercise.alternative),
        ],
      ),
    );
  }
}
