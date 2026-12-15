import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../assessments/assessments_page.dart';
import '../../../assessments/data/assessments_repository.dart';
import '../../../assessments/data/exams_repository.dart';
import '../../../assessments/domain/assessment.dart';
import '../../../progress/data/progress_repository.dart';
import '../../../mentee/resources/presentation/protected_pdf_page.dart';
import '../../../resources/data/placeholder_pdf.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/data/resources_repository.dart';
import '../../../resources/domain/resource_models.dart';
import '../../../resources/presentation/media_player_page.dart';
import '../data/assigned_mentees_provider.dart';
import '../data/module_access_repository.dart';

enum _Grant { none, active, completed, revoked }

enum _TrainingFilter { all, granted, notGranted, completed, required }

_Grant _grantOf(ResourceAssignmentRecord? r) {
  if (r == null) return _Grant.none;
  if (r.isRevoked) return _Grant.revoked;
  if (r.isCompleted) return _Grant.completed;
  return _Grant.active;
}

String _message(Object e, String fallback) =>
    e is ApiException ? e.error.message : fallback;

String _fmtDate(DateTime? d) {
  if (d == null) return '';
  return '${d.day}/${d.month}/${d.year}';
}

class LearningAccessPage extends ConsumerStatefulWidget {
  const LearningAccessPage(
    this.menteeId,
    this.menteeName, {
    super.key,
    this.thematicAreaId,
    this.thematicAreaName = '',
    this.cycleId,
    this.cycleName = '',
    this.facilityId,
    this.assignmentId,
  });

  const LearningAccessPage.named({
    super.key,
    required this.menteeId,
    required this.menteeName,
    this.thematicAreaId,
    this.thematicAreaName = '',
    this.cycleId,
    this.cycleName = '',
    this.facilityId,
    this.assignmentId,
  });

  final int menteeId;
  final String menteeName;
  final int? thematicAreaId;
  final String thematicAreaName;
  final int? cycleId;
  final String cycleName;
  final int? facilityId;

  /// The mentor-mentee assignment (keeps two assignments of one mentee apart).
  final int? assignmentId;

  @override
  ConsumerState<LearningAccessPage> createState() => _LearningAccessPageState();
}

class _LearningAccessPageState extends ConsumerState<LearningAccessPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  int? _selectedTrainingModuleId;

  // Staged access changes for the checklist model
  final Set<int> _stagedGrants = {};
  final Set<int> _stagedRevokes = {};

  bool _busy = false;
  _TrainingFilter _filter = _TrainingFilter.all;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  /// Latest grant record per resource, for this assignment only.
  Map<int, ResourceAssignmentRecord> _latest(
      List<ResourceAssignmentRecord> all) {
    final aid = widget.assignmentId;
    final out = <int, ResourceAssignmentRecord>{};
    for (final a in all) {
      if (aid != null && a.assignmentId != null && a.assignmentId != aid) {
        continue;
      }
      final cur = out[a.resourceId];
      if (cur == null || a.id > cur.id) out[a.resourceId] = a;
    }
    return out;
  }

  int? _resolveThematicAreaId() {
    if (widget.thematicAreaId != null && widget.thematicAreaId! > 0) {
      return widget.thematicAreaId;
    }
    // 1. Look up assignedMenteesProvider for this mentee
    final mentees = ref.watch(assignedMenteesProvider).asData?.value;
    if (mentees != null) {
      for (final m in mentees) {
        if (m.id == widget.menteeId && m.thematicAreaId != null && m.thematicAreaId! > 0) {
          return m.thematicAreaId;
        }
      }
    }
    // 2. Look up existing resource assignments for this mentee
    final menteeResources = ref.watch(menteeResourceHistoryProvider(widget.menteeId)).asData?.value;
    if (menteeResources != null) {
      for (final r in menteeResources) {
        final tid = r.resource?.thematicAreaId;
        if (tid != null && tid > 0) return tid;
      }
    }
    // 3. Fallback to first available thematic area from backend
    final thematicMap = ref.watch(thematicAreaNamesProvider).asData?.value;
    if (thematicMap != null && thematicMap.isNotEmpty) {
      return thematicMap.keys.first;
    }
    return null;
  }

  int? _resolveCycleId() {
    if (widget.cycleId != null && widget.cycleId! > 0) {
      return widget.cycleId;
    }
    final mentees = ref.watch(assignedMenteesProvider).asData?.value;
    if (mentees != null) {
      for (final m in mentees) {
        if (m.id == widget.menteeId && m.cycleId != null && m.cycleId! > 0) {
          return m.cycleId;
        }
      }
    }
    return null;
  }

  String _resolveCycleName() {
    final resolvedCycleId = _resolveCycleId();
    if (resolvedCycleId != null) {
      final directName = ref.watch(cycleNameByIdProvider(resolvedCycleId)).asData?.value;
      if (directName != null && directName.isNotEmpty) return directName;
      final cycleMap = ref.watch(cycleNamesProvider).asData?.value;
      if (cycleMap != null && cycleMap[resolvedCycleId]?.isNotEmpty == true) {
        return cycleMap[resolvedCycleId]!;
      }
    }
    if (widget.cycleName.isNotEmpty &&
        !widget.cycleName.startsWith('Cycle ') &&
        !widget.cycleName.startsWith('Cycle #')) {
      return widget.cycleName.trim();
    }
    final mentees = ref.watch(assignedMenteesProvider).asData?.value;
    if (mentees != null) {
      for (final m in mentees) {
        if (m.id == widget.menteeId &&
            m.cycleName.isNotEmpty &&
            !m.cycleName.startsWith('Cycle ') &&
            !m.cycleName.startsWith('Cycle #')) {
          return m.cycleName.trim();
        }
      }
    }
    return '';
  }

  void _refresh() {
    final areaId = _resolveThematicAreaId();
    final cycleId = _resolveCycleId();
    if (areaId != null) ref.invalidate(mentorCatalogProvider(areaId));
    if (cycleId != null) ref.invalidate(cycleNameByIdProvider(cycleId));
    ref.invalidate(cycleNamesProvider);
    ref.invalidate(menteeResourceHistoryProvider(widget.menteeId));
    ref.invalidate(assessmentsProvider(widget.menteeId));
    ref.invalidate(assignedMenteesProvider);
    setState(() {
      _stagedGrants.clear();
      _stagedRevokes.clear();
    });
  }

  Future<void> _preview(Resource r) async {
    if (r.isMedia || r.isVideo || r.isAudio) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MediaPlayerPage(
          title: r.title,
          contentPath: ResourcesRepository.catalogContentPath(r.id),
          isVideo: !r.isAudio,
        ),
      ));
      return;
    }
    if (!r.isPdf && r.kind != ResourceKind.presentation) {
      _snack('This file type cannot be previewed in the app yet.');
      return;
    }
    _snack('Opening ${r.title}...');
    try {
      final res = await ref.read(dioProvider).get<List<int>>(
            ResourcesRepository.catalogContentPath(r.id),
            options: Options(responseType: ResponseType.bytes),
          );
      final bytes = Uint8List.fromList(res.data ?? const []);
      if (bytes.isEmpty) throw StateError('empty file');
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ProtectedPdfPage(
          title: r.title,
          bytes: bytes,
          resourceId: 'mentor-${r.id}',
        ),
      ));
    } on DioException catch (e) {
      final apiEx = apiExceptionFromDio(e);
      if (apiEx.error.code == 'FILE_NOT_FOUND' ||
          e.response?.statusCode == 404) {
        final placeholder = buildPlaceholderPdf(
          title: r.title,
          category:
              r.rawCategory.isNotEmpty ? r.rawCategory : 'Training Resource',
          module: r.moduleTitle,
          thematicArea: r.thematicAreaName,
        );
        if (!mounted) return;
        _snack('Server file missing. Showing verified placeholder.');
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ProtectedPdfPage(
            title: r.title,
            bytes: placeholder,
            resourceId: 'mentor-${r.id}',
          ),
        ));
        return;
      }
      _snack(apiEx.error.message);
    } catch (_) {
      _snack('Could not open this file. Check your connection.');
    }
  }

  void _toggleResource(Resource r, ResourceAssignmentRecord? rec) {
    if (_busy) return;
    final baseState = _grantOf(rec);
    final isBaseGranted =
        (baseState == _Grant.active || baseState == _Grant.completed);

    setState(() {
      if (isBaseGranted) {
        // Resource is currently granted on server
        if (_stagedRevokes.contains(r.id)) {
          // Cancel pending revoke -> revert back to granted
          _stagedRevokes.remove(r.id);
        } else {
          // Stage for revoke
          _stagedRevokes.add(r.id);
        }
      } else {
        // Resource is currently not granted on server
        if (_stagedGrants.contains(r.id)) {
          // Cancel pending grant -> revert back to unassigned
          _stagedGrants.remove(r.id);
        } else {
          // Stage for grant
          _stagedGrants.add(r.id);
        }
      }
    });
  }

  Future<void> _confirmAndApply(
    List<Resource> allTraining,
    Map<int, ResourceAssignmentRecord> latest,
  ) async {
    final itemsToGrant =
        allTraining.where((r) => _stagedGrants.contains(r.id)).toList();
    final itemsToRevoke =
        allTraining.where((r) => _stagedRevokes.contains(r.id)).toList();
    final recordsToRevoke = [
      for (final r in itemsToRevoke)
        if (latest[r.id] != null) latest[r.id]!,
    ];

    if (itemsToGrant.isEmpty && recordsToRevoke.isEmpty) return;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ConfirmAccessSheet(
        menteeName: widget.menteeName,
        toGrant: itemsToGrant,
        toRevoke: itemsToRevoke,
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      var grantSuccess = 0;
      var revokeSuccess = 0;

      // 1. Grants
      if (itemsToGrant.isNotEmpty) {
        final out = await ref.read(resourcesRepositoryProvider).grant(
              menteeId: widget.menteeId,
              resources: itemsToGrant,
            );
        grantSuccess = out.granted.length;
      }

      // 2. Revokes
      if (recordsToRevoke.isNotEmpty) {
        for (final rec in recordsToRevoke) {
          await ref.read(resourcesRepositoryProvider).revoke(rec.id);
          revokeSuccess++;
        }
      }

      ref.invalidate(menteeResourceHistoryProvider(widget.menteeId));

      setState(() {
        _stagedGrants.clear();
        _stagedRevokes.clear();
      });

      final parts = <String>[];
      if (grantSuccess > 0) parts.add('Granted $grantSuccess resource(s)');
      if (revokeSuccess > 0) parts.add('Revoked $revokeSuccess resource(s)');
      _snack(parts.isEmpty
          ? 'Access updated successfully.'
          : '${parts.join(', ')} for ${widget.menteeName}.');
    } catch (e) {
      _snack(_message(e, 'Could not update access. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'M';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final areaId = _resolveThematicAreaId();

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Learning & Competency',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refresh,
          ),
        ],
        elevation: 0,
      ),
      body: areaId == null
          ? Column(
              children: [
                _buildMenteeHeader(context),
                const Expanded(
                  child: _Notice(
                    'This mentee assignment has no thematic area linked, so learning resources cannot be loaded.',
                    icon: Icons.link_off_rounded,
                  ),
                ),
              ],
            )
          : _buildLoadedBody(areaId),
    );
  }

  Widget _buildMenteeHeader(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final thematicMap = ref.watch(thematicAreaNamesProvider).asData?.value ?? const <int, String>{};
    final resolvedAreaId = _resolveThematicAreaId();

    final areaName = widget.thematicAreaName.trim().isNotEmpty
        ? widget.thematicAreaName.trim()
        : (resolvedAreaId != null ? (thematicMap[resolvedAreaId] ?? '') : '');

    final resolvedCycle = _resolveCycleName();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            child: Text(
              _initials(widget.menteeName),
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.menteeName,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6.5, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Mentee',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final maxBadgeWidth = constraints.maxWidth;
                    return Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (areaName.isNotEmpty)
                          _headerBadge(
                            icon: Icons.medical_services_outlined,
                            label: areaName,
                            isDark: isDark,
                            maxWidth: maxBadgeWidth,
                          ),
                        if (resolvedCycle.isNotEmpty)
                          _headerBadge(
                            icon: Icons.sync_rounded,
                            label: resolvedCycle,
                            isDark: isDark,
                            maxWidth: maxBadgeWidth,
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerBadge({
    required IconData icon,
    required String label,
    required bool isDark,
    double? maxWidth,
  }) {
    return Container(
      constraints: maxWidth != null ? BoxConstraints(maxWidth: maxWidth) : null,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkElevatedSurface : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 11.5,
            color: isDark
                ? AppColors.darkTextSecondary
                : const Color(0xFF6B7280),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : const Color(0xFF4B5563),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadedBody(int areaId) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final catalogAsync = ref.watch(mentorCatalogProvider(areaId));
    final historyAsync =
        ref.watch(menteeResourceHistoryProvider(widget.menteeId));
    final assessmentsAsync =
        ref.watch(assessmentsProvider(widget.menteeId));

    if (catalogAsync.isLoading || historyAsync.isLoading) {
      return Column(
        children: [
          _buildMenteeHeader(context),
          const Expanded(
            child: Center(
              child: CircularProgressIndicator(),
            ),
          ),
        ],
      );
    }

    final error = catalogAsync.error ?? historyAsync.error;
    if (error != null) {
      return Column(
        children: [
          _buildMenteeHeader(context),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded,
                        size: 48, color: AppColors.destructive),
                    const SizedBox(height: 12),
                    Text(
                      _message(error, 'Could not load resources.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      label: 'Try again',
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      onPressed: _refresh,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    final catalog = catalogAsync.value ?? const <Resource>[];
    final latest = _latest(historyAsync.value ?? const []);

    List<Resource> of(ResourceCategory c) =>
        [for (final r in catalog) if (r.category == c) r];

    final manuals = of(ResourceCategory.participantManual);
    final training = of(ResourceCategory.training);
    final guides = [
      for (final r in of(ResourceCategory.facilitatorGuide))
        if (r.examinationStage == null || r.examinationStage!.trim().isEmpty) r,
    ];
    final currentAreaId = _resolveThematicAreaId();
    final allAssessments = assessmentsAsync.value ?? const <Assessment>[];
    final menteeAssessments = [
      for (final a in allAssessments)
        if (currentAreaId == null || a.thematicAreaId == currentAreaId) a,
    ];
    final exams = ref.watch(examsListProvider).value ?? const <ExamSummary>[];
    final activeCycleId = _resolveCycleId();
    ExamSummary? areaExam;
    for (final ex in exams) {
      if ((currentAreaId == null || ex.thematicAreaId == currentAreaId) &&
          (activeCycleId == null ||
              ex.cycleId == null ||
              ex.cycleId == activeCycleId)) {
        areaExam = ex;
        break;
      }
    }
    final postAccess = areaExam != null
        ? ref
            .watch(postTestAccessProvider(
                (examId: areaExam.id, menteeId: widget.menteeId)))
            .value
        : null;
    final preExamBlocked = postAccess != null && !postAccess.preTestSubmitted;

    return Column(
      children: [
        _buildMenteeHeader(context),
        Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            border: Border(
              bottom: BorderSide(
                color: isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB),
              ),
            ),
          ),
          child: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AppColors.primary,
            indicatorWeight: 3,
            labelColor: AppColors.primary,
            unselectedLabelColor: isDark
                ? AppColors.darkTextSecondary
                : const Color(0xFF6B7280),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 13,
            ),
            tabs: [
              Tab(
                icon: const Icon(Icons.menu_book_rounded, size: 20),
                text: 'Manual (${manuals.length})',
              ),
              Tab(
                icon: const Icon(Icons.school_rounded, size: 20),
                text: 'Training (${training.length})',
              ),
              Tab(
                icon: const Icon(Icons.assignment_ind_rounded, size: 20),
                text: 'Guide (${guides.length})',
              ),
              Tab(
                icon: const Icon(Icons.fact_check_rounded, size: 20),
                text: 'Assessments (${menteeAssessments.length})',
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _manualTab(manuals, latest),
              _trainingTab(training, latest, preExamBlocked: preExamBlocked),
              _guideTab(guides),
              _practicalTab(menteeAssessments, assessmentsAsync.isLoading),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // TAB 1: PARTICIPANT / MENTEE MANUAL
  // =========================================================================

  Widget _manualTab(
      List<Resource> items, Map<int, ResourceAssignmentRecord> latest) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _InfoCard(
          icon: Icons.info_outline_rounded,
          title: 'Official Participant Manual',
          description:
              'The core Participant Manual is automatically made available to ${widget.menteeName} once her baseline pre-examination is taken. Mentors can preview it at any time.',
        ),
        const SizedBox(height: 16),
        if (items.isEmpty)
          const _Notice(
            'No Participant Manual has been uploaded for this thematic area yet.',
            icon: Icons.menu_book_outlined,
          )
        else
          for (final r in items) ...[
            _ResourceCard(
              resource: r,
              statusLabel: latest[r.id]?.isCompleted == true
                  ? 'Completed by mentee'
                  : (latest[r.id]?.isActive == true
                      ? 'Unlocked for mentee'
                      : 'Unlocks on pre-exam completion'),
              statusColor: latest[r.id]?.isCompleted == true
                  ? AppColors.primary
                  : (latest[r.id]?.isActive == true
                      ? const Color(0xFF2563EB)
                      : const Color(0xFFD97706)),
              primaryActionLabel: 'Preview Manual',
              primaryActionIcon: Icons.remove_red_eye_rounded,
              onPrimaryAction: () => _preview(r),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  // =========================================================================
  // TAB 2: TRAINING CHECKLIST ACCESS MODEL
  // =========================================================================

  Widget _trainingTab(
      List<Resource> training, Map<int, ResourceAssignmentRecord> latest,
      {bool preExamBlocked = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final granted = [
      for (final r in training)
        if (const {_Grant.active, _Grant.completed}.contains(_grantOf(latest[r.id])))
          r,
    ];
    final batchCompleted =
        granted.where((r) => _grantOf(latest[r.id]) == _Grant.completed).length;

    final required = training.where((r) => r.isRequired).toList();
    final requiredDone = required
        .where((r) =>
            latest[r.id]?.completedAt != null ||
            _grantOf(latest[r.id]) == _Grant.completed)
        .length;

    final grantable = [
      for (final r in training)
        if (const {_Grant.none, _Grant.revoked}.contains(_grantOf(latest[r.id])))
          r,
    ];

    final preExamBanner = preExamBlocked
        ? Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded,
                    size: 20, color: Colors.orange.shade800),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Pre-Exam required: ${widget.menteeName} must finish the Pre-Exam before you can assign resources.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.orange.shade200 : Colors.orange.shade900,
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;

    // Scope to selected module when one is opened; otherwise show module list.
    final areaId = _resolveThematicAreaId();
    final allModules =
        ref.watch(mentorAvailableModulesProvider).value ?? const <ModuleItem>[];
    final areaModules = <int, ModuleItem>{
      for (final m in allModules)
        if (areaId == null || m.thematicAreaId == areaId) m.id: m,
    };
    final resourcesByModule = <int, List<Resource>>{};
    final moduleTitles = <int, String>{
      for (final m in areaModules.values) m.id: m.title,
    };
    for (final r in training) {
      final mid = r.moduleId ?? 0;
      resourcesByModule.putIfAbsent(mid, () => []).add(r);
      if ((moduleTitles[mid] ?? '').isEmpty) {
        moduleTitles[mid] = r.moduleTitle.isNotEmpty
            ? r.moduleTitle
            : (mid > 0 ? 'Module #$mid' : 'General Resources');
      }
    }

    if (_selectedTrainingModuleId == null && moduleTitles.isNotEmpty) {
      final entries = moduleTitles.entries.toList();
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ?preExamBanner,
          Text(
            'Course Modules (${entries.length})',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
          ),
          const SizedBox(height: 4),
          Text(
            'Select a module to view its training materials and grant or revoke access.',
            style: TextStyle(
              fontSize: 12,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < entries.length; i++) ...[
            () {
              final mid = entries[i].key;
              final title = entries[i].value;
              final mod = areaModules[mid];
              final items = resourcesByModule[mid] ?? const <Resource>[];
              final modGranted = [
                for (final r in items)
                  if (const {_Grant.active, _Grant.completed}
                      .contains(_grantOf(latest[r.id])))
                    r,
              ].length;
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _selectedTrainingModuleId = mid),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${i + 1}'.padLeft(2, '0'),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14.5),
                            ),
                            if (mod?.description?.isNotEmpty == true)
                              Text(
                                mod!.description!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.textSecondary,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              '${items.length} materials • $modGranted granted',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          color: AppColors.primary),
                    ],
                  ),
                ),
              );
            }(),
            const SizedBox(height: 10),
          ],
        ],
      );
    }

    final scopedTraining = _selectedTrainingModuleId == null
        ? training
        : (resourcesByModule[_selectedTrainingModuleId!] ?? const <Resource>[]);

    // Filter items based on active chip
    final filtered = scopedTraining.where((r) {
      final state = _grantOf(latest[r.id]);
      return switch (_filter) {
        _TrainingFilter.all => true,
        _TrainingFilter.granted => state == _Grant.active || state == _Grant.completed,
        _TrainingFilter.notGranted => state == _Grant.none || state == _Grant.revoked,
        _TrainingFilter.completed => state == _Grant.completed,
        _TrainingFilter.required => r.isRequired,
      };
    }).toList();

    final hasPendingChanges =
        _stagedGrants.isNotEmpty || _stagedRevokes.isNotEmpty;
    final pendingCount = _stagedGrants.length + _stagedRevokes.length;

    return Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, hasPendingChanges ? 100 : 20),
          children: [
            ?preExamBanner,
            if (_selectedTrainingModuleId != null) ...[
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => _selectedTrainingModuleId = null),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('All Modules'),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      moduleTitles[_selectedTrainingModuleId!] ?? 'Module',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            // Top Overview Card
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Training Access Checklist',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Check items to grant access. Uncheck items to revoke access.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Mini Stat Tiles
                  Row(
                    children: [
                      _statTile(
                        title: 'Granted',
                        value: '${granted.length}',
                        color: const Color(0xFF2563EB),
                        isDark: isDark,
                      ),
                      const SizedBox(width: 8),
                      _statTile(
                        title: 'Completed',
                        value: '$batchCompleted',
                        color: AppColors.primary,
                        isDark: isDark,
                      ),
                      const SizedBox(width: 8),
                      _statTile(
                        title: 'Required',
                        value: '$requiredDone/${required.length}',
                        color: const Color(0xFFD97706),
                        isDark: isDark,
                      ),
                    ],
                  ),
                  if (required.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: required.isEmpty ? 0 : requiredDone / required.length,
                        minHeight: 6,
                        backgroundColor: isDark
                            ? AppColors.darkElevatedSurface
                            : const Color(0xFFE5E7EB),
                        valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Filter chips & quick select row
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterChip('All (${training.length})',
                            _TrainingFilter.all, isDark),
                        const SizedBox(width: 6),
                        _filterChip('Granted (${granted.length})',
                            _TrainingFilter.granted, isDark),
                        const SizedBox(width: 6),
                        _filterChip('Not Granted (${grantable.length})',
                            _TrainingFilter.notGranted, isDark),
                        const SizedBox(width: 6),
                        _filterChip('Completed ($batchCompleted)',
                            _TrainingFilter.completed, isDark),
                        if (required.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          _filterChip('Required (${required.length})',
                              _TrainingFilter.required, isDark),
                        ],
                      ],
                    ),
                  ),
                ),
                if (grantable.isNotEmpty && !preExamBlocked) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () {
                      setState(() {
                        final allGrantableStaged = grantable
                            .every((r) => _stagedGrants.contains(r.id));
                        if (allGrantableStaged) {
                          for (final r in grantable) {
                            _stagedGrants.remove(r.id);
                          }
                        } else {
                          for (final r in grantable) {
                            _stagedGrants.add(r.id);
                          }
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.darkElevatedSurface
                            : const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBorder
                              : const Color(0xFFD1D5DB),
                        ),
                      ),
                      child: Text(
                        grantable.every((r) => _stagedGrants.contains(r.id))
                            ? 'Uncheck All'
                            : 'Check All (${grantable.length})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 14),

            if (training.isEmpty)
              const _Notice(
                'No training materials have been uploaded for this thematic area yet.',
                icon: Icons.school_outlined,
              )
            else if (filtered.isEmpty)
              const _Notice(
                'No training resources match the selected filter.',
                icon: Icons.filter_alt_outlined,
              )
            else
              for (final r in filtered) ...[
                _trainingChecklistCard(
                  r,
                  latest[r.id],
                  preExamBlocked: preExamBlocked,
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),

        // Floating Action Bar for Pending Access Changes
        if (hasPendingChanges)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.35),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '$pendingCount',
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$pendingCount change${pendingCount > 1 ? 's' : ''} staged',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (_stagedGrants.isNotEmpty)
                                  Text(
                                    '+ Grant ${_stagedGrants.length}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (_stagedRevokes.isNotEmpty)
                                  Text(
                                    '- Revoke ${_stagedRevokes.length}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.destructive,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _stagedGrants.clear();
                                  _stagedRevokes.clear();
                                }),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: const Text('Reset',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: _busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 16),
                      label: Text(
                        _busy
                            ? 'Applying...'
                            : 'Apply Access Changes ($pendingCount)',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      onPressed: _busy
                          ? null
                          : () => _confirmAndApply(training, latest),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _statTile({
    required String title,
    required String value,
    required Color color,
    required bool isDark,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkElevatedSurface : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, _TrainingFilter value, bool isDark) {
    final active = _filter == value;
    return InkWell(
      onTap: () => setState(() => _filter = value),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? AppColors.primary
              : (isDark ? AppColors.darkSurface : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active
                ? AppColors.primary
                : (isDark ? AppColors.darkBorder : const Color(0xFFD1D5DB)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active
                ? Colors.white
                : (isDark
                    ? AppColors.darkTextPrimary
                    : const Color(0xFF374151)),
          ),
        ),
      ),
    );
  }

  Widget _trainingChecklistCard(
    Resource r,
    ResourceAssignmentRecord? rec, {
    bool preExamBlocked = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseState = _grantOf(rec);
    final isBaseGranted =
        (baseState == _Grant.active || baseState == _Grant.completed);

    final isStagedForGrant = _stagedGrants.contains(r.id);
    final isStagedForRevoke = _stagedRevokes.contains(r.id);

    // Current displayed checkbox state
    final bool isChecked =
        isBaseGranted ? !isStagedForRevoke : isStagedForGrant;

    // Status label and color
    final (String label, Color color) = isStagedForGrant
        ? ('+ Staged: Will Grant Access', AppColors.primary)
        : (isStagedForRevoke
            ? ('- Staged: Will Revoke Access', AppColors.destructive)
            : switch (baseState) {
                _Grant.none => ('Not Granted', const Color(0xFF6B7280)),
                _Grant.active => ('Assigned / In Progress', const Color(0xFF2563EB)),
                _Grant.completed => ('Completed by Mentee', AppColors.primary),
                _Grant.revoked => (
                    rec?.completedAt != null
                        ? 'Revoked (Completed Earlier)'
                        : 'Revoked',
                    AppColors.destructive,
                  ),
              });

    return _ChecklistResourceCard(
      resource: r,
      isChecked: isChecked,
      isStagedForGrant: isStagedForGrant,
      isStagedForRevoke: isStagedForRevoke,
      statusLabel: label,
      statusColor: color,
      completedAt: rec?.completedAt,
      isDark: isDark,
      onToggle: preExamBlocked
          ? () => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                      '${widget.menteeName} must complete the Pre-Exam before you can assign resources.'),
                ),
              )
          : () => _toggleResource(r, rec),
      onPreview: () => _preview(r),
    );
  }

  // =========================================================================
  // TAB 3: FACILITATOR / MENTOR GUIDE
  // =========================================================================

  Widget _guideTab(List<Resource> items) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _InfoCard(
          icon: Icons.verified_user_rounded,
          title: 'Mentor Reference & Facilitation Guide',
          description:
              'Facilitator guides contain lesson plans, clinical demonstration steps, and discussion checkpoints. These materials are restricted to mentors only and hidden from mentees.',
        ),
        const SizedBox(height: 16),
        if (items.isEmpty)
          const _Notice(
            'No Facilitator Guides uploaded for this thematic area yet.',
            icon: Icons.assignment_ind_outlined,
          )
        else
          ..._groupedModuleWidgets(
            items,
            (r) => _ResourceCard(
              resource: r,
              statusLabel: 'Mentor Reference',
              statusColor: const Color(0xFF7C3AED),
              primaryActionLabel: 'Preview Guide',
              primaryActionIcon: Icons.remove_red_eye_rounded,
              onPrimaryAction: () => _preview(r),
            ),
          ),
      ],
    );
  }

  List<Widget> _groupedModuleWidgets(
    List<Resource> items,
    Widget Function(Resource r) cardBuilder,
  ) {
    final grouped = <int, List<Resource>>{};
    final titles = <int, String>{};
    for (final r in items) {
      final mid = r.moduleId ?? 0;
      grouped.putIfAbsent(mid, () => []).add(r);
      if ((titles[mid] ?? '').isEmpty) {
        titles[mid] = r.moduleTitle.isNotEmpty
            ? r.moduleTitle
            : (mid > 0 ? 'Module #$mid' : 'General Resources');
      }
    }
    return [
      for (final entry in grouped.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Row(
            children: [
              const Icon(Icons.folder_outlined,
                  size: 16, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  titles[entry.key] ?? 'Module',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                '${entry.value.length}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        for (final r in entry.value) ...[
          cardBuilder(r),
          const SizedBox(height: 10),
        ],
      ],
    ];
  }

  // =========================================================================
  // TAB 4: PRACTICAL ASSESSMENTS
  // =========================================================================

  Widget _practicalTab(List<Assessment> assessments, bool isLoading) {
    return AssessmentsPage(
      menteeId: widget.menteeId,
      menteeName: widget.menteeName,
      facilityId: widget.facilityId,
      cycleId: _resolveCycleId(),
      thematicAreaId: _resolveThematicAreaId(),
      embedded: true,
      showEmbeddedFab: true,
    );
  }
}

// ===========================================================================
// CHECKLIST CARD FOR TRAINING
// ===========================================================================

class _ChecklistResourceCard extends StatelessWidget {
  const _ChecklistResourceCard({
    required this.resource,
    required this.isChecked,
    required this.isStagedForGrant,
    required this.isStagedForRevoke,
    required this.statusLabel,
    required this.statusColor,
    this.completedAt,
    required this.isDark,
    required this.onToggle,
    required this.onPreview,
  });

  final Resource resource;
  final bool isChecked;
  final bool isStagedForGrant;
  final bool isStagedForRevoke;
  final String statusLabel;
  final Color statusColor;
  final DateTime? completedAt;
  final bool isDark;
  final VoidCallback onToggle;
  final VoidCallback onPreview;

  Color _kindColor() => switch (resource.kind) {
        ResourceKind.pdf => const Color(0xFFDC2626),
        ResourceKind.presentation => const Color(0xFFEA580C),
        ResourceKind.video => const Color(0xFF2563EB),
        ResourceKind.audio => const Color(0xFF9333EA),
        ResourceKind.unknown => AppColors.primary,
      };

  IconData _kindIcon() => switch (resource.kind) {
        ResourceKind.pdf => Icons.picture_as_pdf_rounded,
        ResourceKind.presentation => Icons.slideshow_rounded,
        ResourceKind.video => Icons.play_circle_fill_rounded,
        ResourceKind.audio => Icons.headphones_rounded,
        ResourceKind.unknown => Icons.insert_drive_file_rounded,
      };

  String _kindLabel() => switch (resource.kind) {
        ResourceKind.pdf => 'PDF Document',
        ResourceKind.presentation => 'Presentation Slides',
        ResourceKind.video => 'Video Demo',
        ResourceKind.audio => 'Audio Recording',
        ResourceKind.unknown => 'Resource',
      };

  @override
  Widget build(BuildContext context) {
    final color = _kindColor();

    Color? cardBorderColor;
    if (isStagedForGrant) {
      cardBorderColor = AppColors.primary;
    } else if (isStagedForRevoke) {
      cardBorderColor = AppColors.destructive;
    }

    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(16),
      child: AppCard(
        padding: const EdgeInsets.all(13),
        borderColor: cardBorderColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Checklist Box
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 6),
                  child: Checkbox(
                    value: isChecked,
                    activeColor: isStagedForRevoke
                        ? AppColors.destructive
                        : AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    onChanged: (_) => onToggle(),
                  ),
                ),

                // Format Icon
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(_kindIcon(), color: color, size: 20),
                ),
                const SizedBox(width: 10),

                // Title & Module
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        resource.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          height: 1.25,
                        ),
                      ),
                      if (resource.moduleTitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          resource.moduleTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Preview Icon Button
                IconButton(
                  tooltip: 'Preview Resource',
                  icon: const Icon(Icons.remove_red_eye_outlined, size: 20),
                  onPressed: onPreview,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Badges row
            Padding(
              padding: const EdgeInsets.only(left: 42),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Format & size
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.darkElevatedSurface
                          : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      [
                        _kindLabel(),
                        if (resource.sizeLabel.isNotEmpty) resource.sizeLabel,
                      ].join(' • '),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : const Color(0xFF4B5563),
                      ),
                    ),
                  ),

                  // Required badge
                  if (resource.isRequired)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Required',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),

                  // Status pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: isStagedForGrant || isStagedForRevoke
                          ? Border.all(color: statusColor.withValues(alpha: 0.4))
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 3,
                          backgroundColor: statusColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                        if (completedAt != null &&
                            !isStagedForGrant &&
                            !isStagedForRevoke) ...[
                          const SizedBox(width: 4),
                          Text(
                            '(${_fmtDate(completedAt)})',
                            style: TextStyle(
                              fontSize: 10,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// CONFIRMATION BOTTOM SHEET
// ===========================================================================

class _ConfirmAccessSheet extends StatelessWidget {
  const _ConfirmAccessSheet({
    required this.menteeName,
    required this.toGrant,
    required this.toRevoke,
  });

  final String menteeName;
  final List<Resource> toGrant;
  final List<Resource> toRevoke;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkBorder : const Color(0xFFD1D5DB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Confirm Access Changes',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Updating learning resource permissions for $menteeName.',
              style: TextStyle(
                fontSize: 13,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),

            // Grants section
            if (toGrant.isNotEmpty) ...[
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      size: 16, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Grant Access (${toGrant.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final r in toGrant)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            const Text('• ',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary)),
                            Expanded(
                              child: Text(
                                r.title,
                                style: const TextStyle(fontSize: 12.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Revokes section
            if (toRevoke.isNotEmpty) ...[
              Row(
                children: [
                  const Icon(Icons.remove_circle_rounded,
                      size: 16, color: AppColors.destructive),
                  const SizedBox(width: 6),
                  Text(
                    'Revoke Access (${toRevoke.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: AppColors.destructive,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.destructive.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.destructive.withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final r in toRevoke)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            const Text('• ',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.destructive)),
                            Expanded(
                              child: Text(
                                r.title,
                                style: const TextStyle(fontSize: 12.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Note: The mentee will no longer be able to open revoked items. Her completion history remains saved.',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('Confirm & Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
}

// ===========================================================================
// STANDARD RESOURCE CARD (FOR MANUAL & GUIDE TABS)
// ===========================================================================

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    required this.resource,
    this.statusLabel,
    this.statusColor,
    this.primaryActionLabel,
    this.primaryActionIcon,
    this.onPrimaryAction,
  });

  final Resource resource;
  final String? statusLabel;
  final Color? statusColor;
  final String? primaryActionLabel;
  final IconData? primaryActionIcon;
  final VoidCallback? onPrimaryAction;

  Color _kindColor() => switch (resource.kind) {
        ResourceKind.pdf => const Color(0xFFDC2626),
        ResourceKind.presentation => const Color(0xFFEA580C),
        ResourceKind.video => const Color(0xFF2563EB),
        ResourceKind.audio => const Color(0xFF9333EA),
        ResourceKind.unknown => AppColors.primary,
      };

  IconData _kindIcon() => switch (resource.kind) {
        ResourceKind.pdf => Icons.picture_as_pdf_rounded,
        ResourceKind.presentation => Icons.slideshow_rounded,
        ResourceKind.video => Icons.play_circle_fill_rounded,
        ResourceKind.audio => Icons.headphones_rounded,
        ResourceKind.unknown => Icons.insert_drive_file_rounded,
      };

  String _kindLabel() => switch (resource.kind) {
        ResourceKind.pdf => 'PDF Document',
        ResourceKind.presentation => 'Presentation Slides',
        ResourceKind.video => 'Video Demo',
        ResourceKind.audio => 'Audio Recording',
        ResourceKind.unknown => 'Resource',
      };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = _kindColor();

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_kindIcon(), color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resource.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        height: 1.25,
                      ),
                    ),
                    if (resource.moduleTitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        resource.moduleTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Metadata & Badges Row
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkElevatedSurface
                      : const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  [
                    _kindLabel(),
                    if (resource.sizeLabel.isNotEmpty) resource.sizeLabel,
                  ].join(' • '),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : const Color(0xFF4B5563),
                  ),
                ),
              ),
              if (resource.isRequired)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Required',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              if (statusLabel != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: (statusColor ?? AppColors.primary)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    statusLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: statusColor ?? AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),

          if (onPrimaryAction != null && primaryActionLabel != null) ...[
            const SizedBox(height: 12),
            Divider(
              height: 1,
              color: isDark ? AppColors.darkBorder : const Color(0xFFF3F4F6),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(
                      color: isDark
                          ? AppColors.darkBorder
                          : const Color(0xFFD1D5DB),
                    ),
                  ),
                  icon:
                      Icon(primaryActionIcon ?? Icons.remove_red_eye, size: 15),
                  label: Text(
                    primaryActionLabel!,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: onPrimaryAction,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : const Color(0xFF374151),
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

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.icon = Icons.info_outline});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 44,
              color: isDark
                  ? AppColors.darkTextSecondary.withValues(alpha: 0.5)
                  : const Color(0xFF9CA3AF),
            ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
