import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../auth/domain/user_role.dart';
import '../../../auth/presentation/current_role_provider.dart';
import '../../../messaging/data/messaging_providers.dart';

/// The user's assignments minus the ones that have ended. Reloaded each time
/// a screen using it opens, so new assignments appear.
final mentorAssignmentsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final role = ref.watch(currentRoleProvider);
  final idAsync = ref.watch(currentUserIdProvider);
  final userId = idAsync.isLoading ? null : idAsync.value;
  if (role == null || userId == null) return const [];

  final path = role == UserRole.mentor
      ? ApiEndpoints.mentorAssignments(userId)
      : ApiEndpoints.menteeAssignments(userId);
  try {
    final r = await ref.watch(dioProvider).get(path);
    final raw = r.data;
    final d = raw is Map ? (raw['data'] ?? raw) : raw;
    final list =
        d is List ? d : (d is Map ? (d['items'] ?? d['assignments']) : null);
    final all = [
      for (final e in (list is List ? list : const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];
    debugPrint('[ASSIGN] server=${all.length} '
        '${all.map((a) => '${a['id']}:${a['status']}:c${a['cycle_id']}').join(', ')}');

    const ended = {'unassigned', 'completed', 'cancelled', 'terminated'};
    return [
      for (final a in all)
        if (!ended.contains(a['status']?.toString())) a,
    ];
  } on DioException catch (e) {
    throw apiExceptionFromDio(e);
  }
});
