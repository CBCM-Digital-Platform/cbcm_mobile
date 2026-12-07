import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';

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

  bool get isCompleted => status == 'completed' || completedAt != null;

  factory MenteeModuleProgress.fromJson(Map<String, dynamic> json) {
    final mod = json['module'] is Map ? json['module'] as Map : null;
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
  Future<List<MenteeModuleProgress>> getMyModules() async {
    try {
      final res = await _dio.get(ApiEndpoints.menteeMyModules);
      final raw = res.data;
      final list = raw is Map && raw['data'] is List
          ? raw['data'] as List
          : (raw is List ? raw : const <dynamic>[]);
      return [
        for (final item in list)
          if (item is Map)
            MenteeModuleProgress.fromJson(Map<String, dynamic>.from(item)),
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
}

final moduleCompletionRepositoryProvider = Provider<ModuleCompletionRepository>(
  (ref) => ModuleCompletionRepository(ref.watch(dioProvider)),
);

final myAssignedModulesProgressProvider =
    FutureProvider.autoDispose<List<MenteeModuleProgress>>(
  (ref) => ref.watch(moduleCompletionRepositoryProvider).getMyModules(),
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
