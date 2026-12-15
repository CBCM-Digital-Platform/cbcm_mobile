import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/storage/secure_storage.dart';
import '../../../../core/storage/secure_storage_provider.dart';
import '../domain/assessment.dart';

class AssessmentPassingRule {
  const AssessmentPassingRule({
    required this.id,
    this.cycleId,
    this.thematicAreaId,
    required this.preTestThreshold,
    required this.postTestThreshold,
    required this.practicalThreshold,
    required this.isActive,
  });

  final int id;
  final int? cycleId;
  final int? thematicAreaId;
  final double preTestThreshold;
  final double postTestThreshold;
  final double practicalThreshold;
  final bool isActive;

  factory AssessmentPassingRule.fromJson(Map<String, dynamic> json) {
    int? asInt(Object? v) => v == null ? null : int.tryParse('$v');
    double asDouble(Object? v) =>
        (v == null ? null : double.tryParse('$v')) ?? 0.0;
    return AssessmentPassingRule(
      id: asInt(json['id']) ?? 0,
      cycleId: asInt(json['cycle_id'] ?? json['cycleId']),
      thematicAreaId:
          asInt(json['thematic_area_id'] ?? json['thematicAreaId']),
      preTestThreshold:
          asDouble(json['pre_test_threshold'] ?? json['preTestThreshold']),
      postTestThreshold:
          asDouble(json['post_test_threshold'] ?? json['postTestThreshold']),
      practicalThreshold:
          asDouble(json['practical_threshold'] ?? json['practicalThreshold']),
      isActive: (json['is_active'] ?? json['isActive'] ?? true) == true,
    );
  }
}

class ExamComponentResult {
  const ExamComponentResult({
    this.examTitle,
    this.earnedMarks,
    this.totalMarks,
    this.percentage,
    this.evaluatedAt,
  });

  final String? examTitle;
  final double? earnedMarks;
  final double? totalMarks;
  final double? percentage;
  final DateTime? evaluatedAt;

  factory ExamComponentResult.fromJson(Map<String, dynamic> json) {
    double? asDouble(Object? v) => v == null ? null : double.tryParse('$v');
    return ExamComponentResult(
      examTitle: (json['exam_title'] ?? json['examTitle'])?.toString(),
      earnedMarks: asDouble(json['earned_marks'] ?? json['earnedMarks']),
      totalMarks: asDouble(json['total_marks'] ?? json['totalMarks']),
      percentage: asDouble(json['percentage']),
      evaluatedAt: json['evaluated_at'] != null
          ? DateTime.tryParse(json['evaluated_at'].toString())
          : (json['evaluatedAt'] != null
              ? DateTime.tryParse(json['evaluatedAt'].toString())
              : null),
    );
  }
}

class AssessmentComponentEligibility {
  const AssessmentComponentEligibility({
    this.score,
    this.minimumScore,
    required this.status,
    required this.informational,
    required this.requiredForCertificate,
    this.examResult,
    this.quizId,
    this.quizAttemptId,
    this.checklistId,
    this.checklistVersion,
  });

  final double? score;
  final double? minimumScore;
  final String status;
  final bool informational;
  final bool requiredForCertificate;
  final ExamComponentResult? examResult;
  final int? quizId;
  final int? quizAttemptId;
  final int? checklistId;
  final int? checklistVersion;

  factory AssessmentComponentEligibility.fromJson(Map<String, dynamic> json) {
    int? asInt(Object? v) => v == null ? null : int.tryParse('$v');
    double? asDouble(Object? v) => v == null ? null : double.tryParse('$v');
    final rawExam = json['exam_result'] ?? json['examResult'];
    return AssessmentComponentEligibility(
      score: asDouble(json['score']),
      minimumScore: asDouble(json['minimum_score'] ?? json['minimumScore']),
      status: (json['status'] ?? 'pending').toString(),
      informational: json['informational'] == true,
      requiredForCertificate:
          (json['required_for_certificate'] ?? json['requiredForCertificate']) ==
              true,
      examResult: rawExam is Map
          ? ExamComponentResult.fromJson(Map<String, dynamic>.from(rawExam))
          : null,
      quizId: asInt(json['quiz_id'] ?? json['quizId']),
      quizAttemptId: asInt(json['quiz_attempt_id'] ?? json['quizAttemptId']),
      checklistId: asInt(json['checklist_id'] ?? json['checklistId']),
      checklistVersion:
          asInt(json['checklist_version'] ?? json['checklistVersion']),
    );
  }
}

class PassingRuleSummary {
  const PassingRuleSummary({
    required this.id,
    this.cycleId,
    this.thematicAreaId,
    this.preTestThreshold,
    this.postTestThreshold,
    this.practicalThreshold,
  });

  final int id;
  final int? cycleId;
  final int? thematicAreaId;
  final double? preTestThreshold;
  final double? postTestThreshold;
  final double? practicalThreshold;

  factory PassingRuleSummary.fromJson(Map<String, dynamic> json) {
    int? asInt(Object? v) => v == null ? null : int.tryParse('$v');
    double? asDouble(Object? v) => v == null ? null : double.tryParse('$v');
    return PassingRuleSummary(
      id: asInt(json['id']) ?? 0,
      cycleId: asInt(json['cycle_id'] ?? json['cycleId']),
      thematicAreaId:
          asInt(json['thematic_area_id'] ?? json['thematicAreaId']),
      preTestThreshold:
          asDouble(json['pre_test_threshold'] ?? json['preTestThreshold']),
      postTestThreshold:
          asDouble(json['post_test_threshold'] ?? json['postTestThreshold']),
      practicalThreshold:
          asDouble(json['practical_threshold'] ?? json['practicalThreshold']),
    );
  }
}

class AssessmentCertificateEligibility {
  const AssessmentCertificateEligibility({
    required this.menteeId,
    required this.assessmentId,
    required this.eligibilityStatus,
    required this.eligibleForCertificate,
    this.preTest,
    this.postTest,
    this.practical,
    this.passingRule,
    required this.unmetRequirements,
    required this.lifecycleState,
    required this.prerequisitesMet,
  });

  final int menteeId;
  final int assessmentId;
  final String eligibilityStatus;
  final bool eligibleForCertificate;
  final AssessmentComponentEligibility? preTest;
  final AssessmentComponentEligibility? postTest;
  final AssessmentComponentEligibility? practical;
  final PassingRuleSummary? passingRule;
  final List<String> unmetRequirements;
  final String lifecycleState;
  final bool prerequisitesMet;

  factory AssessmentCertificateEligibility.fromJson(Map<String, dynamic> json) {
    int? asInt(Object? v) => v == null ? null : int.tryParse('$v');
    final components = json['components'] is Map
        ? Map<String, dynamic>.from(json['components'] as Map)
        : const <String, dynamic>{};
    AssessmentComponentEligibility? parseComp(String snake, String camel) {
      final raw = components[snake] ?? components[camel];
      if (raw is Map) {
        return AssessmentComponentEligibility.fromJson(
          Map<String, dynamic>.from(raw),
        );
      }
      return null;
    }

    final rawRule = json['passing_rule'] ?? json['passingRule'];
    final rawUnmet =
        json['unmet_requirements'] ?? json['unmetRequirements'] ?? const [];

    return AssessmentCertificateEligibility(
      menteeId: asInt(json['mentee_id'] ?? json['menteeId']) ?? 0,
      assessmentId: asInt(json['assessment_id'] ?? json['assessmentId']) ?? 0,
      eligibilityStatus:
          (json['eligibility_status'] ?? json['eligibilityStatus'] ?? 'pending')
              .toString(),
      eligibleForCertificate:
          (json['eligible_for_certificate'] ?? json['eligibleForCertificate']) ==
              true,
      preTest: parseComp('pre_test', 'preTest'),
      postTest: parseComp('post_test', 'postTest'),
      practical: parseComp('practical', 'practical'),
      passingRule: rawRule is Map
          ? PassingRuleSummary.fromJson(Map<String, dynamic>.from(rawRule))
          : null,
      unmetRequirements: [
        if (rawUnmet is List)
          for (final item in rawUnmet) item.toString(),
      ],
      lifecycleState:
          (json['lifecycle_state'] ?? json['lifecycleState'] ?? 'draft')
              .toString(),
      prerequisitesMet:
          (json['prerequisites_met'] ?? json['prerequisitesMet']) == true,
    );
  }
}

class QuizSyncResult {
  const QuizSyncResult({
    required this.synced,
    required this.stage,
    this.score,
    this.passed,
    this.quizId,
    this.quizAttemptId,
    this.attemptNumber,
    this.completedAt,
    this.reason,
  });

  final bool synced;
  final String stage;
  final double? score;
  final bool? passed;
  final int? quizId;
  final int? quizAttemptId;
  final int? attemptNumber;
  final DateTime? completedAt;
  final String? reason;

  factory QuizSyncResult.fromJson(Map<String, dynamic> json) {
    int? asInt(Object? v) => v == null ? null : int.tryParse('$v');
    double? asDouble(Object? v) => v == null ? null : double.tryParse('$v');
    return QuizSyncResult(
      synced: json['synced'] == true,
      stage: (json['stage'] ?? '').toString(),
      score: asDouble(json['score']),
      passed: json['passed'] is bool ? json['passed'] as bool : null,
      quizId: asInt(json['quiz_id'] ?? json['quizId']),
      quizAttemptId: asInt(json['quiz_attempt_id'] ?? json['quizAttemptId']),
      attemptNumber: asInt(json['attempt_number'] ?? json['attemptNumber']),
      completedAt: DateTime.tryParse(
        (json['completed_at'] ?? json['completedAt'] ?? '').toString(),
      ),
      reason: json['reason']?.toString(),
    );
  }
}

class PracticalChecklistQuery {
  const PracticalChecklistQuery({
    required this.assessmentId,
    this.procedure,
  });

  final int assessmentId;
  final String? procedure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PracticalChecklistQuery &&
          assessmentId == other.assessmentId &&
          procedure == other.procedure;

  @override
  int get hashCode => Object.hash(assessmentId, procedure);
}

class AssessmentsRepository {
  AssessmentsRepository(this._dio, this._storage);

  final Dio _dio;
  final SecureStorage _storage;

  List<dynamic> _extractList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is Map) {
      final d = raw['data'];
      if (d is List) return d;
      if (d is Map) {
        final items = d['items'] ?? d['assessments'] ?? d['checklists'];
        if (items is List) return items;
      }
      final items = raw['items'] ?? raw['assessments'] ?? raw['checklists'];
      if (items is List) return items;
    }
    return const [];
  }

  Map<String, dynamic>? _extractMap(dynamic raw) {
    if (raw is Map) {
      final d = raw['data'];
      if (d is Map) return Map<String, dynamic>.from(d);
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  String _localKey(int menteeId) => 'local_assessments_$menteeId';

  Future<List<Assessment>> _getLocalAssessments(int? menteeId) async {
    if (menteeId == null || menteeId <= 0) return const [];
    try {
      final raw = await _storage.read(_localKey(menteeId));
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw);
      if (list is List) {
        return list
            .whereType<Map>()
            .map((m) => Assessment.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (e) {
      debugPrint('[AssessmentsRepository] _getLocalAssessments error: $e');
    }
    return const [];
  }

  Future<void> _saveLocalAssessment(Assessment a) async {
    try {
      final existing = await _getLocalAssessments(a.menteeId);
      final updated = [a, ...existing.where((x) => x.id != a.id)];
      final jsonList = updated.map((item) => {
        'id': item.id,
        'mentee_id': item.menteeId,
        'mentee_name': item.menteeName,
        'mentor_id': item.mentorId,
        'mentor_name': item.mentorName,
        'facility_id': item.facilityId,
        'cycle_id': item.cycleId,
        'thematic_area_id': item.thematicAreaId,
        'area': item.area,
        'status': item.status,
        'prerequisites_met': item.prerequisitesMet,
        'theory_score': item.theoryScore,
        'theory_passed': item.theoryPassed,
        'aggregate_score': item.aggregateScore,
        'criteria_scores': item.criteriaScores.map((c) => c.toJson()).toList(),
        'checklist_items': item.checklistItems.map((c) => c.toJson()).toList(),
        'feedback': item.feedback,
        'created_at': item.createdAt.toIso8601String(),
        'finalized_at': item.finalizedAt?.toIso8601String(),
      }).toList();
      await _storage.write(_localKey(a.menteeId), jsonEncode(jsonList));
    } catch (e) {
      debugPrint('[AssessmentsRepository] _saveLocalAssessment error: $e');
    }
  }

  /// Lists assessments with optional filters, merging remote assessments with locally stored records.
  Future<List<Assessment>> list({
    int? page,
    int limit = 50,
    int? menteeId,
    int? mentorId,
    int? facilityId,
    int? cycleId,
    int? thematicAreaId,
    String? status,
  }) async {
    final remoteList = <Assessment>[];
    try {
      final query = <String, dynamic>{
        'page': ?page,
        'limit': limit,
        if (menteeId != null && menteeId > 0) 'mentee_id': menteeId,
        if (mentorId != null && mentorId > 0) 'mentor_id': mentorId,
        if (facilityId != null && facilityId > 0) 'facility_id': facilityId,
        if (cycleId != null && cycleId > 0) 'cycle_id': cycleId,
        if (thematicAreaId != null && thematicAreaId > 0)
          'thematic_area_id': thematicAreaId,
        if (status != null && status.isNotEmpty) 'status': status,
      };

      final res = await _dio.get(ApiEndpoints.assessments, queryParameters: query);
      final rawList = _extractList(res.data);
      final parsed = rawList
          .whereType<Map>()
          .map((m) => Assessment.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      remoteList.addAll(parsed);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] list failed: ${e.message} (status: ${e.response?.statusCode})');
    } catch (e) {
      debugPrint('[AssessmentsRepository] list unexpected error: $e');
    }

    // Merge with locally stored assessments only when offline (no remote fetch)
    final byId = <int, Assessment>{};
    for (final item in remoteList) {
      byId[item.id] = item;
    }
    if (remoteList.isEmpty) {
      final localList = await _getLocalAssessments(menteeId);
      for (final item in localList) {
        byId.putIfAbsent(item.id, () => item);
      }
    }

    final combined = byId.values.toList();
    combined.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return combined;
  }

  /// Fetches a single assessment with full criteria, checklist, and theory scores.
  Future<Assessment> getById(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.assessment(id));
      final data = _extractMap(res.data);
      if (data == null) throw StateError('Empty response for assessment $id');
      return Assessment.fromJson(data);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] getById failed: ${e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Creates a draft assessment for a mentee-mentor pair.
  Future<Assessment> create(CreateAssessmentRequest req) async {
    try {
      final res = await _dio.post(ApiEndpoints.assessments, data: req.toJson());
      final data = _extractMap(res.data);
      if (data == null) throw StateError('Empty assessment creation response');
      return Assessment.fromJson(data);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] create failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Sets criteria scores for an assessment (advances status to in_review).
  Future<void> setCriteriaScores(
    int assessmentId,
    List<AssessmentCriterionScore> criteria,
  ) async {
    try {
      await _dio.post(
        ApiEndpoints.assessmentCriteriaScores(assessmentId),
        data: {
          'criteria_scores': criteria.map((c) => c.toJson()).toList(),
        },
      );
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] setCriteriaScores failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Sets manually recorded pre-test rubric scores (manual fallback).
  /// POST /api/v1/assessments/{id}/pre-test-scores
  Future<void> setPreTestScores(
    int assessmentId,
    List<AssessmentCriterionScore> scores,
  ) async {
    try {
      await _dio.post(
        ApiEndpoints.assessmentPreTestScores(assessmentId),
        data: {
          'scores': scores.map((c) => c.toJson()).toList(),
        },
      );
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] setPreTestScores failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  Future<QuizSyncResult> _syncQuizStage(
    String path,
    String defaultStage,
    String label,
  ) async {
    try {
      final res = await _dio.post(path);
      final data = _extractMap(res.data);
      if (data != null) return QuizSyncResult.fromJson(data);
      return QuizSyncResult(synced: false, stage: defaultStage);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] $label failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Synchronizes the pre-test result from the latest valid completed PRETEST quiz attempt.
  /// POST /api/v1/assessments/{id}/sync-pre-test
  Future<QuizSyncResult> syncPreTest(int assessmentId) => _syncQuizStage(
        ApiEndpoints.assessmentSyncPreTest(assessmentId),
        'PRETEST',
        'syncPreTest',
      );

  /// Synchronizes the post-test result from the latest valid completed POST_TEST quiz attempt.
  /// POST /api/v1/assessments/{id}/sync-post-test
  Future<QuizSyncResult> syncPostTest(int assessmentId) => _syncQuizStage(
        ApiEndpoints.assessmentSyncPostTest(assessmentId),
        'POST_TEST',
        'syncPostTest',
      );

  /// GET /api/v1/assessment-passing-rules
  Future<List<AssessmentPassingRule>> listPassingRules() async {
    try {
      final res = await _dio.get(ApiEndpoints.assessmentPassingRules);
      return [
        for (final m in _extractList(res.data))
          if (m is Map)
            AssessmentPassingRule.fromJson(Map<String, dynamic>.from(m)),
      ];
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] listPassingRules failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// POST /api/v1/assessment-passing-rules
  Future<AssessmentPassingRule> createPassingRule({
    int? cycleId,
    int? thematicAreaId,
    required double preTestThreshold,
    required double postTestThreshold,
    required double practicalThreshold,
    bool isActive = true,
  }) async {
    try {
      final res = await _dio.post(
        ApiEndpoints.assessmentPassingRules,
        data: {
          'cycle_id': ?cycleId,
          'thematic_area_id': ?thematicAreaId,
          'pre_test_threshold': preTestThreshold,
          'post_test_threshold': postTestThreshold,
          'practical_threshold': practicalThreshold,
          'is_active': isActive,
        },
      );
      final data = _extractMap(res.data);
      if (data != null) return AssessmentPassingRule.fromJson(data);
      throw StateError('Empty response from createPassingRule');
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] createPassingRule failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/assessment-passing-rules/{id}
  Future<AssessmentPassingRule> getPassingRule(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.assessmentPassingRule(id));
      final data = _extractMap(res.data);
      if (data != null) return AssessmentPassingRule.fromJson(data);
      throw StateError('Empty response for passing rule $id');
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] getPassingRule failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// PATCH /api/v1/assessment-passing-rules/{id}
  Future<AssessmentPassingRule> updatePassingRule(
    int id, {
    int? cycleId,
    int? thematicAreaId,
    double? preTestThreshold,
    double? postTestThreshold,
    double? practicalThreshold,
    bool? isActive,
  }) async {
    try {
      final body = <String, dynamic>{
        'cycle_id': ?cycleId,
        'thematic_area_id': ?thematicAreaId,
        'pre_test_threshold': ?preTestThreshold,
        'post_test_threshold': ?postTestThreshold,
        'practical_threshold': ?practicalThreshold,
        'is_active': ?isActive,
      };
      final res = await _dio.patch(
        ApiEndpoints.assessmentPassingRule(id),
        data: body,
      );
      final data = _extractMap(res.data);
      if (data != null) return AssessmentPassingRule.fromJson(data);
      return await getPassingRule(id);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] updatePassingRule failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Returns pre-test, post-test, and practical certificate eligibility details.
  /// GET /api/v1/assessments/{id}/certificate-eligibility
  Future<AssessmentCertificateEligibility> getCertificateEligibility(
    int assessmentId,
  ) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.assessmentCertificateEligibility(assessmentId),
      );
      final data = _extractMap(res.data);
      if (data != null) {
        return AssessmentCertificateEligibility.fromJson(data);
      }
      throw StateError(
        'Empty response for certificate eligibility ($assessmentId)',
      );
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] getCertificateEligibility failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Submits or saves a draft practical checklist evaluation for an assessment.
  /// POST /api/v1/assessments/{id}/practical-evaluation
  Future<Assessment> submitPracticalEvaluation(
    int assessmentId, {
    int? checklistId,
    int? moduleId,
    required List<Map<String, dynamic>> responses,
    bool submit = false,
    int? practicalScore,
    String? notes,
    Map<String, dynamic>? payload,
  }) async {
    try {
      final body = <String, dynamic>{
        ...?payload,
        'checklist_id': ?checklistId,
        if (moduleId != null && moduleId > 0) 'module_id': moduleId,
        'responses': responses,
        'submit': submit,
        'practical_score': ?practicalScore,
        if (notes != null && notes.isNotEmpty) ...{
          'notes': notes,
          'practical_feedback': notes,
        },
      };
      final res = await _dio.post(
        ApiEndpoints.assessmentPracticalEvaluation(assessmentId),
        data: body,
      );
      final data = _extractMap(res.data);
      if (data != null) return Assessment.fromJson(data);
      return await getById(assessmentId);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] submitPracticalEvaluation failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Returns published practical checklist templates applicable to the assessment's thematic area.
  /// GET /api/v1/assessments/{id}/practical-checklist
  Future<List<Map<String, dynamic>>> getPracticalChecklists(
    int assessmentId, {
    String? procedure,
  }) async {
    try {
      final query = <String, dynamic>{
        if (procedure != null && procedure.isNotEmpty) 'procedure': procedure,
      };
      final res = await _dio.get(
        ApiEndpoints.assessmentPracticalChecklist(assessmentId),
        queryParameters: query.isEmpty ? null : query,
      );
      return [
        for (final m in _extractList(res.data))
          if (m is Map) Map<String, dynamic>.from(m),
      ];
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] getPracticalChecklists failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Lists published practical checklists for a thematic area.
  /// GET /api/v1/practical-checklists?thematic_area_id=...&status=published
  Future<List<Map<String, dynamic>>> getPublishedChecklists({
    int? thematicAreaId,
  }) async {
    int? areaOf(Map<String, dynamic> c) {
      final ta = c['thematicArea'] is Map
          ? c['thematicArea'] as Map
          : (c['thematic_area'] is Map ? c['thematic_area'] as Map : null);
      final mod = c['module'] is Map ? c['module'] as Map : null;
      final raw = c['thematic_area_id'] ??
          c['thematicAreaId'] ??
          ta?['id'] ??
          mod?['thematic_area_id'] ??
          mod?['thematicAreaId'];
      return raw == null ? null : int.tryParse('$raw');
    }

    Future<List<Map<String, dynamic>>> fetchAllPages(
      Map<String, dynamic> baseQuery,
    ) async {
      final items = <Map<String, dynamic>>[];
      var page = 1;
      var totalPages = 1;
      do {
        final res = await _dio.get(
          ApiEndpoints.practicalChecklists,
          queryParameters: {
            ...baseQuery,
            'page': page,
            'limit': 100,
          },
        );
        final body = res.data;
        final meta = body is Map ? _extractMap(body['meta']) : null;
        final parsedTotal = meta?['totalPages'] ?? meta?['total_pages'];
        if (parsedTotal != null) {
          totalPages = int.tryParse('$parsedTotal') ?? totalPages;
        }
        items.addAll([
          for (final m in _extractList(body))
            if (m is Map) Map<String, dynamic>.from(m),
        ]);
        page++;
      } while (page <= totalPages && page <= 10);
      return items;
    }

    try {
      var out = await fetchAllPages({
        'status': 'published',
        if (thematicAreaId != null && thematicAreaId > 0)
          'thematic_area_id': thematicAreaId,
      });
      if (out.isEmpty) {
        final all = await fetchAllPages(const {});
        out = [
          for (final c in all)
            if ((thematicAreaId == null ||
                    thematicAreaId <= 0 ||
                    areaOf(c) == thematicAreaId) &&
                (c['status'] == null ||
                    c['status'].toString().toLowerCase() == 'published'))
              c,
        ];
      }
      for (final c in out) {
        debugPrint(
            '[CHECKLISTS_ITEM] id=${c['id']} v=${c['version']} status=${c['status']} ta=${areaOf(c)} proc=${c['procedure']} title=${c['title']}');
      }
      debugPrint(
          '[CHECKLISTS] area=$thematicAreaId count=${out.length} ids=${[for (final c in out) c['id']]}');
      return out;
    } catch (e) {
      debugPrint('[AssessmentsRepository] getPublishedChecklists failed: $e');
      return const [];
    }
  }

  /// Retrieves a practical checklist with its ordered items.
  /// GET /api/v1/practical-checklists/{id}
  Future<Map<String, dynamic>?> getPracticalChecklistById(int checklistId) async {
    try {
      final res = await _dio.get(ApiEndpoints.practicalChecklist(checklistId));
      return _extractMap(res.data);
    } on DioException catch (e) {
      debugPrint(
          '[AssessmentsRepository] getPracticalChecklistById failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Records the practical assessment result (1-5 scale).
  /// POST /api/v1/assessments/{id}/practical-result
  Future<Assessment> setPracticalResult(
    int assessmentId, {
    required int score,
    String? feedback,
    String? notes,
    Map<String, dynamic>? payload,
  }) async {
    try {
      final body = <String, dynamic>{
        ...?payload,
        'practical_score': score,
        'score': score,
        if (feedback != null && feedback.isNotEmpty) 'feedback': feedback,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      };
      final res = await _dio.post(
        ApiEndpoints.assessmentPracticalResult(assessmentId),
        data: body,
      );
      final data = _extractMap(res.data);
      if (data != null) return Assessment.fromJson(data);
      return await getById(assessmentId);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] setPracticalResult failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Adds evidence (file reference) to an assessment.
  /// POST /api/v1/assessments/{id}/evidence
  Future<Map<String, dynamic>> addEvidence(
    int assessmentId, {
    String? fileUrl,
    String? fileName,
    String? fileType,
    String? description,
    Map<String, dynamic>? payload,
  }) async {
    try {
      final body = <String, dynamic>{
        ...?payload,
        if (fileUrl != null && fileUrl.isNotEmpty) 'file_url': fileUrl,
        if (fileName != null && fileName.isNotEmpty) 'file_name': fileName,
        if (fileType != null && fileType.isNotEmpty) 'file_type': fileType,
        if (description != null && description.isNotEmpty)
          'description': description,
      };
      final res = await _dio.post(
        ApiEndpoints.assessmentEvidence(assessmentId),
        data: body,
      );
      return _extractMap(res.data) ?? const {};
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] addEvidence failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Sets checklist items for an assessment.
  Future<void> setChecklistItems(
    int assessmentId,
    List<AssessmentChecklistItem> items,
  ) async {
    try {
      await _dio.post(
        ApiEndpoints.assessmentChecklistItems(assessmentId),
        data: {
          'checklist_items': items.map((i) => i.toJson()).toList(),
        },
      );
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] setChecklistItems failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Sets theory score (backend checks >= 80 for theory_passed).
  Future<void> setTheoryScore(int assessmentId, double theoryScore) async {
    try {
      await _dio.post(
        ApiEndpoints.assessmentTheoryScore(assessmentId),
        data: {'theory_score': theoryScore},
      );
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] setTheoryScore failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Sets the post-test score manually (manual fallback).
  /// POST /api/v1/assessments/{id}/post-test-score
  Future<void> setPostTestScore(
    int assessmentId,
    double postTestScore,
  ) async {
    try {
      await _dio.post(
        ApiEndpoints.assessmentPostTestScore(assessmentId),
        data: {'post_test_score': postTestScore},
      );
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] setPostTestScore failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Updates draft assessment feedback or prerequisites.
  Future<void> updateDetails(
    int assessmentId, {
    String? feedback,
    bool? prerequisitesMet,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (feedback != null) body['feedback'] = feedback;
      if (prerequisitesMet != null) body['prerequisites_met'] = prerequisitesMet;
      if (body.isEmpty) return;

      await _dio.patch(ApiEndpoints.assessment(assessmentId), data: body);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] updateDetails failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Finalizes an assessment (calculates aggregate score and signs off competency).
  /// If the assessment is still in `draft`, advances it to `in_review` via
  /// `setCriteriaScores` first before finalizing.
  Future<Assessment> finalize(int assessmentId) async {
    try {
      final res = await _dio.post(ApiEndpoints.assessmentFinalize(assessmentId));
      final data = _extractMap(res.data);
      if (data != null) return Assessment.fromJson(data);
      return await getById(assessmentId);
    } on DioException catch (e) {
      final raw = e.response?.data?.toString() ?? '';
      if (e.response?.statusCode == 400 &&
          raw.contains('INVALID_STATUS_TRANSITION')) {
        try {
          final current = await getById(assessmentId);
          await setPreTestScores(assessmentId, [
            AssessmentCriterionScore(
              criterion: 'Practical Competency',
              score: current.displayScore,
            ),
          ]);
          final retry =
              await _dio.post(ApiEndpoints.assessmentFinalize(assessmentId));
          final data = _extractMap(retry.data);
          if (data != null) return Assessment.fromJson(data);
          return await getById(assessmentId);
        } on DioException catch (e2) {
          debugPrint(
              '[AssessmentsRepository] finalize retry failed: ${e2.response?.data ?? e2.message}');
          throw apiExceptionFromDio(e2);
        }
      }
      debugPrint('[AssessmentsRepository] finalize failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Reviews a finalized assessment (Admins only).
  /// POST /api/v1/assessments/{id}/review
  Future<Assessment> review(
    int assessmentId, {
    String? feedback,
    String? notes,
    Map<String, dynamic>? payload,
  }) async {
    try {
      final body = <String, dynamic>{
        ...?payload,
        if (feedback != null && feedback.isNotEmpty) 'feedback': feedback,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      };
      final res = await _dio.post(
        ApiEndpoints.assessmentReview(assessmentId),
        data: body.isEmpty ? null : body,
      );
      final data = _extractMap(res.data);
      if (data != null) return Assessment.fromJson(data);
      return await getById(assessmentId);
    } on DioException catch (e) {
      debugPrint('[AssessmentsRepository] review failed: ${e.response?.data ?? e.message}');
      throw apiExceptionFromDio(e);
    }
  }

  /// Finds the currently active mentorship cycle ID.
  Future<int?> getActiveCycleId() async {
    try {
      final res = await _dio.get(ApiEndpoints.mentorshipCycles);
      final list = _extractList(res.data);
      for (final item in list) {
        if (item is Map && item['status'] == 'active') {
          return (item['id'] as num?)?.toInt();
        }
      }
      if (list.isNotEmpty && list.first is Map) {
        return (list.first['id'] as num?)?.toInt();
      }
    } catch (e) {
      debugPrint('[AssessmentsRepository] getActiveCycleId error: $e');
    }
    return null;
  }

  /// Fetches thematic areas scoped to a cycle.
  Future<List<Map<String, dynamic>>> getThematicAreasForCycle(int? cycleId) async {
    if (cycleId == null || cycleId <= 0) return const [];
    try {
      final res = await _dio.get(ApiEndpoints.cycleThematicAreas(cycleId));
      final list = _extractList(res.data);
      return [
        for (final item in list)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    } catch (e) {
      debugPrint('[AssessmentsRepository] getThematicAreas error: $e');
      return const [];
    }
  }

  /// High-level evaluation runner: creates the assessment, records criteria & checklist scores,
  /// saves feedback, and finalizes/signs off.
  /// If the remote backend rejects because the mentorship cycle is not yet active (status: planned),
  /// the evaluation is safely preserved on-device in secure storage and returned.
  Future<Assessment> conductEvaluation({
    int? existingAssessmentId,
    required int menteeId,
    required String menteeName,
    required int mentorId,
    required int facilityId,
    required int cycleId,
    int? thematicAreaId,
    String? thematicAreaName,
    bool prerequisitesMet = true,
    required List<AssessmentCriterionScore> criteriaScores,
    required List<AssessmentChecklistItem> checklistItems,
    double? theoryScore,
    String? feedback,
    bool finalizeSignOff = true,
  }) async {
    try {
      // 1. Reuse existing draft or create a new draft assessment on backend
      final id = existingAssessmentId ??
          (await create(
            CreateAssessmentRequest(
              menteeId: menteeId,
              mentorId: mentorId,
              facilityId: facilityId,
              cycleId: cycleId,
              thematicAreaId: thematicAreaId,
              prerequisitesMet: prerequisitesMet,
            ),
          ))
              .id;

      // 2. Set criteria scores
      if (criteriaScores.isNotEmpty) {
        await setCriteriaScores(id, criteriaScores);
      }

      // 3. Set checklist items
      if (checklistItems.isNotEmpty) {
        await setChecklistItems(id, checklistItems);
      }

      // 4. Set theory score if provided
      if (theoryScore != null) {
        await setTheoryScore(id, theoryScore);
      }

      // 5. Update feedback
      if (feedback != null && feedback.trim().isNotEmpty) {
        await updateDetails(id, feedback: feedback.trim(), prerequisitesMet: prerequisitesMet);
      }

      // 6. Record practical result & finalize if requested
      Assessment result;
      if (finalizeSignOff) {
        if (checklistItems.isNotEmpty) {
          final checked = checklistItems.where((i) => i.checked).length;
          final pct = (checked / checklistItems.length) * 100.0;
          await setPracticalResult(
            id,
            score: ((pct / 20).round()).clamp(1, 5),
            feedback: feedback?.trim(),
          );
        }
        result = await finalize(id);
      } else {
        result = await getById(id);
      }

      await _saveLocalAssessment(result);
      return result;
    } catch (e) {
      debugPrint('[AssessmentsRepository] Server rejected assessment (${e.toString()}). Preserving evaluation on device.');
      
      // Calculate local aggregate score
      final double aggScore = criteriaScores.isNotEmpty
          ? criteriaScores.fold<double>(0.0, (s, c) => s + c.score) / criteriaScores.length
          : 0.0;

      final localAssessment = Assessment(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        menteeId: menteeId,
        menteeName: menteeName,
        mentorId: mentorId,
        facilityId: facilityId,
        cycleId: cycleId,
        thematicAreaId: thematicAreaId,
        area: thematicAreaName ?? 'Clinical Competency',
        status: finalizeSignOff ? 'finalized' : 'in_review',
        prerequisitesMet: prerequisitesMet,
        theoryScore: theoryScore,
        theoryPassed: theoryScore != null ? theoryScore >= 80 : null,
        aggregateScore: aggScore,
        criteriaScores: criteriaScores,
        checklistItems: checklistItems,
        feedback: feedback ?? '',
        createdAt: DateTime.now(),
        finalizedAt: finalizeSignOff ? DateTime.now() : null,
      );

      await _saveLocalAssessment(localAssessment);
      return localAssessment;
    }
  }
}

final assessmentsRepositoryProvider = Provider<AssessmentsRepository>((ref) {
  return AssessmentsRepository(
    ref.watch(dioProvider),
    ref.watch(secureStorageProvider),
  );
});

final assessmentsProvider =
    FutureProvider.autoDispose.family<List<Assessment>, int?>((ref, menteeId) {
  final repo = ref.watch(assessmentsRepositoryProvider);
  return repo.list(menteeId: menteeId);
});

final assessmentDetailProvider =
    FutureProvider.autoDispose.family<Assessment, int>((ref, id) {
  final repo = ref.watch(assessmentsRepositoryProvider);
  return repo.getById(id);
});

final practicalChecklistsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, PracticalChecklistQuery>((ref, q) {
  final repo = ref.watch(assessmentsRepositoryProvider);
  return repo.getPracticalChecklists(q.assessmentId, procedure: q.procedure);
});

final practicalChecklistByIdProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, int>((ref, checklistId) {
  final repo = ref.watch(assessmentsRepositoryProvider);
  return repo.getPracticalChecklistById(checklistId);
});

final assessmentCertificateEligibilityProvider = FutureProvider.autoDispose
    .family<AssessmentCertificateEligibility, int>((ref, assessmentId) {
  final repo = ref.watch(assessmentsRepositoryProvider);
  return repo.getCertificateEligibility(assessmentId);
});

final assessmentPassingRulesProvider =
    FutureProvider.autoDispose<List<AssessmentPassingRule>>((ref) {
  return ref.watch(assessmentsRepositoryProvider).listPassingRules();
});

final assessmentPassingRuleProvider =
    FutureProvider.autoDispose.family<AssessmentPassingRule, int>((ref, id) {
  return ref.watch(assessmentsRepositoryProvider).getPassingRule(id);
});

final publishedChecklistsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, int?>((ref, thematicAreaId) {
  return ref
      .watch(assessmentsRepositoryProvider)
      .getPublishedChecklists(thematicAreaId: thematicAreaId);
});

/// Returns true if the mentorship cycle has ended or is closed/completed.
final cycleEndedProvider = FutureProvider.family<bool, int>((ref, cycleId) async {
  if (cycleId <= 0) return false;
  try {
    final res = await ref.watch(dioProvider).get(ApiEndpoints.mentorshipCycle(cycleId));
    final raw = res.data;
    final data = raw is Map && raw['data'] is Map
        ? Map<String, dynamic>.from(raw['data'] as Map)
        : (raw is Map ? Map<String, dynamic>.from(raw) : null);
    if (data == null) return false;
    final status = (data['status'] ?? '').toString().toLowerCase();
    if (status == 'completed' ||
        status == 'closed' ||
        status == 'ended' ||
        status == 'archived') {
      return true;
    }
    final endRaw = data['end_date'] ?? data['endDate'];
    if (endRaw != null) {
      final end = DateTime.tryParse(endRaw.toString());
      if (end != null && end.isBefore(DateTime.now())) {
        return true;
      }
    }
    return false;
  } catch (_) {
    return false;
  }
});
