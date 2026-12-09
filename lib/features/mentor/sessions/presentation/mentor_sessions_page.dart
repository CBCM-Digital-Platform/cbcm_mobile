import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/storage/secure_storage_provider.dart';
import '../../../../core/storage/storage_keys.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_drawer.dart';
import '../../../../core/widgets/main_app_bar.dart';
import '../../../mentor/mentees/data/assigned_mentees_provider.dart';
import '../data/sessions_repository_provider.dart';
import '../domain/session_model.dart';
import 'meeting_launcher.dart';
import 'schedule_session_sheet.dart';
import 'session_detail_page.dart';

final mentorSessionsProvider =
    FutureProvider.autoDispose<List<SessionModel>>((ref) async {
  final storage = ref.watch(secureStorageProvider);
  final mentorIdStr = await storage.read(StorageKeys.userId);
  final mentorId = int.tryParse(mentorIdStr ?? '');
  final repo = ref.watch(sessionsRepositoryProvider);
  return repo.getSessions(mentorId: mentorId);
});

final menteeSessionsProvider =
    FutureProvider.autoDispose<List<SessionModel>>((ref) async {
  final storage = ref.watch(secureStorageProvider);
  final menteeIdStr = await storage.read(StorageKeys.userId);
  final menteeId = int.tryParse(menteeIdStr ?? '');
  final repo = ref.watch(sessionsRepositoryProvider);
  return repo.getSessions(menteeId: menteeId);
});

class MentorSessionsPage extends ConsumerStatefulWidget {
  const MentorSessionsPage({super.key});

  @override
  ConsumerState<MentorSessionsPage> createState() => _MentorSessionsPageState();
}

class _MentorSessionsPageState extends ConsumerState<MentorSessionsPage> {
  int? _selectedMenteeId; // null = All Mentees

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(mentorSessionsProvider);
    final menteesAsync = ref.watch(assignedMenteesProvider);
    final mentees = menteesAsync.value ?? const <AssignedMentee>[];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;

    final menteeMap = <int, String>{
      for (final m in mentees) m.id: m.fullName,
    };
    for (final s in sessionsAsync.value ?? const <SessionModel>[]) {
      final name = s.menteeName;
      if (name != null &&
          name.isNotEmpty &&
          !menteeMap.containsKey(s.menteeId)) {
        menteeMap[s.menteeId] = name;
      }
    }

    Future<void> refresh() async {
      ref.invalidate(mentorSessionsProvider);
      ref.invalidate(assignedMenteesProvider);
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        drawer: const AppDrawer(),
        appBar: const MainAppBar(title: 'Clinical Sessions'),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'mentor_sessions_fab',
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('Schedule Session'),
          onPressed: () async {
            await ScheduleSessionSheet.show(
              context,
              menteeId: _selectedMenteeId,
              menteeName: _selectedMenteeId != null
                  ? menteeMap[_selectedMenteeId!]
                  : null,
            );
            ref.invalidate(mentorSessionsProvider);
          },
        ),
        body: SafeArea(
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? AppColors.darkBorder
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                ),
                child: TabBar(
                  indicatorColor: AppColors.primary,
                  indicatorWeight: 3,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: muted,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                  tabs: const [
                    Tab(
                      icon: Icon(Icons.event_available_outlined, size: 19),
                      text: 'Upcoming',
                    ),
                    Tab(
                      icon: Icon(Icons.history_outlined, size: 19),
                      text: 'Past & Completed',
                    ),
                  ],
                ),
              ),
              if (menteeMap.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text('All Mentees (${menteeMap.length})'),
                          selected: _selectedMenteeId == null,
                          onSelected: (_) =>
                              setState(() => _selectedMenteeId = null),
                        ),
                        const SizedBox(width: 8),
                        for (final e in menteeMap.entries) ...[
                          ChoiceChip(
                            label: Text(e.value),
                            selected: _selectedMenteeId == e.key,
                            onSelected: (_) =>
                                setState(() => _selectedMenteeId = e.key),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: TabBarView(
                  children: [
                    _buildSessionsList(
                      sessionsAsync,
                      upcomingOnly: true,
                      isDark: isDark,
                      onRefresh: refresh,
                    ),
                    _buildSessionsList(
                      sessionsAsync,
                      upcomingOnly: false,
                      isDark: isDark,
                      onRefresh: refresh,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSessionsList(
    AsyncValue<List<SessionModel>> sessionsAsync, {
    required bool upcomingOnly,
    required bool isDark,
    required Future<void> Function() onRefresh,
  }) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 80),
            Center(
              child: Column(
                children: [
                  const Text('Could not load sessions'),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => ref.invalidate(mentorSessionsProvider),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ],
        ),
        data: (allSessions) {
          final now = DateTime.now();
          final cutoff = now.subtract(const Duration(hours: 1));
          final sessions = _selectedMenteeId == null
              ? allSessions
              : [
                  for (final s in allSessions)
                    if (s.menteeId == _selectedMenteeId) s,
                ];
          final filtered = sessions.where((s) {
            if (upcomingOnly) {
              return !s.isCancelled &&
                  !s.isCompleted &&
                  (s.scheduledStartTime.isAfter(cutoff) || s.isInProgress);
            }
            return s.isCompleted ||
                s.isCancelled ||
                s.scheduledStartTime.isBefore(cutoff);
          }).toList();

          if (filtered.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 60),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      upcomingOnly
                          ? Icons.event_available_outlined
                          : Icons.history_outlined,
                      size: 54,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      upcomingOnly
                          ? 'No upcoming sessions'
                          : 'No past sessions found',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      upcomingOnly
                          ? 'Tap "+ Schedule Session" below to set up supervision.'
                          : 'Completed sessions will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : Colors.grey.shade600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            );
          }

          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final session = filtered[index];
              return SessionCard(
                session: session,
                onReschedule: upcomingOnly
                    ? () async {
                        await ScheduleSessionSheet.show(
                          context,
                          menteeName: session.menteeName,
                          menteeId: session.menteeId,
                          assignmentId: session.assignmentId,
                          rescheduleSession: session,
                        );
                        ref.invalidate(mentorSessionsProvider);
                      }
                    : null,
              );
            },
          );
        },
      ),
    );
  }
}

class SessionCard extends ConsumerWidget {
  const SessionCard({
    super.key,
    required this.session,
    this.onReschedule,
    this.isMenteeView = false,
  });

  final SessionModel session;
  final VoidCallback? onReschedule;
  final bool isMenteeView;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isVirtual = session.isVirtual;
    final partnerName = isMenteeView
        ? (session.mentorName ?? 'Mentor')
        : (session.menteeName ?? 'Mentee');
    final roleSubtitle = isMenteeView ? 'Assigned Mentor' : 'Assigned Mentee';

    return AppCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SessionDetailPage(session: session),
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row: Date/Time + Status & Mode chips
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _formatDateTime(session.scheduledStartTime),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.darkTextSecondary : Colors.grey.shade600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (session.isCompleted) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.blue.withValues(alpha: 0.25) : Colors.blue.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle_outline, size: 12, color: isDark ? Colors.lightBlueAccent : Colors.blue.shade700),
                            const SizedBox(width: 3),
                            Text(
                              'Completed',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.lightBlueAccent : Colors.blue.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                    ] else if (session.isCancelled) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.red.withValues(alpha: 0.25) : Colors.red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.cancel_outlined, size: 12, color: isDark ? Colors.redAccent : Colors.red.shade700),
                            const SizedBox(width: 3),
                            Text(
                              'Cancelled',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.redAccent : Colors.red.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                    ] else if (session.isInProgress) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.green.withValues(alpha: 0.25) : Colors.green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.fiber_manual_record, size: 10, color: Colors.green),
                            SizedBox(width: 3),
                            Text(
                              'Live',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.green,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isVirtual
                            ? (isDark ? Colors.teal.withValues(alpha: 0.25) : Colors.teal.withValues(alpha: 0.12))
                            : (isDark ? Colors.orange.withValues(alpha: 0.25) : Colors.orange.withValues(alpha: 0.12)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isVirtual ? Icons.videocam_outlined : Icons.location_on_outlined,
                            size: 13,
                            color: isVirtual ? (isDark ? Colors.tealAccent : Colors.teal) : Colors.orange.shade800,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            isVirtual ? 'Virtual' : 'In-Person',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: isVirtual ? (isDark ? Colors.tealAccent : Colors.teal) : Colors.orange.shade800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Avatar and title
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  child: Icon(Icons.person, color: isDark ? AppColors.primaryLight : AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        partnerName,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        session.sessionGoals != null && session.sessionGoals!.isNotEmpty
                            ? session.sessionGoals!
                            : '$roleSubtitle • ${session.sessionType}',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? AppColors.darkTextSecondary : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            if (session.location != null && session.location!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.pin_drop_outlined,
                      size: 14, color: isDark ? AppColors.darkTextSecondary : Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      session.location!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.darkTextSecondary : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 14),

            // Action buttons
            Row(
              children: [
                if (session.isCompleted)
                  Expanded(
                    child: AppButton(
                      label: 'Session Completed',
                      variant: AppButtonVariant.secondary,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SessionDetailPage(session: session),
                          ),
                        );
                      },
                    ),
                  )
                else if (session.isCancelled)
                  Expanded(
                    child: AppButton(
                      label: 'Cancelled',
                      variant: AppButtonVariant.secondary,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SessionDetailPage(session: session),
                          ),
                        );
                      },
                    ),
                  )
                else if (isVirtual)
                  Expanded(
                    child: AppButton(
                      label: session.isInProgress ? 'Join Live Meeting' : 'Join Meeting',
                      onPressed: () {
                        launchJitsiMeeting(
                          context: context,
                          ref: ref,
                          sessionId: session.id,
                          sessionTitle: partnerName,
                          fallbackUrl: session.location != null &&
                                  session.location!.startsWith('http')
                              ? session.location
                              : null,
                        );
                      },
                    ),
                  )
                else
                  Expanded(
                    child: AppButton(
                      label: 'Clinical Visit',
                      variant: AppButtonVariant.secondary,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SessionDetailPage(session: session),
                          ),
                        );
                      },
                    ),
                  ),
                if (onReschedule != null && !session.isCompleted && !session.isCancelled) ...[
                  const SizedBox(width: 8),
                  AppButton(
                    label: 'Reschedule',
                    variant: AppButtonVariant.secondary,
                    onPressed: onReschedule,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${months[dt.month - 1]} ${dt.day} • ${hour.toString().padLeft(2, '0')}:$minute $period (${session.durationMinutes}m)';
  }
}
