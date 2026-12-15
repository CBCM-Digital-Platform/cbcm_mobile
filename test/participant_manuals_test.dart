import 'dart:convert';
import 'dart:typed_data';

import 'package:cbcm_mobile/features/messaging/data/messaging_providers.dart';
import 'package:cbcm_mobile/features/resources/data/resources_providers.dart';
import 'package:cbcm_mobile/features/resources/data/resources_repository.dart';
import 'package:cbcm_mobile/features/resources/domain/resource_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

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

ResponseBody _jsonResponse(Object data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('ResourcesRepository.participantManuals (white-box)', () {
    test('sends single GET /resources with category=PARTICIPANT_MANUAL',
        () async {
      final adapter = _StubAdapter((_) => _jsonResponse({
            'success': true,
            'data': [
              {
                'id': 10,
                'title': 'FP Participant Manual',
                'type': 'pdf',
                'category': 'PARTICIPANT_MANUAL',
                'thematicAreaId': 8,
              },
            ],
            'meta': {'totalPages': 5},
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ResourcesRepository(dio);

      final result = await repo.participantManuals(thematicAreaId: 8);

      expect(adapter.requests, hasLength(1));
      final req = adapter.requests.single;
      expect(req.path, '/resources');
      expect(req.queryParameters, {
        'thematic_area_id': 8,
        'category': 'PARTICIPANT_MANUAL',
        'page': 1,
        'limit': 50,
      });
      expect(result, hasLength(1));
      expect(result.single.id, 10);
      expect(result.single.category, ResourceCategory.participantManual);
    });

    test('filters out wrong category or wrong thematicAreaId', () async {
      final adapter = _StubAdapter((_) => _jsonResponse({
            'data': [
              {
                'id': 1,
                'title': 'Valid Manual',
                'type': 'pdf',
                'category': 'PARTICIPANT_MANUAL',
                'thematicAreaId': 8,
              },
              {
                'id': 2,
                'title': 'Null Area Manual',
                'type': 'pdf',
                'category': 'PARTICIPANT_MANUAL',
              },
              {
                'id': 3,
                'title': 'Other Area Manual',
                'type': 'pdf',
                'category': 'PARTICIPANT_MANUAL',
                'thematicAreaId': 99,
              },
              {
                'id': 4,
                'title': 'Guide Leak',
                'type': 'pdf',
                'category': 'FACILITATOR_GUIDE',
                'thematicAreaId': 8,
              },
            ],
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ResourcesRepository(dio);

      final result = await repo.participantManuals(thematicAreaId: 8);

      expect(result.map((r) => r.id).toList(), [1]);
    });

    test('mentorCatalog enforces strict area and preserves General/Others',
        () async {
      final adapter = _StubAdapter((_) => _jsonResponse({
            'data': [
              {
                'id': 1,
                'title': 'Area 8 Training',
                'type': 'presentation',
                'category': 'POWERPOINT_PRESENTATION',
                'thematicAreaId': 8,
              },
              {
                'id': 2,
                'title': 'General Resource',
                'type': 'pdf',
                'category': 'PARTICIPANT_MANUAL',
              },
            ],
            'meta': {'totalPages': 1},
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final repo = ResourcesRepository(dio);

      final area8 = await repo.mentorCatalog(thematicAreaId: 8);
      final general = await repo.mentorCatalog(thematicAreaId: 0);

      expect(area8.map((r) => r.id).toList(), [1]);
      expect(general.map((r) => r.id).toList(), [2]);
    });
  });

  group('participantManualsProvider (white-box)', () {
    test('caches response in memory across reads', () async {
      final adapter = _StubAdapter((_) => _jsonResponse({
            'data': [
              {
                'id': 21,
                'title': 'Cached Manual',
                'type': 'pdf',
                'category': 'PARTICIPANT_MANUAL',
                'thematicAreaId': 8,
              },
            ],
          }));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(overrides: [
        currentUserIdProvider.overrideWith((ref) => Future.value(19)),
        resourcesRepositoryProvider.overrideWithValue(ResourcesRepository(dio)),
      ]);
      addTearDown(container.dispose);

      await container.read(currentUserIdProvider.future);
      final first = await container.read(participantManualsProvider(8).future);
      final second = await container.read(participantManualsProvider(8).future);

      expect(first.map((r) => r.id), [21]);
      expect(second.map((r) => r.id), [21]);
      expect(adapter.requests, hasLength(1));
    });

    test('returns empty list instead of throwing on server error', () async {
      final adapter = _StubAdapter(
        (_) => _jsonResponse({'message': 'Forbidden'}, statusCode: 403),
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(overrides: [
        currentUserIdProvider.overrideWith((ref) => Future.value(19)),
        resourcesRepositoryProvider.overrideWithValue(ResourcesRepository(dio)),
      ]);
      addTearDown(container.dispose);

      await container.read(currentUserIdProvider.future);
      final result = await container.read(participantManualsProvider(8).future);

      expect(result, isEmpty);
      expect(adapter.requests, hasLength(1));
    });
  });
}
