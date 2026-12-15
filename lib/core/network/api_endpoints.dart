/// Backend endpoint paths, relative to the API base URL in .env
/// (which ends in `/api/v1`).
///
/// Synchronized with CBCM Backend OpenAPI 3.0.0 Specification.
class ApiEndpoints {
  ApiEndpoints._();

  // ==========================================
  // Auth
  // ==========================================
  static const login = '/auth/login';
  static const refreshToken = '/auth/refresh-token';
  static const logout = '/auth/logout';
  static const forgotOtp = '/auth/forgot-otp';
  static const resetOtp = '/auth/reset-otp';
  static const forgotPassword = '/auth/forgot-password';
  static const resetPassword = '/auth/reset-password';
  static const changePassword = '/auth/change-password';
  static const session = '/auth/session';

  // ==========================================
  // Users
  // ==========================================
  static const me = '/users/me';
  static const mePreferences = '/users/me/preferences';
  static const users = '/users';
  static String user(int id) => '/users/$id';
  static String userStatus(int id) => '/users/$id/status';

  // ==========================================
  // Facilities
  // ==========================================
  static const facilities = '/facilities';
  static String facility(int id) => '/facilities/$id';

  // ==========================================
  // Mentorship Cycles & Configuration
  // ==========================================
  static const mentorshipCycles = '/mentorship-cycles';
  static String cycleDetails(int cycleId) => '/mentorship-cycles/$cycleId';
  static String mentorshipCycle(int id) => '/mentorship-cycles/$id';
  static String mentorshipCycleStatus(int id) => '/mentorship-cycles/$id/status';
  static String cycleFacilities(int cycleId) => '/mentorship-cycles/$cycleId/facilities';
  static String cycleFacility(int cycleId, int facilityId) =>
      '/mentorship-cycles/$cycleId/facilities/$facilityId';
  static String cycleThematicAreas(int cycleId) =>
      '/mentorship-cycles/$cycleId/thematic-areas';
  static String cycleThematicArea(int cycleId, int thematicAreaId) =>
      '/mentorship-cycles/$cycleId/thematic-areas/$thematicAreaId';

  // ==========================================
  // Thematic Areas
  // ==========================================
  static const thematicAreas = '/thematic-areas';
  static String thematicArea(int id) => '/thematic-areas/$id';

  // ==========================================
  // Assignments
  // ==========================================
  static const assignments = '/assignments';
  static String assignment(int id) => '/assignments/$id';
  static String assignmentStatus(int id) => '/assignments/$id/status';
  static String unassign(int id) => '/assignments/$id/unassign';
  static String mentorAssignments(int mentorId) =>
      '/assignments/mentors/$mentorId/assignments';
  static String menteeAssignments(int menteeId) =>
      '/assignments/mentees/$menteeId/assignments';
  static const assignmentMatching = '/assignments/matching';

  // ==========================================
  // Progress & Competencies
  // ==========================================
  static const progressSummary = '/progress/summary';
  static const progressTrends = '/progress/trends';
  static String menteeProgressTrends(int menteeId) =>
      '/progress/mentees/$menteeId/trends';
  static String menteeCompetencies(int menteeId) =>
      '/progress/mentees/$menteeId/competencies';
  static String menteeKnowledgeSnapshots(int menteeId) =>
      '/progress/mentees/$menteeId/knowledge-snapshots';
  static const knowledgeSnapshots = '/progress/knowledge-snapshots';
  static String knowledgeSnapshot(int id) => '/progress/knowledge-snapshots/$id';

  /// Backwards-compatible alias for existing callers.
  @Deprecated('Use progressTrends instead')
  static const knowledgeTrend = progressTrends;

  // ==========================================
  // Assessments & Passing Rules
  // ==========================================
  static const assessments = '/assessments';
  static String assessment(int id) => '/assessments/$id';
  static String assessmentFinalize(int id) => '/assessments/$id/finalize';
  static String assessmentReview(int id) => '/assessments/$id/review';
  static String assessmentCriteriaScores(int id) =>
      '/assessments/$id/criteria-scores';
  static String assessmentPreTestScores(int id) =>
      '/assessments/$id/pre-test-scores';
  static String assessmentTheoryScore(int id) =>
      '/assessments/$id/theory-score';
  static String assessmentPostTestScore(int id) =>
      '/assessments/$id/post-test-score';
  static String assessmentChecklistItems(int id) =>
      '/assessments/$id/checklist-items';
  static String assessmentPracticalChecklist(int id) =>
      '/assessments/$id/practical-checklist';
  static const practicalChecklists = '/practical-checklists';
  static String practicalChecklist(int id) => '/practical-checklists/$id';
  static String assessmentPracticalEvaluation(int id) =>
      '/assessments/$id/practical-evaluation';
  static String assessmentEvidence(int id) =>
      '/assessments/$id/evidence';
  static String assessmentPracticalResult(int id) =>
      '/assessments/$id/practical-result';
  static String assessmentSyncCriteria(int id) =>
      '/assessments/$id/sync-criteria';
  static String assessmentSyncPreTest(int id) =>
      '/assessments/$id/sync-pre-test';
  static String assessmentSyncPostTest(int id) =>
      '/assessments/$id/sync-post-test';
  static String assessmentSyncTheory(int id) =>
      '/assessments/$id/sync-theory';
  static String assessmentCertificateEligibility(int id) =>
      '/assessments/$id/certificate-eligibility';

  static const assessmentPassingRules = '/assessment-passing-rules';
  static String assessmentPassingRule(int id) =>
      '/assessment-passing-rules/$id';

  // Exams (Pre-Test / Post-Test)
  static const exams = '/exams';
  static const examQuestions = '/exams/questions';
  static String exam(int examId) => '/exams/$examId';
  static String examAttempts(int examId) => '/exams/$examId/attempts';
  static String examAttempt(int examId, int attemptId) =>
      '/exams/$examId/attempts/$attemptId';
  static String examAttemptAnswer(
          int examId, int attemptId, int questionId) =>
      '/exams/$examId/attempts/$attemptId/answers/$questionId';
  static String examAttemptStatus(int examId, int attemptId) =>
      '/exams/$examId/attempts/$attemptId/status';
  static String examAttemptSubmit(int examId, int attemptId) =>
      '/exams/$examId/attempts/$attemptId/submit';
  static String examSubmit(int examId) => '/exams/$examId/submit';
  static String examMyResults(int examId) => '/exams/$examId/my-results';
  static String examPostTestAccess(int examId, int menteeId) =>
      '/exams/$examId/mentees/$menteeId/post-test-access';
  static String examGrantPostTestAccess(int examId, int menteeId) =>
      '/exams/$examId/mentees/$menteeId/grant-post-test-access';

  // ==========================================
  // Clinical Sessions
  // ==========================================
  static const sessions = '/sessions';
  static const sessionAvailableTimes = '/sessions/available-times';
  static String sessionDetails(int id) => '/sessions/$id';
  static String sessionStatus(int id) => '/sessions/$id/status';
  static String sessionNotes(int id) => '/sessions/$id/notes';
  static String sessionJoinToken(int id) => '/sessions/$id/join-token';
  static String sessionParticipantJoin(int id) =>
      '/sessions/$id/participant-join';

  // ==========================================
  // Certificates
  // ==========================================
  static const certificates = '/certificates';
  static String certificate(int id) => '/certificates/$id';
  static String certificateEligibility(
          int menteeId, int cycleId, int thematicAreaId) =>
      '/certificates/eligibility/$menteeId/$cycleId/$thematicAreaId';

  // ==========================================
  // Logbook
  // ==========================================
  static const logbook = '/logbook';
  static String logbookEntry(int id) => '/logbook/$id';
  static String logbookSubmit(int id) => '/logbook/$id/submit';
  static String logbookApprove(int id) => '/logbook/$id/approve';
  static String logbookRequestRevision(int id) =>
      '/logbook/$id/request-revision';
  static String logbookProgress(int menteeId) =>
      '/logbook/progress/$menteeId';

  // ==========================================
  // Resources (Mentor repository & direct endpoints)
  // ==========================================
  static const resources = '/resources';
  static String resource(int id) => '/resources/$id';
  static String resourceContent(int id) => '/resources/$id/content';
  static String resourceMentee(int resourceId, int menteeId) =>
      '/resources/$resourceId/mentees/$menteeId';

  // ==========================================
  // Mentee Learning & Resource Access
  // ==========================================
  static const menteeMyResources = '/learning/my/resources';
  static String menteeMyResource(int resourceId) =>
      '/learning/my/resources/$resourceId';
  static String menteeMyResourceContent(int resourceId) =>
      '/learning/my/resources/$resourceId/content';
  static String menteeCompleteResource(int resourceId) =>
      '/learning/my/resources/$resourceId/complete';
  static String menteeResources(int menteeId) =>
      '/learning/mentees/$menteeId/resources';
  static String moduleResourceAssignments(int moduleId, int resourceId) =>
      '/learning/modules/$moduleId/resources/$resourceId/assignments';
  static String revokeResourceAssignment(int assignmentId) =>
      '/learning/resource-assignments/$assignmentId/revoke';

  // ==========================================
  // Learning Modules & Assignments
  // ==========================================
  static const learningModules = '/learning/modules';
  static String learningModule(int id) => '/learning/modules/$id';
  static const menteeMyModules = '/learning/my/modules';
  static String menteeMyModule(int moduleId) =>
      '/learning/my/modules/$moduleId';
  static String menteeMyModuleProgress(int moduleId) =>
      '/learning/my/modules/$moduleId/progress';
  static String menteeMyModuleResourcesProgress(int moduleId) =>
      '/learning/my/modules/$moduleId/resources/progress';
  static String menteeConfirmModuleCompletion(int moduleId) =>
      '/learning/my/modules/$moduleId/confirm-completion';
  static String moduleMenteeAccess(int moduleId, int menteeId) =>
      '/learning/modules/$moduleId/mentees/$menteeId/access';
  static String moduleMentees(int moduleId) =>
      '/learning/modules/$moduleId/mentees';
  static String menteeModules(int menteeId) =>
      '/learning/mentees/$menteeId/modules';

  // ==========================================
  // Learning Quizzes & Answer Keys
  // ==========================================
  static String moduleQuizzes(int moduleId) =>
      '/learning/modules/$moduleId/quizzes';
  static String moduleQuiz(int moduleId) =>
      '/learning/modules/$moduleId/quiz';
  static String quiz(int quizId) => '/learning/quizzes/$quizId';
  static String quizStart(int quizId) => '/learning/quizzes/$quizId/start';
  static String quizSubmit(int quizId) => '/learning/quizzes/$quizId/submit';
  static String quizResults(int quizId) => '/learning/quizzes/$quizId/results';
  static String quizAttempts(int quizId) =>
      '/learning/quizzes/$quizId/attempts';
  static String quizAnswerKey(int quizId) =>
      '/learning/quizzes/$quizId/answer-key';
  static String quizQuestions(int quizId) =>
      '/learning/quizzes/$quizId/questions';
  static String quizQuestion(int quizId, int questionId) =>
      '/learning/quizzes/$quizId/questions/$questionId';
  static String questionOptions(int questionId) =>
      '/learning/questions/$questionId/options';
  static String questionOption(int questionId, int optionId) =>
      '/learning/questions/$questionId/options/$optionId';
  static String moduleQuizImports(int moduleId) =>
      '/learning/modules/$moduleId/quiz-imports';
  static String quizImportDraft(String draftId) =>
      '/learning/quiz-imports/$draftId';
  static String quizImportExtract(String draftId) =>
      '/learning/quiz-imports/$draftId/extract';
  static String quizImportQuestion(String draftId, int questionIndex) =>
      '/learning/quiz-imports/$draftId/questions/$questionIndex';
  static String quizImportConfirm(String draftId) =>
      '/learning/quiz-imports/$draftId/confirm';

  // ==========================================
  // Uploads
  // ==========================================
  static const uploads = '/uploads';
  static String upload(int id) => '/uploads/$id';
  static String uploadContent(int id) => '/uploads/$id/content';

  // ==========================================
  // Notifications
  // ==========================================
  static const notifications = '/notifications';
  static const notificationsUnreadCount = '/notifications/unread-count';
  static const notificationsReadAll = '/notifications/read-all';
  static String notificationRead(int id) => '/notifications/$id/read';
  static String notification(int id) => '/notifications/$id';

  // ==========================================
  // Messaging
  // ==========================================
  static const conversations = '/messages/conversations';
  static String conversation(int id) => '/messages/conversations/$id';
  static const contacts = '/messages/contacts';
  static String messages(int conversationId) =>
      '/messages/conversations/$conversationId/messages';
  static String message(int conversationId, int messageId) =>
      '/messages/conversations/$conversationId/messages/$messageId';
  static String conversationRead(int conversationId) =>
      '/messages/conversations/$conversationId/read';

  // ==========================================
  // Settings & Help (FAQs, Guides)
  // ==========================================
  static const settingsFaqs = '/settings/faqs';
  static String settingsFaq(int id) => '/settings/faqs/$id';
  static const settingsGuides = '/settings/guides';
  static String settingsGuide(int id) => '/settings/guides/$id';

  // ==========================================
  // News
  // ==========================================
  static const news = '/news';
  static const newsAdmin = '/news/admin';
  static String newsItem(int id) => '/news/$id';

  // ==========================================
  // Activity Logs
  // ==========================================
  static const activityLogs = '/activity-logs';
  static String activityLog(int id) => '/activity-logs/$id';

  // ==========================================
  // Analytics
  // ==========================================
  static const analyticsDashboard = '/analytics/dashboard';
  static const analyticsActivitySummary = '/analytics/activity-summary';
  static const analyticsLearningProgress = '/analytics/learning-progress';

  // ==========================================
  // AI Assistant & Knowledge
  // ==========================================
  static const aiStatus = '/ai/status';
  static const aiConversations = '/ai/conversations';
  static String aiConversation(String id) => '/ai/conversations/$id';
  static String aiConversationMessages(String id) =>
      '/ai/conversations/$id/messages';
  static String aiMessageFeedback(String messageId) =>
      '/ai/messages/$messageId/feedback';
  static const aiUsage = '/ai/usage';
  static const aiKnowledgeDocuments = '/ai/knowledge/documents';
  static String aiKnowledgeDocument(String id) =>
      '/ai/knowledge/documents/$id';
  static const aiKnowledgeSearch = '/ai/knowledge/search';
}
