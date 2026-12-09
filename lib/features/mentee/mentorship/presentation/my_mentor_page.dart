import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_drawer.dart';
import '../../../../core/widgets/main_app_bar.dart';
import '../../../messaging/data/temporary_contacts.dart';
import '../../../messaging/domain/message_models.dart';
import '../../../messaging/presentation/contact_picker.dart';
import '../../../messaging/presentation/messaging_widgets.dart';
import '../../../mentor/sessions/domain/session_model.dart';
import '../../../mentor/sessions/presentation/mentor_sessions_page.dart';
import '../../../mentor/sessions/presentation/schedule_session_sheet.dart';
import '../data/mentee_mentor_assignments_provider.dart';

String _fmtDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

class MyMentorPage extends ConsumerStatefulWidget {
  const MyMentorPage({super.key});

  @override
  ConsumerState<MyMentorPage> createState() => _MyMentorPageState();
}

class _MyMentorPageState extends ConsumerState<MyMentorPage> {
  int _selectedTab = 0; // 0 = Upcoming, 1 = Past & Completed
  int? _selectedMentorId; // null = All Mentors

  Future<void> _refresh() async {
    ref.invalidate(menteeMentorAssignmentsProvider);
    ref.invalidate(contactsApiProvider);
    ref.invalidate(menteeSessionsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final assignmentsAsync = ref.watch(menteeMentorAssignmentsProvider);
    final fallbackContacts = ref.watch(mentorContactsProvider);
    final sessionsAsync = ref.watch(menteeSessionsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;

    final assignments = assignmentsAsync.value ??
        [
          for (final c in fallbackContacts)
            MenteeMentorAssignment(
              mentorId: c.id,
              mentorName: c.fullName,
              mentorEmail: c.email,
              messageUser: c,
            ),
        ];

    // Unique mentors for the top selector chips when there are 2+ mentors.
    final uniqueMentors = <int, String>{
      for (final a in assignments) a.mentorId: a.mentorName,
    };

    final visibleAssignments = _selectedMentorId == null
        ? assignments
        : [
            for (final a in assignments)
              if (a.mentorId == _selectedMentorId) a,
          ];

    final isLoading =
        assignmentsAsync.isLoading && assignments.isEmpty;
    final sessionsCount = sessionsAsync.value?.length ?? 0;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        drawer: const AppDrawer(),
        appBar: const MainAppBar(title: 'My Mentor'),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'mentee_sessions_fab',
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('Schedule Session'),
          onPressed: () async {
            await ScheduleSessionSheet.show(context);
            ref.invalidate(menteeSessionsProvider);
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
                  tabs: [
                    Tab(
                      icon: const Icon(Icons.people_outline, size: 19),
                      text: 'My Mentors (${uniqueMentors.length})',
                    ),
                    Tab(
                      icon: const Icon(Icons.event_note_outlined, size: 19),
                      text: 'Sessions ($sessionsCount)',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    // TAB 1: MY MENTORS (selector + details, cycle, thematic area)
                    RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (uniqueMentors.length > 1) ...[
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  ChoiceChip(
                                    label: Text(
                                        'All (${uniqueMentors.length})'),
                                    selected: _selectedMentorId == null,
                                    onSelected: (_) => setState(
                                        () => _selectedMentorId = null),
                                  ),
                                  const SizedBox(width: 8),
                                  for (final e in uniqueMentors.entries) ...[
                                    ChoiceChip(
                                      label: Text(e.value),
                                      selected: _selectedMentorId == e.key,
                                      onSelected: (_) => setState(
                                          () => _selectedMentorId = e.key),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (isLoading)
                            const Padding(
                              padding: EdgeInsets.only(top: 40),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (visibleAssignments.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 40),
                              child: Center(
                                child: Text(
                                  'No mentor assigned yet.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          else
                            for (final a in visibleAssignments) ...[
                              _MentorAssignmentCard(
                                assignment: a,
                                isDark: isDark,
                                muted: muted,
                                onSchedule: () async {
                                  await ScheduleSessionSheet.show(context);
                                  ref.invalidate(menteeSessionsProvider);
                                },
                                onMessage: () {
                                  final user = a.messageUser ??
                                      MessageUser(
                                        id: a.mentorId,
                                        fullName: a.mentorName,
                                        role: 'mentor',
                                        email: a.mentorEmail ?? '',
                                      );
                                  openChatWith(context, ref, user);
                                },
                              ),
                              const SizedBox(height: 12),
                            ],
                        ],
                      ),
                    ),

                    // TAB 2: CLINICAL SESSIONS
                    RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (uniqueMentors.length > 1) ...[
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  ChoiceChip(
                                    label: const Text('All Mentors'),
                                    selected: _selectedMentorId == null,
                                    onSelected: (_) => setState(
                                        () => _selectedMentorId = null),
                                  ),
                                  const SizedBox(width: 8),
                                  for (final e in uniqueMentors.entries) ...[
                                    ChoiceChip(
                                      label: Text(e.value),
                                      selected: _selectedMentorId == e.key,
                                      onSelected: (_) => setState(
                                          () => _selectedMentorId = e.key),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          _buildSessionsBody(
                              sessionsAsync, isDark, muted),
                        ],
                      ),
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

  Widget _buildSessionsBody(
    AsyncValue<List<SessionModel>> sessionsAsync,
    bool isDark,
    Color muted,
  ) {
    return sessionsAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (e, _) => AppCard(
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: Colors.orange),
            const SizedBox(width: 12),
            const Expanded(child: Text('Could not load sessions.')),
            TextButton(
              onPressed: () => ref.invalidate(menteeSessionsProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (allSessions) {
        final sessions = _selectedMentorId == null
            ? allSessions
            : [
                for (final s in allSessions)
                  if (s.mentorId == _selectedMentorId) s,
              ];
        final now = DateTime.now();
        final cutoff = now.subtract(const Duration(hours: 1));

        final upcoming = sessions.where((s) {
          return !s.isCancelled &&
              !s.isCompleted &&
              (s.scheduledStartTime.isAfter(cutoff) || s.isInProgress);
        }).toList()
          ..sort((a, b) =>
              a.scheduledStartTime.compareTo(b.scheduledStartTime));

        final past = sessions.where((s) {
          return s.isCompleted ||
              s.isCancelled ||
              s.scheduledStartTime.isBefore(cutoff);
        }).toList()
          ..sort((a, b) =>
              b.scheduledStartTime.compareTo(a.scheduledStartTime));

        final filtered = _selectedTab == 0 ? upcoming : past;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(12),
                border: isDark ? Border.all(color: AppColors.darkBorder) : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildTabButton(
                      upcoming.isNotEmpty
                          ? 'Upcoming (${upcoming.length})'
                          : 'Upcoming',
                      0,
                      isDark,
                    ),
                  ),
                  Expanded(
                    child: _buildTabButton(
                      past.isNotEmpty ? 'Past (${past.length})' : 'Past',
                      1,
                      isDark,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (filtered.isEmpty)
              AppCard(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          _selectedTab == 0
                              ? Icons.event_available_outlined
                              : Icons.history_outlined,
                          size: 48,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : Colors.grey.shade400,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _selectedTab == 0
                              ? 'No upcoming sessions'
                              : 'No past sessions found',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : Colors.grey.shade800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _selectedTab == 0
                              ? 'Tap "Schedule" on your mentor card to request a session.'
                              : 'Completed mentoring sessions will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              for (final s in filtered)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SessionCard(
                    session: s,
                    isMenteeView: true,
                    onReschedule: _selectedTab == 0
                        ? () async {
                            await ScheduleSessionSheet.show(
                              context,
                              menteeName: s.menteeName,
                              menteeId: s.menteeId,
                              assignmentId: s.assignmentId,
                              rescheduleSession: s,
                            );
                            ref.invalidate(menteeSessionsProvider);
                          }
                        : null,
                  ),
                ),
          ],
        );
      },
    );
  }

  Widget _buildTabButton(String label, int index, bool isDark) {
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? AppColors.primary : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected
                  ? (isDark ? Colors.white : AppColors.primary)
                  : (isDark
                      ? AppColors.darkTextSecondary
                      : Colors.grey.shade700),
            ),
          ),
        ),
      ),
    );
  }
}

class _MentorAssignmentCard extends StatelessWidget {
  const _MentorAssignmentCard({
    required this.assignment,
    required this.isDark,
    required this.muted,
    required this.onSchedule,
    required this.onMessage,
  });

  final MenteeMentorAssignment assignment;
  final bool isDark;
  final Color muted;
  final VoidCallback onSchedule;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    final user = assignment.messageUser ??
        MessageUser(
          id: assignment.mentorId,
          fullName: assignment.mentorName,
          role: 'mentor',
          email: assignment.mentorEmail ?? '',
        );

    final dateRange =
        (assignment.cycleStartDate != null || assignment.cycleEndDate != null)
            ? [
                if (assignment.cycleStartDate != null)
                  _fmtDate(assignment.cycleStartDate!),
                if (assignment.cycleEndDate != null)
                  _fmtDate(assignment.cycleEndDate!),
              ].join(' – ')
            : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(user: user, radius: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      assignment.mentorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    if (assignment.mentorEmail?.isNotEmpty == true)
                      Text(
                        assignment.mentorEmail!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    if (assignment.mentorPhone?.isNotEmpty == true)
                      Text(
                        assignment.mentorPhone!,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  assignment.status.isNotEmpty
                      ? '${assignment.status[0].toUpperCase()}${assignment.status.substring(1)}'
                      : 'Assigned',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          if (assignment.thematicAreaName?.isNotEmpty == true ||
              assignment.cycleName?.isNotEmpty == true ||
              assignment.facilityName?.isNotEmpty == true ||
              dateRange != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurface
                    : AppColors.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (assignment.thematicAreaName?.isNotEmpty == true)
                    _DetailLine(
                      icon: Icons.school_outlined,
                      value: assignment.thematicAreaName!,
                      muted: muted,
                    ),
                  if (assignment.cycleName?.isNotEmpty == true)
                    _DetailLine(
                      icon: Icons.loop_rounded,
                      label: 'Cycle',
                      value: assignment.cycleName!,
                      muted: muted,
                    ),
                  if (dateRange != null)
                    _DetailLine(
                      icon: Icons.calendar_today_outlined,
                      label: 'Cycle Dates',
                      value: dateRange,
                      muted: muted,
                    ),
                  if (assignment.facilityName?.isNotEmpty == true)
                    _DetailLine(
                      icon: Icons.local_hospital_outlined,
                      label: 'Facility',
                      value: assignment.facilityName!,
                      muted: muted,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Schedule',
                  onPressed: onSchedule,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: 'Message',
                  variant: AppButtonVariant.secondary,
                  onPressed: onMessage,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.icon,
    this.label,
    required this.value,
    required this.muted,
  });

  final IconData icon;
  final String? label;
  final String value;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 8),
          if (label != null && label!.isNotEmpty)
            Text(
              '$label: ',
              style: TextStyle(
                fontSize: 12.5,
                color: muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
