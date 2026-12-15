import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_response.dart';
import '../../core/theme/colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../auth/domain/user_role.dart';
import '../auth/presentation/current_role_provider.dart';
import '../mentee/learning/data/module_completion_repository.dart';
import '../mentee/mentorship/data/mentee_mentor_assignments_provider.dart';
import '../mentor/mentees/data/assigned_mentees_provider.dart';
import '../mentor/mentees/data/module_access_repository.dart';
import '../mentor/sessions/domain/session_model.dart';
import '../mentor/sessions/presentation/mentor_sessions_page.dart';
import '../mentor/sessions/presentation/schedule_session_sheet.dart';
import '../messaging/data/messaging_providers.dart';
import '../progress/data/progress_repository.dart';
import '../resources/data/resources_providers.dart';
import '../resources/domain/resource_models.dart';
import 'assessments_repository.dart';
import 'data/exams_repository.dart';
import 'presentation/assessment_detail_page.dart';
import 'presentation/conduct_assessment_page.dart';
import 'presentation/take_exam_page.dart';

String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

bool _isPracticalSession(SessionModel s) {
  final text = '${s.sessionGoals ?? ''} ${s.sessionType}'.toLowerCase();
  return text.contains('practical') || text.contains('assessment');
}

Map<String, List<Map<String, dynamic>>> _groupChecklistsByModule({
  required List<Map<String, dynamic>> checklists,
  required List<ModuleItem> areaModules,
  required List<Resource> areaResources,
  required String fallbackAreaName,
}) {
  final moduleById = <int, String>{
    for (final m in areaModules) m.id: m.title,
  };
  final moduleByResourceId = <int, String>{
    for (final r in areaResources)
      if (r.moduleId != null && moduleById.containsKey(r.moduleId))
        r.id: moduleById[r.moduleId!]!,
  };
  final modulesMap = <String, List<Map<String, dynamic>>>{};
  for (final c in checklists) {
    final mod = c['module'] is Map ? c['module'] as Map : null;
    final refFile =
        c['reference_file'] is Map ? c['reference_file'] as Map : null;
    final modId = ((c['module_id'] ??
            c['moduleId'] ??
            mod?['id'] ??
            refFile?['module_id'] ??
            refFile?['moduleId']) as num?)
        ?.toInt();
    final refFileId =
        ((c['reference_file_id'] ?? refFile?['id']) as num?)?.toInt();
    var modTitle = (c['module_title'] ??
            c['moduleTitle'] ??
            mod?['title'] ??
            mod?['name'] ??
            (modId != null ? moduleById[modId] : null) ??
            (refFileId != null ? moduleByResourceId[refFileId] : null) ??
            '')
        .toString()
        .trim();
    if (modTitle.isEmpty && areaModules.isNotEmpty) {
      final haystack =
          '${c['procedure'] ?? ''} ${c['title'] ?? ''} ${c['description'] ?? ''}'
              .toLowerCase();
      for (final m in areaModules) {
        if (haystack.contains(m.title.toLowerCase())) {
          modTitle = m.title;
          break;
        }
      }
    }
    if (modTitle.isEmpty && areaResources.isNotEmpty) {
      final proc =
          (c['procedure'] ?? c['topic'] ?? '').toString().trim().toLowerCase();
      if (proc.isNotEmpty) {
        for (final r in areaResources) {
          if (r.moduleId != null &&
              moduleById.containsKey(r.moduleId) &&
              (r.title.toLowerCase().contains(proc) ||
                  proc.contains(r.title.toLowerCase()))) {
            modTitle = moduleById[r.moduleId!]!;
            break;
          }
        }
      }
    }
    final key = modTitle.isNotEmpty
        ? modTitle
        : (areaModules.isNotEmpty ? 'Other Checklists' : fallbackAreaName);
    modulesMap.putIfAbsent(key, () => []).add(c);
  }
  return modulesMap;
}

class AssessmentsPage extends ConsumerStatefulWidget {
  const AssessmentsPage({
    super.key,
    this.menteeId,
    this.menteeName,
    this.facilityId,
    this.cycleId,
    this.thematicAreaId,
    this.embedded = false,
    this.practicalOnly = false,
    this.showEmbeddedFab = false,
  });

  final int? menteeId;
  final String? menteeName;
  final int? facilityId;
  final int? cycleId;
  final int? thematicAreaId;
  final bool embedded;
  final bool practicalOnly;
  final bool showEmbeddedFab;

  @override
  ConsumerState<AssessmentsPage> createState() => _AssessmentsPageState();
}

class _AssessmentsPageState extends ConsumerState<AssessmentsPage> {
  int _selectedTopTab = 0; // 0 = Theoretical, 1 = Practical
  int? _selectedAreaId;

  @override
  void initState() {
    super.initState();
    _selectedAreaId = widget.thematicAreaId;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMentor = widget.menteeId != null ||
        ref.watch(currentRoleProvider) == UserRole.mentor;
    final myIdAsync = ref.watch(currentUserIdProvider);
    final targetId =
        widget.menteeId ?? (myIdAsync.isLoading ? null : myIdAsync.value);

    final areaNames =
        ref.watch(thematicAreaNamesProvider).value ?? const <int, String>{};
    final exams = isMentor
        ? (ref.watch(examsListProvider).value ?? const <ExamSummary>[])
        : const <ExamSummary>[];
    final snapshots = targetId == null || widget.practicalOnly
        ? const <KnowledgeSnapshot>[]
        : (ref.watch(menteeKnowledgeSnapshotsProvider(targetId)).value ??
            const <KnowledgeSnapshot>[]);
    final enrolledCourses =
        (!isMentor && targetId != null && !widget.practicalOnly)
            ? (ref.watch(menteeEnrolledCoursesProvider(targetId)).value ??
                const <EnrolledCourse>[])
            : const <EnrolledCourse>[];
    final menteeAssigns = (!isMentor && !widget.practicalOnly)
        ? (ref.watch(menteeMentorAssignmentsProvider).value ??
            const <MenteeMentorAssignment>[])
        : const <MenteeMentorAssignment>[];
    final mentorAssigns = (isMentor && !widget.practicalOnly)
        ? (ref.watch(assignedMenteesProvider).value ??
            const <AssignedMentee>[])
        : const <AssignedMentee>[];
    final sessions = (isMentor
            ? ref.watch(mentorSessionsProvider).value
            : ref.watch(menteeSessionsProvider).value) ??
        const <SessionModel>[];

    final rawAssessments = targetId == null
        ? const <Assessment>[]
        : (ref.watch(assessmentsProvider(targetId)).value ??
            const <Assessment>[]);

    final areaTitles = <int, String>{};
    void addArea(int id, String? fallback) {
      if (id <= 0) return;
      final cleanFallback =
          fallback != null && fallback != 'Clinical Competency' ? fallback : null;
      if ((areaTitles[id] ?? '').isEmpty) {
        areaTitles[id] = areaNames[id] ??
            (cleanFallback?.isNotEmpty == true
                ? cleanFallback!
                : 'Thematic Area #$id');
      }
    }

    for (final c in enrolledCourses) {
      addArea(c.id, c.name);
    }
    for (final m in menteeAssigns) {
      if (m.thematicAreaId != null) {
        addArea(m.thematicAreaId!, m.thematicAreaName);
      }
    }
    for (final m in mentorAssigns) {
      if ((widget.menteeId == null || m.id == widget.menteeId) &&
          m.thematicAreaId != null) {
        addArea(m.thematicAreaId!, m.thematicAreaName);
      }
    }
    for (final ex in exams) {
      if (ex.thematicAreaId != null) addArea(ex.thematicAreaId!, null);
    }
    for (final a in rawAssessments) {
      if (a.thematicAreaId != null) addArea(a.thematicAreaId!, a.area);
    }
    for (final s in snapshots) {
      addArea(s.thematicAreaId, null);
    }
    if (widget.thematicAreaId != null) {
      addArea(widget.thematicAreaId!, null);
    }

    final areaIds = areaTitles.keys.toList();
    final activeAreaId = widget.thematicAreaId ??
        (areaIds.contains(_selectedAreaId)
            ? _selectedAreaId
            : (areaIds.isNotEmpty ? areaIds.first : null));
    final activeAreaName = activeAreaId != null
        ? (areaTitles[activeAreaId] ?? 'Thematic Area #$activeAreaId')
        : 'Assessments';

    void refreshAll() {
      if (targetId == null) return;
      ref.invalidate(assessmentsProvider(targetId));
      ref.invalidate(menteeKnowledgeSnapshotsProvider(targetId));
      if (isMentor) ref.invalidate(examsListProvider);
      ref.invalidate(
          isMentor ? mentorSessionsProvider : menteeSessionsProvider);
    }

    var isExamResolving = false;
    ExamSummary? activeExam;
    for (final ex in exams) {
      if ((activeAreaId == null || ex.thematicAreaId == activeAreaId) &&
          (widget.cycleId == null || ex.cycleId == widget.cycleId)) {
        activeExam = ex;
        break;
      }
    }
    if (activeExam == null) {
      for (final ex in exams) {
        if (activeAreaId == null || ex.thematicAreaId == activeAreaId) {
          activeExam = ex;
          break;
        }
      }
    }
    if (!isMentor &&
        !widget.practicalOnly &&
        activeExam == null &&
        activeAreaId != null) {
      final areaCycleIds = <int>{
        if ((widget.cycleId ?? 0) > 0) widget.cycleId!,
        for (final m in menteeAssigns)
          if (m.thematicAreaId == activeAreaId && (m.cycleId ?? 0) > 0)
            m.cycleId!,
      };
      if (areaCycleIds.isNotEmpty) {
        final areaExamAsync = ref.watch(menteeAreaExamProvider((
          areaId: activeAreaId,
          cycleIdsCsv: areaCycleIds.join(','),
        )));
        isExamResolving =
            areaExamAsync.isLoading && areaExamAsync.value == null;
        activeExam = areaExamAsync.value;
      }
    }

    final mentorPostAccess = (isMentor && targetId != null && activeExam != null)
        ? ref
            .watch(postTestAccessProvider(
                (examId: activeExam.id, menteeId: targetId)))
            .value
        : null;
    final preExamBlocked =
        isMentor && mentorPostAccess != null && !mentorPostAccess.preTestSubmitted;
    final activeCycleId = widget.cycleId ?? activeExam?.cycleId;
    final cycleEnded = (isMentor && activeCycleId != null && activeCycleId > 0)
        ? (ref.watch(cycleEndedProvider(activeCycleId)).value ?? false)
        : false;

    final body = targetId == null
        ? const Center(child: CircularProgressIndicator())
        : ref.watch(assessmentsProvider(targetId)).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline,
                        size: 48, color: AppColors.destructive),
                    const SizedBox(height: 12),
                    const Text('Could not load assessments.'),
                    TextButton(
                        onPressed: refreshAll, child: const Text('Try again')),
                  ],
                ),
              ),
              data: (rawList) {
                final areaAssessments = [
                  for (final a in rawList)
                    if (activeAreaId == null ||
                        a.thematicAreaId == null ||
                        a.thematicAreaId == activeAreaId)
                      a,
                ];
                final areaSnapshots = [
                  for (final s in snapshots)
                    if (activeAreaId == null || s.thematicAreaId == activeAreaId)
                      s,
                ];
                final practicalSessions = [
                  for (final s in sessions)
                    if (_isPracticalSession(s) &&
                        (widget.menteeId == null ||
                            s.menteeId == widget.menteeId))
                      s,
                ];

                return Column(
                  children: [
                    if (!widget.practicalOnly || widget.thematicAreaId == null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          children: [
                            if (widget.thematicAreaId == null) ...[
                              _AreaSelectorCard(
                                title: activeAreaName,
                                areaTitles: areaTitles,
                                selectedAreaId: activeAreaId,
                                onChanged: (id) =>
                                    setState(() => _selectedAreaId = id),
                              ),
                              if (!widget.practicalOnly)
                                const SizedBox(height: 10),
                            ],
                            if (!widget.practicalOnly)
                              Row(
                                children: [
                                  Expanded(
                                    child: _ModeTabButton(
                                      label: 'Theoretical',
                                      icon: Icons.menu_book_outlined,
                                      selected: _selectedTopTab == 0,
                                      onTap: () =>
                                          setState(() => _selectedTopTab = 0),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _ModeTabButton(
                                      label: 'Practical',
                                      icon: Icons.assignment_turned_in_outlined,
                                      selected: _selectedTopTab == 1,
                                      onTap: () =>
                                          setState(() => _selectedTopTab = 1),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: (!widget.practicalOnly && _selectedTopTab == 0)
                          ? _TheoreticalView(
                              isMentor: isMentor,
                              menteeId: targetId,
                              cycleId: widget.cycleId ?? activeExam?.cycleId,
                              areaId: activeAreaId,
                              areaName: activeAreaName,
                              exam: activeExam,
                              isExamResolving: isExamResolving,
                              assessments: areaAssessments,
                              snapshots: areaSnapshots,
                              onRefresh: refreshAll,
                            )
                          : _PracticalView(
                              isMentor: isMentor,
                              menteeId: targetId,
                              menteeName: widget.menteeName ?? 'Mentee',
                              facilityId: widget.facilityId,
                              cycleId: activeCycleId,
                              areaId: activeAreaId,
                              areaName: activeAreaName,
                              sessions: practicalSessions,
                              assessments: areaAssessments,
                              preExamBlocked: preExamBlocked,
                              cycleEnded: cycleEnded,
                              onRefresh: refreshAll,
                            ),
                    ),
                  ],
                );
              },
            );

    final showFab = isMentor &&
        !preExamBlocked &&
        !cycleEnded &&
        widget.menteeId != null &&
        (widget.practicalOnly || _selectedTopTab == 1);
    final fab = showFab
        ? FloatingActionButton.extended(
            heroTag: widget.embedded
                ? 'embedded_conduct_assessment_fab'
                : 'conduct_assessment_fab',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_task),
            label: const Text('Conduct Checklist'),
            onPressed: () => _openConductChecklistFlow(
              context,
              areaId: activeAreaId,
              areaName: activeAreaName,
              cycleId: activeCycleId,
              onRefresh: refreshAll,
            ),
          )
        : null;

    if (widget.embedded) {
      if (!widget.showEmbeddedFab || fab == null) return body;
      return Stack(
        children: [
          body,
          Positioned(right: 16, bottom: 16, child: fab),
        ],
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          isMentor && widget.menteeName != null
              ? '${widget.menteeName} • $activeAreaName'
              : activeAreaName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      floatingActionButton: fab,
      body: body,
    );
  }

  Future<void> _openConductChecklistFlow(
    BuildContext context, {
    required int? areaId,
    required String areaName,
    required int? cycleId,
    required VoidCallback onRefresh,
  }) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Practical Assessment',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose whether to schedule this practical assessment or conduct it right now.',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.event_outlined),
              ),
              title: const Text('Schedule for Later',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text(
                  'Pick date & time (marked as Practical Assessment)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(ctx).pop('schedule'),
            ),
            const SizedBox(height: 6),
            ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.fact_check_outlined),
              ),
              title: const Text('Conduct Now',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text(
                  'Choose module & practical checklist to evaluate now'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(ctx).pop('now'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || choice == null) return;

    if (choice == 'schedule') {
      await ScheduleSessionSheet.show(
        context,
        menteeId: widget.menteeId,
        menteeName: widget.menteeName ?? 'Mentee',
        initialTopic: 'Practical Assessment',
      );
      onRefresh();
      return;
    }

    if (choice == 'now') {
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => _ConductNowPickerPage(
            menteeId: widget.menteeId!,
            menteeName: widget.menteeName ?? 'Mentee',
            facilityId: widget.facilityId,
            cycleId: cycleId,
            areaId: areaId,
            areaName: areaName,
          ),
        ),
      );
      onRefresh();
    }
  }
}

class _ConductNowPickerPage extends ConsumerStatefulWidget {
  const _ConductNowPickerPage({
    required this.menteeId,
    required this.menteeName,
    required this.facilityId,
    required this.cycleId,
    required this.areaId,
    required this.areaName,
  });

  final int menteeId;
  final String menteeName;
  final int? facilityId;
  final int? cycleId;
  final int? areaId;
  final String areaName;

  @override
  ConsumerState<_ConductNowPickerPage> createState() =>
      _ConductNowPickerPageState();
}

class _ConductNowPickerPageState extends ConsumerState<_ConductNowPickerPage> {
  String? _selectedModule;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final checklistsAsync =
        ref.watch(publishedChecklistsProvider(widget.areaId));
    final checklists = checklistsAsync.value ?? const <Map<String, dynamic>>[];
    final allModules =
        ref.watch(mentorAvailableModulesProvider).value ?? const <ModuleItem>[];
    final areaModules = [
      for (final m in allModules)
        if (widget.areaId == null || m.thematicAreaId == widget.areaId) m,
    ];
    final areaResources = widget.areaId != null
        ? (ref.watch(mentorCatalogProvider(widget.areaId!)).value ??
            const <Resource>[])
        : const <Resource>[];
    final assessments =
        ref.watch(assessmentsProvider(widget.menteeId)).value ??
            const <Assessment>[];

    final modulesMap = _groupChecklistsByModule(
      checklists: checklists,
      areaModules: areaModules,
      areaResources: areaResources,
      fallbackAreaName: widget.areaName,
    );

    final filteredModules = [
      for (final k in modulesMap.keys)
        if (_query.isEmpty || k.toLowerCase().contains(_query.toLowerCase())) k,
    ];

    final moduleChecklists = _selectedModule != null
        ? (modulesMap[_selectedModule!] ?? const <Map<String, dynamic>>[])
        : const <Map<String, dynamic>>[];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          _selectedModule == null
              ? 'Select Module • ${widget.areaName}'
              : _selectedModule!,
        ),
        leading: _selectedModule != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _selectedModule = null),
              )
            : null,
      ),
      body: checklistsAsync.isLoading && checklists.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : modulesMap.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No practical checklists published for ${widget.areaName} yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted),
                    ),
                  ),
                )
              : _selectedModule == null
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search modules...',
                            prefixIcon: Icon(Icons.search),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) =>
                              setState(() => _query = v.trim()),
                        ),
                        const SizedBox(height: 12),
                        for (final modTitle in filteredModules) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () =>
                                setState(() => _selectedModule = modTitle),
                            child: AppCard(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  const Icon(Icons.layers_outlined,
                                      color: AppColors.primary),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(modTitle,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14.5)),
                                        Text(
                                          '${modulesMap[modTitle]!.length} Practical(s)',
                                          style: TextStyle(
                                              fontSize: 12, color: muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right,
                                      color: AppColors.primary),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (final c in moduleChecklists) ...[
                          () {
                            final cid = (c['id'] as num?)?.toInt();
                            final title = (c['title'] ??
                                    c['name'] ??
                                    'Practical Checklist')
                                .toString();
                            final proc =
                                (c['procedure'] ?? c['topic'] ?? '').toString();
                            final mod =
                                c['module'] is Map ? c['module'] as Map : null;
                            final modId = ((c['module_id'] ??
                                    c['moduleId'] ??
                                    mod?['id']) as num?)
                                ?.toInt();
                            Assessment? existing;
                            for (final a in assessments) {
                              if (cid != null &&
                                  (a.checklistId == cid ||
                                      a.feedback.contains('#$cid'))) {
                                existing = a;
                                break;
                              }
                            }
                            final isFinal = existing?.isFinalized == true;
                            return AppCard(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (proc.isNotEmpty)
                                          Text(proc,
                                              style: TextStyle(
                                                  fontSize: 12, color: muted)),
                                        Text(title,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    onPressed: isFinal
                                        ? null
                                        : () async {
                                            await Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ConductAssessmentPage(
                                                  menteeId: widget.menteeId,
                                                  menteeName: widget.menteeName,
                                                  facilityId: widget.facilityId,
                                                  cycleId: widget.cycleId,
                                                  thematicAreaId: widget.areaId,
                                                  initialChecklistId: cid,
                                                  initialModuleId: modId,
                                                  initialModuleTitle:
                                                      _selectedModule,
                                                  existingAssessment: existing,
                                                ),
                                              ),
                                            );
                                          },
                                    child: Text(isFinal
                                        ? 'Finalized'
                                        : (existing != null
                                            ? 'Edit'
                                            : 'Open')),
                                  ),
                                ],
                              ),
                            );
                          }(),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
    );
  }
}

class _AreaSelectorCard extends StatelessWidget {
  const _AreaSelectorCard({
    required this.title,
    required this.areaTitles,
    required this.selectedAreaId,
    required this.onChanged,
  });

  final String title;
  final Map<int, String> areaTitles;
  final int? selectedAreaId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.school_outlined, color: AppColors.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: areaTitles.length <= 1
                ? Text(title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold))
                : DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: selectedAreaId,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                      items: [
                        for (final e in areaTitles.entries)
                          DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value,
                                overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: onChanged,
                    ),
                  ),
          ),
          if (areaTitles.length > 1)
            Text('${areaTitles.length} areas',
                style: TextStyle(fontSize: 11, color: muted)),
        ],
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? AppColors.primary
        : Theme.of(context).cardColor;
    final fg = selected
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : Theme.of(context).dividerColor.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: fg),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13.5, color: fg)),
          ],
        ),
      ),
    );
  }
}

class _TheoreticalView extends ConsumerWidget {
  const _TheoreticalView({
    required this.isMentor,
    required this.menteeId,
    required this.cycleId,
    required this.areaId,
    required this.areaName,
    required this.exam,
    this.isExamResolving = false,
    required this.assessments,
    required this.snapshots,
    required this.onRefresh,
  });

  final bool isMentor;
  final int menteeId;
  final int? cycleId;
  final int? areaId;
  final String areaName;
  final ExamSummary? exam;
  final bool isExamResolving;
  final List<Assessment> assessments;
  final List<KnowledgeSnapshot> snapshots;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final resultsAsync = (exam == null || isMentor)
        ? null
        : ref.watch(myExamResultsProvider(exam!.id));
    final results = resultsAsync?.value ?? const <ExamResult>[];
    final postAccessAsync = (exam != null && isMentor)
        ? ref.watch(
            postTestAccessProvider((examId: exam!.id, menteeId: menteeId)))
        : null;
    final postAccess = postAccessAsync?.value;
    final isLoadingExamStatus = isExamResolving ||
        (resultsAsync != null &&
            resultsAsync.isLoading &&
            resultsAsync.value == null) ||
        (postAccessAsync != null &&
            postAccessAsync.isLoading &&
            postAccessAsync.value == null);
    final threshold =
        ref.watch(passingThresholdProvider(areaId)).value;
    final eligibility = assessments.isNotEmpty
        ? ref
            .watch(assessmentCertificateEligibilityProvider(assessments.first.id))
            .value
        : null;

    final preResults = [for (final r in results) if (r.stage == 'PRE_TEST') r];
    final postResults = [
      for (final r in results) if (r.stage == 'POST_TEST') r
    ];
    final eligPre = eligibility?.preTest;
    final eligPost = eligibility?.postTest;
    final hasEligPre = eligPre != null &&
        (eligPre.score != null || eligPre.examResult?.percentage != null);
    final hasEligPost = eligPost != null &&
        (eligPost.score != null || eligPost.examResult?.percentage != null);

    final preItems = <Widget>[
      if (isLoadingExamStatus) ...[
        const AppCard(
          padding: EdgeInsets.all(14),
          child: LinearProgressIndicator(),
        ),
        const SizedBox(height: 8),
      ] else if (hasEligPre && preResults.isEmpty) ...[
        _ExamResultCard(
          title: 'Pre-Exam (Diagnostic)',
          result: ExamResult(
            examId: exam?.id ?? 0,
            stage: 'PRE_TEST',
            earnedMarks: eligPre.examResult?.earnedMarks ?? eligPre.score ?? 0,
            totalMarks: eligPre.examResult?.totalMarks ?? 100,
            percentage: eligPre.examResult?.percentage ?? eligPre.score ?? 0,
            submittedAt: eligPre.examResult?.evaluatedAt,
          ),
        ),
        const SizedBox(height: 8),
      ] else if (preResults.isNotEmpty) ...[
        for (final r in preResults) ...[
          _ExamResultCard(title: 'Pre-Exam (Diagnostic)', result: r),
          const SizedBox(height: 8),
        ],
      ] else if (isMentor && postAccess?.preTestSubmitted == true) ...[
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.check_circle_outline,
                  color: AppColors.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pre-Exam Completed',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Mentee has submitted the Pre-Exam and unlocked the Participant Manual.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ] else if (exam != null && !isMentor && areaId != null && cycleId != null)
        _MenteeUpcomingExamCard(
          exam: exam!,
          cycleId: cycleId!,
          areaId: areaId!,
          areaName: areaName,
          stage: 'PRE_TEST',
          onCompleted: onRefresh,
        )
      else
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Text('Pre-Exam has not been taken yet.',
              style: TextStyle(fontSize: 12.5, color: muted)),
        ),
    ];

    final postItems = <Widget>[
      if (isMentor) ...[
        if (exam != null)
          _MentorPostTestGrantCard(
            examId: exam!.id,
            menteeId: menteeId,
            onGranted: onRefresh,
          )
        else
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              'No theoretical exam is configured for $areaName yet.',
              style: TextStyle(fontSize: 12.5, color: muted),
            ),
          ),
        const SizedBox(height: 10),
      ],
      if (hasEligPost && postResults.isEmpty) ...[
        _ExamResultCard(
          title: 'Post-Exam',
          result: ExamResult(
            examId: exam?.id ?? 0,
            stage: 'POST_TEST',
            earnedMarks:
                eligPost.examResult?.earnedMarks ?? eligPost.score ?? 0,
            totalMarks: eligPost.examResult?.totalMarks ?? 100,
            percentage: eligPost.examResult?.percentage ?? eligPost.score ?? 0,
            submittedAt: eligPost.examResult?.evaluatedAt,
          ),
          passingThreshold: eligPost.minimumScore ??
              eligibility?.passingRule?.postTestThreshold ??
              threshold,
        ),
        const SizedBox(height: 8),
      ] else if (postResults.isNotEmpty) ...[
        for (final r in postResults) ...[
          _ExamResultCard(
            title: 'Post-Exam',
            result: r,
            passingThreshold: eligPost?.minimumScore ??
                eligibility?.passingRule?.postTestThreshold ??
                threshold,
          ),
          const SizedBox(height: 8),
        ],
      ] else if (isMentor && postAccess?.preTestSubmitted == true) ...[
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.check_circle_outline,
                  color: AppColors.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pre-Exam Completed',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Mentee has submitted the Pre-Exam and unlocked the Participant Manual.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ] else if (exam != null && !isMentor && areaId != null && cycleId != null)
        _MenteeUpcomingExamCard(
          exam: exam!,
          cycleId: cycleId!,
          areaId: areaId!,
          areaName: areaName,
          stage: 'POST_TEST',
          onCompleted: onRefresh,
        )
      else if (!isMentor)
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Text(
              'Post-Exam is not available yet. Complete all modules and wait for your mentor to grant access.',
              style: TextStyle(fontSize: 12.5, color: muted)),
        ),
    ];

    return _UpcomingPastTabs(
      firstLabel: 'Pre-Exam',
      secondLabel: 'Post-Exam',
      upcomingChildren: preItems,
      pastChildren: postItems,
      onRefresh: onRefresh,
    );
  }
}

class _MentorPostTestGrantCard extends ConsumerStatefulWidget {
  const _MentorPostTestGrantCard({
    required this.examId,
    required this.menteeId,
    required this.onGranted,
  });

  final int examId;
  final int menteeId;
  final VoidCallback onGranted;

  @override
  ConsumerState<_MentorPostTestGrantCard> createState() =>
      _MentorPostTestGrantCardState();
}

class _MentorPostTestGrantCardState
    extends ConsumerState<_MentorPostTestGrantCard> {
  PostTestAccessStatus? _status;
  bool _loading = true;
  bool _granting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await ref
        .read(examsRepositoryProvider)
        .getPostTestAccess(widget.examId, widget.menteeId);
    if (mounted) setState(() {_status = s; _loading = false;});
  }

  Future<void> _grant() async {
    setState(() => _granting = true);
    try {
      await ref
          .read(examsRepositoryProvider)
          .grantPostTestAccess(widget.examId, widget.menteeId);
      await _load();
      widget.onGranted();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Post-Exam access granted to mentee.')),
        );
      }
    } catch (e) {
      if (mounted) {
        final msg = e is ApiException ? e.error.message : '$e';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) setState(() => _granting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (_loading) {
      return const AppCard(
          padding: EdgeInsets.all(14),
          child: Center(child: LinearProgressIndicator()));
    }
    final s = _status;
    if (s == null) {
      return AppCard(
        padding: const EdgeInsets.all(12),
        child: Text('Post-Exam status unavailable.',
            style: TextStyle(fontSize: 12.5, color: muted)),
      );
    }
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Post-Exam Access',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 6),
          Text(
            'Pre-Exam: ${s.preTestSubmitted ? "Completed" : "Pending"}  •  '
            'Modules: ${s.completedRequiredModuleCount}/${s.requiredModuleCount}',
            style: TextStyle(fontSize: 12.5, color: muted),
          ),
          const SizedBox(height: 10),
          if (s.accessGranted)
            const Text('Post-Exam access already granted.',
                style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5))
          else ...[
            if (!s.eligibleToGrant) ...[
              Text(
                'Mentee must complete Pre-Exam and all required modules before granting access.',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 8),
            ],
            AppButton(
              label: _granting ? 'Granting...' : 'Grant Post-Exam Access',
              onPressed: (_granting || !s.eligibleToGrant) ? null : _grant,
            ),
          ],
        ],
      ),
    );
  }
}

class _MenteeUpcomingExamCard extends StatelessWidget {
  const _MenteeUpcomingExamCard({
    required this.exam,
    required this.cycleId,
    required this.areaId,
    required this.areaName,
    required this.stage,
    required this.onCompleted,
  });

  final ExamSummary exam;
  final int cycleId;
  final int areaId;
  final String areaName;
  final String stage;
  final VoidCallback onCompleted;

  @override
  Widget build(BuildContext context) {
    final label = stage == 'PRE_TEST' ? 'Pre-Exam' : 'Post-Exam';
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$label Ready',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14)),
                Text(exam.title,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          FilledButton(
            onPressed: () async {
              final ok = await Navigator.of(context, rootNavigator: true).push<bool>(
                MaterialPageRoute(
                  builder: (_) => TakeExamPage(
                    stage: stage,
                    cycleId: cycleId,
                    thematicAreaId: areaId,
                    courseName: areaName,
                  ),
                ),
              );
              if (ok == true) onCompleted();
            },
            child: Text('Start $label'),
          ),
        ],
      ),
    );
  }
}

class _ExamResultCard extends StatelessWidget {
  const _ExamResultCard({
    required this.title,
    required this.result,
    this.passingThreshold,
  });

  final String title;
  final ExamResult result;
  final double? passingThreshold;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final passed = passingThreshold == null
        ? null
        : result.percentage >= passingThreshold!;
    final color = passed == false ? Colors.orange.shade700 : AppColors.primary;

    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14)),
                if (result.submittedAt != null)
                  Text(_date(result.submittedAt!),
                      style: TextStyle(fontSize: 12, color: muted)),
              ],
            ),
          ),
          if (passed != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                passed ? 'Passed' : 'Failed',
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.bold, color: color),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Text(
            '${result.earnedMarks.round()}/${result.totalMarks.round()} (${result.percentage.round()}%)',
            style: TextStyle(
                fontWeight: FontWeight.bold, fontSize: 14, color: color),
          ),
        ],
      ),
    );
  }
}

class _PracticalView extends ConsumerStatefulWidget {
  const _PracticalView({
    required this.isMentor,
    required this.menteeId,
    required this.menteeName,
    required this.facilityId,
    required this.cycleId,
    required this.areaId,
    required this.areaName,
    required this.sessions,
    required this.assessments,
    this.preExamBlocked = false,
    this.cycleEnded = false,
    required this.onRefresh,
  });

  final bool isMentor;
  final int menteeId;
  final String menteeName;
  final int? facilityId;
  final int? cycleId;
  final int? areaId;
  final String areaName;
  final List<SessionModel> sessions;
  final List<Assessment> assessments;
  final bool preExamBlocked;
  final bool cycleEnded;
  final VoidCallback onRefresh;

  @override
  ConsumerState<_PracticalView> createState() => _PracticalViewState();
}

class _PracticalViewState extends ConsumerState<_PracticalView> {
  String? _selectedModuleKey;

  Future<void> _pickModuleSheet(
    BuildContext context,
    Map<String, List<Map<String, dynamic>>> modulesMap,
    String? currentKey,
  ) async {
    final keys = modulesMap.keys.toList();
    var query = '';
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = [
            for (final k in keys)
              if (query.isEmpty ||
                  k.toLowerCase().contains(query.toLowerCase()))
                k,
          ];
          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Select Module',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  autofocus: keys.length > 5,
                  decoration: const InputDecoration(
                    hintText: 'Search modules...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setModalState(() => query = v.trim()),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.5,
                  ),
                  child: filtered.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('No matching modules.'),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final k = filtered[i];
                            final count = modulesMap[k]?.length ?? 0;
                            final selected = k == currentKey;
                            return ListTile(
                              title: Text(k),
                              subtitle: Text(
                                '$count ${count == 1 ? 'Practical' : 'Practicals'}',
                              ),
                              trailing: selected
                                  ? const Icon(Icons.check_circle,
                                      color: AppColors.primary)
                                  : null,
                              onTap: () => Navigator.of(ctx).pop(k),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedModuleKey = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final checklistsAsync = widget.areaId != null
        ? ref.watch(publishedChecklistsProvider(widget.areaId))
        : null;
    final checklists =
        checklistsAsync?.value ?? const <Map<String, dynamic>>[];
    final allModules = widget.isMentor
        ? (ref.watch(mentorAvailableModulesProvider).value ??
            const <ModuleItem>[])
        : const <ModuleItem>[];
    final areaModules = [
      for (final m in allModules)
        if (widget.areaId == null || m.thematicAreaId == widget.areaId) m,
    ];
    final areaResources = (widget.isMentor && widget.areaId != null)
        ? (ref.watch(mentorCatalogProvider(widget.areaId!)).value ??
            const <Resource>[])
        : const <Resource>[];
    final now = DateTime.now();
    final upcoming = [
      for (final s in widget.sessions)
        if (!s.isCompleted && !s.isCancelled && s.scheduledStartTime.isAfter(now))
          s
    ];
    final pastSessions = [
      for (final s in widget.sessions)
        if (s.isCompleted ||
            s.isCancelled ||
            !s.scheduledStartTime.isAfter(now))
          s
    ];

    // Group Super Admin OSCE checklists by Module (matching web UI).
    final modulesMap = _groupChecklistsByModule(
      checklists: checklists,
      areaModules: areaModules,
      areaResources: areaResources,
      fallbackAreaName: widget.areaName,
    );

    final activeModuleKey = (_selectedModuleKey != null &&
            modulesMap.containsKey(_selectedModuleKey))
        ? _selectedModuleKey
        : (modulesMap.isNotEmpty ? modulesMap.keys.first : null);
    final moduleChecklists = activeModuleKey != null
        ? (modulesMap[activeModuleKey] ?? const <Map<String, dynamic>>[])
        : const <Map<String, dynamic>>[];

    // Upcoming only shows checklists that have NOT been conducted yet.
    final pendingChecklists = <Map<String, dynamic>>[];
    for (final c in moduleChecklists) {
      final checklistId = (c['id'] as num?)?.toInt();
      final alreadyConducted = checklistId != null &&
          widget.assessments.any((a) =>
              a.checklistId == checklistId ||
              a.feedback.contains('#$checklistId'));
      if (!alreadyConducted) {
        pendingChecklists.add(c);
      }
    }

    final upcomingItems = <Widget>[
      if (widget.isMentor && widget.cycleEnded) ...[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(Icons.lock_outline, color: muted, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'This mentorship cycle has ended. Practical assessments are now read-only.',
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (widget.isMentor && widget.preExamBlocked) ...[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.orange.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(Icons.lock_outline, color: Colors.orange.shade800, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pre-Exam required: ${widget.menteeName} must complete the Pre-Exam for ${widget.areaName} before scheduling or evaluating practical assessments.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.orange.shade900,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (widget.isMentor) ...[
        if (checklistsAsync?.isLoading == true && checklists.isEmpty) ...[
          const AppCard(
            padding: EdgeInsets.all(14),
            child: LinearProgressIndicator(),
          ),
          const SizedBox(height: 10),
        ] else if (activeModuleKey != null) ...[
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _pickModuleSheet(context, modulesMap, activeModuleKey),
            child: AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.search,
                        color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Module (${modulesMap.length})',
                          style: TextStyle(fontSize: 11.5, color: muted),
                        ),
                        Text(
                          activeModuleKey,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Text('Change',
                      style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5)),
                  const Icon(Icons.expand_more,
                      size: 20, color: AppColors.primary),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final c in pendingChecklists) ...[
            () {
              final checklistId = (c['id'] as num?)?.toInt();
              final title =
                  (c['title'] ?? c['name'] ?? 'Practical Checklist').toString();
              final procedure = (c['procedure'] ?? c['topic'] ?? '').toString();
              final version = c['version'];
              final mod = c['module'] is Map ? c['module'] as Map : null;
              final modId = ((c['module_id'] ?? c['moduleId'] ?? mod?['id'])
                      as num?)
                  ?.toInt();
              final subtitleParts = [
                if (version != null) 'v$version',
                if (procedure.isNotEmpty) procedure,
              ];
              return AppCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (subtitleParts.isNotEmpty) ...[
                            Text(
                              subtitleParts.join(' • '),
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                            const SizedBox(height: 2),
                          ],
                          Text(
                            title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      icon: const Icon(Icons.fact_check_outlined, size: 16),
                      label: const Text('Evaluate'),
                      onPressed: (widget.preExamBlocked || widget.cycleEnded)
                          ? null
                          : () => Navigator.of(context, rootNavigator: true)
                                  .push(
                                MaterialPageRoute(
                                  builder: (_) => ConductAssessmentPage(
                                    menteeId: widget.menteeId,
                                    menteeName: widget.menteeName,
                                    facilityId: widget.facilityId,
                                    cycleId: widget.cycleId,
                                    thematicAreaId: widget.areaId,
                                    initialChecklistId: checklistId,
                                    initialModuleId: modId,
                                    initialModuleTitle: activeModuleKey,
                                  ),
                                ),
                              ),
                    ),
                  ],
                ),
              );
            }(),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 6),
        ],
      ],
      if (widget.isMentor) ...[
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Schedule Practical'),
            onPressed: (widget.preExamBlocked || widget.cycleEnded)
                ? null
                : () async {
                    await ScheduleSessionSheet.show(
                      context,
                      menteeId: widget.menteeId,
                      menteeName: widget.menteeName,
                      initialTopic: 'Practical Assessment',
                    );
                    widget.onRefresh();
                  },
          ),
        ),
        const SizedBox(height: 4),
      ],
      if (!widget.isMentor) ...[
        if (upcoming.isEmpty)
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Text('No upcoming practical assessment scheduled.',
                style: TextStyle(fontSize: 12.5, color: muted)),
          )
        else
          for (final s in upcoming) ...[
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.sessionGoals?.isNotEmpty == true
                              ? s.sessionGoals!
                              : 'Practical Assessment',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_date(s.scheduledStartTime.toLocal())} • ${s.mode == 'virtual' ? 'Remote' : 'In-person'}',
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
      ] else if (pendingChecklists.isEmpty &&
          checklistsAsync?.isLoading != true) ...[
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Text(
            modulesMap.isEmpty
                ? 'No practical checklists published for ${widget.areaName} yet.'
                : 'All practical checklists in this module have been evaluated.',
            style: TextStyle(fontSize: 12.5, color: muted),
          ),
        ),
      ],
    ];

    final pastItems = <Widget>[
      if (widget.assessments.isEmpty && pastSessions.isEmpty)
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Text('No past practical assessments recorded yet.',
              style: TextStyle(fontSize: 12.5, color: muted)),
        )
      else
        for (final a in widget.assessments) ...[
          () {
            Map<String, dynamic>? matchedChecklist;
            for (final c in checklists) {
              final cid = (c['id'] as num?)?.toInt();
              if (cid != null &&
                  (a.checklistId == cid || a.feedback.contains('#$cid'))) {
                matchedChecklist = c;
                break;
              }
            }
            var itemTitle = (matchedChecklist?['title'] ??
                    matchedChecklist?['name'] ??
                    matchedChecklist?['procedure'] ??
                    '')
                .toString()
                .trim();
            if (itemTitle.isEmpty) {
              final m = RegExp(r'Checklist:\s*([^\n(]+)').firstMatch(a.feedback);
              if (m != null) {
                itemTitle = (m.group(1) ?? '').trim();
              }
            }
            if (itemTitle.isEmpty) {
              itemTitle = a.area != 'Clinical Competency'
                  ? a.area
                  : widget.areaName;
            }
            final proc =
                (matchedChecklist?['procedure'] ?? '').toString().trim();
            final subtitleParts = [
              _date(a.createdAt),
              if (proc.isNotEmpty && proc != itemTitle) proc,
              a.isFinalized ? 'Finalized' : 'In Review',
            ];
            final canEdit =
                widget.isMentor && !a.isFinalized && !widget.cycleEnded;
            return InkWell(
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(
                  builder: (_) => canEdit
                      ? ConductAssessmentPage(
                          menteeId: widget.menteeId,
                          menteeName: widget.menteeName,
                          facilityId: widget.facilityId,
                          cycleId: widget.cycleId,
                          thematicAreaId: widget.areaId,
                          initialChecklistId:
                              (matchedChecklist?['id'] as num?)?.toInt() ??
                                  a.checklistId,
                          existingAssessment: a,
                        )
                      : AssessmentDetailPage(assessment: a),
                ),
              ),
              borderRadius: BorderRadius.circular(12),
              child: AppCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            itemTitle,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          Text(
                            subtitleParts.join(' • '),
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${a.displayScore.round()}%',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: a.isFinalized
                            ? Colors.green.shade700
                            : AppColors.primary,
                      ),
                    ),
                    const Icon(Icons.chevron_right,
                        size: 18, color: AppColors.primary),
                  ],
                ),
              ),
            );
          }(),
          const SizedBox(height: 8),
        ],
    ];

    return _UpcomingPastTabs(
      upcomingCount: widget.isMentor ? pendingChecklists.length : upcoming.length,
      pastCount: widget.assessments.length,
      upcomingChildren: upcomingItems,
      pastChildren: pastItems,
      onRefresh: widget.onRefresh,
    );
  }
}

class _UpcomingPastTabs extends StatelessWidget {
  const _UpcomingPastTabs({
    this.firstLabel,
    this.secondLabel,
    this.upcomingCount,
    this.pastCount,
    required this.upcomingChildren,
    required this.pastChildren,
    required this.onRefresh,
  });

  final String? firstLabel;
  final String? secondLabel;
  final int? upcomingCount;
  final int? pastCount;
  final List<Widget> upcomingChildren;
  final List<Widget> pastChildren;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final upLabel = firstLabel ??
        (upcomingCount != null ? 'Upcoming ($upcomingCount)' : 'Upcoming');
    final pastLabel =
        secondLabel ?? (pastCount != null ? 'Past ($pastCount)' : 'Past');

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(
                bottom: BorderSide(
                    color: theme.dividerColor.withValues(alpha: 0.3)),
              ),
            ),
            child: TabBar(
              indicatorColor: AppColors.primary,
              indicatorWeight: 3,
              labelColor: AppColors.primary,
              unselectedLabelColor: muted,
              labelStyle:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              tabs: [Tab(text: upLabel), Tab(text: pastLabel)],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                RefreshIndicator(
                  onRefresh: () async => onRefresh(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                    children: upcomingChildren,
                  ),
                ),
                RefreshIndicator(
                  onRefresh: () async => onRefresh(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                    children: pastChildren,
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
