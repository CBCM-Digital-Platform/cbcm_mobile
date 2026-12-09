import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../messaging/data/messaging_providers.dart';

int? _int(Object? v) => v == null ? null : int.tryParse('$v');
double? _num(Object? v) => v == null ? null : double.tryParse('$v');
DateTime? _date(Object? v) =>
    v == null ? null : DateTime.tryParse(v.toString());

class MenteeModuleProgress {
  const MenteeModuleProgress({
    required this.id,
    required this.moduleId,
    required this.menteeId,
    required this.status,
    required this.completionPercentage,
    this.assignedBy,
    this.assignedAt,
    this.startedAt,
    this.lastAccessedAt,
    this.completedAt,
    this.moduleTitle,
    this.moduleDescription,
    this.thematicAreaId,
    this.thematicAreaName,
    this.cycleId,
  });

  final int id;
  final int moduleId;
  final int menteeId;
  final String status;
  final double completionPercentage;
  final int? assignedBy;
  final DateTime? assignedAt;
  final DateTime? startedAt;
  final DateTime? lastAccessedAt;
  final DateTime? completedAt;
  final String? moduleTitle;
  final String? moduleDescription;
  final int? thematicAreaId;
  final String? thematicAreaName;
  final int? cycleId;

  bool get isCompleted =>
      status.toLowerCase() == 'completed' ||
      completedAt != null ||
      completionPercentage >= 100;

  factory MenteeModuleProgress.fromJson(Map<String, dynamic> json) {
    final mod = json['module'] is Map ? json['module'] as Map : null;
    final ta = mod?['thematicArea'] is Map
        ? mod!['thematicArea'] as Map
        : (mod?['thematic_area'] is Map
            ? mod!['thematic_area'] as Map
            : (json['thematicArea'] is Map
                ? json['thematicArea'] as Map
                : (json['thematic_area'] is Map
                    ? json['thematic_area'] as Map
                    : null)));
    return MenteeModuleProgress(
      id: _int(json['id']) ?? 0,
      moduleId: _int(json['moduleId'] ?? json['module_id'] ?? mod?['id']) ?? 0,
      menteeId: _int(json['menteeId'] ?? json['mentee_id']) ?? 0,
      status: (json['status'] ?? 'not_started').toString(),
      completionPercentage:
          _num(json['completionPercentage'] ?? json['completion_percentage']) ??
              0.0,
      assignedBy: _int(json['assignedBy'] ?? json['assigned_by']),
      assignedAt: _date(json['assignedAt'] ?? json['assigned_at']),
      startedAt: _date(json['startedAt'] ?? json['started_at']),
      lastAccessedAt:
          _date(json['lastAccessedAt'] ?? json['last_accessed_at']),
      completedAt: _date(json['completedAt'] ?? json['completed_at']),
      moduleTitle: (mod?['title'] ??
              mod?['name'] ??
              json['moduleTitle'] ??
              json['title'] ??
              json['name'])
          ?.toString(),
      moduleDescription:
          (mod?['description'] ?? json['description'])?.toString(),
      thematicAreaId: _int(
        mod?['thematicAreaId'] ??
            mod?['thematic_area_id'] ??
            ta?['id'] ??
            json['thematicAreaId'] ??
            json['thematic_area_id'],
      ),
      thematicAreaName: (ta?['name'] ??
              ta?['title'] ??
              json['thematicAreaName'] ??
              json['thematic_area_name'])
          ?.toString(),
      cycleId: _int(
        json['cycleId'] ??
            json['cycle_id'] ??
            (json['cycle'] is Map ? (json['cycle'] as Map)['id'] : null),
      ),
    );
  }
}

class MenteeModuleProgressQuery {
  const MenteeModuleProgressQuery({
    required this.moduleId,
    this.cycleId,
  });

  final int moduleId;
  final int? cycleId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MenteeModuleProgressQuery &&
          moduleId == other.moduleId &&
          cycleId == other.cycleId;

  @override
  int get hashCode => Object.hash(moduleId, cycleId);
}

class EnrolledCourse {
  const EnrolledCourse({
    required this.id,
    required this.name,
    this.cycleName,
    this.startDate,
    this.endDate,
  });

  final int id;
  final String name;
  final String? cycleName;
  final DateTime? startDate;
  final DateTime? endDate;
}

class ModuleCompletionRepository {
  ModuleCompletionRepository(this._dio);
  final Dio _dio;

  Future<MenteeModuleProgress> _fetchModuleProgress(
    String path,
    int moduleId, {
    int? cycleId,
  }) async {
    try {
      final query = <String, dynamic>{
        'cycleId': ?cycleId,
      };
      final res = await _dio.get(
        path,
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = res.data;
      final unwrapped = raw is Map && raw['data'] is Map ? raw['data'] : raw;
      if (unwrapped is Map) {
        return MenteeModuleProgress.fromJson(
          Map<String, dynamic>.from(unwrapped),
        );
      }
      return MenteeModuleProgress(
        id: 0,
        moduleId: moduleId,
        menteeId: 0,
        status: 'not_started',
        completionPercentage: 0,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/learning/my/modules
  /// Enriches each module with its real backend thematicAreaId / thematicAreaName
  /// from /learning/modules and /thematic-areas if not already nested.
  Future<List<MenteeModuleProgress>> getMyModules() async {
    try {
      final res = await _dio.get(ApiEndpoints.menteeMyModules);
      final raw = res.data;
      final list = raw is Map && raw['data'] is List
          ? raw['data'] as List
          : (raw is List ? raw : const <dynamic>[]);
      final parsed = [
        for (final item in list)
          if (item is Map)
            MenteeModuleProgress.fromJson(Map<String, dynamic>.from(item)),
      ];
      if (parsed.isEmpty) return parsed;

      final needsMeta = parsed.any((m) =>
          m.thematicAreaId == null ||
          (m.thematicAreaName == null || m.thematicAreaName!.isEmpty) ||
          (m.moduleTitle == null || m.moduleTitle!.isEmpty));
      if (!needsMeta) return parsed;

      final modById = <int, Map<String, dynamic>>{};
      final areaNames = <int, String>{};
      await Future.wait([
        _dio.get(ApiEndpoints.learningModules).then((r) {
          final mRaw = r.data;
          final mList = mRaw is Map && mRaw['data'] is List
              ? mRaw['data'] as List
              : (mRaw is List ? mRaw : const <dynamic>[]);
          for (final item in mList) {
            if (item is Map) {
              final m = Map<String, dynamic>.from(item);
              final id = _int(m['id']);
              if (id != null) modById[id] = m;
            }
          }
        }).catchError((_) {}),
        _dio.get(ApiEndpoints.thematicAreas).then((r) {
          final aRaw = r.data;
          final aList = aRaw is Map && aRaw['data'] is List
              ? aRaw['data'] as List
              : (aRaw is List ? aRaw : const <dynamic>[]);
          for (final item in aList) {
            if (item is Map) {
              final id = _int(item['id']);
              final name = (item['name'] ?? item['title'])?.toString().trim();
              if (id != null && name != null && name.isNotEmpty) {
                areaNames[id] = name;
              }
            }
          }
        }).catchError((_) {}),
      ]);

      return [
        for (final m in parsed)
          () {
            final meta = modById[m.moduleId];
            final metaTa = meta?['thematicArea'] is Map
                ? meta!['thematicArea'] as Map
                : (meta?['thematic_area'] is Map
                    ? meta!['thematic_area'] as Map
                    : null);
            final resolvedTaId = m.thematicAreaId ??
                _int(meta?['thematicAreaId'] ??
                    meta?['thematic_area_id'] ??
                    metaTa?['id']);
            final resolvedTaName = (m.thematicAreaName?.isNotEmpty == true)
                ? m.thematicAreaName
                : (metaTa?['name'] ??
                        metaTa?['title'] ??
                        (resolvedTaId != null ? areaNames[resolvedTaId] : null))
                    ?.toString();
            final resolvedTitle = (m.moduleTitle?.isNotEmpty == true)
                ? m.moduleTitle
                : (meta?['title'] ?? meta?['name'])?.toString();
            final resolvedDesc = (m.moduleDescription?.isNotEmpty == true)
                ? m.moduleDescription
                : meta?['description']?.toString();
            return MenteeModuleProgress(
              id: m.id,
              moduleId: m.moduleId,
              menteeId: m.menteeId,
              status: m.status,
              completionPercentage: m.completionPercentage,
              assignedBy: m.assignedBy,
              assignedAt: m.assignedAt,
              startedAt: m.startedAt,
              lastAccessedAt: m.lastAccessedAt,
              completedAt: m.completedAt,
              moduleTitle: resolvedTitle,
              moduleDescription: resolvedDesc,
              thematicAreaId: resolvedTaId,
              thematicAreaName: resolvedTaName,
            );
          }(),
      ];
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/learning/my/modules/{moduleId}
  Future<MenteeModuleProgress> getModuleProgress(
    int moduleId, {
    int? cycleId,
  }) =>
      _fetchModuleProgress(
        ApiEndpoints.menteeMyModule(moduleId),
        moduleId,
        cycleId: cycleId,
      );

  /// GET /api/v1/learning/my/modules/{moduleId}/progress
  Future<MenteeModuleProgress> getModuleResourceProgress(
    int moduleId, {
    int? cycleId,
  }) =>
      _fetchModuleProgress(
        ApiEndpoints.menteeMyModuleProgress(moduleId),
        moduleId,
        cycleId: cycleId,
      );

  /// GET /api/v1/learning/my/modules/{moduleId}/resources/progress
  Future<MenteeModuleProgress> getRequiredResourcesProgress(
    int moduleId, {
    int? cycleId,
  }) =>
      _fetchModuleProgress(
        ApiEndpoints.menteeMyModuleResourcesProgress(moduleId),
        moduleId,
        cycleId: cycleId,
      );

  /// POST /api/v1/learning/my/modules/{moduleId}/confirm-completion
  Future<MenteeModuleProgress> confirmModuleCompletion(
    int moduleId, {
    int? cycleId,
  }) async {
    try {
      final query = <String, dynamic>{
        'cycleId': ?cycleId,
      };
      final res = await _dio.post(
        ApiEndpoints.menteeConfirmModuleCompletion(moduleId),
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = res.data;
      final unwrapped = raw is Map && raw['data'] is Map ? raw['data'] : raw;
      if (unwrapped is Map && unwrapped.isNotEmpty) {
        return MenteeModuleProgress.fromJson(
          Map<String, dynamic>.from(unwrapped),
        );
      }
      return MenteeModuleProgress(
        id: 0,
        moduleId: moduleId,
        menteeId: 0,
        status: 'completed',
        completionPercentage: 100,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/assignments/mentees/{menteeId}/assignments
  /// Returns the distinct Thematic Areas (courses) the mentee is enrolled in,
  /// along with their cycle start & end dates.
  Future<List<EnrolledCourse>> getEnrolledThematicAreas(int menteeId) async {
    try {
      final res = await _dio.get('/assignments/mentees/$menteeId/assignments');
      final raw = res.data;
      final list = raw is Map && raw['data'] is List
          ? raw['data'] as List
          : (raw is List ? raw : const <dynamic>[]);

      final courses = <int, EnrolledCourse>{};
      final missingAreaIds = <int>{};
      final missingCycleIds = <int, int>{}; // taId -> cycleId

      for (final item in list) {
        if (item is! Map) continue;
        final status = (item['status'] ?? '').toString().toLowerCase();
        if (status == 'revoked' || status == 'cancelled' || status == 'inactive') {
          continue;
        }
        final ta = item['thematicArea'] is Map
            ? item['thematicArea'] as Map
            : (item['thematic_area'] is Map ? item['thematic_area'] as Map : null);
        final taId = _int(
          item['thematicAreaId'] ?? item['thematic_area_id'] ?? ta?['id'],
        );
        if (taId == null || taId <= 0) continue;

        final taName = (ta?['name'] ??
                ta?['title'] ??
                item['thematicAreaName'] ??
                item['thematic_area_name'])
            ?.toString()
            .trim();

        final cyc = item['cycle'] is Map
            ? item['cycle'] as Map
            : (item['mentorship_cycle'] is Map
                ? item['mentorship_cycle'] as Map
                : null);
        final cycleId =
            _int(cyc?['id'] ?? item['cycle_id'] ?? item['cycleId']);
        final cycleName = (cyc?['name'] ??
                cyc?['title'] ??
                item['cycle_name'] ??
                item['cycleName'])
            ?.toString()
            .trim();
        final startDate =
            _date(cyc?['start_date'] ?? cyc?['startDate'] ?? item['start_date']);
        final endDate =
            _date(cyc?['end_date'] ?? cyc?['endDate'] ?? item['end_date']);

        if (taName == null || taName.isEmpty) {
          missingAreaIds.add(taId);
        }
        if ((startDate == null || endDate == null) && cycleId != null) {
          missingCycleIds[taId] = cycleId;
        }

        courses.putIfAbsent(
          taId,
          () => EnrolledCourse(
            id: taId,
            name: taName ?? '',
            cycleName: cycleName,
            startDate: startDate,
            endDate: endDate,
          ),
        );
      }

      if (missingAreaIds.isNotEmpty) {
        try {
          final aRes = await _dio.get(ApiEndpoints.thematicAreas);
          final aRaw = aRes.data;
          final aList = aRaw is Map && aRaw['data'] is List
              ? aRaw['data'] as List
              : (aRaw is List ? aRaw : const <dynamic>[]);
          for (final item in aList) {
            if (item is Map) {
              final id = _int(item['id']);
              final name = (item['name'] ?? item['title'])?.toString().trim();
              if (id != null &&
                  name != null &&
                  name.isNotEmpty &&
                  courses.containsKey(id) &&
                  courses[id]!.name.isEmpty) {
                final old = courses[id]!;
                courses[id] = EnrolledCourse(
                  id: old.id,
                  name: name,
                  cycleName: old.cycleName,
                  startDate: old.startDate,
                  endDate: old.endDate,
                );
              }
            }
          }
        } catch (_) {}
      }

      if (missingCycleIds.isNotEmpty) {
        await Future.wait([
          for (final entry in missingCycleIds.entries)
            _dio.get(ApiEndpoints.cycleDetails(entry.value)).then((cRes) {
              final cRaw = cRes.data;
              final cData = cRaw is Map && cRaw['data'] is Map
                  ? cRaw['data'] as Map
                  : (cRaw is Map ? cRaw : null);
              if (cData != null && courses.containsKey(entry.key)) {
                final old = courses[entry.key]!;
                courses[entry.key] = EnrolledCourse(
                  id: old.id,
                  name: old.name,
                  cycleName: old.cycleName ??
                      (cData['name'] ?? cData['title'])?.toString().trim(),
                  startDate: old.startDate ??
                      _date(cData['start_date'] ?? cData['startDate']),
                  endDate: old.endDate ??
                      _date(cData['end_date'] ?? cData['endDate']),
                );
              }
            }).catchError((_) {}),
        ]);
      }

      return [
        for (final c in courses.values)
          if (c.name.isNotEmpty) c,
      ];
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }
}

final moduleCompletionRepositoryProvider = Provider<ModuleCompletionRepository>(
  (ref) => ModuleCompletionRepository(ref.watch(dioProvider)),
);

final myAssignedModulesProgressProvider =
    FutureProvider<List<MenteeModuleProgress>>(
  (ref) {
    ref.watch(currentUserIdProvider);
    return ref.watch(moduleCompletionRepositoryProvider).getMyModules();
  },
);

final menteeEnrolledCoursesProvider =
    FutureProvider.family<List<EnrolledCourse>, int>(
  (ref, menteeId) => ref
      .watch(moduleCompletionRepositoryProvider)
      .getEnrolledThematicAreas(menteeId),
);

final menteeModuleProgressProvider = FutureProvider.autoDispose
    .family<MenteeModuleProgress, MenteeModuleProgressQuery>(
  (ref, q) => ref
      .watch(moduleCompletionRepositoryProvider)
      .getModuleProgress(q.moduleId, cycleId: q.cycleId),
);

final menteeModuleResourceProgressProvider = FutureProvider.autoDispose
    .family<MenteeModuleProgress, MenteeModuleProgressQuery>(
  (ref, q) => ref
      .watch(moduleCompletionRepositoryProvider)
      .getModuleResourceProgress(q.moduleId, cycleId: q.cycleId),
);

final menteeModuleRequiredResourcesProgressProvider = FutureProvider.autoDispose
    .family<MenteeModuleProgress, MenteeModuleProgressQuery>(
  (ref, q) => ref
      .watch(moduleCompletionRepositoryProvider)
      .getRequiredResourcesProgress(q.moduleId, cycleId: q.cycleId),
);
