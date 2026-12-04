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

class MyMentorPage extends ConsumerStatefulWidget {
  const MyMentorPage({super.key});

  @override
  ConsumerState<MyMentorPage> createState() => _MyMentorPageState();
}

class _MyMentorPageState extends ConsumerState<MyMentorPage> {
  int _selectedTab = 0; // 0 = Upcoming, 1 = Past & Completed

  @override
  Widget build(BuildContext context) {
    final rawMentors = ref.watch(mentorContactsProvider);
    final fallbackMentor = ref.watch(assignedMentorProvider).value;
    final mentors = rawMentors.isNotEmpty
        ? rawMentors
        : (fallbackMentor != null ? [fallbackMentor] : const <MessageUser>[]);
    final loading = ref.watch(contactsApiProvider).isLoading && mentors.isEmpty;
    final sessionsAsync = ref.watch(menteeSessionsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: const AppDrawer(),
      appBar: const MainAppBar(
        title: 'My Mentor',
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(contactsApiProvider);
            ref.invalidate(assignedMentorProvider);
            ref.invalidate(menteeSessionsProvider);
            await ref
                .read(contactsApiProvider.future)
                .catchError((_) => <MessageUser>[]);
            await ref
                .read(assignedMentorProvider.future)
                .catchError((_) => null);
            await ref
                .read(menteeSessionsProvider.future)
                .catchError((_) => <SessionModel>[]);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              // 1. MENTORS SECTION
              if (loading && mentors.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (!loading && mentors.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(
                    child: Text(
                      'No mentor assigned yet.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              for (final m in mentors)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: AppCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            UserAvatar(user: m, radius: 28),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    'Your mentor',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : Colors.grey.shade600,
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
                              child: AppButton(
                                label: 'Schedule',
                                onPressed: () async {
                                  await ScheduleSessionSheet.show(context);
                                  ref.invalidate(menteeSessionsProvider);
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: AppButton(
                                label: 'Message',
                                variant: AppButtonVariant.secondary,
                                onPressed: () => openChatWith(context, ref, m),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              // 2. SESSIONS SECTION (UPCOMING & PAST)
              sessionsAsync.when(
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
                      const Expanded(
                        child: Text('Could not load sessions.'),
                      ),
                      TextButton(
                        onPressed: () => ref.invalidate(menteeSessionsProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                data: (sessions) {
                  final now = DateTime.now();
                  final cutoff = now.subtract(const Duration(hours: 1));

                  // Partition into Upcoming & Past
                  final upcoming = sessions.where((s) {
                    return !s.isCancelled &&
                        !s.isCompleted &&
                        (s.scheduledStartTime.isAfter(cutoff) || s.isInProgress);
                  }).toList()
                    ..sort((a, b) => a.scheduledStartTime.compareTo(b.scheduledStartTime));

                  final past = sessions.where((s) {
                    return s.isCompleted ||
                        s.isCancelled ||
                        s.scheduledStartTime.isBefore(cutoff);
                  }).toList()
                    ..sort((a, b) => b.scheduledStartTime.compareTo(a.scheduledStartTime));

                  final filtered = _selectedTab == 0 ? upcoming : past;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Section Title
                      Text(
                        'Clinical Sessions',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                      ),
                      const SizedBox(height: 10),

                      // Segmented Tab Filter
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
                                past.isNotEmpty
                                    ? 'Past (${past.length})'
                                    : 'Past',
                                1,
                                isDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Filtered Sessions List or Empty State
                      if (filtered.isEmpty)
                        AppCard(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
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
                                        ? 'Tap "Schedule" above to request a supervision session.'
                                        : 'Completed mentoring sessions will appear here.',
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
              ),
            ],
          ),
        ),
      ),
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
                  : (isDark ? AppColors.darkTextSecondary : Colors.grey.shade700),
            ),
          ),
        ),
      ),
    );
  }
}
