import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/presentation/atomic_design/atoms/glass_panel.dart';
import '../data/training_profile_store.dart';
import '../models/training_profile.dart';
import '../pages/training_assessment_page.dart';
import '../pages/training_profile_summary_page.dart';

class AssessmentEntry extends StatefulWidget {
  const AssessmentEntry({
    super.key,
    required this.store,
    required this.membershipActive,
    this.onOpenAiChat,
    this.onOpenInfo,
    this.openAutomatically = false,
    this.glassStyle = false,
  });
  final TrainingProfileStore store;
  final bool membershipActive;
  final VoidCallback? onOpenAiChat;
  final VoidCallback? onOpenInfo;
  final bool openAutomatically;
  final bool glassStyle;

  @override
  State<AssessmentEntry> createState() => _AssessmentEntryState();
}

class _AssessmentEntryState extends State<AssessmentEntry> {
  TrainingProfile? profile;
  bool hasDraft = false;
  bool loading = true;
  bool opening = false;
  bool automaticChecked = false;
  String? error;

  @override
  void initState() {
    super.initState();
    TrainingProfileStore.changes.addListener(reload);
    reload();
  }

  @override
  void dispose() {
    TrainingProfileStore.changes.removeListener(reload);
    super.dispose();
  }

  Future<void> reload() async {
    try {
      final saved = await widget.store.load();
      final draft = await widget.store.loadDraft();
      if (!mounted) return;
      setState(() {
        profile = saved;
        hasDraft = draft != null;
        error = null;
        loading = false;
      });
      if (!automaticChecked && widget.openAutomatically) {
        automaticChecked = true;
        if (saved == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) open(edit: true);
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'No se pudo leer tu evaluación.';
          loading = false;
        });
      }
    }
  }

  Future<void> open({bool edit = false, int? initialStep}) async {
    if (opening || loading) return;
    opening = true;
    try {
      var current = await widget.store.load();
      if (!mounted) return;
      var shouldEdit = edit || current == null || hasDraft;
      int? targetStep = initialStep;
      while (mounted) {
        if (shouldEdit) {
          if (!mounted) break;
          final saved = await Navigator.push<TrainingProfile>(
            context,
            MaterialPageRoute(
              builder: (_) => TrainingAssessmentPage(
                initialProfile: current,
                store: widget.store,
                initialStep: targetStep,
              ),
            ),
          );
          if (!mounted || saved == null) break;
          current = saved;
          targetStep = null;
        }
        final result = await Navigator.push<dynamic>(
          context,
          MaterialPageRoute(
            builder: (_) => TrainingProfileSummaryPage(
              profile: current!,
              membershipActive: widget.membershipActive,
              onOpenAiChat: widget.onOpenAiChat,
              onOpenInfo: widget.onOpenInfo,
            ),
          ),
        );
        if (result == null || (result is bool && !result)) break;
        shouldEdit = true;
        if (result is int) {
          targetStep = result;
        } else {
          targetStep = null;
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No se pudo abrir tu evaluación. Reintenta.');
      }
    } finally {
      opening = false;
      if (mounted) reload();
    }
  }

  String _compactGoalLabel(String goal) {
    final g = goal.toLowerCase();
    if (g.contains('masa')) return 'Masa';
    if (g.contains('grasa')) return 'Grasa';
    if (g.contains('fuerza')) return 'Fuerza';
    if (g.contains('condición') || g.contains('condicion')) return 'Condición';
    if (g.contains('activo')) return 'Activo';
    return goal;
  }

  Widget _metricSubGlass(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlassCard(BuildContext context) {
    final accentColor = hasDraft
        ? Colors.amber
        : profile != null
        ? const Color(0xFFFF6B80)
        : AppColors.textMuted;
    final badgeBg = hasDraft
        ? Colors.amber.withValues(alpha: 0.16)
        : profile != null
        ? AppColors.brand.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.10);
    final badgeBorder = hasDraft
        ? Colors.amber.withValues(alpha: 0.40)
        : profile != null
        ? AppColors.brand.withValues(alpha: 0.35)
        : Colors.white.withValues(alpha: 0.16);

    return GlassPanel(
      borderRadius: 24,
      blur: 18,
      padding: const EdgeInsets.all(24),
      gradientColors: const [Color(0x9E2A0C11), Color(0xAD100A0C)],
      borderColor: Colors.white.withValues(alpha: 0.14),
      boxShadow: const [
        BoxShadow(
          color: Color(0x73000000),
          blurRadius: 32,
          offset: Offset(0, 14),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: badgeBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          hasDraft
                              ? 'PROGRESO GUARDADO'
                              : profile != null
                              ? 'EVALUACIÓN LISTA'
                              : 'PASO 1 DE TU RUTA',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                hasDraft
                    ? Icons.edit_note_rounded
                    : profile != null
                    ? Icons.check_box_outlined
                    : Icons.fitness_center_rounded,
                size: 20,
                color: accentColor,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            profile == null ? 'Empieza por conocerte' : 'Tu punto de partida',
            style: const TextStyle(
              fontSize: 20,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            profile == null
                ? 'Cuéntanos tus objetivos y tu ritmo. Puedes completarla con o sin membresía activa.'
                : 'Tu rutina se adapta a tus objetivos, tiempo y zonas que querés cuidar.',
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              color: AppColors.textMuted,
            ),
          ),
          if (profile != null && !hasDraft) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                _metricSubGlass(_compactGoalLabel(profile!.goal), 'Objetivo'),
                const SizedBox(width: 8),
                _metricSubGlass('${profile!.daysPerWeek} días', 'Por semana'),
                const SizedBox(width: 8),
                _metricSubGlass(
                  '${profile!.minutesPerSession} min',
                  'Por sesión',
                ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          if (error != null) ...[
            Text(error!, style: const TextStyle(color: AppColors.textPrimary)),
            TextButton(onPressed: reload, child: const Text('Reintentar')),
          ] else
            FilledButton.icon(
              onPressed: loading ? null : () => open(),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: Icon(
                hasDraft ? Icons.play_arrow_rounded : Icons.assignment_outlined,
                size: 20,
              ),
              label: Text(
                loading
                    ? 'Cargando evaluación…'
                    : hasDraft
                    ? 'Reanudar evaluación'
                    : profile == null
                    ? 'Comenzar evaluación'
                    : 'Ver mi evaluación',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          if (profile != null && !hasDraft && error == null) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => open(edit: true),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textPrimary.withValues(alpha: 0.82),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text(
                  'Editar evaluación',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.glassStyle) {
      return _buildGlassCard(context);
    }
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: hasDraft
              ? Colors.amber.withValues(alpha: 0.4)
              : profile != null
              ? AppColors.brand.withValues(alpha: 0.3)
              : Colors.white12,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status row with athletic icon and badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        (hasDraft
                                ? Colors.amber
                                : profile != null
                                ? AppColors.brand
                                : AppColors.brand)
                            .withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    hasDraft
                        ? Icons.edit_note_rounded
                        : profile != null
                        ? Icons.verified_rounded
                        : Icons.fitness_center_rounded,
                    size: 26,
                    color: hasDraft
                        ? Colors.amber
                        : profile != null
                        ? AppColors.brand
                        : AppColors.brand,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (hasDraft
                                      ? Colors.amber
                                      : profile != null
                                      ? AppColors.brand
                                      : Colors.white24)
                                  .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          hasDraft
                              ? 'PROGRESO GUARDADO'
                              : profile != null
                              ? 'EVALUACIÓN LISTA'
                              : 'PASO 1 DE TU RUTA',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: hasDraft
                                ? Colors.amber
                                : profile != null
                                ? AppColors.brand
                                : AppColors.textMuted,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        profile == null
                            ? 'Empieza por conocerte'
                            : 'Tu punto de partida',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              profile == null
                  ? 'Cuéntanos tus objetivos y tu ritmo. Puedes completar esta evaluación con o sin membresía activa.'
                  : 'Revisa tus respuestas y ajústalas cuando lo necesites.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
            if (profile != null && !hasDraft) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.flag_rounded,
                      size: 16,
                      color: AppColors.brand,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${profile!.goal} · ${profile!.daysPerWeek} días/sem · ${profile!.minutesPerSession} min',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (error != null) ...[
              Text(error!),
              TextButton(onPressed: reload, child: const Text('Reintentar')),
            ] else
              FilledButton.icon(
                onPressed: loading ? null : () => open(),
                icon: Icon(
                  hasDraft ? Icons.play_arrow : Icons.assignment_outlined,
                ),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    loading
                        ? 'Cargando evaluación…'
                        : hasDraft
                        ? 'Reanudar evaluación'
                        : profile == null
                        ? 'Comenzar evaluación'
                        : 'Ver mi evaluación',
                  ),
                ),
              ),
            if (profile != null && !hasDraft && error == null)
              TextButton.icon(
                onPressed: () => open(edit: true),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar evaluación'),
              ),
          ],
        ),
      ),
    );
  }
}
