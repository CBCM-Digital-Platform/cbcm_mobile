import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/security/offline_access.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../assessments/data/assessments_repository.dart';
import '../../../assessments/domain/assessment.dart';
import '../../../assessments/presentation/assessment_detail_page.dart';
import '../../../ai_assistant/presentation/ai_assistant_page.dart';
import '../../../messaging/data/messaging_providers.dart';
import '../../../resources/data/offline_downloads.dart';
import '../../../resources/data/placeholder_pdf.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/data/resources_repository.dart';
import '../../../resources/data/starred_resources.dart';
import '../../../resources/domain/resource_models.dart';
import '../../../resources/presentation/media_player_page.dart';
import '../../learning/data/module_completion_repository.dart';
import 'protected_pdf_page.dart';

String _message(Object e, String fallback) =>
    e is ApiException ? e.error.message : fallback;

String _fmtDate(DateTime? d) {
  if (d == null) return '';
  return '${d.day}/${d.month}/${d.year}';
}

Future<void> _showAccessDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Verify your access'),
      content: Text(
        'Your offline access period (${OfflineAccess.maxOfflineDays} days) '
        'has ended. Connect to the internet and try again.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class ResourcesPage extends ConsumerStatefulWidget {
  const ResourcesPage({super.key});

  @override
  ConsumerState<ResourcesPage> createState() => _ResourcesPageState();
}

class _ResourcesPageState extends ConsumerState<ResourcesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  String _query = '';
  ResourceKind? _kind; // null = any type
  bool _starredOnly = false;
  bool _downloadedOnly = false;

  @override
  void initState() {
    super.initState();
    // Opening the library while online re-verifies access and restarts the
    // offline period. Fails quietly when offline.
    Future.microtask(
      () => ref.read(offlineAccessProvider.notifier).verifyNow(),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(myResourcesProvider);
    final uid = ref.read(currentUserIdProvider).value;
    if (uid != null) {
      ref.invalidate(assessmentsProvider(uid));
    }
    try {
      await ref.read(myResourcesProvider.future);
    } catch (_) {}
  }

  bool _matchesKind(Resource r) {
    final k = _kind;
    if (k == null) return true;
    if (k == ResourceKind.pdf) return r.isPdf;
    return r.kind == k;
  }

  bool _isManual(Resource? r) {
    if (r == null) return false;
    final cat = r.rawCategory.toLowerCase().trim();
    final title = r.title.toLowerCase().trim();
    return r.category == ResourceCategory.participantManual ||
        cat == 'manual' ||
        cat == 'participant manual' ||
        cat.contains('participant manual') ||
        title.contains('participant manual');
  }

  @override
  Widget build(BuildContext context) {
    // Whenever the server list loads, drop local copies she no longer has.
    ref.listen<AsyncValue<List<ResourceAssignmentRecord>>>(
      myResourcesProvider,
      (_, next) {
        final list = next.value;
        if (list == null) return;
        ref
            .read(offlineDownloadsProvider.notifier)
            .purgeExcept({for (final a in list) a.resourceId});
      },
    );

    final async = ref.watch(myResourcesProvider);
    final starred = ref.watch(starredProvider);
    final downloadedIds = _downloadedOnly
        ? ref
            .watch(offlineDownloadsProvider)
            .entries
            .where((e) => e.value.status == DownloadStatus.downloaded)
            .map((e) => e.key)
            .toSet()
        : const <int>{};

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final currentUserId = ref.watch(currentUserIdProvider).value;
    final assessmentsAsync = ref.watch(assessmentsProvider(currentUserId));
    final assessments = assessmentsAsync.value ?? const <Assessment>[];

    if (async.hasError && (async.value == null || async.value!.isEmpty)) {
      return Scaffold(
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
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded,
                    size: 48, color: AppColors.destructive),
                const SizedBox(height: 12),
                Text(
                  _message(async.error!, 'Could not load resources.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  onPressed: _refresh,
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final all = async.value ?? const <ResourceAssignmentRecord>[];
    final manualRecords = all.where((a) => _isManual(a.resource)).toList();
    final trainingRecords = all.where((a) => !_isManual(a.resource)).toList();

    return Scaffold(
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
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                border: Border(
                  bottom: BorderSide(
                    color:
                        isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB),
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
                    text: 'Manual (${manualRecords.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.school_rounded, size: 20),
                    text: 'Training (${trainingRecords.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.fact_check_rounded, size: 20),
                    text: 'Practical (${assessments.length})',
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _buildManualTab(context, manualRecords, async.isLoading),
                  _buildTrainingTab(context, trainingRecords, starred,
                      downloadedIds, async.isLoading),
                  _buildPracticalTab(
                      context, assessments, assessmentsAsync.isLoading),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildManualTab(
    BuildContext context,
    List<ResourceAssignmentRecord> items,
    bool isLoading,
  ) {
    if (isLoading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const _InfoCard(
            icon: Icons.menu_book_rounded,
            title: 'Official Participant Manual',
            description:
                'The core Participant Manual is your primary handbook and curriculum guide for this mentorship cycle. You can read, download, or star it for offline access.',
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const _Notice(
              'No Participant Manual has been assigned to you yet. Your mentor will make it available as you progress.',
              icon: Icons.menu_book_outlined,
            )
          else
            for (final rec in items) ...[
              _ResourceTile(record: rec),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Widget _buildTrainingTab(
    BuildContext context,
    List<ResourceAssignmentRecord> items,
    Set<int> starred,
    Set<int> downloadedIds,
    bool isLoading,
  ) {
    final scheme = Theme.of(context).colorScheme;

    if (isLoading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final q = _query.trim().toLowerCase();
    final shown = items.where((a) {
      final r = a.resource;
      if (r == null) return false;
      if (_starredOnly && !starred.contains(r.id)) return false;
      if (_downloadedOnly && !downloadedIds.contains(r.id)) return false;
      if (!_matchesKind(r)) return false;
      return q.isEmpty ||
          r.title.toLowerCase().contains(q) ||
          r.moduleTitle.toLowerCase().contains(q) ||
          r.thematicAreaName.toLowerCase().contains(q);
    }).toList();

    final groups = <String, List<ResourceAssignmentRecord>>{};
    for (final a in shown) {
      final name = a.resource!.moduleTitle.isNotEmpty
          ? a.resource!.moduleTitle
          : (a.resource!.thematicAreaName.isNotEmpty
              ? a.resource!.thematicAreaName
              : 'General Training');
      groups.putIfAbsent(name, () => []).add(a);
    }
    final rows = <Object>[];
    groups.forEach((area, recs) {
      rows.add(area);
      rows.addAll(recs);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        const _AccessBanner(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Search training materials...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              _chip(
                'All',
                _kind == null && !_starredOnly && !_downloadedOnly,
                () => setState(() {
                  _kind = null;
                  _starredOnly = false;
                  _downloadedOnly = false;
                }),
              ),
              _chip('Downloaded', _downloadedOnly,
                  () => setState(() => _downloadedOnly = !_downloadedOnly)),
              _chip('Starred', _starredOnly,
                  () => setState(() => _starredOnly = !_starredOnly)),
              _chip('PDF', _kind == ResourceKind.pdf,
                  () => setState(() => _kind = ResourceKind.pdf)),
              _chip('Video', _kind == ResourceKind.video,
                  () => setState(() => _kind = ResourceKind.video)),
              _chip('Audio', _kind == ResourceKind.audio,
                  () => setState(() => _kind = ResourceKind.audio)),
            ],
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(32),
                    children: [
                      const SizedBox(height: 30),
                      _Notice(
                        _starredOnly
                            ? 'No starred training materials yet. Tap the star on a resource.'
                            : _downloadedOnly
                                ? 'Nothing downloaded yet. Tap download to save for offline access.'
                                : items.isEmpty
                                    ? 'No training materials assigned yet. Your mentor assigns resources to you.'
                                    : 'No training resources match the selected filters.',
                        icon: Icons.school_outlined,
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final row = rows[i];
                      if (row is String) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(0, 14, 0, 8),
                          child: Text(
                            row,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ResourceTile(
                          record: row as ResourceAssignmentRecord,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildPracticalTab(
    BuildContext context,
    List<Assessment> assessments,
    bool isLoading,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final passedCount =
        assessments.where((a) => (a.aggregateScore ?? 0) >= 80).length;
    final avgScore = assessments.isEmpty
        ? 0
        : (assessments
                    .map((a) => a.aggregateScore ?? 0)
                    .reduce((a, b) => a + b) /
                assessments.length)
            .round();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const _InfoCard(
            icon: Icons.fact_check_rounded,
            title: 'Clinical Practical Competency',
            description:
                'Review your clinical competency assessments (OSCE / skill checklists) conducted by your mentor. These verify your practical bedside readiness alongside theoretical learning.',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _statTile(
                title: 'Evaluations',
                value: '${assessments.length}',
                color: const Color(0xFF2563EB),
                isDark: isDark,
              ),
              const SizedBox(width: 8),
              _statTile(
                title: 'Passed (>=80%)',
                value: '$passedCount',
                color: AppColors.primary,
                isDark: isDark,
              ),
              const SizedBox(width: 8),
              _statTile(
                title: 'Average Score',
                value: assessments.isEmpty ? 'N/A' : '$avgScore%',
                color: const Color(0xFFD97706),
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Assessment History (${assessments.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              if (assessments.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  'Tap for scorecard',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (isLoading && assessments.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          else if (assessments.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(
                    Icons.assignment_turned_in_outlined,
                    size: 44,
                    color: AppColors.primary.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No practical assessments on file yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Once your mentor conducts bedside clinical assessments or OSCE checklist evaluations, your scorecards and sign-offs will appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final a in assessments) ...[
              _AssessmentHistoryCard(
                assessment: a,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => AssessmentDetailPage(assessment: a),
                )),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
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
          color:
              isDark ? AppColors.darkElevatedSurface : const Color(0xFFF9FAFB),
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

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: AppColors.primary,
        labelStyle: selected ? const TextStyle(color: Colors.white) : null,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _AssessmentHistoryCard extends StatelessWidget {
  const _AssessmentHistoryCard({
    required this.assessment,
    required this.onTap,
  });

  final Assessment assessment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isFinalized = assessment.status == 'finalized';
    final score = assessment.aggregateScore;
    final isPassed = score != null && score >= 80;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color:
                        (isPassed ? AppColors.primary : const Color(0xFFD97706))
                            .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isPassed
                        ? Icons.verified_rounded
                        : Icons.pending_actions_rounded,
                    color:
                        isPassed ? AppColors.primary : const Color(0xFFD97706),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        assessment.area.isNotEmpty
                            ? assessment.area
                            : 'Practical Competency Assessment',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Conducted on ${_fmtDate(assessment.createdAt)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: Color(0xFF9CA3AF), size: 20),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (score != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (isPassed
                              ? AppColors.primary
                              : const Color(0xFFD97706))
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Score: ${score.toStringAsFixed(0)}% (${isPassed ? 'Passed' : 'Needs Practice'})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isPassed
                            ? AppColors.primary
                            : const Color(0xFFD97706),
                      ),
                    ),
                  ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isFinalized
                        ? AppColors.primary.withValues(alpha: 0.1)
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isFinalized ? 'Finalized Sign-Off' : 'In Review',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isFinalized
                          ? AppColors.primary
                          : const Color(0xFF6B7280),
                    ),
                  ),
                ),
                Text(
                  '${assessment.checklistItems.length} checklist items',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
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
            child: Icon(icon, color: AppColors.primary, size: 20),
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
                    height: 1.4,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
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

/// Shows how long downloaded files stay available offline.
class _AccessBanner extends ConsumerWidget {
  const _AccessBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(offlineAccessProvider);
    if (status.level == AccessLevel.checking) return const SizedBox.shrink();

    final expired = status.level == AccessLevel.expired;
    final color =
        expired ? Theme.of(context).colorScheme.error : AppColors.primary;
    final days = status.daysLeft;
    final text = expired
        ? 'Offline access has expired. Connect to the internet to verify '
            'your access.'
        : 'Offline access: $days ${days == 1 ? 'day' : 'days'} left';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              expired ? Icons.lock_clock : Icons.verified_user_outlined,
              size: 18,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
            if (expired)
              TextButton(
                onPressed: () =>
                    ref.read(offlineAccessProvider.notifier).verifyNow(),
                child: const Text('Verify'),
              ),
          ],
        ),
      ),
    );
  }
}

class _ResourceTile extends ConsumerStatefulWidget {
  const _ResourceTile({required this.record});
  final ResourceAssignmentRecord record;

  @override
  ConsumerState<_ResourceTile> createState() => _ResourceTileState();
}

class _ResourceTileState extends ConsumerState<_ResourceTile> {
  bool _completing = false;

  Resource get _r => widget.record.resource!;

  IconData get _icon => switch (_r.kind) {
        ResourceKind.pdf || ResourceKind.presentation =>
          Icons.picture_as_pdf_outlined,
        ResourceKind.video => Icons.play_circle_outline,
        ResourceKind.audio => Icons.headphones_outlined,
        ResourceKind.unknown => Icons.insert_drive_file_outlined,
      };

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(DownloadInfo info) async {
    final r = _r;
    final isMedia = r.isMedia || r.isVideo || r.isAudio;
    if (!r.isPdf && !isMedia && r.kind != ResourceKind.presentation) {
      _snack('This file type cannot be opened in the app yet.');
      return;
    }

    final allowed =
        await ref.read(offlineAccessProvider.notifier).ensureAccess();
    if (!mounted) return;
    if (!allowed) {
      await _showAccessDialog(context);
      return;
    }

    final nav = Navigator.of(context);
    if (isMedia) {
      await nav.push(MaterialPageRoute(
        builder: (_) => MediaPlayerPage(
          title: r.title,
          contentPath: ResourcesRepository.myContentPath(r.id),
          isVideo: !r.isAudio,
        ),
      ));
      return;
    }
    if (info.status == DownloadStatus.downloaded && info.path != null) {
      await nav.push(MaterialPageRoute(
        builder: (_) => ProtectedPdfPage(
          title: r.title,
          encryptedPath: info.path,
          resourceId: '${r.id}',
        ),
      ));
      return;
    }

    // Not downloaded: read it online without saving anything on the phone.
    _snack('Opening...');
    try {
      final res = await ref.read(dioProvider).get<List<int>>(
            ResourcesRepository.myContentPath(r.id),
            options: Options(responseType: ResponseType.bytes),
          );
      final bytes = Uint8List.fromList(res.data ?? const []);
      if (bytes.isEmpty) throw StateError('empty file');
      if (!mounted) return;
      await nav.push(MaterialPageRoute(
        builder: (_) => ProtectedPdfPage(
          title: r.title,
          bytes: bytes,
          resourceId: '${r.id}',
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
        await nav.push(MaterialPageRoute(
          builder: (_) => ProtectedPdfPage(
            title: r.title,
            bytes: placeholder,
            resourceId: '${r.id}',
          ),
        ));
        return;
      }
      _snack(apiEx.error.message);
    } catch (_) {
      _snack('Could not open this file. Check your connection, or download it first.');
    }
  }

  Future<void> _complete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Mark as completed?'),
        content: Text('Confirm that you have finished "${_r.title}".'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _completing = true);
    try {
      await ref.read(resourcesRepositoryProvider).complete(_r.id);
      ref.invalidate(myResourcesProvider);
      ref.invalidate(myAssignedModulesProgressProvider);
      _snack('Marked as completed.');
    } catch (e) {
      _snack(_message(e, 'Could not mark as completed. Please try again.'));
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  Widget _downloadButton(DownloadInfo info) {
    if (!_r.isPdf) return const SizedBox.shrink();
    switch (info.status) {
      case DownloadStatus.downloading:
        return SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                value: info.progress > 0 ? info.progress : null,
              ),
            ),
          ),
        );
      case DownloadStatus.downloaded:
        return PopupMenuButton<String>(
          tooltip: 'Downloaded',
          icon: const Icon(Icons.check_circle, color: AppColors.primary),
          onSelected: (value) {
            if (value == 'open') {
              _open(info);
            } else {
              ref.read(offlineDownloadsProvider.notifier).remove(_r.id);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'open', child: Text('Open')),
            PopupMenuItem(value: 'remove', child: Text('Remove download')),
          ],
        );
      case DownloadStatus.failed:
        return IconButton(
          tooltip: 'Retry',
          onPressed: () => ref.read(offlineDownloadsProvider.notifier).download(_r),
          icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.error),
        );
      case DownloadStatus.none:
        return IconButton(
          tooltip: 'Download',
          onPressed: () => ref.read(offlineDownloadsProvider.notifier).download(_r),
          icon: const Icon(Icons.download_outlined),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final scheme = Theme.of(context).colorScheme;
    final info = ref.watch(downloadInfoProvider(r.id));
    final isStarred = ref.watch(starredProvider.select((s) => s.contains(r.id)));
    final completed = widget.record.isCompleted;
    final downloaded = info.status == DownloadStatus.downloaded;

    final subtitle = [
      if (r.moduleTitle.isNotEmpty) r.moduleTitle,
      if (r.sizeLabel.isNotEmpty) r.sizeLabel,
      if (downloaded) 'Available offline',
    ].join(' • ');

    return GestureDetector(
      onTap: () => _open(info),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_icon, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(subtitle,
                            style: TextStyle(
                                fontSize: 12, color: scheme.onSurfaceVariant)),
                      ],
                      if (info.status == DownloadStatus.failed)
                        Text(info.error ?? 'Download failed.',
                            style: TextStyle(fontSize: 12, color: scheme.error)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Star',
                  onPressed: () =>
                      ref.read(starredProvider.notifier).toggle(r.id),
                  icon: Icon(
                    isStarred ? Icons.star : Icons.star_border,
                    color: isStarred
                        ? AppColors.pageIndicator
                        : scheme.onSurfaceVariant,
                  ),
                ),
                _downloadButton(info),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (completed
                              ? AppColors.primary
                              : scheme.onSurfaceVariant)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      completed ? 'Completed' : 'Assigned',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: completed
                            ? AppColors.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AiAssistantPage(
                              initialTitle: r.title,
                              initialPrompt:
                                  'Explain the key concepts in "${r.title}"${r.moduleTitle.isNotEmpty ? ' (${r.moduleTitle})' : ''}.',
                              thematicAreaId: (r.thematicAreaId ?? 0) > 0
                                  ? r.thematicAreaId
                                  : null,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.psychology_outlined, size: 16),
                        label: const Text('Ask AI'),
                      ),
                      if (!completed)
                        TextButton(
                          onPressed: _completing ? null : _complete,
                          child: Text(
                              _completing ? 'Saving...' : 'Mark as completed'),
                        ),
                    ],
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
