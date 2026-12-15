import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../assessments/data/exams_repository.dart';
import '../../../assessments/presentation/take_exam_page.dart';
import '../../../messaging/data/messaging_providers.dart';
import '../../../progress/data/progress_repository.dart';
import '../../../resources/data/offline_downloads.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/domain/resource_models.dart';
import '../../learning/data/module_completion_repository.dart';
import '../../learning/presentation/mentee_course_pages.dart';
import '../../mentorship/data/mentee_mentor_assignments_provider.dart';
import 'resource_assignment_tile.dart';

String _fmtDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

MenteeModuleProgress? _resolveResumeModule(
  int? thematicAreaId,
  List<MenteeModuleProgress> allModules,
  List<ResourceAssignmentRecord> resources,
) {
  final courseModules = [
    for (final m in allModules)
      if (thematicAreaId == null
          ? m.thematicAreaId == null
          : m.thematicAreaId == thematicAreaId)
        m,
  ];
  if (courseModules.isEmpty) return null;

  final moduleHasResources = <int>{
    for (final r in resources)
      if (r.resource?.moduleId != null) r.resource!.moduleId!,
  };

  // 1. Most recently accessed incomplete module
  final accessed = courseModules
      .where((m) => !m.isCompleted && m.lastAccessedAt != null)
      .toList()
    ..sort((a, b) => b.lastAccessedAt!.compareTo(a.lastAccessedAt!));
  if (accessed.isNotEmpty) return accessed.first;

  // 2. First incomplete module with assigned resources
  for (final m in courseModules) {
    if (!m.isCompleted && moduleHasResources.contains(m.moduleId)) return m;
  }

  // 3. First incomplete module, or first module overall
  for (final m in courseModules) {
    if (!m.isCompleted) return m;
  }
  return courseModules.first;
}

/// Mentee Courses & Resources entry point.
///
/// Always lists the Thematic Areas (courses) the mentee is enrolled in,
/// showing cycle start/end dates, progress, and a "Continue" button that opens
/// the course's Participant Manual and Modules tabs.
class ResourcesPage extends ConsumerStatefulWidget {
  const ResourcesPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ResourcesPage> createState() => _ResourcesPageState();
}

class _ResourcesPageState extends ConsumerState<ResourcesPage> {
  bool _checkingPreExam = false;
  int? _checkingAreaKey;
  final Set<int> _preExamClearedAreas = {};

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider).value;
    final enrolledAsync = userId != null
        ? ref.watch(menteeEnrolledCoursesProvider(userId))
        : null;
    final assignsAsync = ref.watch(menteeMentorAssignmentsProvider);
    final modulesAsync = ref.watch(myAssignedModulesProgressProvider);
    final resourcesAsync = ref.watch(myResourcesProvider);
    final thematicNamesAsync = ref.watch(thematicAreaNamesProvider);
    final thematicNames = thematicNamesAsync.value ?? const <int, String>{};
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;

    final enrolled = enrolledAsync?.value ?? const <EnrolledCourse>[];
    final modules =
        modulesAsync.value ?? const <MenteeModuleProgress>[];
    final resources =
        resourcesAsync.value ?? const <ResourceAssignmentRecord>[];

    final coursesById = <int?, EnrolledCourse>{
      for (final c in enrolled) c.id: c,
    };
    final moduleCount = <int?, int>{};
    final completedModuleCount = <int?, int>{};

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

    for (final m in modules) {
      final taId = m.thematicAreaId;
      if (!coursesById.containsKey(taId)) {
        coursesById[taId] = EnrolledCourse(
          id: taId ?? 0,
          name: taId == null
              ? 'Other Modules'
              : ((m.thematicAreaName?.isNotEmpty == true)
                  ? m.thematicAreaName!
                  : (thematicNames[taId] ?? 'Course #$taId')),
        );
      }
      moduleCount[taId] = (moduleCount[taId] ?? 0) + 1;
      final totalRes = totalByModule[m.moduleId] ?? 0;
      final completedRes = completedByModule[m.moduleId] ?? 0;
      final allResourcesDone = totalRes > 0 && completedRes == totalRes;
      if (m.isCompleted || allResourcesDone) {
        completedModuleCount[taId] = (completedModuleCount[taId] ?? 0) + 1;
      }
    }

    for (final rec in resources) {
      final r = rec.resource;
      if (r == null) continue;
      final taId = r.thematicAreaId;
      if (!coursesById.containsKey(taId)) {
        coursesById[taId] = EnrolledCourse(
          id: taId ?? 0,
          name: taId == null
              ? 'Other Modules'
              : (r.thematicAreaName.isNotEmpty
                  ? r.thematicAreaName
                  : (thematicNames[taId] ?? 'Course #$taId')),
        );
      }
    }

    final isLoading = ((enrolledAsync?.isLoading ?? true) ||
            modulesAsync.isLoading ||
            resourcesAsync.isLoading ||
            thematicNamesAsync.isLoading) &&
        coursesById.isEmpty;

    Future<void> refresh() async {
      if (userId != null) ref.invalidate(menteeEnrolledCoursesProvider(userId));
      ref.invalidate(myAssignedModulesProgressProvider);
      ref.invalidate(myResourcesProvider);
    }

    final offlineDownloads = ref.watch(offlineDownloadsProvider);
    final offlineRecords = [
      for (final e in offlineDownloads.entries)
        if (e.value.status == DownloadStatus.downloaded)
          ResourceAssignmentRecord(
            id: e.key,
            resourceId: e.key,
            status: AssignmentStatus.active,
            resource: e.value.resource ??
                Resource(
                  id: e.key,
                  title: 'Downloaded Resource #${e.key}',
                  kind: ResourceKind.pdf,
                  category: ResourceCategory.training,
                  rawCategory: 'POWERPOINT_PRESENTATION',
                  isRequired: false,
                ),
          ),
    ];
    final isOfflineEmpty = coursesById.isEmpty &&
        (resourcesAsync.hasError || modulesAsync.hasError);

    final content = isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  const OfflineAccessBanner(),
                  if (coursesById.isEmpty && offlineRecords.isNotEmpty) ...[
                    const Text(
                      'Downloaded for Offline Reading',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    for (final rec in offlineRecords) ...[
                      ResourceAssignmentTile(record: rec),
                      const SizedBox(height: 10),
                    ],
                  ] else if (coursesById.isEmpty) ...[
                    const SizedBox(height: 32),
                    AppCard(
                      child: Column(
                        children: [
                          Icon(
                            isOfflineEmpty
                                ? Icons.cloud_off_outlined
                                : Icons.school_outlined,
                            size: 44,
                            color: muted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isOfflineEmpty
                                ? 'You are offline'
                                : 'No courses enrolled yet',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isOfflineEmpty
                                ? 'No downloaded resources found on this device. Connect to the internet to sync your courses and download materials.'
                                : 'Once you are assigned to a mentorship thematic area, your courses will appear here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const Text(
                      'Enrolled Courses',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    for (final entry in coursesById.entries) ...[
                      () {
                        final resumeMod = _resolveResumeModule(
                            entry.key, modules, resources);
                        Future<bool> ensurePreExamDone() async {
                          final areaId = entry.key;
                          if (areaId == null ||
                              areaId <= 0 ||
                              _preExamClearedAreas.contains(areaId)) {
                            return true;
                          }
                          if (_checkingPreExam) return false;

                          setState(() {
                            _checkingPreExam = true;
                            _checkingAreaKey = areaId;
                          });

                          try {
                            final assigns = assignsAsync.value ??
                                await ref
                                    .read(
                                        menteeMentorAssignmentsProvider.future)
                                    .timeout(const Duration(seconds: 8));
                            final candidateCycles = <int>{
                              for (final a in assigns)
                                if (a.thematicAreaId == areaId &&
                                    (a.cycleId ?? 0) > 0)
                                  a.cycleId!,
                            }.toList();
                            if (candidateCycles.isEmpty) {
                              _preExamClearedAreas.add(areaId);
                              return true;
                            }

                            final repo = ref.read(examsRepositoryProvider);
                            final papers = await Future.wait([
                              for (final cid in candidateCycles)
                                repo.fetchQuestions(
                                  stage: 'PRE_TEST',
                                  cycleId: cid,
                                  thematicAreaId: areaId,
                                ),
                            ]).timeout(const Duration(seconds: 10));

                            ExamPaper? paper;
                            var matchedCycleId = 0;
                            for (var i = 0; i < papers.length; i++) {
                              if (papers[i] != null) {
                                paper = papers[i];
                                matchedCycleId = candidateCycles[i];
                                break;
                              }
                            }
                            if (paper == null) {
                              _preExamClearedAreas.add(areaId);
                              return true;
                            }

                            final results = await repo
                                .fetchMyResults(paper.id)
                                .timeout(const Duration(seconds: 10));
                            final hasPre =
                                results.any((r) => r.stage == 'PRE_TEST');
                            if (hasPre) {
                              _preExamClearedAreas.add(areaId);
                              return true;
                            }
                            if (!context.mounted) return false;

                            if (mounted) {
                              setState(() {
                                _checkingPreExam = false;
                                _checkingAreaKey = null;
                              });
                            }

                            final completed =
                                await Navigator.of(context).push<bool>(
                              MaterialPageRoute(
                                builder: (_) => TakeExamPage(
                                  stage: 'PRE_TEST',
                                  cycleId: matchedCycleId,
                                  thematicAreaId: areaId,
                                  courseName: entry.value.name,
                                  initialPaper: paper,
                                ),
                              ),
                            );
                            if (completed == true) {
                              _preExamClearedAreas.add(areaId);
                              ref.invalidate(myResourcesProvider);
                              ref.invalidate(myAssignedModulesProgressProvider);
                              ref.invalidate(participantManualsProvider(areaId));
                            }
                            return completed == true;
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Could not check Pre-Exam status. Please try again.'),
                                ),
                              );
                            }
                            return false;
                          } finally {
                            if (mounted) {
                              setState(() {
                                _checkingPreExam = false;
                                _checkingAreaKey = null;
                              });
                            }
                          }
                        }

                        Future<void> openCourse() async {
                          if (!await ensurePreExamDone() || !context.mounted) {
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ThematicCoursePage(
                                thematicAreaId: entry.key,
                                thematicAreaName: entry.value.name,
                              ),
                            ),
                          );
                        }

                        Future<void> continueCourse() async {
                          if (!await ensurePreExamDone() || !context.mounted) {
                            return;
                          }
                          if (resumeMod == null) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ThematicCoursePage(
                                  thematicAreaId: entry.key,
                                  thematicAreaName: entry.value.name,
                                ),
                              ),
                            );
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => MenteeModuleDetailPage(
                                moduleId: resumeMod.moduleId,
                                moduleTitle: resumeMod.moduleTitle ??
                                    'Module ${resumeMod.moduleId}',
                                thematicAreaId:
                                    resumeMod.thematicAreaId ?? entry.key,
                                thematicAreaName: resumeMod.thematicAreaName ??
                                    entry.value.name,
                              ),
                            ),
                          );
                        }

                        return _EnrolledCourseCard(
                          course: entry.value,
                          totalModules: moduleCount[entry.key] ?? 0,
                          completedModules:
                              completedModuleCount[entry.key] ?? 0,
                          resumeModuleTitle: resumeMod?.moduleTitle,
                          isDark: isDark,
                          muted: muted,
                          isChecking: _checkingPreExam &&
                              _checkingAreaKey == entry.key,
                          onOpenCourse: openCourse,
                          onContinue: continueCourse,
                        );
                      }(),
                      const SizedBox(height: 12),
                    ],
                  ],
                ],
              ),
            );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Courses & Resources')),
      body: content,
    );
  }
}

class _EnrolledCourseCard extends StatelessWidget {
  const _EnrolledCourseCard({
    required this.course,
    required this.totalModules,
    required this.completedModules,
    required this.isDark,
    required this.muted,
    required this.onOpenCourse,
    required this.onContinue,
    this.isChecking = false,
    this.resumeModuleTitle,
  });

  final EnrolledCourse course;
  final int totalModules;
  final int completedModules;
  final bool isDark;
  final Color muted;
  final VoidCallback onOpenCourse;
  final VoidCallback onContinue;
  final bool isChecking;
  final String? resumeModuleTitle;

  @override
  Widget build(BuildContext context) {
    final pct = totalModules > 0 ? completedModules / totalModules : 0.0;
    final hasDates = course.startDate != null || course.endDate != null;
    final dateText = hasDates
        ? [
            if (course.startDate != null)
              'Start: ${_fmtDate(course.startDate!)}',
            if (course.endDate != null) 'End: ${_fmtDate(course.endDate!)}',
          ].join('  •  ')
        : null;

    return GestureDetector(
      onTap: onOpenCourse,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.school_outlined,
                      color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      if (course.cycleName?.isNotEmpty == true) ...[
                        const SizedBox(height: 2),
                        Text(
                          course.cycleName!,
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (dateText != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.calendar_today_outlined, size: 14, color: muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      dateText,
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (course.id > 0)
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct.clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: isDark
                            ? AppColors.darkBorder
                            : AppColors.border.withValues(alpha: 0.6),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    totalModules > 0
                        ? '$completedModules/$totalModules modules (${(pct * 100).round()}%)'
                        : '0 modules',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                ],
              )
            else
              Text(
                '$totalModules ${totalModules == 1 ? 'module' : 'modules'}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isChecking ? null : onContinue,
                icon: isChecking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(
                  isChecking
                      ? 'Opening...'
                      : (resumeModuleTitle?.isNotEmpty == true
                          ? 'Continue: $resumeModuleTitle'
                          : 'Continue'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
