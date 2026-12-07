import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/storage/secure_storage_provider.dart';
import '../../../../core/storage/storage_keys.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_drawer.dart';
import '../../../../core/widgets/main_app_bar.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../../../routing/app_routes.dart';
import '../../../logbook/data/logbook_providers.dart';
import '../../learning/domain/curriculum.dart';
import '../../learning/presentation/curriculum_controller.dart';
import '../../learning/presentation/learning_flow_navigator.dart';
import '../../../mentor/sessions/data/assignments_provider.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/domain/resource_models.dart';
import '../data/mentee_recent_activity_provider.dart';
import '../../../mentor/sessions/presentation/mentor_sessions_page.dart';
import '../../../mentor/sessions/presentation/schedule_session_sheet.dart';
import '../../../mentor/sessions/presentation/meeting_launcher.dart';
import '../../../mentor/sessions/presentation/session_detail_page.dart';
import '../../../mentor/sessions/domain/session_model.dart';
import '../../../messaging/data/temporary_contacts.dart';
import '../../../messaging/presentation/contact_picker.dart';
import '../../../progress/data/progress_repository.dart';

final _userNameProvider = FutureProvider.autoDispose((ref) async {
  final storage = ref.watch(secureStorageProvider);
  return (await storage.read(StorageKeys.userName)) ?? 'there';
});

({String cycleName, String thematicAreaName}) _resolveAssignmentMeta(
  WidgetRef ref, {
  CurriculumProgress? curriculum,
  List<ResourceAssignmentRecord> records = const [],
}) {
  final assignments = ref.watch(mentorAssignmentsProvider).value ?? const [];
  final cycleMapLookup =
      ref.watch(cycleNamesProvider).asData?.value ?? const <int, String>{};
  final thematicMapLookup =
      ref.watch(thematicAreaNamesProvider).asData?.value ??
          const <int, String>{};

  String cycleName = '';
  int? cycleId;
  String thematicAreaName = '';
  int? thematicAreaId;

  for (final a in assignments) {
    if (cycleId == null) {
      final cycleMap = a['cycle'] is Map
          ? a['cycle'] as Map
          : (a['mentorship_cycle'] is Map
              ? a['mentorship_cycle'] as Map
              : null);
      final cycleIdNum =
          (cycleMap?['id'] ?? a['cycle_id'] ?? a['cycleId']) as num?;
      if (cycleIdNum != null) cycleId = cycleIdNum.toInt();

      final rawName = (cycleMap?['name'] ??
              cycleMap?['title'] ??
              a['cycle_name'] ??
              a['cycleName'] ??
              '')
          .toString()
          .trim();
      if (rawName.isNotEmpty) cycleName = rawName;
    }

    if (thematicAreaName.isEmpty) {
      final thematicMap = a['thematic_area'] is Map
          ? a['thematic_area'] as Map
          : (a['thematicArea'] is Map ? a['thematicArea'] as Map : null);
      final tIdNum = (thematicMap?['id'] ??
          a['thematic_area_id'] ??
          a['thematicAreaId']) as num?;
      if (tIdNum != null && thematicAreaId == null) {
        thematicAreaId = tIdNum.toInt();
      }

      thematicAreaName = (thematicMap?['name'] ??
              thematicMap?['title'] ??
              thematicMap?['code'] ??
              a['thematic_area_name'] ??
              a['thematicAreaName'] ??
              '')
          .toString()
          .trim();
    }
  }

  if (cycleId != null &&
      (cycleName.isEmpty ||
          cycleName.startsWith('Cycle ') ||
          cycleName.startsWith('Cycle #'))) {
    final fromMap = cycleMapLookup[cycleId];
    if (fromMap != null && fromMap.isNotEmpty) {
      cycleName = fromMap;
    } else {
      final byId = ref.watch(cycleNameByIdProvider(cycleId)).asData?.value;
      if (byId != null && byId.isNotEmpty) {
        cycleName = byId;
      }
    }
  }

  if (thematicAreaName.isEmpty && thematicAreaId != null) {
    thematicAreaName = thematicMapLookup[thematicAreaId] ?? '';
  }

  if (thematicAreaName.isEmpty) {
    for (final rec in records) {
      final t = rec.resource?.thematicAreaName.trim();
      if (t != null && t.isNotEmpty) {
        thematicAreaName = t;
        break;
      }
    }
  }

  if (thematicAreaName.isEmpty && curriculum != null) {
    final chTitle = curriculum.activeChapter?.title ??
        (curriculum.chapters.isNotEmpty ? curriculum.chapters.first.title : '');
    if (chTitle.isNotEmpty && chTitle != 'Core Curriculum') {
      thematicAreaName = chTitle;
    }
  }

  return (cycleName: cycleName, thematicAreaName: thematicAreaName);
}

class MenteeDashboardPage extends ConsumerStatefulWidget {
  const MenteeDashboardPage({super.key});

  @override
  ConsumerState<MenteeDashboardPage> createState() => _MenteeDashboardPageState();
}

class _MenteeDashboardPageState extends ConsumerState<MenteeDashboardPage> {
  @override
  Widget build(BuildContext context) {
    final name = ref.watch(_userNameProvider);
    final curriculum = ref.watch(curriculumControllerProvider);
    final logbookAsync = ref.watch(menteeLogbookEntriesProvider);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final needsRevisionCount = (logbookAsync.value ?? [])
        .where((e) => e.isNeedsRevision)
        .length;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      drawer: const AppDrawer(),
      appBar: MainAppBar(
        title: 'Mentee',
        titleWidget: name.when(
          data: (n) => Text(
            'Mentee: $n',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          loading: () => const Text(
            'Mentee',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          error: (_, _) => const Text(
            'Mentee',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      body: curriculum.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text('Could not load your progress')),
        data: (data) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(curriculumControllerProvider);
            ref.invalidate(menteeLogbookEntriesProvider);
            ref.invalidate(mentorAssignmentsProvider);
            ref.invalidate(cycleNamesProvider);
            ref.invalidate(thematicAreaNamesProvider);
            ref.invalidate(myResourcesProvider);
            ref.invalidate(menteeSessionsProvider);
          },
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              // 1. WELCOME HERO CARD
              _WelcomeHeroCard(
                name: name.value ?? 'there',
                curriculum: data,
              ),

              if (needsRevisionCount > 0) ...[
                const SizedBox(height: 12),
                StatCard(
                  label: 'Logbooks Needing Revision',
                  value: '$needsRevisionCount',
                  icon: Icons.menu_book_outlined,
                  iconColor: AppColors.warning,
                  accentColor: AppColors.warning,
                  onTap: () => context.push(AppRoutes.menteeLogbook),
                ),
              ],
              const SizedBox(height: 16),

              // 2. KEY METRICS GRID (Display cards)
              const _MetricsGrid(),

              const SizedBox(height: 24),

            // 3. TODAY'S SCHEDULE
            const _MenteeTodayScheduleSection(),

            const SizedBox(height: 24),

            // 4. RECENT ACTIVITY
            const _MenteeRecentActivitySection(),

            const SizedBox(height: 24),

            // 5. CLINICAL SUPPORT & SIMULATION
            Text(
              'CLINICAL SUPPORT & SIMULATION',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: isDark ? AppColors.darkTextSecondary : const Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 12),
            const _MentorPreceptorCard(),
            const SizedBox(height: 12),
            const _HandbookResourceCard(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    ),
  );
}
}

// -------------------------------------------------------------
// 1. WELCOME HERO CARD
// -------------------------------------------------------------
class _WelcomeHeroCard extends ConsumerWidget {
  const _WelcomeHeroCard({
    required this.name,
    required this.curriculum,
  });

  final String name;
  final CurriculumProgress curriculum;

  static String _timeGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeChapter = curriculum.activeChapter;
    final activeModule = curriculum.activeModule;

    final resourcesAsync = ref.watch(myResourcesProvider);
    final records = resourcesAsync.value ?? [];

    final meta = _resolveAssignmentMeta(
      ref,
      curriculum: curriculum,
      records: records,
    );
    final cycleName = meta.cycleName;
    final thematicAreaName = meta.thematicAreaName;

    final tagLabel = thematicAreaName.isNotEmpty
        ? thematicAreaName
        : 'Clinical Mentorship';

    // Resolve current active resource or pre-exam objective
    final targetModuleNum = activeModule?.number;

    ResourceAssignmentRecord? currentRecord;
    if (targetModuleNum != null) {
      for (final r in records) {
        if (!r.isRevoked && !r.isCompleted && r.resource != null && r.resource!.moduleId == targetModuleNum) {
          currentRecord = r;
          break;
        }
      }
      if (currentRecord == null) {
        for (final r in records) {
          if (!r.isRevoked && r.resource != null && r.resource!.moduleId == targetModuleNum) {
            currentRecord = r;
            break;
          }
        }
      }
    }
    if (currentRecord == null) {
      for (final r in records) {
        if (!r.isRevoked && !r.isCompleted && r.resource != null) {
          currentRecord = r;
          break;
        }
      }
    }
    if (currentRecord == null) {
      for (final r in records) {
        if (!r.isRevoked && r.resource != null) {
          currentRecord = r;
          break;
        }
      }
    }

    final String objectiveHeader;
    final String cardTitle;
    final String progressBadge;
    final double progressFraction;
    final IconData typeIcon;
    final String typeLabel;
    final IconData statusIcon;
    final String statusText;
    final String actionButtonLabel;

    final rec = currentRecord;
    if (rec != null && rec.resource != null) {
      final res = rec.resource!;
      objectiveHeader = activeModule != null
          ? 'CURRENT RESOURCE • MODULE ${activeModule.number}'
          : 'CURRENT RESOURCE';
      cardTitle = res.title;

      if (rec.isCompleted) {
        progressBadge = '100%';
        progressFraction = 1.0;
        statusIcon = Icons.check_circle;
        statusText = 'Completed';
        actionButtonLabel = 'Review Material';
      } else {
        final pct = activeModule != null && activeModule.percent > 0
            ? activeModule.percent
            : curriculum.curriculumPercent;
        progressBadge = pct > 0 ? '${pct.toStringAsFixed(0)}%' : 'In Progress';
        progressFraction = (pct / 100).clamp(0.0, 1.0);
        statusIcon = Icons.timelapse;
        statusText = 'Active Learning';
        actionButtonLabel = 'Resume Material';
      }

      if (res.isPdf) {
        typeIcon = Icons.picture_as_pdf_outlined;
        typeLabel = res.category == ResourceCategory.participantManual
            ? 'Participant Manual'
            : 'Clinical Guide (PDF)';
      } else if (res.isMedia) {
        typeIcon = res.kind == ResourceKind.video
            ? Icons.play_circle_outline
            : Icons.headphones_outlined;
        typeLabel = res.kind == ResourceKind.video ? 'Video Demo' : 'Audio Guide';
      } else {
        typeIcon = Icons.menu_book_outlined;
        typeLabel = 'Study Material';
      }
    } else {
      // No assigned materials yet
      objectiveHeader = 'LEARNING RESOURCES';
      cardTitle = 'No learning resources assigned yet';
      progressBadge = 'Pending';
      progressFraction = 0.0;
      typeIcon = Icons.folder_open_outlined;
      typeLabel = 'Assigned Materials';
      statusIcon = Icons.hourglass_empty;
      statusText = 'Awaiting Mentor';
      actionButtonLabel = 'Browse Resources';
    }

    return Container(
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
          // Top row tag and icon
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.circle, size: 7, color: Color(0xFFFACC15)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          tagLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.medical_services_outlined,
                color: Colors.white38,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Greeting & Active Cycle / Chapter subtitle
          Text(
            _timeGreeting(),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${curriculum.curriculumPercent > 0 ? "Welcome back" : "Welcome"}, $name!',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          if (cycleName.isNotEmpty || activeChapter != null)
            Text(
              cycleName.isNotEmpty
                  ? cycleName
                  : 'Chapter ${activeChapter!.number}: ${activeChapter.title}',
              style: const TextStyle(
                fontSize: 12.5,
                color: Colors.white70,
              ),
            ),
          const SizedBox(height: 16),

          // Inner Next Up card (Actual current resource or pre-exam)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        objectiveHeader,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFACC15),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        progressBadge,
                        style: const TextStyle(
                          color: Color(0xFFFACC15),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  cardTitle,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progressFraction,
                    minHeight: 5,
                    backgroundColor: Colors.white24,
                    valueColor:
                        const AlwaysStoppedAnimation(Color(0xFFFACC15)),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(typeIcon, size: 13, color: Colors.white70),
                        const SizedBox(width: 4),
                        Text(
                          typeLabel,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 13, color: Colors.white70),
                        const SizedBox(width: 4),
                        Text(
                          statusText,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Bottom action button
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFACC15),
                foregroundColor: const Color(0xFF1F2937),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () {
                if (rec != null) {
                  LearningFlowNavigator.resume(
                    context,
                    ref,
                    moduleId: rec.resource?.moduleId,
                  );
                } else {
                  context.push(AppRoutes.menteeResources);
                }
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.play_arrow,
                      size: 20, color: Color(0xFF1F2937)),
                  const SizedBox(width: 6),
                  Text(
                    actionButtonLabel,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 2. METRICS GRID (2x2)
// -------------------------------------------------------------
class _MetricsGrid extends ConsumerWidget {
  const _MetricsGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logbookEntries = ref.watch(menteeLogbookEntriesProvider).value ?? [];
    final resources = ref.watch(myResourcesProvider).value ?? [];
    final sessions = ref.watch(menteeSessionsProvider).value ?? [];
    final meta = _resolveAssignmentMeta(ref, records: resources);
    final cycleName = meta.cycleName;

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'Clinical Logbook',
                  value: '${logbookEntries.length}',
                  icon: Icons.menu_book_outlined,
                  iconColor: AppColors.primary,
                  badgeBg: AppColors.primary.withValues(alpha: 0.12),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  label: 'Learning Materials',
                  value: '${resources.length}',
                  icon: Icons.folder_open_outlined,
                  iconColor: const Color(0xFF2563EB),
                  badgeBg: const Color(0xFF2563EB).withValues(alpha: 0.12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'Mentoring Sessions',
                  value: '${sessions.length}',
                  icon: Icons.calendar_today_outlined,
                  iconColor: const Color(0xFFD97706),
                  badgeBg: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  label: 'Mentorship Cycle',
                  value: cycleName.isNotEmpty ? cycleName : '—',
                  icon: Icons.school_outlined,
                  iconColor: const Color(0xFF16A34A),
                  badgeBg: const Color(0xFF16A34A).withValues(alpha: 0.12),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.badgeBg,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color badgeBg;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkSurface : Colors.white;
    final border = isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1.0),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 3.5,
              child: Container(color: iconColor),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(icon, size: 18, color: iconColor),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            value,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : const Color(0xFF111827),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : const Color(0xFF4B5563),
                      height: 1.25,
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

// -------------------------------------------------------------
// 4. CLINICAL SUPPORT & SIMULATION CARDS
// -------------------------------------------------------------
class _MentorPreceptorCard extends ConsumerWidget {
  const _MentorPreceptorCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mentors = ref.watch(mentorContactsProvider);
    final mentor = mentors.isNotEmpty ? mentors.first : null;
    final mentorName = mentor?.fullName ?? 'Assigned Mentor';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Text(
                  mentorName.isNotEmpty ? mentorName[0].toUpperCase() : 'M',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: isDark ? AppColors.primaryLight : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            mentorName,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppColors.darkTextPrimary : const Color(0xFF1F2937),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.check_circle,
                          size: 15,
                          color: Color(0xFF16A34A),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mentor != null
                          ? (mentor.role.isNotEmpty ? mentor.role : 'Mentor')
                          : 'No mentor assigned yet',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.darkTextSecondary : const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: isDark ? AppColors.darkBorder : const Color(0xFFD1D5DB)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: () {
                    if (mentor != null) {
                      openChatWith(context, ref, mentor);
                    } else {
                      context.go(AppRoutes.menteeMessages);
                    }
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.chat_bubble_outline,
                          size: 16, color: isDark ? AppColors.darkTextPrimary : const Color(0xFF1F2937)),
                      const SizedBox(width: 8),
                      Text(
                        'Message',
                        style: TextStyle(
                          color: isDark ? AppColors.darkTextPrimary : const Color(0xFF1F2937),
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: () async {
                    await ScheduleSessionSheet.show(
                      context,
                      menteeName: mentor?.fullName,
                    );
                    ref.invalidate(menteeSessionsProvider);
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.calendar_today_outlined,
                          size: 16, color: Colors.white),
                      SizedBox(width: 8),
                      Text(
                        'Schedule 1-on-1',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenteeTodayScheduleSection extends ConsumerWidget {
  const _MenteeTodayScheduleSection();

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _formatTime(DateTime dt) {
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  static String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sessionsAsync = ref.watch(menteeSessionsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Today's Schedule",
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ) ??
                  TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AppColors.darkTextPrimary : const Color(0xFF111827),
                  ),
            ),
            InkWell(
              onTap: () async {
                await ScheduleSessionSheet.show(context);
                ref.invalidate(menteeSessionsProvider);
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.add_circle_outline_rounded,
                        size: 14, color: AppColors.primary),
                    SizedBox(width: 4),
                    Text(
                      'Book 1-on-1',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        sessionsAsync.when(
          loading: () => Container(
            height: 70,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB),
              ),
            ),
            child: const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (_, _) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No sessions scheduled for today.',
              style: TextStyle(
                color: isDark ? AppColors.darkTextSecondary : Colors.grey.shade600,
                fontSize: 13,
              ),
            ),
          ),
          data: (sessions) {
            final now = DateTime.now();
            final active =
                sessions.where((s) => !s.isCancelled && !s.isCompleted).toList();
            final todaySessions = active
                .where((s) => _sameDay(s.scheduledStartTime.toLocal(), now))
                .toList()
              ..sort((a, b) => a.scheduledStartTime.compareTo(b.scheduledStartTime));

            if (todaySessions.isNotEmpty) {
              return Column(
                children: [
                  for (final s in todaySessions)
                    _MenteeScheduleCard(
                      session: s,
                      timeLabel:
                          '${_formatTime(s.scheduledStartTime.toLocal())} (${s.durationMinutes}m)',
                      isToday: true,
                    ),
                ],
              );
            }

            final nextUpcoming = active
                .where((s) => s.scheduledStartTime.toLocal().isAfter(now))
                .toList()
              ..sort((a, b) => a.scheduledStartTime.compareTo(b.scheduledStartTime));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    'No sessions scheduled for today.',
                    style: TextStyle(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : Colors.grey.shade600,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (nextUpcoming.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _MenteeScheduleCard(
                    session: nextUpcoming.first,
                    timeLabel:
                        'Upcoming: ${_formatDate(nextUpcoming.first.scheduledStartTime.toLocal())} at ${_formatTime(nextUpcoming.first.scheduledStartTime.toLocal())} (${nextUpcoming.first.durationMinutes}m)',
                    isToday: false,
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MenteeScheduleCard extends ConsumerWidget {
  const _MenteeScheduleCard({
    required this.session,
    required this.timeLabel,
    required this.isToday,
  });

  final SessionModel session;
  final String timeLabel;
  final bool isToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final title = session.sessionGoals?.isNotEmpty == true
        ? session.sessionGoals!
        : (session.mentorName != null
            ? 'Mentoring with ${session.mentorName}'
            : 'Clinical Supervision Session');

    final subtitle = session.isVirtual
        ? (session.mentorName != null
            ? 'Virtual session • Mentor: ${session.mentorName}'
            : 'Virtual session')
        : (session.mentorName != null
            ? '${session.location ?? 'In-person visit'} • Mentor: ${session.mentorName}'
            : (session.location ?? 'In-person facility visit'));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => SessionDetailPage(session: session),
          ));
        },
        borderRadius: BorderRadius.circular(16),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      timeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? AppColors.pageIndicator : const Color(0xFFB45309),
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7.5, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isToday
                          ? AppColors.primary.withValues(alpha: 0.12)
                          : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isToday ? 'TODAY' : 'UPCOMING',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color:
                            isToday ? AppColors.primary : const Color(0xFF92400E),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: isDark
                        ? AppColors.darkElevatedSurface
                        : (isToday
                            ? AppColors.primary.withValues(alpha: 0.1)
                            : const Color(0xFFF3F4F6)),
                    child: session.isVirtual
                        ? Icon(
                            Icons.videocam_outlined,
                            color: isDark
                                ? AppColors.pageIndicator
                                : AppColors.primary,
                          )
                        : Icon(
                            Icons.person,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.primary,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : const Color(0xFF1F2937),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : Colors.grey.shade600,
                            fontSize: 12.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: Color(0xFF9CA3AF), size: 20),
                ],
              ),
              const SizedBox(height: 12),
              session.isVirtual
                  ? SizedBox(
                      width: double.infinity,
                      child: AppButton(
                        label: 'Join Session (Video)',
                        icon: const Icon(Icons.videocam_rounded, size: 18),
                        onPressed: () {
                          launchJitsiMeeting(
                            context: context,
                            ref: ref,
                            sessionId: session.id,
                            sessionTitle: title,
                            fallbackUrl: session.location != null &&
                                    session.location!.startsWith('http')
                                ? session.location
                                : null,
                          );
                        },
                      ),
                    )
                  : SizedBox(
                      width: double.infinity,
                      child: AppButton(
                        label: 'Session Details',
                        variant: AppButtonVariant.secondary,
                        icon: const Icon(Icons.info_outline, size: 16),
                        onPressed: () {
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                SessionDetailPage(session: session),
                          ));
                        },
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HandbookResourceCard extends StatelessWidget {
  const _HandbookResourceCard();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkElevatedSurface : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.folder_open_outlined,
              color: isDark ? AppColors.pageIndicator : const Color(0xFF1D4ED8),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Clinical Learning Resources',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AppColors.darkTextPrimary : const Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Browse guidelines, protocols, and reference materials',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? AppColors.darkTextSecondary : const Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => context.go(AppRoutes.menteeResources),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Text(
                    'Open',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 11,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// RECENT ACTIVITY SECTION FOR MENTEE
// -------------------------------------------------------------
class _MenteeRecentActivitySection extends ConsumerStatefulWidget {
  const _MenteeRecentActivitySection();

  @override
  ConsumerState<_MenteeRecentActivitySection> createState() =>
      _MenteeRecentActivitySectionState();
}

class _MenteeRecentActivitySectionState
    extends ConsumerState<_MenteeRecentActivitySection> {
  int _daysFilter = 0; // 0 = All time, 1 = Today, 3 = Last 3 days, 7 = Last 7 days, 30 = Last 30 days

  PopupMenuItem<int> _filterMenuItem(int days, String label) {
    final isSelected = _daysFilter == days;
    return PopupMenuItem<int>(
      value: days,
      child: Row(
        children: [
          Icon(
            isSelected ? Icons.check_circle : Icons.circle_outlined,
            size: 16,
            color: isSelected ? AppColors.primary : Colors.grey,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? AppColors.primary : null,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activitiesAsync = ref.watch(menteeRecentActivityProvider);
    final allItems = activitiesAsync.value ?? const <MenteeActivityItem>[];
    final now = DateTime.now();

    final filtered = _daysFilter == 0
        ? allItems
        : allItems.where((item) {
            final diff = now.difference(item.timestamp).inDays;
            if (_daysFilter == 1) {
              return item.timestamp.year == now.year &&
                  item.timestamp.month == now.month &&
                  item.timestamp.day == now.day;
            }
            return diff <= _daysFilter;
          }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recent Activity',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : const Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Logbook status, assigned modules & assessments',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : const Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<int>(
              tooltip: 'Filter by days',
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: isDark
                      ? (_daysFilter > 0
                          ? AppColors.primary.withValues(alpha: 0.25)
                          : AppColors.darkElevatedSurface)
                      : (_daysFilter > 0
                          ? AppColors.primary.withValues(alpha: 0.12)
                          : Colors.grey.shade100),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _daysFilter > 0
                        ? AppColors.primary
                        : (isDark
                            ? AppColors.darkBorder
                            : Colors.grey.shade300),
                  ),
                ),
                child: Icon(
                  Icons.filter_list_rounded,
                  size: 18,
                  color: _daysFilter > 0
                      ? AppColors.primary
                      : (isDark ? Colors.white70 : Colors.grey.shade700),
                ),
              ),
              onSelected: (val) => setState(() => _daysFilter = val),
              itemBuilder: (_) => [
                _filterMenuItem(0, 'All time'),
                _filterMenuItem(1, 'Today'),
                _filterMenuItem(3, 'Last 3 days'),
                _filterMenuItem(7, 'Last 7 days'),
                _filterMenuItem(30, 'Last 30 days'),
              ],
            ),
          ],
        ),
        if (_daysFilter > 0) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _daysFilter == 1
                          ? 'Showing: Today'
                          : 'Showing: Last $_daysFilter days',
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: () => setState(() => _daysFilter = 0),
                      child: const Icon(Icons.close,
                          size: 13, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkElevatedSurface : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: isDark
                      ? AppColors.darkBorder
                      : const Color(0xFFE5E7EB)),
            ),
            child: Column(
              children: [
                Icon(Icons.history_outlined,
                    size: 36, color: Colors.grey.shade400),
                const SizedBox(height: 10),
                Text(
                  _daysFilter > 0
                      ? 'No activity recorded in ${_daysFilter == 1 ? "the last 24 hours" : "the last $_daysFilter days"}.'
                      : 'No recent activity yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkElevatedSurface : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: isDark
                      ? AppColors.darkBorder
                      : const Color(0xFFE5E7EB)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: filtered.length > 5 ? 5 : filtered.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                color: isDark
                    ? AppColors.darkBorder
                    : const Color(0xFFF3F4F6),
              ),
              itemBuilder: (context, index) {
                final item = filtered[index];
                return _MenteeActivityTile(item: item);
              },
            ),
          ),
      ],
    );
  }
}

class _MenteeActivityTile extends ConsumerWidget {
  const _MenteeActivityTile({required this.item});
  final MenteeActivityItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: () => onMenteeActivityTap(context, ref, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isDark
                    ? item.iconColor.withValues(alpha: 0.18)
                    : item.iconBgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, color: item.iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : const Color(0xFF1F2937),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        item.timeAgo(),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : const Color(0xFF4B5563),
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? item.tagColor.withValues(alpha: 0.2)
                          : item.tagBgColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item.tag,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : item.tagColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded,
                size: 18, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }
}
