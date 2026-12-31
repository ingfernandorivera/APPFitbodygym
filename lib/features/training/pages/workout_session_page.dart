import '../data/routine_profile.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../data/exercise_catalog.dart';
import '../data/progression_engine.dart';
import '../data/workout_history_store.dart';
import '../models/workout_plan.dart';
import '../models/workout_session.dart';
import '../widgets/exercise_video_player.dart';
import 'exercise_detail_page.dart';
import 'session_alternatives.dart';
import 'workout_result_page.dart';

class WorkoutSessionPage extends StatefulWidget {
  const WorkoutSessionPage({
    super.key,
    required this.planName,
    required this.day,
    this.planId,
    this.planVersion = 1,
    this.historyStore,
    this.storageUserId,
    this.deloadActive = false,
    this.rollingAdherence,
  });

  final String planName;
  final String? planId, storageUserId;
  final int planVersion;
  final WorkoutDay day;
  final WorkoutHistoryStore? historyStore;
  final bool deloadActive;
  final double? rollingAdherence;

  @override
  State<WorkoutSessionPage> createState() => _WorkoutSessionPageState();
}

class _WorkoutSessionPageState extends State<WorkoutSessionPage> {
  late final store =
      widget.historyStore ??
      WorkoutHistoryStore(storageUserId: widget.storageUserId);
  late final List<_ExerciseInput> inputs;
  final elapsed = Stopwatch()..start();
  final restClock = Stopwatch();
  Timer? elapsedTimer;
  Timer? restTimer;
  int prescribedRest = 0;
  bool saving = false;
  String? error;
  String? expandedExerciseId;
  final previous = <String, ExerciseResult>{};
  List<WorkoutSession> sessionHistory = const [];

  bool get _effectiveDeload =>
      widget.deloadActive ||
      const ProgressionEngine().detectSystemicFatigue(sessionHistory);

  int get remaining =>
      (prescribedRest - restClock.elapsed.inSeconds).clamp(0, prescribedRest);

  @override
  void initState() {
    super.initState();
    inputs = widget.day.exercises.map(_ExerciseInput.new).toList();
    if (inputs.isNotEmpty) {
      expandedExerciseId = inputs.first.exercise.stableId;
    }
    // Ticker para el reloj superior en vivo
    elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    loadPrevious();
  }

  Future<void> loadPrevious() async {
    try {
      final history = await store.load();
      if (!mounted) return;
      setState(() {
        sessionHistory = history;
        for (final session in history) {
          for (final r in session.results) {
            if (r.completed || r.discomfort) {
              previous.putIfAbsent(r.exerciseId, () => r);
            }
          }
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No se pudo leer el rendimiento anterior.');
      }
    }
  }

  void startRest(int seconds, {bool reset = false}) {
    restTimer?.cancel();
    if (reset || seconds != prescribedRest || remaining == 0) {
      restClock.reset();
      prescribedRest = seconds;
    }
    restClock.start();
    restTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (remaining == 0) {
          restClock.stop();
          restTimer?.cancel();
        }
      });
    });
    setState(() {});
  }

  void pauseRest() {
    restTimer?.cancel();
    restClock.stop();
    setState(() {});
  }

  void resumeRest() {
    if (remaining > 0) {
      restClock.start();
      restTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          if (remaining == 0) {
            restClock.stop();
            restTimer?.cancel();
          }
        });
      });
      setState(() {});
    }
  }

  void addRestTime(int extraSeconds) {
    setState(() {
      prescribedRest += extraSeconds;
    });
  }

  void stopRest() {
    restTimer?.cancel();
    restClock.stop();
    restClock.reset();
    setState(() {
      prescribedRest = 0;
    });
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatSeconds(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    elapsedTimer?.cancel();
    restTimer?.cancel();
    elapsed.stop();
    restClock.stop();
    for (final input in inputs) {
      input.dispose();
    }
    super.dispose();
  }

  void _toggleExerciseCompletion(_ExerciseInput input) {
    setState(() {
      if (input.isCompleted) {
        input.setCompleted(false);
        expandedExerciseId = input.exercise.stableId;
      } else {
        input.setCompleted(true);
        startRest(input.exercise.restSeconds, reset: true);
        final nextPending = inputs.where((e) => !e.isCompleted).firstOrNull;
        expandedExerciseId = nextPending?.exercise.stableId;
      }
    });
  }

  Future<void> _openAlternatives(_ExerciseInput input) async {
    final index = inputs.indexOf(input);
    final originalEx = widget.day.exercises[index];
    final ex = input.exercise;
    final sessionIds = <String>{
      for (final item in inputs) ...[
        item.exercise.id,
        item.exercise.stableId,
      ],
      for (final planned in widget.day.exercises) ...[
        planned.id,
        planned.stableId,
      ],
    };
    final chosen = await chooseSessionAlternative(
      context,
      originalEx,
      currentExercise: ex,
      storageUserId: widget.storageUserId,
      sessionExerciseIds: sessionIds,
    );
    if (!mounted || chosen == null || saving) {
      return;
    }
    final permitted = await sessionAllowed(widget.storageUserId, [chosen]);
    if (!mounted) return;
    if (!permitted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Revisá el equipo y las limitaciones con tu entrenador antes de continuar.',
          ),
        ),
      );
      return;
    }
    setState(() {
      input.exercise = chosen.copyWith(
        sets: input.sets.length,
        targetMin: ex.minReps,
        targetMax: ex.maxReps,
        restSeconds: ex.restSeconds,
      );
      for (final set in input.sets) {
        set.weight.clear();
      }
      expandedExerciseId = input.exercise.stableId;
    });
  }

  Future<void> _openExerciseDetail(_ExerciseInput input) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExerciseDetailPage(
          exercise: input.exercise,
          setsCount: input.sets.length,
          repsText: input.repsSummary,
          weightKg: input.currentWeight,
          restSeconds: input.exercise.restSeconds,
          onSaveCustomization: (setsCount, repsText, weightKg, restSeconds) {
            setState(() {
              input.applyCustomization(
                setsCount: setsCount,
                repsText: repsText,
                weightKg: weightKg,
              );
            });
          },
          onStartRest: (seconds) {
            startRest(seconds, reset: true);
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> finish() async {
    if (!inputs.any((e) => e.sets.any((s) => s.completed))) {
      setState(
        () => error =
            'Completa al menos un ejercicio o serie antes de finalizar.',
      );
      return;
    }
    if (inputs.any((e) => e.sets.any((s) => s.completed && !s.valid))) {
      setState(
        () => error = 'Revisa peso y repeticiones de las series completadas.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await store.add(
        WorkoutSession(
          planName: widget.planName,
          planId: widget.planId,
          planVersion: widget.planVersion,
          dayNumber: widget.day.dayNumber,
          dayTitle: widget.day.title,
          completedAt: DateTime.now(),
          durationSeconds: elapsed.elapsed.inSeconds,
          results: inputs.map((i) => i.result()).toList(),
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se pudo guardar la sesión. Tus datos siguen aquí; reintenta.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingInputs = inputs.where((e) => !e.isCompleted).toList();
    final completedInputs = inputs.where((e) => e.isCompleted).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0D0E),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          _formatDuration(elapsed.elapsed),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: 1.2,
            fontFamily: 'monospace',
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Detalle de la rutina',
            icon: const Icon(Icons.info_outline, color: Colors.white70),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => WorkoutResultPage(
                    plan: WorkoutPlan(
                      name: widget.planName,
                      goal: 'Entrenamiento activo',
                      createdAt: DateTime.now(),
                      days: [widget.day],
                      version: widget.planVersion,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Banner de descanso activo si el temporizador está corriendo
          if (remaining > 0)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.brand.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer, color: AppColors.brand, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Descanso: ${_formatSeconds(remaining)}',
                      style: const TextStyle(
                        color: AppColors.brand,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => addRestTime(30),
                    child: const Text(
                      '+30s',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      restClock.isRunning
                          ? Icons.pause_circle
                          : Icons.play_circle,
                      color: AppColors.brand,
                    ),
                    onPressed: restClock.isRunning ? pauseRest : resumeRest,
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white60,
                      size: 20,
                    ),
                    onPressed: stopRest,
                  ),
                ],
              ),
            ),
          // Lista de ejercicios
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                // Título de la sesión y acción
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.day.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (widget.day.focus.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.day.focus,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => WorkoutResultPage(
                              plan: WorkoutPlan(
                                name: widget.planName,
                                goal: 'Entrenamiento activo',
                                createdAt: DateTime.now(),
                                days: [widget.day],
                                version: widget.planVersion,
                              ),
                            ),
                          ),
                        );
                      },
                      child: const Text(
                        'Editar rutina',
                        style: TextStyle(
                          color: AppColors.brand,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.error.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                // Barra de progreso e indicación superior
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF17171B),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF282830)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              completedInputs.isNotEmpty
                                  ? '${completedInputs.length} de ${inputs.length} ejercicios completados'
                                  : '${inputs.length} ejercicios programados hoy',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            inputs.isEmpty
                                ? '0%'
                                : '${((completedInputs.length / inputs.length) * 100).round()}%',
                            style: TextStyle(
                              color:
                                  completedInputs.length == inputs.length &&
                                      inputs.isNotEmpty
                                  ? const Color(0xFF2ECC71)
                                  : AppColors.brand,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: inputs.isEmpty
                              ? 0.0
                              : (completedInputs.length / inputs.length).clamp(
                                  0.0,
                                  1.0,
                                ),
                          minHeight: 6,
                          backgroundColor: const Color(0xFF26262E),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            completedInputs.length == inputs.length &&
                                    inputs.isNotEmpty
                                ? const Color(0xFF2ECC71)
                                : AppColors.brand,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.day.warmupSummary.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF17171B),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF282830)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.whatshot_outlined,
                          size: 16,
                          color: AppColors.brand,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Calentamiento: ${widget.day.warmupSummary}',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_effectiveDeload)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amberAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.amberAccent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.battery_charging_full_rounded,
                          size: 16,
                          color: Colors.amberAccent,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Semana de descarga activa · bajá ~10 % la carga y trabajá con RIR 3–4.',
                            style: TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                // LISTADO DE EJERCICIOS PENDIENTES
                ...pendingInputs.asMap().entries.map((entry) {
                  final index = entry.key;
                  final input = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildExerciseCard(
                      input: input,
                      index: index + 1,
                      isCompleted: false,
                    ),
                  );
                }),
                // SECCIÓN "COMPLETADOS" (Indicación 4 y 5)
                if (completedInputs.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Completados',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...completedInputs.asMap().entries.map((entry) {
                    final index = entry.key;
                    final input = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildExerciseCard(
                        input: input,
                        index: pendingInputs.length + index + 1,
                        isCompleted: true,
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 20),
              ],
            ),
          ),
          // Botón fijo inferior "Finalizar entrenamiento"
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Color(0xFF0D0D0E),
              border: Border(top: BorderSide(color: Color(0xFF1E1E22))),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brand,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                  elevation: 0,
                ),
                onPressed: saving ? null : finish,
                child: Text(
                  saving ? 'Guardando…' : 'Finalizar entrenamiento',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseCard({
    required _ExerciseInput input,
    required int index,
    required bool isCompleted,
  }) {
    final ex = input.exercise;
    final isExpanded = expandedExerciseId == ex.stableId || inputs.length == 1;
    final resolvedMediaUrl = (ex.mediaUrl != null && ex.mediaUrl!.isNotEmpty)
        ? ex.mediaUrl
        : ExerciseCatalog.exercises
              .where(
                (c) =>
                    c.stableId == ex.stableId ||
                    c.id == ex.id ||
                    c.name.toLowerCase() == ex.name.toLowerCase(),
              )
              .firstOrNull
              ?.mediaUrl;
    final cardBg = isCompleted
        ? const Color(0xFF141416)
        : const Color(0xFF1B1B1E);
    final border = isCompleted
        ? const Color(0xFF222226)
        : (isExpanded
              ? AppColors.brand.withValues(alpha: 0.55)
              : const Color(0xFF2C2C32));
    final textColor = isCompleted ? AppColors.textMuted : Colors.white;

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: border,
          width: isExpanded && !isCompleted ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          // Fila principal del ejercicio
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Checkbox a la izquierda (Indicación 4 y 5)
                GestureDetector(
                  key: ValueKey('exercise_check_${ex.stableId}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _toggleExerciseCompletion(input),
                  child: Container(
                    width: 28,
                    height: 28,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: isCompleted ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: isCompleted
                            ? Colors.white
                            : const Color(0xFF55555F),
                        width: 2,
                      ),
                    ),
                    child: isCompleted
                        ? const Icon(Icons.check, size: 20, color: Colors.black)
                        : null,
                  ),
                ),
                // Mini video real del ejercicio con postura inicial y botón central para reproducir/pausar
                ExerciseMiniVideoPreview(
                  url: resolvedMediaUrl,
                  index: index,
                  width: 88,
                  height: 64,
                  onExpand: () => _openExerciseDetail(input),
                ),
                const SizedBox(width: 12),
                // Contenido del ejercicio que abre detalle y video grande
                Expanded(
                  child: InkWell(
                    onTap: () => _openExerciseDetail(input),
                    borderRadius: BorderRadius.circular(12),
                    child: Row(
                      children: [
                        // Nombre, grupo muscular y repeticiones
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ex.name,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.brand.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      ex.muscleGroup,
                                      style: const TextStyle(
                                        color: AppColors.brand,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${input.sets.length}x ${input.repsSummary}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        // Flecha a la derecha para ver detalle y video grande
                        const Icon(
                          Icons.chevron_right,
                          color: Color(0xFF7E7E88),
                          size: 24,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Fila inferior: tiempo de descanso sugerido, botón Play y botón de desplegar series
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() {
                        expandedExerciseId = expandedExerciseId == ex.stableId
                            ? null
                            : ex.stableId;
                      });
                    },
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${_formatSeconds(ex.restSeconds)} (Descanso entre series)',
                            style: TextStyle(
                              color: isCompleted
                                  ? Colors.white38
                                  : Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          isExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (!isExpanded)
                  IconButton(
                    tooltip: 'Cambiar por alternativa',
                    icon: Icon(
                      Icons.swap_horiz_rounded,
                      color:
                          saving || input.sets.any((s) => s.completed) || isCompleted
                          ? Colors.white24
                          : input.discomfort
                          ? Colors.orangeAccent
                          : AppColors.brand,
                      size: 22,
                    ),
                    onPressed: saving || input.sets.any((s) => s.completed)
                        ? null
                        : () => _openAlternatives(input),
                  ),
                IconButton(
                  tooltip: 'Iniciar descanso',
                  icon: Icon(
                    Icons.play_arrow_rounded,
                    color: isCompleted ? Colors.white38 : AppColors.brand,
                    size: 28,
                  ),
                  onPressed: () => startRest(ex.restSeconds, reset: true),
                ),
              ],
            ),
          ),
          // Panel desplegable de series (solo abierto en el ejercicio activo o seleccionado)
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCoachRecommendationBanner(input, isCompleted),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: saving || input.sets.any((s) => s.completed)
                            ? null
                            : () => _openAlternatives(input),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          backgroundColor: input.discomfort
                              ? Colors.orange.withValues(alpha: 0.18)
                              : AppColors.brand.withValues(alpha: 0.14),
                          foregroundColor: input.discomfort
                              ? Colors.orangeAccent
                              : AppColors.textPrimary,
                          disabledForegroundColor: Colors.white30,
                          side: BorderSide(
                            color: saving || input.sets.any((s) => s.completed)
                                ? Colors.white12
                                : input.discomfort
                                ? Colors.orangeAccent
                                : AppColors.brand.withValues(alpha: 0.55),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: Icon(
                          Icons.swap_horiz_rounded,
                          size: 16,
                          color: saving || input.sets.any((s) => s.completed)
                              ? Colors.white30
                              : input.discomfort
                              ? Colors.orangeAccent
                              : const Color(0xFFFF6B80),
                        ),
                        label: const Text(
                          'Ver alternativa',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _openExerciseDetail(input),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          foregroundColor: AppColors.textPrimary.withValues(
                            alpha: 0.88,
                          ),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(
                          Icons.play_circle_outline_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'Ver técnica',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...input.sets.asMap().entries.map((entry) {
                    final setIndex = entry.key;
                    final s = entry.value;
                    return Padding(
                      key: ObjectKey(s),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Text(
                            'S${setIndex + 1}',
                            style: TextStyle(
                              color: isCompleted
                                  ? AppColors.textMuted
                                  : Colors.white70,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: SizedBox(
                              height: 40,
                              child: TextField(
                                controller: s.weight,
                                enabled: !saving,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                style: TextStyle(
                                  color: isCompleted
                                      ? AppColors.textMuted
                                      : Colors.white,
                                  fontSize: 13,
                                ),
                                decoration: const InputDecoration(
                                  labelText: 'Peso (kg)',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: SizedBox(
                              height: 40,
                              child: TextField(
                                controller: s.reps,
                                enabled: !saving,
                                keyboardType: TextInputType.number,
                                style: TextStyle(
                                  color: isCompleted
                                      ? AppColors.textMuted
                                      : Colors.white,
                                  fontSize: 13,
                                ),
                                decoration: InputDecoration(
                                  labelText: ex.type == 'cardio'
                                      ? 'Minutos'
                                      : 'Reps',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Checkbox(
                            value: s.completed,
                            onChanged: saving
                                ? null
                                : (v) {
                                    setState(() {
                                      s.completed = v ?? false;
                                    });
                                    if (v == true) {
                                      startRest(ex.restSeconds, reset: true);
                                    }
                                  },
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Esfuerzo:',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      for (final option in const [
                        (label: 'Fácil', rir: 3, diff: 2),
                        (label: 'Moderado', rir: 2, diff: 3),
                        (label: 'Duro', rir: 1, diff: 4),
                        (label: 'Límite', rir: 0, diff: 5),
                      ])
                        ChoiceChip(
                          label: Text(option.label),
                          selected: input.difficulty == option.diff,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          labelStyle: const TextStyle(fontSize: 11),
                          onSelected: saving
                              ? null
                              : (_) => setState(() {
                                  input.difficulty = option.diff;
                                  for (final st in input.sets) {
                                    st.rir = option.rir;
                                  }
                                }),
                        ),
                      FilterChip(
                        label: const Text('Molestia'),
                        selected: input.discomfort,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        labelStyle: const TextStyle(fontSize: 11),
                        selectedColor: Colors.orange.withValues(alpha: 0.28),
                        onSelected: saving
                            ? null
                            : (v) => setState(() => input.discomfort = v),
                      ),
                    ],
                  ),
                  if (input.discomfort) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'Detén este ejercicio si hay dolor y usa Ver alternativa.',
                      style: TextStyle(
                        color: Colors.orangeAccent,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  TextButton.icon(
                    onPressed: !saving && input.sets.length < 8
                        ? () => setState(input.addSet)
                        : null,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text(
                      'Añadir serie',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCoachRecommendationBanner(
    _ExerciseInput input,
    bool isCompleted,
  ) {
    final ex = input.exercise;
    final rec = const ProgressionEngine().evaluateExercise(
      ex,
      sessionHistory,
      rollingAdherence: widget.rollingAdherence,
      deloadActive: _effectiveDeload,
    );
    final isAlert =
        rec.action == ExerciseProgressionAction.stopAndConsult ||
        rec.action == ExerciseProgressionAction.reduceLoad ||
        rec.action == ExerciseProgressionAction.deload;
    final accent = rec.action == ExerciseProgressionAction.stopAndConsult
        ? Colors.orangeAccent
        : isAlert
        ? Colors.amberAccent
        : AppColors.brand;
    final String recommendationText;
    if (rec.lastWeightKg != null && rec.lastWeightKg! > 0) {
      final formattedLast = ProgressionEngine.formatKg(rec.lastWeightKg!);
      recommendationText =
          '${rec.badge} (último: $formattedLast kg) · ${rec.reason}';
    } else {
      recommendationText = '${rec.badge} · ${rec.reason}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isCompleted ? 0.06 : 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(alpha: isCompleted ? 0.18 : 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isAlert ? Icons.info_outline_rounded : Icons.auto_awesome_rounded,
            size: 16,
            color: isCompleted ? Colors.white38 : accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              recommendationText,
              style: TextStyle(
                color: isCompleted ? Colors.white54 : const Color(0xFFEAECEF),
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetInput {
  final weight = TextEditingController(text: '0');
  final reps = TextEditingController(text: '12');
  int rir = 2;
  bool completed = false;
  bool warmup = false;

  double? get kg => double.tryParse(weight.text.replaceAll(',', '.'));
  int? get count => int.tryParse(reps.text);
  bool get valid =>
      kg != null &&
      kg!.isFinite &&
      kg! >= 0 &&
      kg! <= 1000 &&
      count != null &&
      count! > 0 &&
      count! <= 100;

  SetResult result() => SetResult(
    weightKg: valid ? kg! : 0,
    repetitions: valid ? count! : 0,
    rir: rir,
    completed: completed,
    warmup: warmup,
  );

  void dispose() {
    weight.dispose();
    reps.dispose();
  }
}

class _ExerciseInput {
  _ExerciseInput(this.exercise)
    : sets = List.generate(
        exercise.sets.clamp(1, 6),
        (_) => _SetInput()..reps.text = exercise.minReps.toString(),
      );

  WorkoutExercise exercise;
  final List<_SetInput> sets;
  final notes = TextEditingController();
  int difficulty = 3;
  bool discomfort = false;

  bool get isCompleted => sets.isNotEmpty && sets.every((s) => s.completed);

  void setCompleted(bool val) {
    for (final s in sets) {
      s.completed = val;
      if (val) {
        if (s.reps.text.isEmpty) s.reps.text = exercise.minReps.toString();
        if (s.weight.text.isEmpty) s.weight.text = '0';
      }
    }
  }

  String get repsSummary {
    if (exercise.minReps == exercise.maxReps) {
      return '${exercise.minReps}';
    }
    return '${exercise.minReps} a ${exercise.maxReps}';
  }

  double get currentWeight {
    for (final s in sets) {
      final w = s.kg;
      if (w != null && w > 0) return w;
    }
    return 0;
  }

  void addSet() {
    final added = _SetInput()
      ..weight.text = sets.isNotEmpty ? sets.last.weight.text : '0'
      ..reps.text =
          sets.isNotEmpty ? sets.last.reps.text : exercise.minReps.toString()
      ..rir = (5 - difficulty).clamp(0, 4);
    sets.add(added);
  }

  void applyCustomization({
    required int setsCount,
    required String repsText,
    required double weightKg,
  }) {
    while (sets.length < setsCount) {
      sets.add(_SetInput()..rir = (5 - difficulty).clamp(0, 4));
    }
    while (sets.length > setsCount) {
      final removed = sets.removeLast();
      removed.dispose();
    }
    final parsedReps =
        int.tryParse(RegExp(r'\d+').firstMatch(repsText)?.group(0) ?? '') ??
        exercise.minReps;
    for (final s in sets) {
      s.reps.text = parsedReps.toString();
      s.weight.text = weightKg.truncateToDouble() == weightKg
          ? weightKg.toInt().toString()
          : weightKg.toString();
    }
  }

  ExerciseResult result() => ExerciseResult(
    exerciseId: exercise.stableId,
    exerciseName: exercise.name,
    difficulty: difficulty,
    sets: sets.map((s) => s.result()).toList(),
    notes: notes.text,
    discomfort: discomfort,
  );

  void dispose() {
    notes.dispose();
    for (final s in sets) {
      s.dispose();
    }
  }
}
