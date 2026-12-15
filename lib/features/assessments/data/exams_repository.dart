import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../messaging/data/messaging_providers.dart';

int? _asInt(Object? v) => v == null ? null : int.tryParse('$v');
double? _asDouble(Object? v) => v == null ? null : double.tryParse('$v');

class ExamSummary {
  const ExamSummary({
    required this.id,
    required this.title,
    this.cycleId,
    this.thematicAreaId,
    this.stage,
    this.postTestPublished = false,
    this.postTestAuthorized = false,
  });

  final int id;
  final String title;
  final int? cycleId;
  final int? thematicAreaId;
  final String? stage;
  final bool postTestPublished;
  final bool postTestAuthorized;

  factory ExamSummary.fromJson(Map<String, dynamic> json) {
    final cyc = json['cycle'] is Map ? json['cycle'] as Map : null;
    final ta = json['thematicArea'] is Map
        ? json['thematicArea'] as Map
        : (json['thematic_area'] is Map ? json['thematic_area'] as Map : null);
    return ExamSummary(
      id: _asInt(json['id'] ?? json['examId']) ?? 0,
      title: (json['title'] ?? json['name'] ?? 'Theoretical Exam').toString(),
      cycleId: _asInt(json['cycleId'] ?? json['cycle_id'] ?? cyc?['id']),
      thematicAreaId: _asInt(
        json['thematicAreaId'] ??
            json['thematic_area_id'] ??
            ta?['id'] ??
            cyc?['thematicAreaId'] ??
            cyc?['thematic_area_id'],
      ),
      stage: json['stage']?.toString(),
      postTestPublished:
          json['postTestPublished'] == true || json['post_test_published'] == true,
      postTestAuthorized:
          json['postTestAuthorized'] == true || json['post_test_authorized'] == true,
    );
  }
}

class ExamOption {
  const ExamOption({required this.id, required this.label, required this.text});
  final int id;
  final String label;
  final String text;

  factory ExamOption.fromJson(Map<String, dynamic> json) => ExamOption(
        id: _asInt(json['id']) ?? 0,
        label: (json['label'] ?? '').toString(),
        text: (json['text'] ?? '').toString(),
      );
}

class ExamQuestion {
  const ExamQuestion({
    required this.id,
    required this.text,
    required this.order,
    required this.marks,
    required this.options,
  });

  final int id;
  final String text;
  final int order;
  final double marks;
  final List<ExamOption> options;

  factory ExamQuestion.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'] is List ? json['options'] as List : const [];
    return ExamQuestion(
      id: _asInt(json['id']) ?? 0,
      text: (json['text'] ?? '').toString(),
      order: _asInt(json['order']) ?? 0,
      marks: _asDouble(json['marks']) ?? 1,
      options: [
        for (final o in rawOpts)
          if (o is Map) ExamOption.fromJson(Map<String, dynamic>.from(o)),
      ],
    );
  }
}

class ExamPaper {
  const ExamPaper({
    required this.id,
    required this.title,
    required this.stage,
    required this.cycleId,
    required this.thematicAreaId,
    required this.totalQuestions,
    required this.totalMarks,
    required this.questions,
  });

  final int id;
  final String title;
  final String stage;
  final int cycleId;
  final int thematicAreaId;
  final int totalQuestions;
  final double totalMarks;
  final List<ExamQuestion> questions;

  factory ExamPaper.fromJson(Map<String, dynamic> json) {
    final rawQs = json['questions'] is List ? json['questions'] as List : const [];
    final qs = [
      for (final q in rawQs)
        if (q is Map) ExamQuestion.fromJson(Map<String, dynamic>.from(q)),
    ]..sort((a, b) => a.order.compareTo(b.order));
    return ExamPaper(
      id: _asInt(json['id']) ?? 0,
      title: (json['title'] ?? 'Theoretical Exam').toString(),
      stage: (json['stage'] ?? 'PRE_TEST').toString(),
      cycleId: _asInt(json['cycleId'] ?? json['cycle_id']) ?? 0,
      thematicAreaId:
          _asInt(json['thematicAreaId'] ?? json['thematic_area_id']) ?? 0,
      totalQuestions: _asInt(json['totalQuestions']) ?? qs.length,
      totalMarks: _asDouble(json['totalMarks']) ?? qs.length.toDouble(),
      questions: qs,
    );
  }
}

class ExamAttemptStatus {
  const ExamAttemptStatus({
    required this.attemptId,
    required this.status,
    required this.remainingSeconds,
  });

  final int attemptId;
  final String status;
  final int remainingSeconds;

  bool get isExpired => status.toUpperCase() == 'EXPIRED';
  bool get isSubmitted => status.toUpperCase() == 'SUBMITTED';

  factory ExamAttemptStatus.fromJson(Map<String, dynamic> json) {
    return ExamAttemptStatus(
      attemptId: _asInt(json['attemptId'] ?? json['id']) ?? 0,
      status: (json['status'] ?? 'IN_PROGRESS').toString(),
      remainingSeconds: _asInt(json['remainingSeconds']) ?? 0,
    );
  }
}

class ExamAttemptSession {
  const ExamAttemptSession({
    required this.attemptId,
    required this.examId,
    required this.stage,
    required this.status,
    required this.durationMinutes,
    required this.remainingSeconds,
    required this.paper,
    required this.savedAnswers,
    required this.revisions,
    this.result,
  });

  final int attemptId;
  final int examId;
  final String stage;
  final String status;
  final int durationMinutes;
  final int remainingSeconds;
  final ExamPaper paper;
  final Map<int, int> savedAnswers;
  final Map<int, int> revisions;
  final ExamResult? result;

  factory ExamAttemptSession.fromJson(
    Map<String, dynamic> json, {
    int? fallbackExamId,
  }) {
    final attempt = json['attempt'] is Map
        ? Map<String, dynamic>.from(json['attempt'] as Map)
        : json;
    final attemptId = _asInt(attempt['id'] ?? json['attemptId']) ?? 0;
    final examId =
        _asInt(attempt['examId'] ?? json['examId']) ?? fallbackExamId ?? 0;
    final stage = (attempt['stage'] ?? json['stage'] ?? 'PRE_TEST').toString();
    final rawQs = json['questions'] is List ? json['questions'] as List : const [];
    final qs = [
      for (final q in rawQs)
        if (q is Map) ExamQuestion.fromJson(Map<String, dynamic>.from(q)),
    ]..sort((a, b) => a.order.compareTo(b.order));

    final savedAnswers = <int, int>{};
    final revisions = <int, int>{};
    final rawAnswers = json['answers'] is List
        ? json['answers'] as List
        : (attempt['answers'] is List ? attempt['answers'] as List : const []);
    for (final a in rawAnswers) {
      if (a is! Map) continue;
      final qId = _asInt(a['questionId'] ?? a['question_id']);
      final oId = _asInt(a['optionId'] ?? a['option_id']);
      final rev = _asInt(a['revision']) ?? 0;
      if (qId != null && oId != null) {
        savedAnswers[qId] = oId;
        revisions[qId] = rev;
      }
    }

    final rawResult = json['result'];
    final result = rawResult is Map
        ? ExamResult.fromJson(
            Map<String, dynamic>.from(rawResult),
            examId: examId,
          )
        : null;

    final paper = ExamPaper(
      id: examId,
      title: (json['title'] ?? attempt['examTitle'] ?? 'Theoretical Exam')
          .toString(),
      stage: stage,
      cycleId: _asInt(attempt['cycleId'] ?? attempt['cycle_id']) ?? 0,
      thematicAreaId:
          _asInt(attempt['thematicAreaId'] ?? attempt['thematic_area_id']) ?? 0,
      totalQuestions: qs.length,
      totalMarks: qs.length.toDouble(),
      questions: qs,
    );

    return ExamAttemptSession(
      attemptId: attemptId,
      examId: examId,
      stage: stage,
      status: (attempt['status'] ?? 'IN_PROGRESS').toString(),
      durationMinutes: _asInt(attempt['durationMinutes']) ?? 0,
      remainingSeconds: _asInt(attempt['remainingSeconds']) ?? 0,
      paper: paper,
      savedAnswers: savedAnswers,
      revisions: revisions,
      result: result,
    );
  }
}

class ExamResult {
  const ExamResult({
    required this.examId,
    required this.stage,
    required this.earnedMarks,
    required this.totalMarks,
    required this.percentage,
    this.submittedAt,
  });

  final int examId;
  final String stage; // PRE_TEST | POST_TEST
  final double earnedMarks;
  final double totalMarks;
  final double percentage;
  final DateTime? submittedAt;

  factory ExamResult.fromJson(Map<String, dynamic> json, {int? examId}) {
    return ExamResult(
      examId: _asInt(json['examId'] ?? json['exam_id']) ?? examId ?? 0,
      stage: (json['stage'] ?? 'PRE_TEST').toString(),
      earnedMarks: _asDouble(json['earnedMarks'] ?? json['earned_marks']) ?? 0,
      totalMarks: _asDouble(json['totalMarks'] ?? json['total_marks']) ?? 0,
      percentage: _asDouble(json['percentage']) ?? 0,
      submittedAt: json['submittedAt'] == null
          ? null
          : DateTime.tryParse(json['submittedAt'].toString()),
    );
  }
}

class PostTestAccessStatus {
  const PostTestAccessStatus({
    required this.examId,
    required this.menteeId,
    required this.cycleId,
    required this.thematicAreaId,
    required this.preTestSubmitted,
    required this.requiredModulesComplete,
    required this.requiredModuleCount,
    required this.completedRequiredModuleCount,
    required this.postTestPublished,
    required this.postTestAuthorized,
    required this.accessGranted,
    required this.eligibleToGrant,
  });

  final int examId;
  final int menteeId;
  final int cycleId;
  final int thematicAreaId;
  final bool preTestSubmitted;
  final bool requiredModulesComplete;
  final int requiredModuleCount;
  final int completedRequiredModuleCount;
  final bool postTestPublished;
  final bool postTestAuthorized;
  final bool accessGranted;
  final bool eligibleToGrant;

  factory PostTestAccessStatus.fromJson(Map<String, dynamic> json) {
    final rm = json['requiredModules'] is Map
        ? Map<String, dynamic>.from(json['requiredModules'] as Map)
        : const <String, dynamic>{};
    return PostTestAccessStatus(
      examId: _asInt(json['examId']) ?? 0,
      menteeId: _asInt(json['menteeId']) ?? 0,
      cycleId: _asInt(json['cycleId']) ?? 0,
      thematicAreaId: _asInt(json['thematicAreaId']) ?? 0,
      preTestSubmitted: json['preTestSubmitted'] == true,
      requiredModulesComplete: rm['complete'] == true,
      requiredModuleCount: _asInt(rm['requiredModuleCount']) ?? 0,
      completedRequiredModuleCount:
          _asInt(rm['completedRequiredModuleCount']) ?? 0,
      postTestPublished: json['postTestPublished'] == true,
      postTestAuthorized: json['postTestAuthorized'] == true,
      accessGranted: json['accessGranted'] == true,
      eligibleToGrant: json['eligibleToGrant'] == true,
    );
  }
}

class ExamsRepository {
  ExamsRepository(this._dio);
  final Dio _dio;

  dynamic _unwrap(dynamic raw) =>
      raw is Map && raw.containsKey('data') ? raw['data'] : raw;

  Future<List<ExamSummary>> listExams() async {
    try {
      final res = await _dio.get(ApiEndpoints.exams);
      final data = _unwrap(res.data);
      final list = data is List
          ? data
          : (data is Map && data['items'] is List
              ? data['items'] as List
              : (data is Map && data['exams'] is List
                  ? data['exams'] as List
                  : (data is Map && data['rows'] is List
                      ? data['rows'] as List
                      : (data is Map && data['results'] is List
                          ? data['results'] as List
                          : (data is Map && data['data'] is List
                              ? data['data'] as List
                              : const <dynamic>[])))));
      final parsed = [
        for (final item in list)
          if (item is Map) ExamSummary.fromJson(Map<String, dynamic>.from(item)),
      ];
      debugPrint(
          '[EXAMS] count=${parsed.length} rawKeys=${data is Map ? data.keys.toList() : data.runtimeType} items=${[for (final e in parsed) '${e.id}:c${e.cycleId}:ta${e.thematicAreaId}']}');
      return parsed;
    } catch (e) {
      debugPrint('[EXAMS] listExams error: $e');
      return const [];
    }
  }

  Future<ExamPaper?> fetchQuestions({
    required String stage,
    required int cycleId,
    required int thematicAreaId,
    int? attemptId,
  }) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.examQuestions,
        queryParameters: {
          'stage': stage,
          'cycle_id': cycleId,
          'thematic_area_id': thematicAreaId,
          if (attemptId != null && attemptId > 0) 'attempt_id': attemptId,
        },
      );
      final data = _unwrap(res.data);
      if (data is Map) {
        return ExamPaper.fromJson(Map<String, dynamic>.from(data));
      }
      return null;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 404 || status == 403) {
        return null;
      }
      if (status == 400 && attemptId == null) {
        final body = e.response?.data?.toString().toLowerCase() ?? '';
        if (body.contains('attempt_id')) {
          return null;
        }
      }
      throw apiExceptionFromDio(e);
    }
  }

  /// POST /api/v1/exams/{examId}/attempts
  Future<ExamAttemptSession> startOrResumeAttempt(
    int examId, {
    required String stage,
  }) async {
    try {
      final res = await _dio.post(
        ApiEndpoints.examAttempts(examId),
        data: {'stage': stage},
      );
      final data = _unwrap(res.data);
      return ExamAttemptSession.fromJson(
        data is Map ? Map<String, dynamic>.from(data) : const {},
        fallbackExamId: examId,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/exams/{examId}/attempts/{attemptId}
  Future<ExamAttemptSession> getAttempt(int examId, int attemptId) async {
    try {
      final res = await _dio.get(ApiEndpoints.examAttempt(examId, attemptId));
      final data = _unwrap(res.data);
      return ExamAttemptSession.fromJson(
        data is Map ? Map<String, dynamic>.from(data) : const {},
        fallbackExamId: examId,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// PUT /api/v1/exams/{examId}/attempts/{attemptId}/answers/{questionId}
  Future<int> saveAttemptAnswer(
    int examId,
    int attemptId, {
    required int questionId,
    required int optionId,
    required int expectedRevision,
  }) async {
    try {
      final res = await _dio.put(
        ApiEndpoints.examAttemptAnswer(examId, attemptId, questionId),
        data: {
          'optionId': optionId,
          'expectedRevision': expectedRevision,
        },
      );
      final data = _unwrap(res.data);
      if (data is Map) {
        return _asInt(data['revision']) ?? (expectedRevision + 1);
      }
      return expectedRevision + 1;
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/exams/{examId}/attempts/{attemptId}/status
  Future<ExamAttemptStatus> getAttemptStatus(int examId, int attemptId) async {
    try {
      final res =
          await _dio.get(ApiEndpoints.examAttemptStatus(examId, attemptId));
      final data = _unwrap(res.data);
      return ExamAttemptStatus.fromJson(
        data is Map ? Map<String, dynamic>.from(data) : const {},
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// POST /api/v1/exams/{examId}/attempts/{attemptId}/submit
  Future<ExamResult> submitAttempt(int examId, int attemptId) async {
    try {
      final res =
          await _dio.post(ApiEndpoints.examAttemptSubmit(examId, attemptId));
      final data = _unwrap(res.data);
      final resultMap = data is Map && data['result'] is Map
          ? Map<String, dynamic>.from(data['result'] as Map)
          : (data is Map ? Map<String, dynamic>.from(data) : const <String, dynamic>{});
      return ExamResult.fromJson(resultMap, examId: examId);
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  Future<ExamResult> submitExam(
    int examId, {
    required String stage,
    required Map<int, int> answersByQuestionId,
  }) async {
    try {
      final res = await _dio.post(
        ApiEndpoints.examSubmit(examId),
        data: {
          'stage': stage,
          'answers': [
            for (final e in answersByQuestionId.entries)
              {'questionId': e.key, 'optionId': e.value},
          ],
        },
      );
      final data = _unwrap(res.data);
      return ExamResult.fromJson(
        data is Map ? Map<String, dynamic>.from(data) : const {},
        examId: examId,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  Future<List<ExamResult>> fetchMyResults(int examId) async {
    try {
      final res = await _dio.get(ApiEndpoints.examMyResults(examId));
      final data = _unwrap(res.data);
      if (data is Map && data['results'] is List) {
        return [
          for (final r in data['results'] as List)
            if (r is Map)
              ExamResult.fromJson(Map<String, dynamic>.from(r), examId: examId),
        ];
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<PostTestAccessStatus?> getPostTestAccess(
      int examId, int menteeId) async {
    try {
      final res =
          await _dio.get(ApiEndpoints.examPostTestAccess(examId, menteeId));
      final data = _unwrap(res.data);
      if (data is Map) {
        return PostTestAccessStatus.fromJson(Map<String, dynamic>.from(data));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> grantPostTestAccess(int examId, int menteeId) async {
    try {
      await _dio.post(ApiEndpoints.examGrantPostTestAccess(examId, menteeId));
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// Resolves the active `post_test_threshold` from an existing assessment's
  /// `/certificate-eligibility` first (accessible to all roles), then falls
  /// back to `/assessment-passing-rules` (admin-only) by scope precedence.
  Future<double?> getPassingThreshold(
    int? thematicAreaId, {
    int? cycleId,
  }) async {
    try {
      final aRes = await _dio.get(ApiEndpoints.assessments);
      final aData = _unwrap(aRes.data);
      final aList = aData is List
          ? aData
          : (aData is Map && aData['items'] is List
              ? aData['items'] as List
              : const <dynamic>[]);
      for (final item in aList) {
        if (item is! Map) continue;
        final id = _asInt(item['id']);
        final aId = _asInt(item['thematic_area_id'] ?? item['thematicAreaId']);
        final cId = _asInt(item['cycle_id'] ?? item['cycleId']);
        if (id == null || id >= 1000000000) continue;
        if ((thematicAreaId == null || aId == thematicAreaId) &&
            (cycleId == null || cId == cycleId)) {
          final eRes =
              await _dio.get(ApiEndpoints.assessmentCertificateEligibility(id));
          final eData = _unwrap(eRes.data);
          if (eData is Map) {
            final rule = eData['passing_rule'] ?? eData['passingRule'];
            if (rule is Map) {
              final t = _asDouble(
                  rule['post_test_threshold'] ?? rule['postTestThreshold']);
              if (t != null) return t;
            }
          }
        }
      }
    } catch (_) {}

    try {
      final res = await _dio.get(ApiEndpoints.assessmentPassingRules);
      final data = _unwrap(res.data);
      final list = data is List
          ? data
          : (data is Map && data['items'] is List
              ? data['items'] as List
              : (data is Map && data['exams'] is List
                  ? data['exams'] as List
                  : const <dynamic>[]));
      final rules = <Map<String, dynamic>>[
        for (final item in list)
          if (item is Map &&
              item['is_active'] != false &&
              item['isActive'] != false)
            Map<String, dynamic>.from(item),
      ];

      double? pickRule(bool Function(int? c, int? a) match) {
        for (final r in rules) {
          final c = _asInt(r['cycle_id'] ?? r['cycleId']);
          final a = _asInt(r['thematic_area_id'] ?? r['thematicAreaId']);
          if (match(c, a)) {
            final t = _asDouble(r['post_test_threshold'] ??
                r['postTestThreshold'] ??
                r['theory_threshold'] ??
                r['theoryThreshold']);
            if (t != null) return t;
          }
        }
        return null;
      }

      if (cycleId != null && thematicAreaId != null) {
        final t = pickRule((c, a) => c == cycleId && a == thematicAreaId);
        if (t != null) return t;
      }
      if (cycleId != null) {
        final t = pickRule((c, a) => c == cycleId && a == null);
        if (t != null) return t;
      }
      if (thematicAreaId != null) {
        final t = pickRule((c, a) => c == null && a == thematicAreaId);
        if (t != null) return t;
      }
      final sys = pickRule((c, a) => c == null && a == null);
      if (sys != null) return sys;
    } catch (_) {}

    return null;
  }
}

final examsRepositoryProvider = Provider<ExamsRepository>(
  (ref) => ExamsRepository(ref.watch(dioProvider)),
);

final examsListProvider = FutureProvider<List<ExamSummary>>((ref) {
  ref.watch(currentUserIdProvider);
  return ref.watch(examsRepositoryProvider).listExams();
});

final myExamResultsProvider =
    FutureProvider.family<List<ExamResult>, int>((ref, examId) {
  ref.watch(currentUserIdProvider);
  return ref.watch(examsRepositoryProvider).fetchMyResults(examId);
});

final passingThresholdProvider =
    FutureProvider.family<double?, int?>((ref, thematicAreaId) {
  ref.watch(currentUserIdProvider);
  return ref.watch(examsRepositoryProvider).getPassingThreshold(thematicAreaId);
});

final postTestAccessProvider = FutureProvider
    .family<PostTestAccessStatus?, ({int examId, int menteeId})>((ref, q) {
  ref.watch(currentUserIdProvider);
  return ref
      .watch(examsRepositoryProvider)
      .getPostTestAccess(q.examId, q.menteeId);
});

/// Resolves the active exam for a mentee's thematic area without calling the
/// mentor-only GET /exams endpoint.
final menteeAreaExamProvider = FutureProvider
    .family<ExamSummary?, ({int areaId, String cycleIdsCsv})>((ref, q) async {
  ref.watch(currentUserIdProvider);
  final cycleIds = <int>[
    for (final s in q.cycleIdsCsv.split(','))
      if (int.tryParse(s) != null && int.parse(s) > 0) int.parse(s),
  ];
  if (cycleIds.isEmpty) return null;

  final repo = ref.watch(examsRepositoryProvider);
  final papers = await Future.wait([
    for (final cid in cycleIds)
      repo.fetchQuestions(
        stage: 'PRE_TEST',
        cycleId: cid,
        thematicAreaId: q.areaId,
      ),
  ]);
  for (var i = 0; i < papers.length; i++) {
    final p = papers[i];
    if (p != null) {
      return ExamSummary(
        id: p.id,
        title: p.title,
        cycleId: cycleIds[i],
        thematicAreaId: q.areaId,
      );
    }
  }
  return null;
});
