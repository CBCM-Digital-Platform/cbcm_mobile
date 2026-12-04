import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/network/dio_provider.dart';

double? _num(Object? v) => v == null ? null : double.tryParse('$v');

dynamic _unwrap(dynamic raw) =>
    raw is Map && raw['data'] != null ? raw['data'] : raw;

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)]
    : const [];

class KnowledgeSnapshot {
  const KnowledgeSnapshot({
    required this.id,
    required this.menteeId,
    this.facilityId,
    this.cycleId,
    required this.thematicAreaId,
    required this.score,
    required this.competencyLevel,
    this.triggeredBy,
    this.recordedAt,
  });

  final int id;
  final int menteeId;
  final int? facilityId;
  final int? cycleId;
  final int thematicAreaId;
  final double score;
  final String competencyLevel;
  final int? triggeredBy;
  final DateTime? recordedAt;

  factory KnowledgeSnapshot.fromJson(Map<String, dynamic> json) {
    return KnowledgeSnapshot(
      id: (_num(json['id']) ?? 0).toInt(),
      menteeId: (_num(json['mentee_id'] ?? json['menteeId']) ?? 0).toInt(),
      facilityId: _num(json['facility_id'] ?? json['facilityId'])?.toInt(),
      cycleId: _num(json['cycle_id'] ?? json['cycleId'])?.toInt(),
      thematicAreaId:
          (_num(json['thematic_area_id'] ?? json['thematicAreaId']) ?? 0)
              .toInt(),
      score: _num(json['score']) ?? 0.0,
      competencyLevel:
          (json['competency_level'] ?? json['competencyLevel'] ?? '')
              .toString(),
      triggeredBy: _num(json['triggered_by'] ?? json['triggeredBy'])?.toInt(),
      recordedAt: DateTime.tryParse(
        (json['recorded_at'] ?? json['recordedAt'] ?? '').toString(),
      ),
    );
  }
}

class Competency {
  const Competency({
    required this.thematicAreaId,
    required this.score,
    required this.level,
    this.recordedAt,
  });
  final int thematicAreaId;
  final double score;
  final String level;
  final DateTime? recordedAt;

  factory Competency.fromJson(Map<String, dynamic> json) {
    return Competency(
      thematicAreaId:
          (_num(json['thematic_area_id'] ?? json['thematicAreaId']) ?? 0)
              .toInt(),
      score: _num(json['score']) ?? 0.0,
      level: (json['competency_level'] ?? json['competencyLevel'] ?? '')
          .toString(),
      recordedAt: DateTime.tryParse(
        (json['recorded_at'] ?? json['recordedAt'] ?? '').toString(),
      ),
    );
  }
}

class ProgressTrendPoint {
  const ProgressTrendPoint({
    required this.date,
    required this.averageScore,
    required this.snapshotCount,
  });

  final String date;
  final double averageScore;
  final int snapshotCount;

  factory ProgressTrendPoint.fromJson(Map<String, dynamic> json) {
    return ProgressTrendPoint(
      date: (json['date'] ?? '').toString(),
      averageScore: _num(json['average_score'] ?? json['averageScore']) ?? 0.0,
      snapshotCount:
          (_num(json['snapshot_count'] ?? json['snapshotCount']) ?? 0).toInt(),
    );
  }
}

class ProgressTrendsResponse {
  const ProgressTrendsResponse({
    required this.trends,
    required this.totalSnapshots,
    this.startDate,
    this.endDate,
  });

  final List<ProgressTrendPoint> trends;
  final int totalSnapshots;
  final DateTime? startDate;
  final DateTime? endDate;

  factory ProgressTrendsResponse.fromJson(Map<String, dynamic> json) {
    final rawTrends = _maps(json['trends']);
    final range = json['date_range'] is Map
        ? Map<String, dynamic>.from(json['date_range'] as Map)
        : (json['dateRange'] is Map
            ? Map<String, dynamic>.from(json['dateRange'] as Map)
            : const <String, dynamic>{});
    return ProgressTrendsResponse(
      trends: [for (final m in rawTrends) ProgressTrendPoint.fromJson(m)],
      totalSnapshots:
          (_num(json['total_snapshots'] ?? json['totalSnapshots']) ??
                  rawTrends.length)
              .toInt(),
      startDate: DateTime.tryParse((range['start'] ?? '').toString()),
      endDate: DateTime.tryParse((range['end'] ?? '').toString()),
    );
  }
}

class ProgressTrendsQuery {
  const ProgressTrendsQuery({
    this.facilityId,
    this.cycleId,
    this.thematicAreaId,
    this.startDate,
    this.endDate,
  });

  final int? facilityId;
  final int? cycleId;
  final int? thematicAreaId;
  final String? startDate;
  final String? endDate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProgressTrendsQuery &&
          facilityId == other.facilityId &&
          cycleId == other.cycleId &&
          thematicAreaId == other.thematicAreaId &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode =>
      Object.hash(facilityId, cycleId, thematicAreaId, startDate, endDate);
}

class MenteeTrendPoint {
  const MenteeTrendPoint({
    required this.thematicAreaId,
    required this.date,
    required this.score,
    required this.competencyLevel,
  });

  final int thematicAreaId;
  final String date;
  final double score;
  final String competencyLevel;

  factory MenteeTrendPoint.fromJson(Map<String, dynamic> json) {
    return MenteeTrendPoint(
      thematicAreaId:
          (_num(json['thematic_area_id'] ?? json['thematicAreaId']) ?? 0)
              .toInt(),
      date: (json['date'] ?? '').toString(),
      score: _num(json['score']) ?? 0.0,
      competencyLevel:
          (json['competency_level'] ?? json['competencyLevel'] ?? '')
              .toString(),
    );
  }
}

class MenteeTrendsResponse {
  const MenteeTrendsResponse({
    required this.menteeId,
    required this.trends,
    required this.totalSnapshots,
  });

  final int menteeId;
  final List<MenteeTrendPoint> trends;
  final int totalSnapshots;

  factory MenteeTrendsResponse.fromJson(Map<String, dynamic> json) {
    final rawTrends = _maps(json['trends']);
    return MenteeTrendsResponse(
      menteeId: (_num(json['mentee_id'] ?? json['menteeId']) ?? 0).toInt(),
      trends: [for (final m in rawTrends) MenteeTrendPoint.fromJson(m)],
      totalSnapshots:
          (_num(json['total_snapshots'] ?? json['totalSnapshots']) ??
                  rawTrends.length)
              .toInt(),
    );
  }
}

class MenteeTrendsQuery {
  const MenteeTrendsQuery({
    required this.menteeId,
    this.startDate,
    this.endDate,
  });

  final int menteeId;
  final String? startDate;
  final String? endDate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MenteeTrendsQuery &&
          menteeId == other.menteeId &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode => Object.hash(menteeId, startDate, endDate);
}

class KnowledgeSnapshotsPage {
  const KnowledgeSnapshotsPage({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
  });

  final List<KnowledgeSnapshot> items;
  final int total;
  final int page;
  final int limit;
  final int totalPages;

  factory KnowledgeSnapshotsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = _maps(json['items'] ?? json['data']);
    return KnowledgeSnapshotsPage(
      items: [for (final m in rawItems) KnowledgeSnapshot.fromJson(m)],
      total: (_num(json['total']) ?? rawItems.length).toInt(),
      page: (_num(json['page']) ?? 1).toInt(),
      limit: (_num(json['limit']) ?? 20).toInt(),
      totalPages: (_num(json['totalPages'] ?? json['total_pages']) ?? 1).toInt(),
    );
  }
}

class KnowledgeSnapshotsQuery {
  const KnowledgeSnapshotsQuery({
    this.page,
    this.limit,
    this.menteeId,
    this.facilityId,
    this.cycleId,
    this.thematicAreaId,
  });

  final int? page;
  final int? limit;
  final int? menteeId;
  final int? facilityId;
  final int? cycleId;
  final int? thematicAreaId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KnowledgeSnapshotsQuery &&
          page == other.page &&
          limit == other.limit &&
          menteeId == other.menteeId &&
          facilityId == other.facilityId &&
          cycleId == other.cycleId &&
          thematicAreaId == other.thematicAreaId;

  @override
  int get hashCode =>
      Object.hash(page, limit, menteeId, facilityId, cycleId, thematicAreaId);
}

class ProgressSummary {
  const ProgressSummary({
    required this.totalSnapshots,
    required this.averageScore,
    required this.competencyDistribution,
  });

  final int totalSnapshots;
  final double averageScore;
  final Map<String, int> competencyDistribution;

  factory ProgressSummary.fromJson(Map<String, dynamic> json) {
    final rawDist = json['competency_distribution'] ??
        json['competencyDistribution'];
    final dist = <String, int>{};
    if (rawDist is Map) {
      rawDist.forEach((k, v) {
        final n = _num(v)?.toInt();
        if (n != null) dist[k.toString()] = n;
      });
    }
    return ProgressSummary(
      totalSnapshots:
          (_num(json['total_snapshots'] ?? json['totalSnapshots']) ?? 0)
              .toInt(),
      averageScore: _num(json['average_score'] ?? json['averageScore']) ?? 0.0,
      competencyDistribution: dist,
    );
  }
}

class ProgressSummaryQuery {
  const ProgressSummaryQuery({
    this.facilityId,
    this.cycleId,
    this.thematicAreaId,
  });

  final int? facilityId;
  final int? cycleId;
  final int? thematicAreaId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProgressSummaryQuery &&
          facilityId == other.facilityId &&
          cycleId == other.cycleId &&
          thematicAreaId == other.thematicAreaId;

  @override
  int get hashCode => Object.hash(facilityId, cycleId, thematicAreaId);
}

class MenteeProgress {
  const MenteeProgress({
    required this.competencies,
    required this.snapshotCount,
    this.snapshots = const [],
  });
  final List<Competency> competencies;
  final int snapshotCount;
  final List<KnowledgeSnapshot> snapshots;

  double? get average => competencies.isEmpty
      ? null
      : competencies.fold<double>(0, (s, c) => s + c.score) /
          competencies.length;
}

class ProgressRepository {
  ProgressRepository(this._dio);
  final Dio _dio;

  /// GET /api/v1/progress/trends
  Future<ProgressTrendsResponse> trends({
    int? facilityId,
    int? cycleId,
    int? thematicAreaId,
    String? startDate,
    String? endDate,
  }) async {
    try {
      final query = <String, dynamic>{
        'facility_id': ?facilityId,
        'cycle_id': ?cycleId,
        'thematic_area_id': ?thematicAreaId,
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      };
      final res = await _dio.get(
        ApiEndpoints.progressTrends,
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = _unwrap(res.data);
      if (raw is Map) {
        return ProgressTrendsResponse.fromJson(Map<String, dynamic>.from(raw));
      }
      return const ProgressTrendsResponse(trends: [], totalSnapshots: 0);
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/progress/summary
  Future<ProgressSummary> summary({
    int? facilityId,
    int? cycleId,
    int? thematicAreaId,
  }) async {
    try {
      final query = <String, dynamic>{
        'facility_id': ?facilityId,
        'cycle_id': ?cycleId,
        'thematic_area_id': ?thematicAreaId,
      };
      final res = await _dio.get(
        ApiEndpoints.progressSummary,
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = _unwrap(res.data);
      if (raw is Map) {
        return ProgressSummary.fromJson(Map<String, dynamic>.from(raw));
      }
      return const ProgressSummary(
        totalSnapshots: 0,
        averageScore: 0,
        competencyDistribution: {},
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/progress/knowledge-snapshots/{id}
  Future<KnowledgeSnapshot> getKnowledgeSnapshot(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.knowledgeSnapshot(id));
      final raw = _unwrap(res.data);
      if (raw is Map) {
        return KnowledgeSnapshot.fromJson(Map<String, dynamic>.from(raw));
      }
      throw StateError('Unexpected response from getKnowledgeSnapshot');
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// POST /api/v1/progress/knowledge-snapshots
  Future<KnowledgeSnapshot> createKnowledgeSnapshot({
    required int menteeId,
    required int thematicAreaId,
    required double score,
    int? facilityId,
    int? cycleId,
    String? competencyLevel,
  }) async {
    try {
      final body = <String, dynamic>{
        'mentee_id': menteeId,
        'thematic_area_id': thematicAreaId,
        'score': score,
        'facility_id': ?facilityId,
        'cycle_id': ?cycleId,
        if (competencyLevel != null && competencyLevel.isNotEmpty)
          'competency_level': competencyLevel,
      };
      final res = await _dio.post(
        ApiEndpoints.knowledgeSnapshots,
        data: body,
      );
      final raw = _unwrap(res.data);
      if (raw is Map) {
        return KnowledgeSnapshot.fromJson(Map<String, dynamic>.from(raw));
      }
      throw StateError('Unexpected response from createKnowledgeSnapshot');
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/progress/knowledge-snapshots
  Future<KnowledgeSnapshotsPage> listKnowledgeSnapshots({
    int? page,
    int? limit,
    int? menteeId,
    int? facilityId,
    int? cycleId,
    int? thematicAreaId,
  }) async {
    try {
      final query = <String, dynamic>{
        'page': ?page,
        'limit': ?limit,
        'mentee_id': ?menteeId,
        'facility_id': ?facilityId,
        'cycle_id': ?cycleId,
        'thematic_area_id': ?thematicAreaId,
      };
      final res = await _dio.get(
        ApiEndpoints.knowledgeSnapshots,
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = _unwrap(res.data);
      if (raw is Map) {
        return KnowledgeSnapshotsPage.fromJson(Map<String, dynamic>.from(raw));
      }
      if (raw is List) {
        final items = [
          for (final m in _maps(raw)) KnowledgeSnapshot.fromJson(m),
        ];
        return KnowledgeSnapshotsPage(
          items: items,
          total: items.length,
          page: page ?? 1,
          limit: limit ?? 20,
          totalPages: 1,
        );
      }
      return const KnowledgeSnapshotsPage(
        items: [],
        total: 0,
        page: 1,
        limit: 20,
        totalPages: 1,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/progress/mentees/{menteeId}/trends
  Future<MenteeTrendsResponse> menteeTrends(
    int menteeId, {
    String? startDate,
    String? endDate,
  }) async {
    try {
      final query = <String, dynamic>{
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      };
      final res = await _dio.get(
        ApiEndpoints.menteeProgressTrends(menteeId),
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = _unwrap(res.data);
      if (raw is Map) {
        return MenteeTrendsResponse.fromJson(Map<String, dynamic>.from(raw));
      }
      return MenteeTrendsResponse(
        menteeId: menteeId,
        trends: const [],
        totalSnapshots: 0,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/progress/mentees/{menteeId}/competencies
  Future<List<Competency>> competencies(int menteeId) async {
    try {
      final res = await _dio.get(ApiEndpoints.menteeCompetencies(menteeId));
      final comp = _unwrap(res.data);
      final list = comp is Map
          ? (comp['latest_competencies'] ?? comp['competencies'] ?? comp['items'])
          : comp;
      return [
        for (final m in _maps(list))
          if (_num(m['score']) != null) Competency.fromJson(m),
      ];
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/progress/mentees/{menteeId}/knowledge-snapshots
  Future<List<KnowledgeSnapshot>> knowledgeSnapshots(int menteeId) async {
    try {
      final res =
          await _dio.get(ApiEndpoints.menteeKnowledgeSnapshots(menteeId));
      final raw = _unwrap(res.data);
      final list = raw is Map ? (raw['items'] ?? raw['snapshots'] ?? raw['data']) : raw;
      return [
        for (final m in _maps(list)) KnowledgeSnapshot.fromJson(m),
      ];
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  Future<MenteeProgress> forMentee(int menteeId) async {
    List<Competency> compList = [];
    List<KnowledgeSnapshot> snapshots = [];
    Object? lastError;

    try {
      compList = await competencies(menteeId);
    } on ApiException catch (e) {
      lastError = e;
    } on DioException catch (e) {
      lastError = apiExceptionFromDio(e);
    }

    try {
      snapshots = await knowledgeSnapshots(menteeId);
    } on ApiException catch (e) {
      lastError ??= e;
    } on DioException catch (e) {
      lastError ??= apiExceptionFromDio(e);
    }

    if (compList.isEmpty && snapshots.isEmpty && lastError != null) {
      throw lastError;
    }

    if (compList.isEmpty && snapshots.isNotEmpty) {
      final latestByArea = <int, KnowledgeSnapshot>{};
      for (final s in snapshots) {
        latestByArea[s.thematicAreaId] = s;
      }
      compList = [
        for (final s in latestByArea.values)
          Competency(
            thematicAreaId: s.thematicAreaId,
            score: s.score,
            level: s.competencyLevel,
            recordedAt: s.recordedAt,
          ),
      ];
    }

    return MenteeProgress(
      competencies: compList,
      snapshotCount: snapshots.length,
      snapshots: snapshots,
    );
  }

  /// Resolves all available thematic area IDs to their names.
  /// Tries GET /thematic-areas first, and falls back to inspecting cycle thematic areas.
  Future<Map<int, String>> thematicAreaNames() async {
    final names = <int, String>{};

    // 1. Try GET /thematic-areas
    try {
      final res = await _dio.get(
        ApiEndpoints.thematicAreas,
        queryParameters: {'limit': 100},
      );
      final raw = _unwrap(res.data);
      final list = _maps(raw is Map ? (raw['items'] ?? raw['data']) : raw);
      for (final a in list) {
        final id = (_num(a['id']) ?? _num(a['thematic_area_id']))?.toInt();
        final name = (a['name'] ?? a['title'] ?? a['code'])?.toString().trim();
        if (id != null && name != null && name.isNotEmpty) {
          names[id] = name;
        }
      }
      if (names.isNotEmpty) return names;
    } catch (_) {}

    // 2. Fallback: query from cycles
    try {
      final raw = _unwrap((await _dio.get(ApiEndpoints.mentorshipCycles)).data);
      final cycles = _maps(raw is Map ? (raw['items'] ?? raw['data']) : raw);
      for (final c in cycles) {
        final id = _num(c['id'])?.toInt();
        if (id == null) continue;
        try {
          final r = await _dio.get(ApiEndpoints.cycleThematicAreas(id));
          for (final a in _maps(_unwrap(r.data))) {
            final aid = (_num(a['id']) ?? _num(a['thematic_area_id']))?.toInt();
            final aname = (a['name'] ?? a['title'] ?? a['code'])?.toString().trim();
            if (aid != null && aname != null && aname.isNotEmpty) {
              names[aid] = aname;
            }
          }
        } catch (_) {}
      }
      return names;
    } catch (_) {
      return names;
    }
  }

  /// Resolves all available mentorship cycle IDs to their real backend names.
  Future<Map<int, String>> cycleNames() async {
    final names = <int, String>{};

    void parseFromList(List<dynamic> list) {
      for (final item in list) {
        if (item is! Map) continue;
        final c = item;
        final id = (_num(c['id']) ?? _num(c['cycle_id']) ?? _num(c['mentorship_cycle_id']))?.toInt();
        final name = (c['name'] ??
                c['title'] ??
                c['cycle_name'] ??
                c['cycleName'] ??
                c['cohort_name'] ??
                c['code'])
            ?.toString()
            .trim();
        if (id != null && name != null && name.isNotEmpty) {
          names[id] = name;
        }
      }
    }

    try {
      final res = await _dio.get(ApiEndpoints.mentorshipCycles);
      final raw = _unwrap(res.data);
      if (raw is List) {
        parseFromList(raw);
      } else if (raw is Map) {
        final d = raw['data'] ?? raw;
        if (d is List) {
          parseFromList(d);
        } else if (d is Map) {
          const keys = ['items', 'cycles', 'mentorship_cycles', 'data'];
          for (final k in keys) {
            if (d[k] is List) {
              parseFromList(d[k] as List);
              break;
            }
          }
        }
      }
    } catch (_) {}

    return names;
  }

  /// Fetches a single cycle name directly by ID from GET /mentorship-cycles/:id
  Future<String?> cycleName(int cycleId) async {
    try {
      final res = await _dio.get(ApiEndpoints.cycleDetails(cycleId));
      final raw = _unwrap(res.data);
      if (raw is Map) {
        final name = (raw['name'] ??
                raw['title'] ??
                raw['cycle_name'] ??
                raw['cycleName'] ??
                raw['code'])
            ?.toString()
            .trim();
        if (name != null && name.isNotEmpty) return name;
      }
    } catch (_) {}
    return null;
  }
}

final progressRepositoryProvider = Provider<ProgressRepository>(
  (ref) => ProgressRepository(ref.watch(dioProvider)),
);

final menteeProgressProvider =
    FutureProvider.autoDispose.family<MenteeProgress, int>(
  (ref, id) => ref.watch(progressRepositoryProvider).forMentee(id),
);

final menteeCompetenciesProvider =
    FutureProvider.autoDispose.family<List<Competency>, int>(
  (ref, menteeId) =>
      ref.watch(progressRepositoryProvider).competencies(menteeId),
);

final menteeKnowledgeSnapshotsProvider =
    FutureProvider.autoDispose.family<List<KnowledgeSnapshot>, int>(
  (ref, menteeId) =>
      ref.watch(progressRepositoryProvider).knowledgeSnapshots(menteeId),
);

final progressTrendsProvider = FutureProvider.autoDispose
    .family<ProgressTrendsResponse, ProgressTrendsQuery>(
  (ref, q) => ref.watch(progressRepositoryProvider).trends(
        facilityId: q.facilityId,
        cycleId: q.cycleId,
        thematicAreaId: q.thematicAreaId,
        startDate: q.startDate,
        endDate: q.endDate,
      ),
);

final menteeTrendsProvider =
    FutureProvider.autoDispose.family<MenteeTrendsResponse, MenteeTrendsQuery>(
  (ref, q) => ref.watch(progressRepositoryProvider).menteeTrends(
        q.menteeId,
        startDate: q.startDate,
        endDate: q.endDate,
      ),
);

final knowledgeSnapshotsProvider = FutureProvider.autoDispose
    .family<KnowledgeSnapshotsPage, KnowledgeSnapshotsQuery>(
  (ref, q) => ref.watch(progressRepositoryProvider).listKnowledgeSnapshots(
        page: q.page,
        limit: q.limit,
        menteeId: q.menteeId,
        facilityId: q.facilityId,
        cycleId: q.cycleId,
        thematicAreaId: q.thematicAreaId,
      ),
);

final knowledgeSnapshotProvider =
    FutureProvider.autoDispose.family<KnowledgeSnapshot, int>(
  (ref, id) => ref.watch(progressRepositoryProvider).getKnowledgeSnapshot(id),
);

final progressSummaryProvider =
    FutureProvider.autoDispose.family<ProgressSummary, ProgressSummaryQuery>(
  (ref, q) => ref.watch(progressRepositoryProvider).summary(
        facilityId: q.facilityId,
        cycleId: q.cycleId,
        thematicAreaId: q.thematicAreaId,
      ),
);

final thematicAreaNamesProvider = FutureProvider<Map<int, String>>(
  (ref) => ref.watch(progressRepositoryProvider).thematicAreaNames(),
);

final cycleNamesProvider = FutureProvider<Map<int, String>>(
  (ref) => ref.watch(progressRepositoryProvider).cycleNames(),
);

final cycleNameByIdProvider = FutureProvider.family<String?, int>((ref, cycleId) async {
  final repo = ref.watch(progressRepositoryProvider);
  final map = await ref.watch(cycleNamesProvider.future).catchError((_) => <int, String>{});
  if (map.containsKey(cycleId) && map[cycleId]!.isNotEmpty) {
    return map[cycleId];
  }
  return await repo.cycleName(cycleId);
});