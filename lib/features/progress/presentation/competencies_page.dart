import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_response.dart';
import '../../../core/theme/colors.dart';
import '../../../core/widgets/app_card.dart';
import '../../mentee/learning/data/module_completion_repository.dart';
import '../../messaging/data/messaging_providers.dart';
import '../../resources/data/resources_providers.dart';
import '../../resources/domain/resource_models.dart';
import '../data/progress_repository.dart';

class CompetenciesPage extends ConsumerWidget {
  const CompetenciesPage({
    super.key,
    this.menteeId,
    this.embedded = false,
    this.initialAreaId,
    this.title,
  });

  /// Optional explicit mentee ID (e.g. when opened by a mentor).
  /// Defaults to the signed-in user ID.
  final int? menteeId;
  final bool embedded;
  final int? initialAreaId;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userIdAsync = ref.watch(currentUserIdProvider);
    final resolvedId = menteeId ?? userIdAsync.value;
    final theme = Theme.of(context);

    final body = resolvedId == null
        ? const Center(child: CircularProgressIndicator())
        : _CompetenciesBody(
            menteeId: resolvedId,
            lockedAreaId: initialAreaId,
          );

    if (embedded) return body;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(title ?? 'Competency Progress'),
      ),
      body: body,
    );
  }
}

class _CompetenciesBody extends ConsumerStatefulWidget {
  const _CompetenciesBody({
    required this.menteeId,
    this.lockedAreaId,
  });

  final int menteeId;
  final int? lockedAreaId;

  @override
  ConsumerState<_CompetenciesBody> createState() => _CompetenciesBodyState();
}

class _CompetenciesBodyState extends ConsumerState<_CompetenciesBody> {
  int? _selectedAreaId;

  @override
  void initState() {
    super.initState();
    _selectedAreaId = widget.lockedAreaId;
  }

  @override
  Widget build(BuildContext context) {
    final menteeId = widget.menteeId;
    final async = ref.watch(menteeProgressProvider(menteeId));
    final enrolled =
        ref.watch(menteeEnrolledCoursesProvider(menteeId)).value ??
            const <EnrolledCourse>[];
    final modulesAsync = ref.watch(myAssignedModulesProgressProvider);
    final resources =
        ref.watch(myResourcesProvider).value ??
            const <ResourceAssignmentRecord>[];
    final names =
        ref.watch(thematicAreaNamesProvider).value ?? const <int, String>{};
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline,
                  size: 40, color: Color(0xFFDC2626)),
              const SizedBox(height: 12),
              Text(
                e is ApiException
                    ? e.error.message
                    : 'Could not load competencies.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () =>
                    ref.invalidate(menteeProgressProvider(menteeId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (progress) {
        final areaChoices = <int, String>{
          for (final c in enrolled) c.id: c.name,
          for (final c in progress.competencies)
            c.thematicAreaId:
                names[c.thematicAreaId] ?? 'Area #${c.thematicAreaId}',
        };
        final effectiveAreaId = widget.lockedAreaId ??
            (_selectedAreaId != null && areaChoices.containsKey(_selectedAreaId)
                ? _selectedAreaId
                : null);

        final filteredCompetencies = effectiveAreaId == null
            ? progress.competencies
            : [
                for (final c in progress.competencies)
                  if (c.thematicAreaId == effectiveAreaId) c,
              ];
        final filteredSnapshots = effectiveAreaId == null
            ? progress.snapshots
            : [
                for (final s in progress.snapshots)
                  if (s.thematicAreaId == effectiveAreaId) s,
              ];
        final allModules =
            modulesAsync.value ?? const <MenteeModuleProgress>[];
        final filteredModules = effectiveAreaId == null
            ? allModules
            : [
                for (final m in allModules)
                  if (m.thematicAreaId == effectiveAreaId) m,
              ];

        final totalByModule = <int, int>{};
        final completedByModule = <int, int>{};
        for (final rec in resources) {
          final modId = rec.resource?.moduleId;
          if (modId == null) continue;
          totalByModule[modId] = (totalByModule[modId] ?? 0) + 1;
          if (rec.isCompleted) {
            completedByModule[modId] = (completedByModule[modId] ?? 0) + 1;
          }
        }

        final avg = filteredCompetencies.isNotEmpty
            ? filteredCompetencies.fold<double>(0.0, (s, c) => s + c.score) /
                filteredCompetencies.length
            : (effectiveAreaId == null ? progress.average : null);
        final avgText = avg != null ? '${avg.round()}%' : '—';

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(menteeProgressProvider(menteeId));
            ref.invalidate(menteeEnrolledCoursesProvider(menteeId));
            ref.invalidate(myAssignedModulesProgressProvider);
            ref.invalidate(myResourcesProvider);
            ref.invalidate(thematicAreaNamesProvider);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.lockedAreaId == null && areaChoices.length > 1) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: effectiveAreaId == null,
                        onSelected: (_) =>
                            setState(() => _selectedAreaId = null),
                      ),
                      const SizedBox(width: 8),
                      for (final e in areaChoices.entries) ...[
                        ChoiceChip(
                          label: Text(e.value),
                          selected: effectiveAreaId == e.key,
                          onSelected: (_) =>
                              setState(() => _selectedAreaId = e.key),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              // Hero Mastery Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B431E),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle,
                                  size: 7, color: Color(0xFFFACC15)),
                              SizedBox(width: 6),
                              Text(
                                'CLINICAL COMPETENCIES',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.workspace_premium_outlined,
                          color: Colors.white38,
                          size: 22,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Overall Competency Score',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      avgText,
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _HeroStat(
                              label: 'Thematic Areas',
                              value: '${progress.competencies.length}',
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: Colors.white24,
                          ),
                          Expanded(
                            child: _HeroStat(
                              label: 'Knowledge Snapshots',
                              value: '${progress.snapshots.length}',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Thematic Area Mastery Section
              const Text(
                'Thematic Area Mastery',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              if (filteredCompetencies.isEmpty)
                AppCard(
                  child: Row(
                    children: [
                      Icon(Icons.insights_outlined, color: muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'No competency scores recorded yet. Complete pre-tests, post-tests, or mentor evaluations to build your competency profile.',
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final c in filteredCompetencies) ...[
                  () {
                    final areaTitle = names[c.thematicAreaId] ??
                        areaChoices[c.thematicAreaId] ??
                        'Area #${c.thematicAreaId}';
                    return _CompetencyAreaCard(
                      title: areaTitle,
                      score: c.score,
                      level: c.level,
                      recordedAt: c.recordedAt,
                      isDark: isDark,
                      muted: muted,
                      onTap: widget.lockedAreaId == null
                          ? () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => CompetenciesPage(
                                    menteeId: menteeId,
                                    initialAreaId: c.thematicAreaId,
                                    title: areaTitle,
                                  ),
                                ),
                              )
                          : null,
                    );
                  }(),
                  const SizedBox(height: 10),
                ],

              // Module Progress Section (per module)
              const SizedBox(height: 14),
              const Text(
                'Progress per Module',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              if (filteredModules.isEmpty)
                AppCard(
                  child: Row(
                    children: [
                      Icon(Icons.menu_book_outlined, color: muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'No modules assigned yet.',
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final m in filteredModules) ...[
                  () {
                    final totalRes = totalByModule[m.moduleId] ?? 0;
                    final completedRes = completedByModule[m.moduleId] ?? 0;
                    final resPct = totalRes > 0
                        ? (completedRes / totalRes) * 100.0
                        : 0.0;
                    final displayPct = m.isCompleted
                        ? 100.0
                        : (m.completionPercentage > resPct
                            ? m.completionPercentage
                            : resPct);
                    final statusColor = m.isCompleted
                        ? const Color(0xFF16A34A)
                        : (displayPct > 0 ||
                                m.status.toLowerCase() == 'in_progress'
                            ? AppColors.warning
                            : AppColors.primary);
                    final statusLabel = m.isCompleted
                        ? 'Completed'
                        : (displayPct > 0 ||
                                m.status.toLowerCase() == 'in_progress'
                            ? 'In Progress'
                            : 'Not Started');

                    return AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  m.moduleTitle ?? 'Module ${m.moduleId}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (totalRes > 0 || m.isCompleted) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    statusLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: statusColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            totalRes > 0
                                ? '$completedRes of $totalRes resources completed'
                                : 'No resources assigned yet',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                          if (totalRes > 0 || m.isCompleted) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: (displayPct / 100).clamp(0.0, 1.0),
                                      minHeight: 6,
                                      backgroundColor: isDark
                                          ? AppColors.darkBorder
                                          : AppColors.border
                                              .withValues(alpha: 0.6),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        m.isCompleted
                                            ? const Color(0xFF16A34A)
                                            : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '${displayPct.round()}%',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  }(),
                  const SizedBox(height: 10),
                ],

              // Knowledge Snapshots Section
              if (filteredSnapshots.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Knowledge Snapshots (${filteredSnapshots.length})',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                for (final s in filteredSnapshots.reversed) ...[
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${s.score.round()}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                names[s.thematicAreaId] ??
                                    'Area #${s.thematicAreaId}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (s.competencyLevel.isNotEmpty)
                                    '${s.competencyLevel[0].toUpperCase()}${s.competencyLevel.substring(1)}',
                                  if (s.recordedAt != null)
                                    '${s.recordedAt!.day}/${s.recordedAt!.month}/${s.recordedAt!.year}',
                                ].join(' • '),
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Color(0xFFFACC15),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}

class _CompetencyAreaCard extends StatelessWidget {
  const _CompetencyAreaCard({
    required this.title,
    required this.score,
    required this.level,
    required this.recordedAt,
    required this.isDark,
    required this.muted,
    this.onTap,
  });

  final String title;
  final double score;
  final String level;
  final DateTime? recordedAt;
  final bool isDark;
  final Color muted;
  final VoidCallback? onTap;

  Color _levelColor() {
    final l = level.toLowerCase();
    if (l.contains('competent') || l.contains('proficient') || score >= 80) {
      return const Color(0xFF16A34A);
    }
    if (l.contains('intermediate') || score >= 50) {
      return AppColors.warning;
    }
    return AppColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final badgeColor = _levelColor();
    final levelText = level.isNotEmpty
        ? '${level[0].toUpperCase()}${level.substring(1)}'
        : '';

    return GestureDetector(
      onTap: onTap,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (levelText.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      levelText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: muted),
                ],
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: (score / 100).clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: isDark
                        ? AppColors.darkBorder
                        : AppColors.border.withValues(alpha: 0.6),
                    valueColor: AlwaysStoppedAnimation<Color>(badgeColor),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${score.round()}%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: badgeColor,
                ),
              ),
            ],
          ),
          if (recordedAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'Updated ${recordedAt!.day}/${recordedAt!.month}/${recordedAt!.year}',
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
          ],
        ],
      ),
    ),
    );
  }
}
