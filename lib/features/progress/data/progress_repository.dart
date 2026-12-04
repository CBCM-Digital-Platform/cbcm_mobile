import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/network/dio_provider.dart';

double? _num(Object? v) => v == null ? null : double.tryParse('$v');

dynamic _unwrap(dynamic raw) =>
    raw is Map && raw['data'] != null ? raw['data'] : raw;

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)]
    : const [];

class Competency {
  const Competency({
    required this.thematicAreaId,
    required this.score,
    required this.level,
  });
  final int thematicAreaId;
  final double score;
  final String level;
}

class MenteeProgress {
  const MenteeProgress({required this.competencies, required this.snapshotCount});
  final List<Competency> competencies;
  final int snapshotCount;

  double? get average => competencies.isEmpty
      ? null
      : competencies.fold<double>(0, (s, c) => s + c.score) /
          competencies.length;
}

class ProgressRepository {
  ProgressRepository(this._dio);
  final Dio _dio;

  Future<MenteeProgress> forMentee(int menteeId) async {
    try {
      final results = await Future.wait([
        _dio.get(ApiEndpoints.menteeCompetencies(menteeId)),
        _dio.get(ApiEndpoints.menteeKnowledgeSnapshots(menteeId)),
      ]);

      final comp = _unwrap(results[0].data);
      final list = comp is Map ? comp['latest_competencies'] : comp;
      final competencies = [
        for (final m in _maps(list))
          if (_num(m['score']) != null)
            Competency(
              thematicAreaId: (_num(m['thematic_area_id']) ?? 0).toInt(),
              score: _num(m['score'])!,
              level: (m['competency_level'] ?? '').toString(),
            ),
      ];

      final snaps = _unwrap(results[1].data);
      final count = snaps is List
          ? snaps.length
          : (snaps is Map && snaps['items'] is List
              ? (snaps['items'] as List).length
              : 0);

      return MenteeProgress(competencies: competencies, snapshotCount: count);
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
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