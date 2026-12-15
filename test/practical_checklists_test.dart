import 'dart:convert';
import 'dart:typed_data';

import 'package:cbcm_mobile/core/storage/secure_storage.dart';
import 'package:cbcm_mobile/features/assessments/data/assessments_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _PaginatedStubAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final page = options.queryParameters['page'] ?? 1;
    final payload = page == 1
        ? {
            'data': [
              {'id': 13, 'thematic_area_id': 8, 'status': 'published'},
            ],
            'meta': {'page': 1, 'limit': 100, 'total': 2, 'totalPages': 2},
          }
        : {
            'data': [
              {'id': 5, 'thematic_area_id': 8, 'status': 'published'},
            ],
            'meta': {'page': 2, 'limit': 100, 'total': 2, 'totalPages': 2},
          };
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('getPublishedChecklists paginates through all totalPages', () async {
    final adapter = _PaginatedStubAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
      ..httpClientAdapter = adapter;
    final repo = AssessmentsRepository(dio, SecureStorage());

    final list = await repo.getPublishedChecklists(thematicAreaId: 8);

    expect(adapter.requests, hasLength(2));
    expect(adapter.requests[0].queryParameters['page'], 1);
    expect(adapter.requests[0].queryParameters['limit'], 100);
    expect(adapter.requests[1].queryParameters['page'], 2);
    expect(list.map((c) => c['id']).toList(), [13, 5]);
  });
}
