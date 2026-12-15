import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../ai_assistant/presentation/ai_assistant_page.dart';
import '../../../assessments/assessments_page.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/domain/resource_models.dart';
import '../../mentorship/data/mentee_mentor_assignments_provider.dart';
import '../../resources/presentation/resource_assignment_tile.dart';
import '../data/module_completion_repository.dart';

/// Displays a Thematic Area (course) with top tabs:
/// 1. Participant Manual
/// 2. Modules (clean list of modules in this thematic area)
class ThematicCoursePage extends StatelessWidget {
  const ThematicCoursePage({
    super.key,
    required this.thematicAreaId,
    required this.thematicAreaName,
    this.showProgress = false,
  });

  final int? thematicAreaId;
  final String thematicAreaName;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(thematicAreaName)),
      body: ThematicCourseBody(
        thematicAreaId: thematicAreaId,
        thematicAreaName: thematicAreaName,
        showProgress: showProgress,
      ),
    );
  }
}

/// Reusable tabbed body for a Thematic Area / Course:
/// - Tab 1: Participant Manual
/// - Tab 2: Modules
class ThematicCourseBody extends ConsumerWidget {
  const ThematicCourseBody({
    super.key,
    required this.thematicAreaId,
    required this.thematicAreaName,
    this.showOfflineBanner = false,
    this.showProgress = false,
  });

  final int? thematicAreaId;
  final String thematicAreaName;
  final bool showOfflineBanner;
  final bool showProgress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modulesAsync = ref.watch(myAssignedModulesProgressProvider);
    final myResourcesAsync = ref.watch(myResourcesProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;

    final allModules =
        modulesAsync.value ?? const <MenteeModuleProgress>[];
    final modules = [
      for (final m in allModules)
        if (thematicAreaId == null
            ? m.thematicAreaId == null
            : m.thematicAreaId == thematicAreaId)
          m,
    ];

    final resources =
        myResourcesAsync.value ?? const <ResourceAssignmentRecord>[];
    final catalogManualsAsync = thematicAreaId != null
        ? ref.watch(participantManualsProvider(thematicAreaId!))
        : null;
    final catalogManuals = catalogManualsAsync?.value ?? const <Resource>[];
    final manualsByResourceId = <int, ResourceAssignmentRecord>{};
    for (final rec in resources) {
      if (rec.resource?.category == ResourceCategory.participantManual &&
          (thematicAreaId == null
              ? rec.resource?.thematicAreaId == null
              : rec.resource?.thematicAreaId == thematicAreaId)) {
        manualsByResourceId[rec.resourceId] = rec;
      }
    }
    for (final r in catalogManuals) {
      manualsByResourceId.putIfAbsent(
        r.id,
        () => ResourceAssignmentRecord(
          id: r.id,
          resourceId: r.id,
          status: AssignmentStatus.active,
          resource: r,
        ),
      );
    }
    final manuals = manualsByResourceId.values.toList();

    final showModuleProgress = showProgress && thematicAreaId != null;
    final totalByModule = <int, int>{};
    final completedByModule = <int, int>{};
    if (showModuleProgress) {
      for (final rec in resources) {
        final modId = rec.resource?.moduleId;
        if (modId == null) continue;
        totalByModule[modId] = (totalByModule[modId] ?? 0) + 1;
        if (rec.isCompleted) {
          completedByModule[modId] = (completedByModule[modId] ?? 0) + 1;
        }
      }
    }

    Future<void> refresh() async {
      ref.invalidate(myAssignedModulesProgressProvider);
      ref.invalidate(myResourcesProvider);
      if (thematicAreaId != null) {
        ref.invalidate(participantManualsProvider(thematicAreaId!));
      }
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(
                bottom: BorderSide(
                  color:
                      isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB),
                ),
              ),
            ),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: AppColors.primary,
              indicatorWeight: 3,
              labelColor: AppColors.primary,
              unselectedLabelColor: muted,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              tabs: [
                Tab(
                  icon: const Icon(Icons.menu_book_rounded, size: 19),
                  text: 'Participant Manual (${manuals.length})',
                ),
                Tab(
                  icon: const Icon(Icons.school_rounded, size: 19),
                  text: 'Modules (${modules.length})',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                // Tab 1: Participant Manual
                RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (showOfflineBanner) const OfflineAccessBanner(),
                      if ((myResourcesAsync.isLoading ||
                              (catalogManualsAsync?.isLoading ?? false)) &&
                          manuals.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (manuals.isEmpty)
                        AppCard(
                          child: Row(
                            children: [
                              Icon(Icons.menu_book_outlined, color: muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'No Participant Manual assigned for $thematicAreaName yet.',
                                  style: TextStyle(fontSize: 13, color: muted),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final rec in manuals) ...[
                          ResourceAssignmentTile(record: rec),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),

                // Tab 2: Modules (clean list without progress clutter)
                RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (modulesAsync.isLoading && modules.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (modules.isEmpty)
                        AppCard(
                          child: Row(
                            children: [
                              Icon(Icons.menu_book_outlined, color: muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'No modules assigned in $thematicAreaName yet.',
                                  style: TextStyle(color: muted),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final m in modules) ...[
                          () {
                            final totalRes = totalByModule[m.moduleId] ?? 0;
                            final completedRes =
                                completedByModule[m.moduleId] ?? 0;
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

                            return GestureDetector(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => MenteeModuleDetailPage(
                                    moduleId: m.moduleId,
                                    moduleTitle:
                                        m.moduleTitle ?? 'Module ${m.moduleId}',
                                    thematicAreaId:
                                        m.thematicAreaId ?? thematicAreaId,
                                    thematicAreaName: m.thematicAreaName ??
                                        thematicAreaName,
                                  ),
                                ),
                              ),
                              child: AppCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: (showProgress && m.isCompleted
                                                    ? const Color(0xFF16A34A)
                                                    : AppColors.primary)
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Icon(
                                            showModuleProgress && m.isCompleted
                                                ? Icons.check_circle
                                                : Icons.menu_book_outlined,
                                            color: showModuleProgress &&
                                                    m.isCompleted
                                                ? const Color(0xFF16A34A)
                                                : AppColors.primary,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                m.moduleTitle ??
                                                    'Module ${m.moduleId}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              if (!showModuleProgress &&
                                                  m.moduleDescription
                                                          ?.isNotEmpty ==
                                                      true) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  m.moduleDescription!,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: muted,
                                                  ),
                                                ),
                                              ],
                                              if (showModuleProgress) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  totalRes > 0
                                                      ? '$completedRes of $totalRes resources completed'
                                                      : 'No resources assigned yet',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: muted,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (showModuleProgress &&
                                            totalRes > 0) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(
                                                  alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(8),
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
                                        const SizedBox(width: 4),
                                        Icon(Icons.chevron_right, color: muted),
                                      ],
                                    ),
                                    if (showModuleProgress && totalRes > 0) ...[
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              child: LinearProgressIndicator(
                                                value: (displayPct / 100)
                                                    .clamp(0.0, 1.0),
                                                minHeight: 6,
                                                backgroundColor: isDark
                                                    ? AppColors.darkBorder
                                                    : AppColors.border
                                                        .withValues(alpha: 0.6),
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                        Color>(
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
                              ),
                            );
                          }(),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Module detail page with top tabs:
/// 1. Module Resources (assigned inside this module)
/// 2. Practical Assessments
class MenteeModuleDetailPage extends ConsumerWidget {
  const MenteeModuleDetailPage({
    super.key,
    required this.moduleId,
    required this.moduleTitle,
    this.thematicAreaId,
    this.thematicAreaName,
  });

  final int moduleId;
  final String moduleTitle;
  final int? thematicAreaId;
  final String? thematicAreaName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modulesAsync = ref.watch(myAssignedModulesProgressProvider);
    final myResourcesAsync = ref.watch(myResourcesProvider);
    final totalModuleCountAsync =
        ref.watch(moduleTotalResourcesCountProvider(moduleId));
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    MenteeModuleProgress? modProgress;
    for (final m in modulesAsync.value ?? const <MenteeModuleProgress>[]) {
      if (m.moduleId == moduleId) {
        modProgress = m;
        break;
      }
    }

    final moduleResources = [
      for (final rec
          in myResourcesAsync.value ?? const <ResourceAssignmentRecord>[])
        if (rec.resource?.moduleId == moduleId) rec,
    ];
    final totalModuleResources = totalModuleCountAsync.value;
    final canConfirmModule = totalModuleResources != null &&
        totalModuleResources > 0 &&
        moduleResources.isNotEmpty &&
        moduleResources.length >= totalModuleResources &&
        moduleResources.every((r) => r.isCompleted) &&
        !(modProgress?.isCompleted ?? false);
    final resourceCycleId = moduleResources
        .map((r) => r.cycleId)
        .whereType<int>()
        .where((id) => id > 0)
        .firstOrNull;

    Future<void> refresh() async {
      ref.invalidate(myResourcesProvider);
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(moduleTitle),
          actions: [
            IconButton(
              tooltip: 'Ask AI about this module',
              icon: const Icon(Icons.psychology_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AiAssistantPage(
                    initialTitle: moduleTitle,
                    initialPrompt:
                        'Help me understand the learning module "$moduleTitle".',
                    thematicAreaId: thematicAreaId,
                  ),
                ),
              ),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AppColors.primary,
            indicatorWeight: 3,
            labelColor: AppColors.primary,
            unselectedLabelColor: muted,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            tabs: [
              Tab(
                icon: const Icon(Icons.folder_open_rounded, size: 19),
                text: 'Module Resources (${moduleResources.length})',
              ),
              const Tab(
                icon: Icon(Icons.fact_check_rounded, size: 19),
                text: 'Practical Assessments',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Tab 1: Module Resources
            RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (myResourcesAsync.isLoading && moduleResources.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (moduleResources.isEmpty)
                    AppCard(
                      child: Row(
                        children: [
                          Icon(Icons.folder_open_outlined, color: muted),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'No resources assigned to this module yet. Ask your mentor to assign resources.',
                              style: TextStyle(fontSize: 13, color: muted),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    for (final rec in moduleResources) ...[
                      ResourceAssignmentTile(record: rec),
                      const SizedBox(height: 10),
                    ],
                    if (canConfirmModule) ...[
                      const SizedBox(height: 6),
                      _ConfirmModuleCompletionButton(
                        moduleId: moduleId,
                        thematicAreaId: thematicAreaId,
                        initialCycleId: modProgress?.cycleId ?? resourceCycleId,
                      ),
                    ],
                  ],
                ],
              ),
            ),

            // Tab 2: Practical Assessments (practical-only view of AssessmentsPage)
            AssessmentsPage(
              thematicAreaId: thematicAreaId,
              embedded: true,
              practicalOnly: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmModuleCompletionButton extends ConsumerStatefulWidget {
  const _ConfirmModuleCompletionButton({
    required this.moduleId,
    required this.thematicAreaId,
    this.initialCycleId,
  });

  final int moduleId;
  final int? thematicAreaId;
  final int? initialCycleId;

  @override
  ConsumerState<_ConfirmModuleCompletionButton> createState() =>
      _ConfirmModuleCompletionButtonState();
}

class _ConfirmModuleCompletionButtonState
    extends ConsumerState<_ConfirmModuleCompletionButton> {
  bool _submitting = false;

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      var cycleId =
          (widget.initialCycleId ?? 0) > 0 ? widget.initialCycleId : null;
      if (cycleId == null) {
        final assigns =
            await ref.read(menteeMentorAssignmentsProvider.future);
        for (final a in assigns) {
          if (widget.thematicAreaId != null &&
              a.thematicAreaId == widget.thematicAreaId &&
              (a.cycleId ?? 0) > 0) {
            cycleId = a.cycleId;
            break;
          }
        }
        cycleId ??= assigns
            .where((a) => (a.cycleId ?? 0) > 0)
            .firstOrNull
            ?.cycleId;
      }
      await ref.read(moduleCompletionRepositoryProvider).confirmModuleCompletion(
            widget.moduleId,
            cycleId: cycleId,
          );
      ref.invalidate(myAssignedModulesProgressProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Module marked as completed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        final msg = e is ApiException ? e.error.message : '$e';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not confirm completion: $msg')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: _submitting ? null : _submit,
        icon: _submitting
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.check_circle_outline, size: 18),
        label: Text(
          _submitting ? 'Confirming...' : 'Confirm Module Completion',
        ),
      ),
    );
  }
}
