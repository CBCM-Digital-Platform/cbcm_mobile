import 'package:dio/dio.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../domain/learning_resource.dart';
import '../domain/resource_repository.dart';

class DioResourceRepository implements ResourceRepository {
  const DioResourceRepository(this._dio, {this.isMentor = false});

  final Dio _dio;
  final bool isMentor;

  @override
  Future<List<LearningResource>> getResources() async {
    if (isMentor) {
      // Mentor access: fetch catalog resources directly
      try {
        final res = await _dio.get(
          ApiEndpoints.resources,
          queryParameters: {'limit': 100},
        );
        final raw = res.data;
        final list = raw is Map && raw['data'] is List
            ? raw['data'] as List
            : (raw is List ? raw : const []);

        return list
            .whereType<Map>()
            .map((item) => _fromResourceJson(Map<String, dynamic>.from(item)))
            .toList();
      } on DioException catch (e) {
        throw apiExceptionFromDio(e);
      }
    } else {
      // Mentee access: fetch mentee's personally assigned resources
      try {
        final myRes = await _dio.get(ApiEndpoints.menteeMyResources);
        final myRaw = myRes.data;
        final myList = myRaw is Map && myRaw['data'] is List
            ? myRaw['data'] as List
            : (myRaw is List ? myRaw : const []);

        return myList
            .whereType<Map>()
            .map((item) => _fromResourceJson(Map<String, dynamic>.from(item)))
            .toList();
      } on DioException catch (e) {
        throw apiExceptionFromDio(e);
      }
    }
  }

  @override
  Future<LearningResource?> getResource(String id) async {
    try {
      final intId = int.tryParse(id);
      final res = await _dio.get(
        intId != null ? ApiEndpoints.resource(intId) : '/resources/$id',
      );
      final raw = res.data;
      final map = raw is Map && raw['data'] is Map
          ? raw['data'] as Map
          : (raw is Map ? raw : null);
      if (map != null) {
        return _fromResourceJson(Map<String, dynamic>.from(map));
      }
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
    return null;
  }

  @override
  Future<void> assignToMentee(int menteeId, Set<String> resourceIds,
      {int? moduleId, Map<String, int?>? moduleIds}) async {
    for (final rId in resourceIds) {
      final intId = int.tryParse(rId);
      if (intId == null) continue;
      final modId = moduleIds?[rId] ?? moduleId;

      // 1. Try module resource assignment if moduleId is known
      if (modId != null) {
        try {
          await _dio.post(
            ApiEndpoints.moduleResourceAssignments(modId, intId),
            data: {'mentee_id': menteeId},
          );
          continue;
        } on DioException catch (e) {
          if (e.response?.statusCode != 404 && e.response?.statusCode != 405) {
            throw apiExceptionFromDio(e);
          }
        }
      }

      // 2. Direct assignment endpoint: POST /resources/{id}/mentees/{menteeId}
      try {
        await _dio.post(ApiEndpoints.resourceMentee(intId, menteeId));
      } on DioException catch (e) {
        // If direct endpoint gave 404 and we don't have moduleId yet, inspect resource to find moduleId
        if (e.response?.statusCode == 404 && modId == null) {
          try {
            final rRes = await _dio.get(ApiEndpoints.resource(intId));
            final rData = rRes.data is Map ? (rRes.data['data'] ?? rRes.data) : null;
            final discModId = (rData is Map
                ? (rData['moduleId'] ??
                    rData['module_id'] ??
                    (rData['module'] is Map ? rData['module']['id'] : null))
                : null) as num?;
            if (discModId != null) {
              await _dio.post(
                ApiEndpoints.moduleResourceAssignments(discModId.toInt(), intId),
                data: {'mentee_id': menteeId},
              );
              continue;
            }
          } catch (_) {}
        }
        throw apiExceptionFromDio(e);
      }
    }
  }

  @override
  Future<void> revokeFromMentee(int menteeId, Set<String> resourceIds,
      {int? moduleId, Map<String, int?>? moduleIds}) async {
    for (final rId in resourceIds) {
      final intId = int.tryParse(rId);
      if (intId == null) continue;
      final modId = moduleIds?[rId] ?? moduleId;

      try {
        await _dio.delete(ApiEndpoints.resourceMentee(intId, menteeId));
      } on DioException catch (e) {
        if (modId != null && e.response?.statusCode == 404) {
          try {
            await _dio.delete(ApiEndpoints.menteeModuleAssignment(modId, menteeId));
            continue;
          } catch (_) {}
        }
        throw apiExceptionFromDio(e);
      }
    }
  }

  @override
  Future<void> setStarred(String resourceId, bool starred) async {
    // Starred state is maintained per-user in secure storage on the phone.
  }

  LearningResource _fromResourceJson(Map<String, dynamic> raw) {
    final res = raw['resource'] is Map ? raw['resource'] as Map : null;
    final j = res != null ? Map<String, dynamic>.from(res) : raw;

    final id = (j['id'] ?? raw['resourceId'] ?? raw['resource_id'] ?? '').toString();
    final title = (j['title'] ?? 'Learning Resource').toString();
    final type = _parseType(j['type']);

    final thematic = j['thematicArea'] is Map
        ? j['thematicArea'] as Map
        : (j['thematic_area'] is Map ? j['thematic_area'] as Map : null);

    final thematicAreaId =
        (j['thematicAreaId'] ?? j['thematic_area_id'] ?? thematic?['id'] as num?)
            ?.toInt();
    final thematicAreaName =
        (thematic?['name'] ?? thematic?['title'] ?? '').toString();

    final category = thematicAreaName.isNotEmpty
        ? thematicAreaName
        : (j['module'] is Map
            ? (j['module']['title'] ?? 'General').toString()
            : (j['category'] ?? 'General').toString());

    final rawCategory = (j['category'] ?? '').toString();
    final moduleId =
        (j['moduleId'] ?? j['module_id'] ?? (j['module'] is Map ? j['module']['id'] : null) as num?)
            ?.toInt();
    final isRequired = j['isRequired'] == true || j['is_required'] == true;

    final fileMap = j['file'] is Map ? j['file'] as Map : null;
    final sizeBytes = (fileMap?['sizeBytes'] ??
            fileMap?['size_bytes'] ??
            j['file_size_bytes'] ??
            j['sizeBytes'] ??
            0) as num;

    final desc = (j['description'] ??
            (j['module'] is Map ? j['module']['title'] : ''))
        .toString();

    final directUrl = j['url']?.toString();
    final downloadUrl = (directUrl != null && directUrl.trim().isNotEmpty)
        ? directUrl
        : (int.tryParse(id) != null
            ? ApiEndpoints.resourceContent(int.parse(id))
            : '/resources/$id/content');

    return LearningResource(
      id: id,
      title: title,
      type: type,
      category: category,
      sizeBytes: sizeBytes.toInt(),
      description: desc,
      downloadUrl: downloadUrl,
      thematicAreaId: thematicAreaId,
      thematicAreaName: thematicAreaName,
      rawCategory: rawCategory,
      moduleId: moduleId,
      isRequired: isRequired,
    );
  }

  ResourceType _parseType(dynamic raw) {
    final s = (raw ?? '').toString().toLowerCase().trim();
    if (s == 'pdf') return ResourceType.pdf;
    if (s == 'video' || s == 'mp4') return ResourceType.video;
    if (s == 'audio' || s == 'mp3') return ResourceType.audio;
    return ResourceType.other;
  }
}
