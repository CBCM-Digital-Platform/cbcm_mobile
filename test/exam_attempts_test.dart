import 'dart:convert';
import 'dart:typed_data';

import 'package:cbcm_mobile/features/assessments/data/exams_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _ExamStubAdapter implements HttpClientAdapter {
  _ExamStubAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('ExamsRepository attempt flow (white-box)', () {
    test('startOrResumeAttempt posts stage and parses session + saved answers',
        () async {
      final adapter = _ExamStubAdapter((_) => _json({
            'success': true,
            'data': {
              'attempt': {
                'id': 601,
                'examId': 1,
                'stage': 'PRE_TEST',
                'status': 'IN_PROGRESS',
                'durationMinutes': 30,
                'remainingSeconds': 1795,
              },
              'questions': [
                {
                  'id': 10,
                  'questionText': 'Sample question?',
                  'order': 1,
                  'options': [
                    {'id': 1001, 'label': 'A', 'text': 'Option A'},
                    {'id': 1002, 'label': 'B', 'text': 'Option B'},
                  ],
                },
              ],
              'answers': [
                {'questionId': 10, 'optionId': 1001, 'revision': 2},
              ],
              'result': null,
            },
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ExamsRepository(dio);

      final session = await repo.startOrResumeAttempt(1, stage: 'PRE_TEST');

      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, '/exams/1/attempts');
      expect(adapter.requests.single.data, {'stage': 'PRE_TEST'});
      expect(session.attemptId, 601);
      expect(session.examId, 1);
      expect(session.remainingSeconds, 1795);
      expect(session.paper.questions, hasLength(1));
      expect(session.savedAnswers, {10: 1001});
      expect(session.revisions, {10: 2});
    });

    test('saveAttemptAnswer sends PUT with optionId and expectedRevision',
        () async {
      final adapter = _ExamStubAdapter((_) => _json({
            'success': true,
            'data': {
              'attemptId': 601,
              'questionId': 10,
              'optionId': 1002,
              'revision': 3,
            },
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ExamsRepository(dio);

      final nextRev = await repo.saveAttemptAnswer(
        1,
        601,
        questionId: 10,
        optionId: 1002,
        expectedRevision: 2,
      );

      final req = adapter.requests.single;
      expect(req.method, 'PUT');
      expect(req.path, '/exams/1/attempts/601/answers/10');
      expect(req.data, {'optionId': 1002, 'expectedRevision': 2});
      expect(nextRev, 3);
    });

    test('getAttemptStatus parses status and remainingSeconds', () async {
      final adapter = _ExamStubAdapter((_) => _json({
            'success': true,
            'data': {
              'attemptId': 601,
              'status': 'IN_PROGRESS',
              'remainingSeconds': 420,
            },
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ExamsRepository(dio);

      final status = await repo.getAttemptStatus(1, 601);

      expect(adapter.requests.single.path, '/exams/1/attempts/601/status');
      expect(status.attemptId, 601);
      expect(status.remainingSeconds, 420);
      expect(status.isExpired, isFalse);
    });

    test('submitAttempt posts submit and parses nested ExamResult', () async {
      final adapter = _ExamStubAdapter((_) => _json({
            'success': true,
            'data': {
              'attemptId': 601,
              'status': 'SUBMITTED',
              'result': {
                'stage': 'PRE_TEST',
                'earnedMarks': 4,
                'totalMarks': 5,
                'percentage': 80,
              },
            },
          }, statusCode: 201));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ExamsRepository(dio);

      final res = await repo.submitAttempt(1, 601);

      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, '/exams/1/attempts/601/submit');
      expect(res.examId, 1);
      expect(res.earnedMarks, 4);
      expect(res.totalMarks, 5);
      expect(res.percentage, 80);
    });

    test('fetchQuestions returns null cleanly on 400 attempt_id error',
        () async {
      final adapter = _ExamStubAdapter((_) => _json({
            'success': false,
            'error': {
              'code': 'VALIDATION_ERROR',
              'message': 'attempt_id must be a positive integer.',
            },
          }, statusCode: 400));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ExamsRepository(dio);

      final paper = await repo.fetchQuestions(
        stage: 'PRE_TEST',
        cycleId: 12,
        thematicAreaId: 8,
      );

      expect(paper, isNull);
    });

    test('fetchQuestions passes attempt_id when provided', () async {
      final adapter = _ExamStubAdapter((_) => _json({
            'success': true,
            'data': {
              'id': 1,
              'title': 'FP Exam',
              'stage': 'PRE_TEST',
              'cycleId': 12,
              'thematicAreaId': 8,
              'questions': [],
            },
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ExamsRepository(dio);

      final paper = await repo.fetchQuestions(
        stage: 'PRE_TEST',
        cycleId: 12,
        thematicAreaId: 8,
        attemptId: 601,
      );

      expect(adapter.requests.single.queryParameters['attempt_id'], 601);
      expect(paper?.id, 1);
    });
  });
}
