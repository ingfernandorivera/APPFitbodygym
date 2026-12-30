import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../data/exercise_catalog.dart';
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

  static String? thumbnailAssetFor(WorkoutExercise exercise) =>
      _ExerciseCard.thumbnailAssetFor(exercise);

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
            if (ExerciseCatalog.isHomeOnly(id: exercise.id)) {
              return false;
            }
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
                isExpanded: true,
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

  // Some video URLs come from Supabase and may change independently of local assets.
  static const thumbnailsById = {
    'incline_dumbbell_flyes': '007_aperturas_inclinadas_mancuernas_mp4.jpg',
    'cable_crossover_mid': '012_cruce_poleas_media_altura_mp4.jpg',
    'lat_pulldown': 'jalon_pecho_agarre_ancho_mp4.jpg',
    'assisted_pull_up_neutral': '026_dominada_asistida_neutra_mp4.jpg',
    'barbell_row': '028_remo_con_barra_mp4.jpg',
    'hammer_curl_dumbbell': '041_curl_martillo_mancuernas_mp4.jpg',
    'low_pulley_bicep_curl': '042_curl_biceps_polea_baja_mp4.jpg',
    'cable_hammer_curl': '043_curl_martillo_cuerda_polea_mp4.jpg',
    'tricep_extension_machine': '044_extension_triceps_maquina_loop_5s_mp4.jpg',
    'rope_tricep_pushdown': '045_jalon_triceps_cuerda_mp4.jpg',
    'bar_tricep_pushdown': '046_jalon_triceps_barra_mp4.jpg',
    'overhead_cable_tricep_extension':
        '047_extension_triceps_sobre_cabeza_cuerda_mp4.jpg',
    'assisted_dip': '048_fondo_asistido_mp4.jpg',
    'leg_press': '049_prensa_inclinada_de_piernas_mp4.jpg',
    'leg_press_high_feet': '050_prensa_con_pies_altos_mp4.jpg',
    'leg_press_wide_stance': '051_prensa_postura_amplia_mp4.jpg',
    'belt_squat': '052_belt_squat_loop_5s_mp4.jpg',
    'belt_squat_sumo': '053_belt_squat_sumo_loop_5s_mp4.jpg',
    'squat_barbell': '054_sentadilla_trasera_barra_loop_5s_mp4.jpg',
    'front_squat_barbell': '055_sentadilla_frontal_barra_loop_5s_mp4.jpg',
    'sumo_squat_barbell': '056_sentadilla_sumo_barra_loop_5s_mp4.jpg',
    'smith_machine_squat': '057_sentadilla_smith_loop_5s_mp4.jpg',
    'bulgarian_split_squat_smith':
        '058_sentadilla_bulgara_smith_mujer_loop_5s_1_mp4.jpg',
    'dumbbell_lunge': '059_zancada_mancuernas_loop_5s_mp4.jpg',
    'deadlift_conventional': '060_peso_muerto_convencional_mp4.jpg',
    'romanian_deadlift_barbell': '061_peso_muerto_rumano_barra_loop_5s_mp4.jpg',
    'dumbbell_rdl': '062_peso_muerto_rumano_con_mancuernas_mp4.jpg',
    'deadlift_sumo': '063_peso_muerto_sumo_mp4.jpg',
    'hip_thrust_smith': '064_hip_thrust_en_smith_mp4.jpg',
    'glute_extension_machine': '065_extension_de_gluteo_en_maquina_mp4.jpg',
    'cable_glute_kickback': '066_patada_de_gluteo_en_polea_mp4.jpg',
    'cable_pull_through': '067_pull_through_en_polea_mp4.jpg',
    'seated_hip_abduction_machine':
        '068_abduccion_de_cadera_en_maquina_descargable_mp4.jpg',
    'cable_hip_abduction':
        '069_abduccion_de_cadera_en_polea_descarga_nueva_mp4.jpg',
    'cable_hip_adduction': '070_aduccion_de_cadera_en_polea_descargar_mp4.jpg',
    'leg_extension_bilateral': '071_extension_de_cuadriceps_bilateral_mp4.jpg',
    'leg_extension_unilateral':
        '072_extension_de_cuadriceps_unilateral_descargable_mp4.jpg',
    'leg_press_calf_raise': '073_elevacion_talones_prensa_mp4.jpg',
    'standing_calf_raise_smith': '074_elevacion_talones_de_pie_smith_mp4.jpg',
    'machine_crunch':
        '075_crunch_abdominal_en_maquina_descarga_directa_mp4.jpg',
    'kneeling_cable_crunch': '076_crunch_arrodillado_en_polea_mp4.jpg',
    'pallof_press': '077_press_pallof_mp4.jpg',
    'hyperextension_45': '079_hiperextension_a_45_grados_mp4.jpg',
    'hyperextension_hip_extension':
        '080_extension_de_cadera_en_banco_de_hiperextension_a_45_grados_loop_15s_2_mp4.jpg',
    'treadmill_walk': '081_caminata_en_caminadora_mp4.jpg',
    'treadmill_run': '082_carrera_en_caminadora_mp4.jpg',
    'stair_climber': '083_escaladora_peldanos_mp4.jpg',
    'elliptical_trainer': '084_entrenamiento_eliptica_mp4.jpg',
    'spinning_bike': '085_bicicleta_de_spinning_mp4.jpg',
    'hybrid_climber_elliptical':
        '086_equipo_hibrido_escaladora_eliptica_mp4.jpg',
    'leg_press_low_feet': '087_prensa_inclinada_pies_bajos_mp4.jpg',
    'belt_squat_calf_raise': '088_elevacion_talones_belt_squat_mp4.jpg',
    'unilateral_tricep_extension_machine':
        '089_extension_unilateral_triceps_maquina_mp4.jpg',
    'barbell_split_squat': '090_split_squat_barra_mp4.jpg',
    'rack_pull': '091_rack_pull_mp4.jpg',
    'glute_bridge_smith':
        '093_puente_de_gluteo_en_maquina_smith_vertical_mp4.jpg',
    'close_grip_incline_bench_press':
        '096_press_inclinado_agarre_cerrado_mp4.jpg',
    'leg_curl': 'leg_curl_mp4.jpg',
    'low_pulley_row': 'low_pulley_row_mp4.jpg',
    'goblet_squat': 'goblet_squat_mp4.jpg',
    'dumbbell_row': 'dumbbell_row_mp4.jpg',
    'decline_dumbbell_press': 'decline_dumbbell_press_mp4.jpg',
    'bicep_curl_barbell': 'bicep_curl_barbell_mp4.jpg',
    'tricep_extension_dumbbell': 'tricep_extension_dumbbell_mp4.jpg',
    'incline_bench_dumbbell_row': 'incline_bench_dumbbell_row_mp4.jpg',
    'dumbbell_pullover': 'dumbbell_pullover_mp4.jpg',
    'parallel_dips': 'parallel_dips_mp4.jpg',
  };

  static String? thumbnailAssetFor(WorkoutExercise exercise) {
    final filename =
        Uri.tryParse(exercise.mediaUrl ?? '')?.pathSegments.lastOrNull ?? '';
    final thumbnail = filename.toLowerCase().replaceAll(
      RegExp('[^a-z0-9]+'),
      '_',
    );
    return thumbnailsById[exercise.id] ??
        (thumbnail.isNotEmpty && exercise.mediaStatus == 'video'
            ? '$thumbnail.jpg'
            : null);
  }

  @override
  Widget build(BuildContext context) {
    final asset = thumbnailAssetFor(exercise);
    const fallback = Icon(Icons.fitness_center, size: 24);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        leading: SizedBox(
          width: 68,
          height: 52,
          child: asset == null
              ? fallback
              : ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/exercise_thumbnails/$asset',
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
