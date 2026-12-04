import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/network/dio_provider.dart';

class DashboardAnalytics {
  const DashboardAnalytics({required this.data});

  final Map<String, dynamic> data;

  factory DashboardAnalytics.fromJson(Map<String, dynamic> json) {
    return DashboardAnalytics(data: Map<String, dynamic>.from(json));
  }

  int? _int(String snake, String camel) {
    final v = data[snake] ?? data[camel];
    return v == null ? null : int.tryParse('$v');
  }

  double? _double(String snake, String camel) {
    final v = data[snake] ?? data[camel];
    return v == null ? null : double.tryParse('$v');
  }

  int? get totalMentees => _int('total_mentees', 'totalMentees');
  int? get activeSessions => _int('active_sessions', 'activeSessions');
  int? get pendingLogbooks => _int('pending_logbooks', 'pendingLogbooks');
  int? get completedModules => _int('completed_modules', 'completedModules');
  double? get averageScore => _double('average_score', 'averageScore');
}

class DashboardAnalyticsQuery {
  const DashboardAnalyticsQuery({
    this.menteeId,
    this.cycleId,
    this.thematicAreaId,
  });

  final int? menteeId;
  final int? cycleId;
  final int? thematicAreaId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DashboardAnalyticsQuery &&
          menteeId == other.menteeId &&
          cycleId == other.cycleId &&
          thematicAreaId == other.thematicAreaId;

  @override
  int get hashCode => Object.hash(menteeId, cycleId, thematicAreaId);
}

class ActivitySummaryAnalytics {
  const ActivitySummaryAnalytics({
    required this.totalEvents,
    required this.successCount,
    required this.failureCount,
    required this.deniedCount,
    this.start,
    this.end,
  });

  final int totalEvents;
  final int successCount;
  final int failureCount;
  final int deniedCount;
  final DateTime? start;
  final DateTime? end;

  factory ActivitySummaryAnalytics.fromJson(Map<String, dynamic> json) {
    int numInt(String snake, String camel) =>
        int.tryParse('${json[snake] ?? json[camel] ?? 0}') ?? 0;
    final period = json['period'] is Map
        ? Map<String, dynamic>.from(json['period'] as Map)
        : const <String, dynamic>{};
    return ActivitySummaryAnalytics(
      totalEvents: numInt('total_events', 'totalEvents'),
      successCount: int.tryParse('${json['success'] ?? 0}') ?? 0,
      failureCount: int.tryParse('${json['failure'] ?? 0}') ?? 0,
      deniedCount: int.tryParse('${json['denied'] ?? 0}') ?? 0,
      start: DateTime.tryParse('${period['start'] ?? ''}'),
      end: DateTime.tryParse('${period['end'] ?? ''}'),
    );
  }
}

class ActivitySummaryQuery {
  const ActivitySummaryQuery({this.startDate, this.endDate});

  final String? startDate;
  final String? endDate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActivitySummaryQuery &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode => Object.hash(startDate, endDate);
}

class LearningProgressAnalytics {
  const LearningProgressAnalytics({
    required this.totalProgressRecords,
    required this.totalModules,
  });

  final int totalProgressRecords;
  final int totalModules;

  factory LearningProgressAnalytics.fromJson(Map<String, dynamic> json) {
    return LearningProgressAnalytics(
      totalProgressRecords: int.tryParse(
            '${json['total_progress_records'] ?? json['totalProgressRecords'] ?? 0}',
          ) ??
          0,
      totalModules:
          int.tryParse('${json['total_modules'] ?? json['totalModules'] ?? 0}') ??
              0,
    );
  }
}

class AnalyticsRepository {
  AnalyticsRepository(this._dio);
  final Dio _dio;

  /// GET /api/v1/analytics/dashboard
  Future<DashboardAnalytics> getDashboardMetrics({
    int? menteeId,
    int? cycleId,
    int? thematicAreaId,
  }) async {
    try {
      final query = <String, dynamic>{
        'mentee_id': ?menteeId,
        'cycle_id': ?cycleId,
        'thematic_area_id': ?thematicAreaId,
      };
      final res = await _dio.get(
        ApiEndpoints.analyticsDashboard,
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = res.data;
      final unwrapped =
          raw is Map && raw['data'] is Map ? raw['data'] : raw;
      if (unwrapped is Map) {
        return DashboardAnalytics.fromJson(
          Map<String, dynamic>.from(unwrapped),
        );
      }
      return const DashboardAnalytics(data: {});
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/analytics/activity-summary
  Future<ActivitySummaryAnalytics> getActivitySummary({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final query = <String, dynamic>{
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      };
      final res = await _dio.get(
        ApiEndpoints.analyticsActivitySummary,
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = res.data;
      final unwrapped = raw is Map && raw['data'] is Map ? raw['data'] : raw;
      if (unwrapped is Map) {
        return ActivitySummaryAnalytics.fromJson(
          Map<String, dynamic>.from(unwrapped),
        );
      }
      return const ActivitySummaryAnalytics(
        totalEvents: 0,
        successCount: 0,
        failureCount: 0,
        deniedCount: 0,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/analytics/learning-progress
  Future<LearningProgressAnalytics> getLearningProgress() async {
    try {
      final res = await _dio.get(ApiEndpoints.analyticsLearningProgress);
      final raw = res.data;
      final unwrapped = raw is Map && raw['data'] is Map ? raw['data'] : raw;
      if (unwrapped is Map) {
        return LearningProgressAnalytics.fromJson(
          Map<String, dynamic>.from(unwrapped),
        );
      }
      return const LearningProgressAnalytics(
        totalProgressRecords: 0,
        totalModules: 0,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }
}

final analyticsRepositoryProvider = Provider<AnalyticsRepository>(
  (ref) => AnalyticsRepository(ref.watch(dioProvider)),
);

final dashboardAnalyticsProvider = FutureProvider.autoDispose
    .family<DashboardAnalytics, DashboardAnalyticsQuery>(
  (ref, q) => ref.watch(analyticsRepositoryProvider).getDashboardMetrics(
        menteeId: q.menteeId,
        cycleId: q.cycleId,
        thematicAreaId: q.thematicAreaId,
      ),
);

final activitySummaryAnalyticsProvider = FutureProvider.autoDispose
    .family<ActivitySummaryAnalytics, ActivitySummaryQuery>(
  (ref, q) => ref.watch(analyticsRepositoryProvider).getActivitySummary(
        startDate: q.startDate,
        endDate: q.endDate,
      ),
);

final learningProgressAnalyticsProvider =
    FutureProvider.autoDispose<LearningProgressAnalytics>(
  (ref) => ref.watch(analyticsRepositoryProvider).getLearningProgress(),
);
