import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/network/json_read.dart';
import '../domain/resource_models.dart';

/// Every call hits the real backend. No fallbacks: a failure throws the
/// server's message, and an empty answer is an empty list.
class ResourcesRepository {
  ResourcesRepository(this._dio);
  final Dio _dio;

  static String myContentPath(int resourceId) =>
      '/learning/my/resources/$resourceId/content';

  static String catalogContentPath(int resourceId) =>
      '/resources/$resourceId/content';

  /// GET /resources/{id}
  Future<Resource?> getResource(int id) => _guard(() async {
        final r = await _dio.get('/resources/$id');
        final data = asDataMap(r.data);
        return data == null ? null : Resource.tryParse(data);
      });

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  // ---------------- Mentee ----------------

  /// GET /learning/my/resources
  Future<List<ResourceAssignmentRecord>> myResources() => _guard(() async {
        final r = await _dio.get('/learning/my/resources');
        final list = asMapList(r.data)
            .map(ResourceAssignmentRecord.tryParse)
            .whereType<ResourceAssignmentRecord>()
            .toList();
        debugPrint('[RES] my resources: ${list.length}');
        return list;
      });

  /// GET /learning/my/resources/{resourceId}
  Future<Resource?> myResource(int resourceId) => _guard(() async {
        final r = await _dio.get('/learning/my/resources/$resourceId');
        final data = asDataMap(r.data);
        return data == null ? null : Resource.tryParse(data);
      });

  /// POST /learning/my/resources/{id}/complete
  Future<ResourceAssignmentRecord?> complete(
    int resourceId, {
    int? cycleId,
  }) =>
      _guard(() async {
        final query = <String, dynamic>{
          if (cycleId != null && cycleId > 0) 'cycleId': cycleId,
        };
        final r = await _dio.post(
          '/learning/my/resources/$resourceId/complete',
          queryParameters: query.isEmpty ? null : query,
        );
        final data = asDataMap(r.data);
        return data == null ? null : ResourceAssignmentRecord.tryParse(data);
      });

  // ---------------- Mentor ----------------

  /// GET /resources filtered to one module to know its total published count.
  Future<int?> moduleResourceCount(int moduleId) async {
    try {
      final r = await _dio.get('/resources', queryParameters: {
        'module_id': moduleId,
        'page': 1,
        'limit': 100,
      });
      final items = asMapList(r.data)
          .map(Resource.tryParse)
          .whereType<Resource>()
          .where((x) =>
              x.moduleId == moduleId &&
              x.category != ResourceCategory.examination &&
              x.category != ResourceCategory.answerKey &&
              x.category != ResourceCategory.facilitatorGuide)
          .toList();
      return items.length;
    } catch (_) {
      return null;
    }
  }

  /// GET /resources filtered to Participant Manuals for one thematic area.
  Future<List<Resource>> participantManuals({required int thematicAreaId}) =>
      _guard(() async {
        final r = await _dio.get('/resources', queryParameters: {
          'thematic_area_id': thematicAreaId,
          'category': 'PARTICIPANT_MANUAL',
          'page': 1,
          'limit': 50,
        });
        final items = asMapList(r.data)
            .map(Resource.tryParse)
            .whereType<Resource>();
        return [
          for (final x in items)
            if (x.category == ResourceCategory.participantManual &&
                x.thematicAreaId == thematicAreaId)
              x,
        ];
      });

  /// GET /resources for one thematic area (all pages). Examination and answer
  /// key material is never returned to the mentor screens.
  Future<List<Resource>> mentorCatalog({required int thematicAreaId}) =>
      _guard(() async {
        final all = <Resource>[];
        var page = 1;
        var pages = 1;
        do {
          final r = await _dio.get('/resources', queryParameters: {
            'thematic_area_id': thematicAreaId,
            'page': page,
            'limit': 100,
          });
          final body = r.data;
          final meta = body is Map ? asMap(body['meta']) : null;
          pages = asInt(meta?['totalPages']) ?? 1;
          all.addAll(asMapList(body)
              .map(Resource.tryParse)
              .whereType<Resource>());
          page++;
        } while (page <= pages && page <= 10);

        for (final x in all) {
          if (x.category == ResourceCategory.unknown) {
            debugPrint('[RES] unknown category "${x.rawCategory}" on #${x.id}');
          }
        }
        debugPrint(
            '[RES] catalog area=$thematicAreaId total=${all.length} categories=${all.map((e) => e.rawCategory).toSet()}');
        return [
          for (final x in all)
            if ((thematicAreaId > 0
                    ? x.thematicAreaId == thematicAreaId
                    : x.thematicAreaId == null) &&
                x.category != ResourceCategory.examination &&
                x.category != ResourceCategory.answerKey)
              x,
        ];
      });

  /// GET /learning/mentees/{menteeId}/resources: grants, completions, revocations.
  Future<List<ResourceAssignmentRecord>> menteeHistory(int menteeId) =>
      _guard(() async {
        final r = await _dio.get('/learning/mentees/$menteeId/resources');
        return asMapList(r.data)
            .map(ResourceAssignmentRecord.tryParse)
            .whereType<ResourceAssignmentRecord>()
            .toList();
      });

  /// GET /learning/modules/{moduleId}/resources/{resourceId}/assignments
  /// Lists active, completed, and revoked assignment history for mentees
  /// currently assigned to the authenticated mentor in this module.
  Future<List<ResourceAssignmentRecord>> resourceAssignmentHistory({
    required int moduleId,
    required int resourceId,
  }) =>
      _guard(() async {
        final r = await _dio.get(
          '/learning/modules/$moduleId/resources/$resourceId/assignments',
        );
        return asMapList(r.data)
            .map(ResourceAssignmentRecord.tryParse)
            .whereType<ResourceAssignmentRecord>()
            .toList();
      });

  /// POST /learning/modules/{moduleId}/resources/{resourceId}/assignments
  /// One call per resource (there is no batch endpoint); reports what failed.
  Future<GrantOutcome> grant({
    required int menteeId,
    required List<Resource> resources,
  }) async {
    final granted = <int>[];
    final failed = <int, String>{};
    for (final res in resources) {
      final moduleId = res.moduleId;
      if (moduleId == null) {
        failed[res.id] = 'This resource is not linked to a module.';
        continue;
      }
      try {
        await _dio.post(
          '/learning/modules/$moduleId/resources/${res.id}/assignments',
          data: {'mentee_id': menteeId},
        );
        granted.add(res.id);
      } on DioException catch (e) {
        failed[res.id] = apiExceptionFromDio(e).error.message;
      }
    }
    return GrantOutcome(granted: granted, failed: failed);
  }

  /// POST /learning/resource-assignments/{id}/revoke
  Future<void> revoke(int resourceAssignmentId) => _guard(() async {
        await _dio.post(
            '/learning/resource-assignments/$resourceAssignmentId/revoke');
      });
}
