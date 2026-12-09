import '../features/auth/presentation/forgot_password_page.dart';
import '../features/certificates/presentation/certificates_page.dart';
import '../features/assessments/assessments_page.dart';
import '../features/progress/presentation/competencies_page.dart';
import '../features/help/presentation/help_page.dart';
import '../features/notifications/presentation/notifications_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/ai_assistant/presentation/ai_assistant_page.dart';
import '../features/auth/domain/user_role.dart';
import '../features/auth/presentation/current_role_provider.dart';
import '../features/auth/presentation/login_page.dart';
import '../features/auth/presentation/must_change_password_provider.dart';
import '../features/auth/presentation/reset_password_page.dart';
import '../features/home/welcome_page.dart';
import '../features/mentee/dashboard/presentation/mentee_dashboard_page.dart';
import '../features/mentee/learning/domain/curriculum.dart';
import '../features/mentee/learning/presentation/learn_page.dart';
import '../features/mentee/learning/presentation/lesson_reader_page.dart';
import '../features/mentee/learning/presentation/module_detail_page.dart';
import '../features/mentee/mentorship/presentation/my_mentor_page.dart';
import '../features/mentee/presentation/mentee_shell.dart';
import '../features/mentee/quizzes/presentation/quiz_page.dart';
import '../features/logbook/presentation/mentee_logbook_page.dart';
import '../features/logbook/presentation/mentee_logbook_detail_page.dart';
import '../features/logbook/presentation/mentor_logbook_review_page.dart';
import '../features/logbook/presentation/mentor_logbook_detail_page.dart';
import '../features/mentee/resources/presentation/resources_page.dart';
import '../features/mentor/dashboard/presentation/mentor_dashboard_page.dart';
import '../features/mentor/mentees/presentation/mentees_page.dart';
import '../features/mentor/presentation/mentor_shell.dart';
import '../features/mentor/sessions/presentation/mentor_sessions_page.dart';
import '../features/messaging/presentation/conversations_page.dart';
import '../features/mentee/settings/presentation/settings_page.dart';
import '../features/profile/presentation/profile_page.dart';
import 'app_routes.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(currentRoleProvider, (previous, next) => refresh.value++);
  ref.listen(mustChangePasswordProvider, (previous, next) => refresh.value++);
  ref.onDispose(refresh.dispose);

  String dashboardFor(UserRole role) => role == UserRole.mentee
      ? AppRoutes.menteeDashboard
      : AppRoutes.mentorDashboard;

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    refreshListenable: refresh,
    // Synchronous on purpose: no storage reads on navigation.
    redirect: (context, state) {
      final role = ref.read(currentRoleProvider);
      final mustChange = ref.read(mustChangePasswordProvider);
      final path = state.matchedLocation;

      // Signed out: only the welcome and login screens.
      if (role == null) {
        final isPublic = path == AppRoutes.home || path == AppRoutes.login || path == AppRoutes.forgotPassword;
        return isPublic ? null : AppRoutes.login;
      }

      // Signed in with a temporary password: only the reset screen.
      if (mustChange) {
        return path == AppRoutes.resetPassword ? null : AppRoutes.resetPassword;
      }

      // Signed in: skip the public screens.
      if (path == AppRoutes.home ||
          path == AppRoutes.login ||
          path == AppRoutes.resetPassword) {
        return dashboardFor(role);
      }

      // Shared routes that both mentor and mentee can access
      if (path == AppRoutes.assessments ||
          path == AppRoutes.resources ||
          path == AppRoutes.certificates ||
          path == AppRoutes.settings ||
          path == AppRoutes.profile ||
          path == AppRoutes.help ||
          path == AppRoutes.notifications) {
        return null;
      }

      if (path.startsWith('/mentee') && role != UserRole.mentee) {
        return dashboardFor(role);
      }
      if (path.startsWith('/mentor') && role != UserRole.mentor) {
        return dashboardFor(role);
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const WelcomePage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => ForgotPasswordPage(
          initialEmail: state.uri.queryParameters['email'],
        ),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (context, state) => const ResetPasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsPage(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfilePage(),
      ),
      GoRoute(
        path: AppRoutes.help,
        builder: (context, state) => const HelpPage(),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        builder: (context, state) => const NotificationsPage(),
      ),
      GoRoute(
        path: AppRoutes.moduleDetail,
        builder: (context, state) {
          final module = state.extra;
          if (module is! CurriculumModule) {
            // Data lost (e.g. page reload): send back instead of crashing.
            return const _RedirectToMenteeHome();
          }
          return ModuleDetailPage(module: module);
        },
      ),
      GoRoute(
        path: AppRoutes.lessonReader,
        builder: (context, state) {
          final lesson = state.extra;
          if (lesson is! Lesson) return const _RedirectToMenteeHome();
          return LessonReaderPage(lesson: lesson);
        },
      ),
      GoRoute(
        path: AppRoutes.menteeResources,
        builder: (context, state) => const ResourcesPage(),
      ),
      GoRoute(
        path: AppRoutes.menteeQuiz,
        builder: (context, state) {
          final extra = state.extra;
          int? quizId;
          int? moduleId;

          if (extra is int) {
            quizId = extra;
          } else if (extra is String) {
            quizId = int.tryParse(extra);
          } else if (extra is Map) {
            quizId = extra['quizId'] is int
                ? extra['quizId'] as int
                : int.tryParse(extra['quizId']?.toString() ?? extra['id']?.toString() ?? '');
            moduleId = extra['moduleId'] is int
                ? extra['moduleId'] as int
                : int.tryParse(extra['moduleId']?.toString() ?? '');
          }

          quizId ??= int.tryParse(state.uri.queryParameters['quizId'] ?? '');
          moduleId ??= int.tryParse(state.uri.queryParameters['moduleId'] ?? '');

          return QuizPage(
            quizId: quizId,
            moduleId: moduleId,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.menteeLogbook,
        builder: (context, state) => const MenteeLogbookPage(),
      ),
      GoRoute(
        path: AppRoutes.menteeLogbookDetail,
        builder: (context, state) =>
            MenteeLogbookDetailPage(entryId: state.extra as int),
      ),
      GoRoute(
        path: AppRoutes.menteeAssessments,
        builder: (context, state) => const AssessmentsPage(),
      ),
      GoRoute(
        path: AppRoutes.menteeCertificates,
        builder: (context, state) => const CertificatesPage(),
      ),
      GoRoute(
        path: AppRoutes.menteeCompetencies,
        builder: (context, state) => const CompetenciesPage(),
      ),
      GoRoute(
        path: AppRoutes.mentorLogbookReview,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return MentorLogbookReviewPage(
            menteeId: extra?['menteeId'] as int?,
            menteeName: extra?['menteeName'] as String?,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.mentorLogbookDetail,
        builder: (context, state) =>
            MentorLogbookDetailPage(entryId: state.extra as int),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MenteeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.menteeDashboard,
              builder: (context, state) => const MenteeDashboardPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.menteeMentorChat,
              builder: (context, state) => const MyMentorPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.menteeLearn,
              builder: (context, state) => const LearnPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.menteeMessages,
              builder: (context, state) => const ConversationsPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.menteeAiAssist,
              builder: (context, state) => const AiAssistantPage(),
            ),
          ]),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MentorShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.mentorDashboard,
              builder: (context, state) => const MentorDashboardPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.mentorMentees,
              builder: (context, state) => const MenteesPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.mentorSessions,
              builder: (context, state) => const MentorSessionsPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.mentorMessages,
              builder: (context, state) => const ConversationsPage(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.mentorAskAi,
              builder: (context, state) => const AiAssistantPage(),
            ),
          ]),
        ],
      ),
    ],
  );
});

class _RedirectToMenteeHome extends StatelessWidget {
  const _RedirectToMenteeHome();

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.go(AppRoutes.menteeDashboard);
    });
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}