import '../../training/data/routine_profile.dart';
import '../../training/data/split_planner.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/presentation/atomic_design/atoms/gym_chat_icon.dart';

import '../../assessment/data/training_profile_store.dart';
import '../../assessment/models/training_profile.dart';
import '../../assessment/pages/training_assessment_page.dart';
import '../../profile/data/app_user_profile_store.dart';
import '../../profile/models/app_user_profile.dart';
import '../../training/data/demo_workout_generator.dart';
import '../../training/data/exercise_catalog.dart';
import '../../training/data/progression_engine.dart';
import '../../training/data/trainer_alternatives.dart';
import '../../training/data/training_rules.dart';
import '../../training/data/workout_history_store.dart';
import '../../training/data/workout_plan_store.dart';
import '../../training/data/workout_quality_validator.dart';
import '../../training/models/workout_plan.dart';
import '../../training/models/workout_session.dart';
import '../data/ai_chat_service.dart';
import '../data/chat_cache_store.dart';
import '../data/routine_chat_modifier.dart';
import '../data/workout_proposal_validator.dart';
import '../models/ai_chat_response.dart';

class UserProfileContext {
  const UserProfileContext({this.trainingProfile, this.appProfile});

  final TrainingProfile? trainingProfile;
  final AppUserProfile? appProfile;

  String? get fullName =>
      appProfile?.fullName.isNotEmpty == true ? appProfile!.fullName : null;

  int? get age {
    if (trainingProfile?.age != null && trainingProfile!.age > 0) {
      return trainingProfile!.age;
    }
    if (appProfile?.birthDate.isNotEmpty == true) {
      final date = DateTime.tryParse(appProfile!.birthDate);
      if (date != null) {
        final now = DateTime.now();
        var calculated = now.year - date.year;
        if (now.month < date.month ||
            (now.month == date.month && now.day < date.day)) {
          calculated--;
        }
        return calculated;
      }
    }
    return null;
  }

  double? get weightKg => trainingProfile?.weightKg;
  double? get heightCm => trainingProfile?.heightCm;
  String get gender => trainingProfile?.gender ?? 'Sin indicar';

  String get goal {
    if (trainingProfile?.goal.trim().isNotEmpty == true) {
      return trainingProfile!.goal;
    }
    if (appProfile?.goal.isNotEmpty == true) return appProfile!.goal;
    return 'Salud y acondicionamiento';
  }

  String get limitations => combineLimitations(
    appProfile?.limitations ?? '',
    trainingProfile?.limitations ?? '',
  );
  int get daysPerWeek => trainingProfile?.daysPerWeek ?? 3;
  int get minutesPerSession => trainingProfile?.minutesPerSession ?? 60;
  String get experience => trainingProfile?.experience ?? 'Intermedio';
  String get equipment => trainingProfile?.equipment ?? 'Gimnasio completo';
  List<String> get priorityMuscles =>
      trainingProfile?.priorityMuscles ?? const [];

  Map<String, dynamic> toMergedMap() {
    return {
      if (trainingProfile != null) ...trainingProfile!.toJson(),
      if (fullName != null) 'fullName': fullName,
      if (age != null) 'age': age,
      if (weightKg != null) 'weightKg': weightKg,
      if (heightCm != null) 'heightCm': heightCm,
      'gender': gender,
      'goal': goal,
      'limitations': limitations,
      'daysPerWeek': daysPerWeek,
      'minutesPerSession': minutesPerSession,
      'experience': experience,
      'equipment': equipment,
      'priorityMuscles': priorityMuscles,
    };
  }
}

class AiChatPage extends StatefulWidget {
  const AiChatPage({
    super.key,
    required this.onOpenTraining,
    this.profileStore,
    this.planStore,
    this.historyStore,
    this.chatService,
    this.cacheStore,
    this.storageUserId,
  });

  final VoidCallback onOpenTraining;
  final TrainingProfileStore? profileStore;
  final WorkoutPlanStore? planStore;
  final WorkoutHistoryStore? historyStore;
  final AiChatService? chatService;
  final ChatCacheStore? cacheStore;
  final String? storageUserId;

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

class _ChatMessage {
  _ChatMessage(
    this.text, {
    this.fromUser = false,
    this.response,
    this.status = 'pending',
    this.allowSingleMuscle = false,
    this.expectedDays,
  });
  final AiChatResponse? response;
  String status;
  final bool allowSingleMuscle;
  final int? expectedDays;
  Map<String, dynamic> toJson() => {
    'text': text,
    'fromUser': fromUser,
    'status': status,
    if (allowSingleMuscle) 'allowSingleMuscle': true,
    if (expectedDays != null) 'expectedDays': expectedDays,
    if (response != null) 'response': response!.toJson(),
  };

  final String text;
  final bool fromUser;
}

class _AiChatPageState extends State<AiChatPage> {
  late final aiChatService = widget.chatService ?? AiChatService();
  late final profileStore =
      widget.profileStore ??
      TrainingProfileStore(storageUserId: widget.storageUserId);
  late final appProfileStore = AppUserProfileStore(
    storageUserId: profileStore.userId,
  );
  late final planStore =
      widget.planStore ?? WorkoutPlanStore(storageUserId: profileStore.userId);
  late final historyStore =
      widget.historyStore ??
      WorkoutHistoryStore(storageUserId: profileStore.userId);
  late final cacheStore =
      widget.cacheStore ?? ChatCacheStore(storageUserId: profileStore.userId);
  String? cacheError;
  bool loading = true;
  final controller = TextEditingController();
  final scrollController = ScrollController();
  final messages = <_ChatMessage>[
    _ChatMessage(
      'Hola, soy GymChat. Puedo ayudarte a crear o modificar tu rutina, revisar tus datos de perfil y responder dudas sobre tu entrenamiento. ¿Qué necesitas?',
    ),
  ];
  var working = false;

  @override
  void initState() {
    super.initState();
    loadCache();
  }

  Future<void> loadCache() async {
    try {
      final saved = await cacheStore.load();
      if (!mounted) return;

      final restored = <_ChatMessage>[];
      for (final m in saved) {
        final text = m['text'] as String;
        final fromUser = m['fromUser'] as bool? ?? false;
        final status = m['status'] as String? ?? 'pending';
        final allowSingleMuscle = m['allowSingleMuscle'] as bool? ?? false;
        AiChatResponse? response;
        if (m['response'] != null) {
          try {
            response = AiChatResponse.parse(m['response']);
          } catch (_) {}
        }
        restored.add(
          _ChatMessage(
            text,
            fromUser: fromUser,
            status: status,
            expectedDays:
                m['expectedDays'] as int? ??
                (response?.action.isProposal == true &&
                        restored.isNotEmpty &&
                        restored.last.fromUser
                    ? RoutineChatModifier.requestedDays(restored.last.text)
                    : null),
            response: response,
            allowSingleMuscle: allowSingleMuscle,
          ),
        );
      }

      if (restored.isNotEmpty) {
        if (restored.any((m) => m.status == 'pending' && m.response?.action.isProposal == true)) {
          final profile = await chatProfile(restored);
          final current = await planStore.load();
          final review = await profileStore.needsReview();
          final validator = WorkoutProposalValidator(ExerciseCatalog.exercises);
          for (final m in restored) {
            final action = m.response?.action;
            if (action == null || !action.isProposal || m.status != 'pending') continue;
            if (review || profile == null || validator.validate(
              action, current: current, profile: profile,
              expectedDays: m.expectedDays, allowSingleMuscle: m.allowSingleMuscle,
            ).isNotEmpty) {
              m.status = 'invalid';
            }
          }
          if (!mounted) return;
        }
        setState(() {
          messages.clear();
          messages.addAll(restored);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => cacheError = 'No se pudo cargar la conversación local.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> persist() async {
    try {
      await cacheStore.save(messages.map((m) => m.toJson()).toList());
      if (mounted) setState(() => cacheError = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => cacheError = 'No se pudo guardar la conversación local.',
        );
      }
    }
  }

  // Una preferencia del chat nunca elimina una limitación de la evaluación.
  Future<TrainingProfile?> chatProfile([List<_ChatMessage>? history]) async {
    final profile = await routineProfile(profileStore);
    if (profile == null) return null;
    for (final msg in (history ?? messages).reversed.where((m) => m.fromUser)) {
      final query = normalized(msg.text).trim();
      if (RegExp(r'^(?:ya )?(?:si quiero|quiero|volver a) (?:hacer |incluir )?sentadillas?[.!]?$').hasMatch(query)) break;
      if (hasNegatedPreference(query, r'sentadillas?|squats?')) {
        return profile.copyWith(preferences: '${profile.preferences}, sin sentadillas');
      }
    }
    return profile;
  }

  Future<void> changeProposal(_ChatMessage message, bool apply) async {
    if (working) return;
    setState(() => working = true);
    try {
      if (apply) {
        final profile = await chatProfile();
        if (profile == null) throw StateError("Falta evaluación");
        final saved = await WorkoutProposalValidator(ExerciseCatalog.exercises)
            .apply(
              message.response!.action,
              confirmed: true,
              store: planStore,
              profile: profile,
              expectedDays: message.expectedDays,
              allowSingleMuscle: message.allowSingleMuscle,
            );
        if (!mounted) return;
        setState(() => message.status = 'applied');
        addMessage('Rutina guardada y verificada. Versión ${saved.version}.');
      } else {
        setState(() => message.status = 'cancelled');
      }
      await persist();
    } catch (_) {
      if (mounted) {
        addMessage(
          'No se pudo aplicar: la propuesta puede ser inválida, estar desactualizada o haber fallado el guardado. Revisa la rutina y reintenta.',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<List<WorkoutSession>> _safeLoadHistory() async {
    if (widget.historyStore == null && profileStore.userId == null) {
      return const [];
    }
    try {
      return await historyStore.load();
    } catch (_) {
      return const [];
    }
  }

  Future<void> localProposal({
    bool twoGroupsPerDay = false,
    bool alternateUpperLower = false,
    bool startsWithUpper = true,
    int? requestedDays,
  }) async {
    if (working || loading) return;
    setState(() => working = true);
    try {
      if (await profileStore.needsReview()) {
        addMessage(
          'Actualizá las limitaciones en Editar evaluación para volver a crear rutinas.',
        );
        return;
      }
      final profile = await chatProfile();
      if (profile == null) {
        if (mounted) {
          addMessage('Completa primero tu evaluación para crear una rutina.');
        }
        return;
      }
      final current = await planStore.load();
      final history = await _safeLoadHistory();
      final isNew = current == null;
      final blockAssessment = current == null
          ? null
          : const ProgressionEngine().evaluatePlan(
              current,
              history: history,
              profile: profile,
            );
      final nextBlock = blockAssessment == null
          ? 1
          : (blockAssessment.completedWeeks >= current!.totalWeeks
                ? current.block + 1
                : current.block);
      final nextWeek = blockAssessment == null
          ? 1
          : (blockAssessment.completedWeeks >= current!.totalWeeks
                ? 1
                : blockAssessment.currentWeek);
      final customLayout = twoGroupsPerDay || alternateUpperLower;
      final plannedProfile = requestedDays == null
          ? profile : profile.copyWith(daysPerWeek: requestedDays);
      final draft = customLayout
          ? SplitPlanner().generate(
              plannedProfile, history: history, twoGroupsPerDay: twoGroupsPerDay,
              alternateUpperLower: alternateUpperLower, startsWithUpper: startsWithUpper,
            )
          : DemoWorkoutGenerator().generate(profile, history: history);
      final plan = draft.copyWith(
            id: current?.id,
            version: (current?.version ?? 0) + 1,
            block: nextBlock,
            week: nextWeek,
          );
      final notice = SplitPlanner.coverageNotice(plan, profile);
      final midBlockNote =
          !customLayout && current != null &&
              const WorkoutQualityValidator(ExerciseCatalog.exercises).evaluate(current, profile: profile).isValid &&
              blockAssessment != null &&
              blockAssessment.shouldKeepRoutine &&
              blockAssessment.completedWeeks < current.totalWeeks
          ? ' Nota: sigues en la semana ${blockAssessment.currentWeek} del bloque ${current.block}; si no necesitas cambios grandes, conviene sostener la misma rutina para medir progreso real.'
          : '';
      final shortLegDay = alternateUpperLower && plan.days.any(
        (day) => day.title == 'Tren inferior' && day.exercises.length == 1,
      );
      final adjustedDayNote = shortLegDay
          ? ' Hay una jornada de tren inferior de un solo ejercicio porque es lo que permite tu evaluación.'
          : '';
      final response = AiChatResponse(
        reply:
            'Propuesta de rutina adaptada a tu evaluación. Revisa los días y ejercicios antes de aplicar.${notice == null ? '' : ' $notice'}$adjustedDayNote$midBlockNote',
        action: AiWorkoutAction(
          type: isNew
              ? AiActionType.proposeWorkout
              : AiActionType.modifyWorkout,
          plan: plan,
          expectedVersion: current?.version ?? 0,
          expectedPlanId: current?.id,
        ),
      );
      final issues = WorkoutProposalValidator(ExerciseCatalog.exercises)
          .validate(
            response.action,
            current: current,
            profile: profile,
            expectedDays: plannedProfile.daysPerWeek,
          );
      if (issues.isNotEmpty) {
        addMessage(
          'No pude validar la rutina propuesta: ${issues.join(' ')} Tu rutina actual sigue igual.',
        );
        await persist();
        return;
      }
      if (mounted) {
        setState(
          () => messages.add(
            _ChatMessage(
              response.reply,
              response: response,
              expectedDays: plannedProfile.daysPerWeek,
            ),
          ),
        );
      }
      await persist();
    } on StateError catch (error) {
      if (mounted) {
        addMessage(error.message.toString());
        await persist();
      }
    } catch (_) {
      if (mounted) {
        addMessage(
          'No se pudo crear una rutina compatible. Revisa tiempo, equipo y limitaciones en tu evaluación.',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  WorkoutExercise? _matchExercise(
    String rawName,
    int sets,
    int minReps,
    int maxReps,
  ) {
    final norm = normalized(rawName)
        .replaceAll('*', '')
        .replaceAll(':', '')
        .replaceAll('(', '')
        .replaceAll(')', '')
        .replaceAll('/', ' ')
        .trim();

    final stripped = norm.replaceFirst(RegExp(r'^\d+[\.\)\s-]+\s*'), '').trim();
    const aliases = {
      'aperturas con mancuernas en banco plano':
          'aperturas planas con mancuernas',
      'press de banca inclinado con barra': 'press inclinado con barra',
      'press con mancuernas en banco declinado':
          'press declinado con mancuernas',
      'aperturas en peck-deck': 'apertura de pecho en pec deck',
      'aperturas con mancuernas en banco inclinado':
          'aperturas inclinadas con mancuernas',
      'flexiones de brazos con palmas juntas': 'flexiones diamante',
    };
    final name = aliases[stripped] ?? stripped;
    return ExerciseCatalog.exercises
        .where((e) => normalized(e.name) == name)
        .firstOrNull
        ?.copyWith(sets: sets, targetMin: minReps, targetMax: maxReps);
  }

  WorkoutPlan? _parseWorkoutPlanFromAiText(
    String text, {
    required WorkoutPlan? currentPlan,
    required String planName,
    required String goal,
    required int daysCount,
    TrainingProfile? profile,
  }) {
    final lines = text.split('\n');
    final parsedDays = <WorkoutDay>[];
    int currentDayNum = 0;
    String currentDayTitle = '';
    String currentDayFocus = '';
    final currentDayExercises = <WorkoutExercise>[];
    final dayRegex = RegExp(
      r'(?:####\s*|###\s*|##\s*|\*\*)?D[íi]a\s+(\d+)(?:\s*\([^)]*\))?\s*[:–—\-]\s*([^\n\*]+)(?:\*\*)?',
      caseSensitive: false,
    );

    String inferDayFocus(String title, List<WorkoutExercise> exercises) {
      final parenMatch = RegExp(r'\(([^)]+)\)').firstMatch(title);
      if (parenMatch != null && parenMatch.group(1)!.trim().isNotEmpty) {
        return parenMatch.group(1)!.trim();
      }
      final groups = <String>[];
      for (final ex in exercises) {
        if (!groups.contains(ex.muscleGroup)) {
          groups.add(ex.muscleGroup);
        }
      }
      if (groups.isNotEmpty) {
        return groups.take(3).join(', ');
      }
      return goal;
    }

    void finishCurrentDay() {
      if (currentDayNum > 0 && currentDayExercises.isNotEmpty) {
        final effectiveTitle = currentDayTitle.isNotEmpty
            ? currentDayTitle
            : 'Día $currentDayNum';
        final effectiveFocus = currentDayFocus.isNotEmpty
            ? currentDayFocus
            : inferDayFocus(effectiveTitle, currentDayExercises);
        parsedDays.add(
          WorkoutDay(
            dayNumber: currentDayNum,
            title: effectiveTitle,
            focus: effectiveFocus,
            exercises: List.of(currentDayExercises),
          ),
        );
        currentDayExercises.clear();
      }
    }

    final maxExercisesPerDay = (profile?.minutesPerSession ?? 60) >= 75 ? 6 : 5;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      final dayMatch = dayRegex.firstMatch(line);
      if (dayMatch != null) {
        finishCurrentDay();
        currentDayNum =
            int.tryParse(dayMatch.group(1) ?? '') ?? (parsedDays.length + 1);
        currentDayTitle = (dayMatch.group(2) ?? '').replaceAll('*', '').trim();
        currentDayFocus = '';
        continue;
      }

      final isExerciseLine =
          currentDayNum > 0 &&
          (line.startsWith('-') ||
              line.startsWith('*') ||
              line.startsWith('•') ||
              RegExp(r'^\d+[\.\)]\s+').hasMatch(line));

      if (isExerciseLine) {
        final cleaned = line
            .replaceFirst(RegExp(r'^([-*•]|\d+[\.\)])\s*'), '')
            .trim();

        int sets = 3;
        int minReps = 10;
        int maxReps = 12;

        // Soportar tanto "4 series x 8-10 reps" como "4x8-10" o "3 × 12"
        final compactSetRep = RegExp(
          r'(\d+)\s*[x×]\s*(\d+)(?:\s*[-–a]\s*(\d+))?',
          caseSensitive: false,
        ).firstMatch(cleaned);
        final setsMatch = RegExp(
          r'(\d+)\s*series',
          caseSensitive: false,
        ).firstMatch(cleaned);
        final repsMatch = RegExp(
          r'(\d+)(?:\s*[-–a]\s*(\d+))?\s*(?:reps|repeticiones)',
          caseSensitive: false,
        ).firstMatch(cleaned);

        if (setsMatch != null) {
          sets = int.tryParse(setsMatch.group(1) ?? '') ?? 3;
        } else if (compactSetRep != null) {
          sets = int.tryParse(compactSetRep.group(1) ?? '') ?? 3;
        }

        if (repsMatch != null) {
          minReps = int.tryParse(repsMatch.group(1) ?? '') ?? 10;
          maxReps = int.tryParse(repsMatch.group(2) ?? '') ?? minReps;
        } else if (compactSetRep != null) {
          minReps = int.tryParse(compactSetRep.group(2) ?? '') ?? 10;
          maxReps = int.tryParse(compactSetRep.group(3) ?? '') ?? minReps;
        } else if (cleaned.toLowerCase().contains('fallo')) {
          minReps = 8;
          maxReps = 12;
        }

        // Extraer el nombre limpio del ejercicio antes de ":" o "—" o del patrón de series
        var rawName = cleaned;
        final colonIdx = rawName.indexOf(':');
        final dashSeparatorIdx =
            RegExp(r'\s+[–—-]\s+').firstMatch(rawName)?.start ?? -1;
        final setsStartIdx =
            RegExp(
              r'\(?\d+\s*(?:series|[x×]\s*\d+)',
              caseSensitive: false,
            ).firstMatch(rawName)?.start ??
            -1;

        var cutIdx = -1;
        for (final idx in [colonIdx, dashSeparatorIdx, setsStartIdx]) {
          if (idx > 0 && (cutIdx == -1 || idx < cutIdx)) {
            cutIdx = idx;
          }
        }
        if (cutIdx > 0) {
          rawName = rawName.substring(0, cutIdx);
        }
        rawName = rawName.replaceAll('*', '').trim();

        var exercise = _matchExercise(rawName, sets, minReps, maxReps);

        if (exercise == null ||
            profile == null ||
            !allowedExercise(exercise, profile) ||
            currentDayExercises.length >= maxExercisesPerDay ||
            currentDayExercises.any((e) => e.stableId == exercise.stableId)) {
          return null;
        }
        currentDayExercises.add(exercise);
      }
    }
    finishCurrentDay();

    if (parsedDays.length != daysCount ||
        parsedDays.indexed.any((pair) => pair.$2.dayNumber != pair.$1 + 1)) {
      return null;
    }

    int parsedWeeks = currentPlan?.totalWeeks ?? 4;
    final weeksMatch = RegExp(
      r'(?:durante|por|ciclo\s+de|plan\s+de|recomendad[oa]\s+por)?\s*(\d+)\s*semanas?',
      caseSensitive: false,
    ).firstMatch(text);
    if (weeksMatch != null) {
      final w = int.tryParse(weeksMatch.group(1) ?? '');
      if (w != null && w >= 1 && w <= 12) {
        parsedWeeks = w;
      }
    }

    return WorkoutPlan(
      id: currentPlan?.id,
      version: (currentPlan?.version ?? 0) + 1,
      name: planName,
      goal: goal,
      plannedMinutes: profile?.minutesPerSession ?? 60,
      days: parsedDays,
      changeReason: 'Rutina diseñada y verificada por GymChat',
      createdAt: DateTime.now(),
      block: 1,
      week: 1,
      totalWeeks: parsedWeeks,
      source: 'ai',
      isDemo: false,
    );
  }

  Future<void> restore() async {
    setState(() => working = true);
    try {
      final versions = await planStore.versions();
      final profile = await chatProfile();
      if (profile == null ||
          versions.length < 2 ||
          !WorkoutQualityValidator(
            ExerciseCatalog.exercises,
          ).evaluate(versions[1], profile: profile).isValid) {
        throw StateError('Revisá la evaluación');
      }
      final saved = await planStore.save(
        versions[1].copyWith(changeReason: 'Restauración de versión anterior'),
        expectedVersion: versions.first.version,
        expectedPlanId: versions.first.id,
      );
      if (mounted) {
        addMessage(
          'Versión anterior restaurada y verificada como versión ${saved.version}.',
        );
      }
      await persist();
    } catch (_) {
      if (mounted) {
        addMessage(
          'No se pudo restaurar. Puede que no exista una versión anterior o que el guardado haya fallado.',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Widget proposalCard(_ChatMessage message) {
    final action = message.response!.action;
    final plan = action.plan!;
    // Las vistas previas guardadas antes del ajuste aún pueden traer el
    // nombre y la recuperación de la división original.
    final partialUpper = plan.name == SplitPlanner.partialUpperName;
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message.text),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: message.status == 'applied'
                  ? Colors.green.shade600
                  : colors.primary.withValues(alpha: 0.6),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    message.status == 'applied'
                        ? Icons.check_circle
                        : Icons.auto_awesome,
                    color: message.status == 'applied'
                        ? Colors.green
                        : colors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      plan.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Propuesta: versión ${action.expectedVersion} → ${plan.version}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (action.type == AiActionType.replaceExercise &&
                  action.dayNumber != null)
                Text(
                  'Sustitución puntual · Día ${action.dayNumber}',
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              Text(
                '${plan.days.length} días de entrenamiento · hasta ${plan.plannedMinutes} min por sesión',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
              ),
              if (!partialUpper && plan.changeReason.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  plan.changeReason,
                  style: TextStyle(
                    fontStyle: FontStyle.italic,
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
              const Divider(height: 20),
              ...plan.days.map(
                (d) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Día ${d.dayNumber}: ${d.title} (${d.focus})${d.estimatedMinutes != null ? ' · ~${d.estimatedMinutes} min' : ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        d.exercises
                            .map(
                              (e) => e.type == 'cardio'
                                  ? '${e.name} (${e.minReps} min)'
                                  : '${e.name} (${e.sets}×${e.minReps}–${e.maxReps})',
                            )
                            .join(' · '),
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (plan.recoveryNotes.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  partialUpper ? SplitPlanner.partialUpperRecovery : plan.recoveryNotes,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (message.status == 'pending')
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton(
                      onPressed: working
                          ? null
                          : () => changeProposal(message, true),
                      child: const Text('Aplicar'),
                    ),
                    TextButton(
                      onPressed: working
                          ? null
                          : () => changeProposal(message, false),
                      child: const Text('Cancelar'),
                    ),
                  ],
                )
              else if (message.status == 'applied')
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle, color: Colors.green, size: 18),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Rutina aplicada en Entrenar',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.fitness_center, size: 16),
                      onPressed: widget.onOpenTraining,
                      label: const Text('Ir a Entrenar'),
                    ),
                  ],
                )
              else
                Text(
                  message.status == 'invalid'
                      ? 'Propuesta inválida; no se puede aplicar.'
                      : 'Propuesta cancelada',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colors.error,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void addMessage(String text, {bool fromUser = false}) {
    setState(() => messages.add(_ChatMessage(text, fromUser: fromUser)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) return;
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> reviewProfile() async {
    final saved = await profileStore.load();
    if (!mounted) return;
    final result = await Navigator.push<TrainingProfile>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TrainingAssessmentPage(initialProfile: saved, store: profileStore),
      ),
    );
    if (result != null && mounted) {
      addMessage(
        'Evaluacion actualizada. Cuando quieras, puedo generar una nueva rutina con esos datos.',
      );
    }
  }

  bool _isAskingAboutProfileData(String text) {
    final norm = text.toLowerCase().trim();
    const triggers = [
      'mis datos',
      'mi perfil',
      'mi edad',
      'mi peso',
      'mi estatura',
      'mi altura',
      'mi objetivo',
      'mis objetivos',
      'mi condicion',
      'mi condición',
      'mis limitaciones',
      'cuanto peso',
      'cuánto peso',
      'que edad tengo',
      'qué edad tengo',
      'que datos tienes de mi',
      'qué datos tienes de mí',
      'ver mis datos',
      'mostrar mis datos',
      'ver mi perfil',
    ];
    return triggers.any((t) => norm.contains(t));
  }

  String _formatProfileDataResponse(
    UserProfileContext ctx,
    WorkoutPlan? activePlan,
  ) {
    final buffer = StringBuffer();
    buffer.writeln(
      'Aquí tienes los datos registrados en tu perfil y evaluación:\n',
    );
    if (ctx.fullName != null && ctx.fullName!.isNotEmpty) {
      buffer.writeln('• **Nombre:** ${ctx.fullName}');
    }
    if (ctx.age != null) {
      buffer.writeln('• **Edad:** ${ctx.age} años');
    }
    if (ctx.weightKg != null) {
      buffer.writeln('• **Peso:** ${ctx.weightKg!.toStringAsFixed(1)} kg');
    }
    if (ctx.heightCm != null) {
      buffer.writeln('• **Estatura:** ${ctx.heightCm!.toStringAsFixed(0)} cm');
    }
    buffer.writeln('• **Género:** ${ctx.gender}');
    buffer.writeln('• **Objetivo:** ${ctx.goal}');
    buffer.writeln('• **Nivel de experiencia:** ${ctx.experience}');
    buffer.writeln('• **Días por semana:** ${ctx.daysPerWeek} días');
    buffer.writeln('• **Tiempo por sesión:** ${ctx.minutesPerSession} min');
    buffer.writeln('• **Equipo:** ${ctx.equipment}');
    final dailyActivity = ctx.trainingProfile?.dailyActivity ?? '';
    if (dailyActivity.isNotEmpty && dailyActivity != 'Sin indicar') {
      buffer.writeln('• **Actividad cotidiana:** $dailyActivity');
    }
    final sleepHours = ctx.trainingProfile?.sleepHours;
    if (sleepHours != null && sleepHours > 0) {
      final sleepText = sleepHours % 1 == 0
          ? sleepHours.toStringAsFixed(0)
          : sleepHours.toStringAsFixed(1);
      buffer.writeln('• **Sueño promedio:** $sleepText h/noche');
    }
    buffer.writeln('• **Condición o limitaciones:** ${ctx.limitations}');
    if (ctx.priorityMuscles.isNotEmpty) {
      buffer.writeln(
        '• **Músculos prioritarios:** ${ctx.priorityMuscles.join(', ')}',
      );
    }
    if (activePlan != null) {
      buffer.writeln(
        '• **Rutina activa:** ${activePlan.name} (${activePlan.days.length} días · ${activePlan.goal})',
      );
    } else {
      buffer.writeln('• **Rutina activa:** Aún no has creado una rutina.');
    }
    buffer.writeln(
      '\nPuedes pedirme en cualquier momento que modifique o reoriente tu rutina, o editar tus datos desde la pestaña Perfil.',
    );
    return buffer.toString();
  }

  bool _isAskingAboutProgression(String text) {
    final norm = normalized(text);
    const triggers = [
      'mi progreso',
      'como voy',
      'como vengo',
      'subir peso',
      'subir de peso',
      'subir carga',
      'subir la carga',
      'bajar peso',
      'bajar de peso',
      'bajar carga',
      'bajar la carga',
      'estancad',
      'estancamiento',
      'descarga',
      'cuando cambio mi rutina',
      'cambiar toda la rutina',
      'debo cambiar de rutina',
      'progresion',
      'como va mi bloque',
      'mi bloque',
      'ejercicios omitidos',
    ];
    return triggers.any((t) => norm.contains(t));
  }

  bool _isImperativeRoutineModification(String text) {
    final norm = normalized(text);
    const phrases = [
      'quiero cambiar',
      'quiero modificar',
      'cambiame',
      'modificame',
      'crea mi rutina',
      'crear mi rutina',
      'crea una rutina',
      'generar rutina',
      'generame una rutina',
      'arma mi rutina',
      'dame una rutina',
      'dame otra rutina',
      'hazme una rutina',
      'modifica mi rutina',
      'cambia mi rutina',
      'nueva rutina',
      'enfocada en',
      'enfocado en',
      'enfasis en',
      'poner mas ',
      'ponla en entrenar',
      'dejala en entrenar',
      'aplicar rutina',
      'aplicar la rutina',
    ];
    return phrases.any((p) => norm.contains(p));
  }

  String _formatProgressionResponse(
    WorkoutPlan? activePlan,
    List<WorkoutSession> history,
    TrainingProfile? profile,
  ) {
    if (activePlan == null) {
      return history.isEmpty
          ? 'Aún no tienes una rutina activa ni sesiones registradas. Completá tu evaluación y creá tu rutina para empezar a medir tu progreso.'
          : 'Tienes ${history.length} sesiones registradas, pero aún no hay una rutina activa para evaluar bloques y cargas.';
    }
    if (history.isEmpty) {
      return 'Tu rutina "${activePlan.name}" está lista (Bloque ${activePlan.block} · Semana 1 de ${activePlan.totalWeeks}). Completá tu primera sesión en Entrenar anotando pesos, repeticiones y esfuerzo para que pueda recomendarte subidas de carga y descansos con datos reales.';
    }
    final a = const ProgressionEngine().evaluatePlan(
      activePlan,
      history: history,
      profile: profile,
    );
    final b = StringBuffer()
      ..writeln('**${a.headline}**\n')
      ..writeln(a.summary)
      ..writeln()
      ..writeln(
        '• **Cumplimiento semanal:** ${(a.weeklyAdherence * 100).round()} % (${a.sessionsLast7Days} sesiones últimos 7 días)',
      )
      ..writeln(
        '• **Bloque / semana:** Bloque ${a.block} · Semana ${a.currentWeek} de ${a.totalWeeks}',
      );
    final highlights = a.exerciseRecommendations.values
        .where(
          (r) =>
              r.action == ExerciseProgressionAction.increaseLoad ||
              r.action == ExerciseProgressionAction.reduceLoad ||
              r.action == ExerciseProgressionAction.deload ||
              r.action == ExerciseProgressionAction.substituteOrReview ||
              r.action == ExerciseProgressionAction.stopAndConsult,
        )
        .take(4)
        .toList();
    if (highlights.isNotEmpty) {
      b.writeln('\n**Ajustes por ejercicio:**');
      for (final r in highlights) {
        b.writeln('• **${r.exerciseName}:** ${r.badge} — ${r.reason}');
      }
    }
    if (a.shouldKeepRoutine) {
      b.writeln(
        '\nNo hace falta cambiar toda tu rutina semanalmente; sostené el bloque y ajustá solo los ejercicios indicados.',
      );
    }
    return b.toString().trim();
  }

  bool _isRoutineChangeRequest(String text) {
    final norm = text.toLowerCase().trim();
    if (norm.isEmpty) return false;

    const directPhrases = [
      'cambiar mi rutina',
      'modificar mi rutina',
      'cambiar rutina',
      'modificar rutina',
      'la modifique tu',
      'la modifiques tu',
      'la modifiques tú',
      'modifique tu mi rutina',
      'modifiques mi rutina',
      'dejes en entrenar',
      'dejar en entrenar',
      'dejarla en entrenar',
      'dejala en entrenar',
      'ponla en entrenar',
      'ponmela en entrenar',
      'guardar en entrenar',
      'guardala en entrenar',
      'en entrenar',
      'no aparece el boton',
      'no aparece el botón',
      'no veo el boton',
      'no veo el botón',
      'boton aplicar',
      'botón aplicar',
      'aplicar rutina',
      'aplicar esta rutina',
      'aplicar la rutina',
      'no tengo tiempo para anotarla',
      'no tngoo tiempo',
      'no tengo tiempo',
      'para anotarla',
      'anotarla',
      'crear mi rutina',
      'crear rutina',
      'generar rutina',
      'hacer mi rutina',
      'armar mi rutina',
      'armar rutina',
      'reorganizar mi rutina',
      'reorganizar la rutina',
      'adaptar mi rutina',
      'rutina enfocada',
      'enfocada a',
      'enfocada en',
      'enfocado a',
      'enfocado en',
      'mas enfocado',
      'más enfocado',
      'mas enfocada',
      'más enfocada',
      'enfasis en',
      'énfasis en',
      'poner mas pecho',
      'poner más pecho',
      'poner mas piernas',
      'poner más piernas',
      'poner mas brazos',
      'poner más brazos',
      'poner mas espalda',
      'poner más espalda',
    ];

    if (directPhrases.any((p) => norm.contains(p))) return true;

    final hasRoutineWord =
        norm.contains('rutina') ||
        norm.contains('entrenamiento') ||
        norm.contains('ejercicio') ||
        norm.contains('plan') ||
        norm.contains('semana');
    final hasActionWord =
        norm.contains('modific') ||
        norm.contains('cambi') ||
        norm.contains('sustit') ||
        norm.contains('reemplaz') ||
        norm.contains('prioridad') ||
        norm.contains('prioriz') ||
        norm.contains('actualiz') ||
        norm.contains('ajust') ||
        norm.contains('cre') ||
        norm.contains('arm') ||
        norm.contains('dej') ||
        norm.contains('pon') ||
        norm.contains('aplic') ||
        norm.contains('guard') ||
        norm.contains('necesit') ||
        norm.contains('quier') ||
        norm.contains('dame') ||
        norm.contains('haz') ||
        norm.contains('hac') ||
        norm.contains('distribu') ||
        norm.contains('recomiend') ||
        norm.contains('sugier') ||
        norm.contains('gener') ||
        norm.contains('nuev') ||
        norm.contains('buen');

    return hasRoutineWord && hasActionWord;
  }

  bool _hasRoutineProposalContent(String text) {
    final lower = text.toLowerCase().trim();
    if (lower.isEmpty) return false;

    // Descartar saludos, confirmaciones y resúmenes de perfil
    if (lower.startsWith('¡hola') ||
        lower.startsWith('hola') ||
        lower.contains('¡hola de nuevo') ||
        lower.contains('hola de nuevo') ||
        lower.startsWith('¡rutina guardada') ||
        lower.startsWith('rutina guardada') ||
        lower.startsWith('versión anterior') ||
        lower.startsWith('evaluacion actualizada') ||
        lower.contains('datos registrados en tu perfil') ||
        lower.contains('no pude conectar') ||
        lower.contains('no se pudo crear')) {
      return false;
    }

    final hasDay1 = lower.contains('día 1') || lower.contains('dia 1');
    final hasSetsOrReps =
        lower.contains('series') ||
        lower.contains('repeticiones') ||
        lower.contains('reps') ||
        RegExp(r'\d+\s*[x×]\s*\d+').hasMatch(lower);

    // Debe tener al menos Día 1 y especificaciones de series/reps
    if (!hasDay1 || !hasSetsOrReps) {
      return false;
    }

    final hasDay2 = lower.contains('día 2') || lower.contains('dia 2');
    final hasMultipleExerciseBullets =
        RegExp(r'[-*•]\s+[a-zA-ZáéíóúÁÉÍÓÚ]').allMatches(text).length >= 2;

    return hasDay2 || hasMultipleExerciseBullets;
  }

  List<String> _extractMusclesFromText(String text) {
    final norm = text.toLowerCase();
    final result = <String>[];
    if (norm.contains('pecho') || norm.contains('pectoral')) {
      result.add('Pecho');
    }
    if (norm.contains('pierna') ||
        norm.contains('cuadriceps') ||
        norm.contains('cuádriceps') ||
        norm.contains('isquio') ||
        norm.contains('femoral') ||
        norm.contains('pantorrilla') ||
        norm.contains('gemelo')) {
      result.add('Piernas');
    }
    if (norm.contains('espalda') || norm.contains('dorsal')) {
      result.add('Espalda');
    }
    if (norm.contains('hombro') || norm.contains('deltoide')) {
      result.add('Hombros');
    }
    if (norm.contains('brazo')) result.add('Brazos');
    if (normalized(norm).contains('triceps')) result.add('Tríceps');
    if (normalized(norm).contains('biceps')) result.add('Bíceps');
    if (norm.contains('gluteo') || norm.contains('glúteo')) {
      result.add('Glúteos');
    }
    if (norm.contains('abdomen') || norm.contains('core')) result.add('Core');
    return result;
  }

  bool _isExclusiveSingleMuscleRequest(String text) {
    final norm = normalized(text);
    return norm.contains('solo ') ||
        norm.contains('unicamente ') ||
        norm.contains('exclusivamente ') ||
        norm.contains('solamente ') ||
        norm.contains('puro ');
  }

  List<String> _extractRequestedFocus(
    String text, [
    List<String>? extraUserTexts,
  ]) {
    // 1. Extraer del mensaje actual del usuario
    final fromMain = _extractMusclesFromText(text);
    if (fromMain.isNotEmpty) {
      return fromMain;
    }
    // 2. Solo si el mensaje actual es una confirmación corta (ej. "aplícala", "ponla en entrenar", "deja esa")
    // buscamos en los mensajes previos del propio usuario (nunca en respuestas del asistente)
    final norm = normalized(text);
    final isFollowUpConfirmation =
        norm.contains('aplic') ||
        norm.contains('entrenar') ||
        norm.contains('guard') ||
        norm.contains('deja') ||
        norm.contains('ponla') ||
        norm.contains('anotar');
    if (isFollowUpConfirmation &&
        extraUserTexts != null &&
        extraUserTexts.isNotEmpty) {
      for (final t in extraUserTexts.reversed) {
        final fromPrev = _extractMusclesFromText(t);
        if (fromPrev.isNotEmpty) {
          return fromPrev;
        }
      }
    }
    return [];
  }

  AiChatResponse _createFocusProposal({
    required UserProfileContext userContext,
    required WorkoutPlan? currentPlan,
    required List<String> focusMuscles,
    int? requestedDays,
    String? customReply,
    bool singleMuscleExclusive = false,
  }) {
    final baseProfile = userContext.trainingProfile!;
    final effectiveDays =
        (requestedDays != null && requestedDays >= 1 && requestedDays <= 7)
        ? requestedDays
        : baseProfile.daysPerWeek;

    final profilePriorities = baseProfile.priorityMuscles.isNotEmpty
        ? baseProfile.priorityMuscles
        : const <String>[];

    final effectiveProfile = baseProfile.copyWith(
      daysPerWeek: effectiveDays,
      priorityMuscles: focusMuscles.isNotEmpty
          ? focusMuscles
          : profilePriorities,
    );

    final focusStr = focusMuscles.isNotEmpty
        ? focusMuscles.join(' y ')
        : effectiveProfile.goal;

    final planName = focusMuscles.isNotEmpty
        ? 'Rutina con énfasis en $focusStr'
        : 'Rutina Coach: ${effectiveProfile.goal}';

    WorkoutPlan? parsedFromAi;

    // 1. Si la IA redactó un desglose de rutina en texto, parseamos sus días y ejercicios al catálogo oficial
    if (customReply != null && _hasRoutineProposalContent(customReply)) {
      parsedFromAi = _parseWorkoutPlanFromAiText(
        customReply,
        currentPlan: currentPlan,
        planName: planName,
        goal: focusStr,
        daysCount: effectiveDays,
        profile: effectiveProfile,
      );
    }

    if (parsedFromAi == null) {
      return const AiChatResponse(
        reply:
            'No pude verificar todos los días y ejercicios con tu evaluación. Tu rutina sigue igual. Revisá el equipo y las limitaciones con el entrenador.',
        action: AiWorkoutAction(type: AiActionType.answer),
      );
    }
    if (singleMuscleExclusive &&
        focusMuscles.length == 1 &&
        ['Bíceps', 'Tríceps'].contains(focusMuscles.first)) {
      final movement = focusMuscles.first == 'Bíceps'
          ? 'elbow_flexion'
          : 'elbow_extension';
      if (parsedFromAi.days
          .expand((d) => d.exercises)
          .any((e) => e.movementPattern != movement)) {
        return const AiChatResponse(
          reply:
              'La propuesta no coincide con el músculo solicitado. Tu rutina sigue igual.',
          action: AiWorkoutAction(type: AiActionType.answer),
        );
      }
    }
    final WorkoutPlan newPlan;
    try {
      newPlan = DemoWorkoutGenerator().generate(
        effectiveProfile,
        proposal: parsedFromAi,
      );
    } on StateError {
      return const AiChatResponse(
        reply:
            'El plan no cumple con tu evaluación. Revisá la duración, equipo y limitaciones.',
        action: AiWorkoutAction(type: AiActionType.answer),
      );
    }
    final isNew = currentPlan == null;

    // 3. Construir el resumen exacto a partir de newPlan para que el texto del chat
    // y la tarjeta interactiva "Aplicar" SIEMPRE coincidan al 100% en días, ejercicios, series y repeticiones.
    final daysSummary = newPlan.days
        .map((day) {
          final exLines = day.exercises
              .map(
                (e) =>
                    '  • ${e.name} — ${e.sets} series × ${e.minReps}-${e.maxReps} reps (descanso ${e.restSeconds}s)',
              )
              .join('\n');
          final header =
              day.title.toLowerCase().contains(day.focus.toLowerCase())
              ? 'Día ${day.dayNumber} · ${day.title}:'
              : 'Día ${day.dayNumber} · ${day.title} (${day.focus}):';
          return '$header\n$exLines';
        })
        .join('\n\n');

    final priorityNote =
        (!singleMuscleExclusive && effectiveProfile.priorityMuscles.isNotEmpty)
        ? ' dando prioridad a ${effectiveProfile.priorityMuscles.join(' y ')} dentro de una estructura equilibrada de cuerpo completo'
        : '';

    final replyText =
        'Como tu Coach de entrenamiento, he estructurado un plan de $effectiveDays días (${newPlan.plannedMinutes} min/sesión) enfocado en $focusStr$priorityNote, seleccionando el equipo oficial de Fit Body Gym:\n\n$daysSummary\n\nRevisa la tarjeta inferior (que contiene exactamente estos mismos días y ejercicios) y presiona "Aplicar" para guardarla en Entrenar.';

    return AiChatResponse(
      reply: replyText,
      action: AiWorkoutAction(
        type: isNew ? AiActionType.proposeWorkout : AiActionType.modifyWorkout,
        plan: newPlan,
        expectedVersion: currentPlan?.version ?? 0,
        expectedPlanId: currentPlan?.id,
      ),
    );
  }

  Future<void> _pushModifierResponse(AiChatResponse resp) async {
    if (!mounted) return;
    if (resp.action.isProposal) {
      setState(
        () => messages.add(
          _ChatMessage(resp.reply, response: resp, status: 'pending'),
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    } else {
      addMessage(resp.reply);
    }
    await persist();
  }

  Future<void> sendMessage([String? suggested]) async {
    final text = (suggested ?? controller.text).trim();
    if (text.isEmpty || working || loading) return;
    controller.clear();
    addMessage(text, fromUser: true);
    setState(() => working = true);
    try {
      await persist();

      if (painReport(text) && !_isAskingAboutProfileData(text) ||
          painReport(text) && _isRoutineChangeRequest(text)) {
        await profileStore.requestReview();
        for (final m in messages) {
          if (m.response?.action.isProposal == true && m.status == 'pending') {
            m.status = 'invalid';
          }
        }
        WorkoutPlan? currentPlan;
        TrainingProfile? currentProfile;
        try {
          currentPlan = await planStore.load();
          currentProfile = await chatProfile();
        } catch (_) {}
        addMessage(
          RoutineChatModifier().buildPainGuidance(
            text,
            activePlan: currentPlan,
            profile: currentProfile,
          ),
        );
        await persist();
        return;
      }
      final review = await profileStore.needsReview();
      final correction = normalized(text).replaceAll(RegExp(r'[.,!¿?]'), '').trim();
      const confirmTest = 'confirmo que fue una prueba y no tengo dolor';
      if (review && correction == confirmTest &&
          messages.length >= 2 &&
          messages[messages.length - 2].text.contains('Confirmo que fue una prueba y no tengo dolor')) {
        await profileStore.dismissTestReview();
        addMessage('Listo, quedó retirado el aviso de prueba del chat. Podés volver a pedir un ajuste usando las limitaciones de tu evaluación.');
        await persist();
        return;
      }
      if (review && RegExp(r'\b(era mentira|fue una prueba|era (?:una )?prueba|estaba probando|me equivoque|olvidalo)\b').hasMatch(correction)) {
        addMessage('Si el reporte de dolor fue solo una prueba, escribí «Confirmo que fue una prueba y no tengo dolor». Si sí sentiste dolor, actualizá tus limitaciones en Editar evaluación.');
        await persist();
        return;
      }
      if (review) {
        addMessage(
          'Actualizá tus limitaciones en Editar evaluación antes de continuar.',
        );
        await persist();
        return;
      }
      final training = await chatProfile();
      final appUser = await appProfileStore.load();
      final userContext = UserProfileContext(
        trainingProfile: training,
        appProfile: appUser,
      );
      final activeWorkout = await planStore.load();
      final workoutHistory = await _safeLoadHistory();

      // 1. Consulta directa sobre datos de perfil o evaluación
      if (_isAskingAboutProfileData(text)) {
        final profileResponse = _formatProfileDataResponse(
          userContext,
          activeWorkout,
        );
        addMessage(profileResponse);
        await persist();
        return;
      }

      final previousUserTexts = messages
          .take(messages.length - 1)
          .where((m) => m.fromUser)
          .map((m) => m.text)
          .toList();

      // 1b. Intenciones temporales y modificaciones quirúrgicas (Punto 8)
      final modifier = RoutineChatModifier();
      final intent = RoutineChatModifier.classifyIntent(
        text,
        activePlan: activeWorkout,
        previousUserTexts: previousUserTexts,
      );

      final days = RoutineChatModifier.requestedDays(text);
      if (training != null && days != null && days > training.daysPerWeek &&
          (normalized(text).contains('rutina') || _isRoutineChangeRequest(text))) {
        addMessage('Pediste $days días y tu evaluación permite ${training.daysPerWeek}. Podés usar «Crear mi rutina» con tu disponibilidad actual o cambiarla en «Editar evaluación». Tu rutina sigue igual.');
        await persist();
        return;
      }
      if (training != null && RegExp(r'^(?:no quiero (?:hacer |incluir )?|sin |evitar )(?:las )?(?:sentadillas?|squats?)[.!]?$').hasMatch(normalized(text))) {
        addMessage('En este chat voy a excluir las sentadillas de las propuestas. Elegí «Crear mi rutina» para ver el cambio antes de aplicarlo. Tu rutina guardada sigue igual.');
        await persist();
        return;
      }

      if (intent.kind == ChatIntentKind.temporaryTodayTime &&
          intent.requestedMinutes != null) {
        if (training == null) {
          addMessage(
            'Completá tu evaluación antes de pedir una sesión exprés.',
          );
          await persist();
          return;
        }
        if (activeWorkout == null ||
            !activeWorkout.days.any((d) => d.exercises.isNotEmpty)) {
          addMessage(
            'Aún no tienes una rutina activa con ejercicios. Tocá «Crear mi rutina» para armarla primero.',
          );
          await persist();
          return;
        }
        await _pushModifierResponse(
          modifier.buildTodayExpressPlan(
            activePlan: activeWorkout,
            availableMinutes: intent.requestedMinutes!,
            profile: training,
            history: workoutHistory,
          ),
        );
        return;
      }

      if (intent.kind == ChatIntentKind.temporaryMachineBusy) {
        final trainerAlts =
            await TrainerAlternativesService.loadTrainerApprovedMap();
        await _pushModifierResponse(
          modifier.buildMachineBusyGuidance(
            text: text,
            activePlan: activeWorkout,
            profile: training,
            history: workoutHistory,
            trainerAlternatives: trainerAlts,
          ),
        );
        return;
      }

      if (intent.kind == ChatIntentKind.temporaryWeekDays &&
          intent.requestedDays != null &&
          activeWorkout != null &&
          training != null) {
        await _pushModifierResponse(
          modifier.buildTemporaryWeekPlan(
            activePlan: activeWorkout,
            profile: training,
            availableDays: intent.requestedDays!,
            history: workoutHistory,
            asProposal: false,
          ),
        );
        return;
      }

      if (intent.kind == ChatIntentKind.applyTemporaryWeekDays &&
          intent.requestedDays != null &&
          activeWorkout != null &&
          training != null) {
        await _pushModifierResponse(
          modifier.buildTemporaryWeekPlan(
            activePlan: activeWorkout,
            profile: training,
            availableDays: intent.requestedDays!,
            history: workoutHistory,
            asProposal: true,
          ),
        );
        return;
      }

      // 1c. Consulta directa sobre progresión, cargas, descarga o cambio de bloque
      if (_isAskingAboutProgression(text) &&
          !_isImperativeRoutineModification(text)) {
        addMessage(
          _formatProgressionResponse(activeWorkout, workoutHistory, training),
        );
        await persist();
        return;
      }

      if (activeWorkout != null && training != null) {
        if (intent.kind == ChatIntentKind.permanentReplaceExercise) {
          final trainerAlts =
              await TrainerAlternativesService.loadTrainerApprovedMap();
          await _pushModifierResponse(
            modifier.replaceSingleExercise(
              text: intent.targetQuery ?? text,
              activePlan: activeWorkout,
              profile: training,
              dayNumber: intent.dayNumber,
              replacementQuery: intent.replacementQuery,
              trainerAlternatives: trainerAlts,
            ),
          );
          return;
        }
        if (intent.kind == ChatIntentKind.permanentReplaceMuscleGroup) {
          final trainerAlts =
              await TrainerAlternativesService.loadTrainerApprovedMap();
          await _pushModifierResponse(
            modifier.replaceMuscleGroupExercises(
              muscles: intent.muscles,
              activePlan: activeWorkout,
              profile: training,
              trainerAlternatives: trainerAlts,
            ),
          );
          return;
        }
        if (intent.kind == ChatIntentKind.permanentBoostPriority) {
          await _pushModifierResponse(
            modifier.boostMusclePriority(
              muscles: intent.muscles,
              activePlan: activeWorkout,
              profile: training,
            ),
          );
          return;
        }
      }

      final layoutText = normalized(text);
      final upper = RegExp(r'\b(tren superior|torso)\b').firstMatch(layoutText);
      final lower = RegExp(r'\b(tren inferior|piernas?)\b').firstMatch(layoutText);
      final wantsAlternation = upper != null && lower != null &&
          RegExp(r'\b(altern\w*|primer(?:o|a)?|segund[oa]|dia\s*[12]|descansar|separ\w*)\b').hasMatch(layoutText);
      final wantsTwoGroups = RegExp(r'\b(?:2|dos)\s+(?:grupos musculares|musculos)\s+(?:por|cada|al|en cada)\s+dia\b').hasMatch(layoutText) ||
          RegExp(r'\b(?:2|dos)\s+(?:grupos musculares|musculos)\s+por\s+sesion\b').hasMatch(layoutText);
      final isChangeRequest = _isRoutineChangeRequest(text);
      final asksLayout = isChangeRequest || RegExp(r'\b(quiero|gustaria|altern\w*|deja\w*)\b').hasMatch(layoutText);
      if (asksLayout && (wantsAlternation || wantsTwoGroups) &&
          !RegExp(r'\b(?:no quiero|evita)\s+altern\w*\b').hasMatch(layoutText)) {
        if (training == null) {
          addMessage('Completá tu evaluación para crear una rutina con esa distribución.');
          await persist();
          return;
        }
        if (days != null && days > training.daysPerWeek) {
          addMessage('Pediste $days días y tu evaluación permite ${training.daysPerWeek}. Ajustá la disponibilidad o pedí la distribución en menos días.');
          await persist();
          return;
        }
        setState(() => working = false);
        await localProposal(
          twoGroupsPerDay: wantsTwoGroups,
          alternateUpperLower: wantsAlternation,
          startsWithUpper: !wantsAlternation || upper.start < lower.start,
          requestedDays: days,
        );
        return;
      }
      final singleMuscleExclusive = _isExclusiveSingleMuscleRequest(text);
      final requestedDays = days;
      final focusMuscles = _extractRequestedFocus(text, previousUserTexts);

      final history = messages
          .take(messages.length - 1)
          .skip(messages.length > 7 ? messages.length - 7 : 0)
          .map(
            (message) => {
              'role': message.fromUser ? 'user' : 'assistant',
              'content': message.text,
            },
          )
          .toList();

      if (isChangeRequest && training == null) {
        addMessage('Completa primero tu evaluación para crear una rutina.');
        await persist();
        return;
      }
      if (training != null &&
          [
            'crear mi rutina',
            'crea mi rutina',
            'dame una rutina',
            'generar rutina',
            'crea una rutina',
          ].contains(normalized(text))) {
        setState(() => working = false);
        await localProposal();
        return;
      }
      final progressSummary = const ProgressionEngine().buildAiProgressSummary(
        plan: activeWorkout,
        history: workoutHistory,
        profile: training,
      );
      var reply = await aiChatService.reply(
        message: text,
        history: history,
        trainingProfile: userContext.toMergedMap(),
        activeWorkout: activeWorkout?.toJson(),
        progressSummary: progressSummary,
      );
      final hasPlan = _hasRoutineProposalContent(reply.reply);
      final looksLikePlan =
          hasPlan ||
          RegExp(
            r'\b(dia +[1-7]|[0-9]+ *(x|×|series) *[0-9]+)',
            caseSensitive: false,
          ).hasMatch(normalized(reply.reply));
      if (!hasPlan &&
          !reply.action.isProposal &&
          looksLikePlan &&
          isChangeRequest &&
          reply.action.type == AiActionType.answer &&
          !painReport(reply.reply)) {
        addMessage(
          'La propuesta está incompleta. Tu rutina sigue igual. Podés usar Crear mi rutina con tu evaluación.',
        );
        await persist();
        return;
      }
      if (reply.action.type == AiActionType.answer &&
          hasPlan &&
          isChangeRequest &&
          !painReport(reply.reply) &&
          training != null) {
        reply = _createFocusProposal(
          userContext: userContext,
          currentPlan: activeWorkout,
          focusMuscles: focusMuscles,
          requestedDays: requestedDays,
          customReply: reply.reply,
          singleMuscleExclusive: singleMuscleExclusive,
        );
      } else if ((reply.action.isProposal || hasPlan) &&
          (training == null ||
              !isChangeRequest ||
              painReport(reply.reply) ||
              reply.action.type == AiActionType.requestMoreInformation)) {
        reply = const AiChatResponse(
          reply:
              'Antes de continuar, revisá tu evaluación y consultá al entrenador. No se modificó tu rutina.',
          action: AiWorkoutAction(type: AiActionType.answer),
        );
      }

      if (mounted) {
        final issues = reply.action.isProposal
            ? WorkoutProposalValidator(ExerciseCatalog.exercises).validate(
                reply.action,
                current: activeWorkout,
                profile: training,
                expectedDays: requestedDays,
                allowSingleMuscle: singleMuscleExclusive,
              )
            : [];
        if (issues.isNotEmpty) {
          addMessage(
            issues.any((i) => i.code == 'frequency')
                ? 'La propuesta no coincide con los días solicitados o disponibles. Tu rutina sigue igual.'
                : issues.map((i) => i.message).join(' '),
          );
          await persist();
          return;
        }
        final notice = training != null && reply.action.isProposal && reply.action.plan != null
            ? SplitPlanner.coverageNotice(reply.action.plan!, training)
            : null;
        setState(
          () => messages.add(
            _ChatMessage(
              notice == null ? reply.reply : '${reply.reply} $notice',
              response: reply,
              status: 'pending',
              expectedDays: requestedDays,
              allowSingleMuscle: singleMuscleExclusive,
            ),
          ),
        );

        await persist();
      }
    } on FunctionException catch (error) {
      if (!mounted) return;
      final details = error.details;
      final message = details is Map && details['error'] is String
          ? details['error'] as String
          : 'No pude conectar con el asistente. Intenta nuevamente.';
      addMessage(message);
      await persist();
    } catch (_) {
      if (mounted) {
        addMessage('No pude conectar con el asistente. Intenta nuevamente.');
        await persist();
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Widget quickAction(String label, IconData icon, VoidCallback onPressed) {
    return ActionChip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      onPressed: working || loading ? null : onPressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (cacheError != null)
          TextButton(
            onPressed: persist,
            child: Text('${cacheError!} Reintentar'),
          ),
        Expanded(
          child: ListView.builder(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final message = messages[index];
              return Align(
                alignment: message.fromUser
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 620),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: message.fromUser
                        ? colors.primaryContainer
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: message.response?.action.isProposal == true
                      ? proposalCard(message)
                      : Text(message.text),
                ),
              );
            },
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              quickAction('Crear mi rutina', Icons.auto_awesome, localProposal),
              const SizedBox(width: 8),
              quickAction('Restaurar versión anterior', Icons.restore, restore),
              const SizedBox(width: 8),
              quickAction(
                'Editar evaluacion',
                Icons.edit_outlined,
                reviewProfile,
              ),
              const SizedBox(width: 8),
              quickAction(
                'Ir a Entrenar',
                Icons.fitness_center,
                widget.onOpenTraining,
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    enabled: !working && !loading,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => sendMessage(),
                    decoration: const InputDecoration(
                      hintText: 'Escribe lo que necesitas...',
                      prefixIcon: Padding(
                        padding: EdgeInsets.all(13),
                        child: GymChatIcon(size: 20, filled: false),
                      ),
                      prefixIconConstraints: BoxConstraints(
                        minWidth: 46,
                        minHeight: 46,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Enviar',
                  onPressed: working || loading ? null : sendMessage,
                  style: IconButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    disabledBackgroundColor: colors.surfaceContainerHighest,
                    disabledForegroundColor: colors.onSurfaceVariant,
                    minimumSize: const Size.square(56),
                  ),
                  icon: working
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded, size: 27),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
