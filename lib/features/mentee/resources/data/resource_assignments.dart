import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/storage/secure_storage_provider.dart';

/// Resources given to each mentee, saved securely on this device and synced with backend.
const _key = 'resource_assignments';

class ResourceAssignments extends AsyncNotifier<Map<int, Set<String>>> {
  @override
  Future<Map<int, Set<String>>> build() async {
    final raw = await ref.read(secureStorageProvider).read(_key);
    if (raw == null) return const {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in m.entries)
          int.parse(e.key): {...(e.value as List).map((x) => '$x')},
      };
    } catch (_) {
      return const {};
    }
  }

  /// Returns the assigned IDs for a mentee.
  Set<String>? idsFor(int? menteeId) => state.value?[menteeId];

  bool isAssigned(int? menteeId, String resourceId) {
    if (menteeId == null) return false;
    return state.value?[menteeId]?.contains(resourceId) ?? false;
  }

  Future<void> setFor(int menteeId, Set<String> ids) async {
    final next = {...?state.value, menteeId: Set.of(ids)};
    state = AsyncData(next);
    await ref.read(secureStorageProvider).write(
          _key,
          jsonEncode({for (final e in next.entries) '${e.key}': e.value.toList()}),
        );
  }

  Future<void> assignOne(int menteeId, String resourceId) async {
    final current = state.value?[menteeId] ?? <String>{};
    await setFor(menteeId, {...current, resourceId});
  }

  Future<void> revokeOne(int menteeId, String resourceId) async {
    final current = state.value?[menteeId] ?? <String>{};
    await setFor(menteeId, current.where((id) => id != resourceId).toSet());
  }

  Future<void> assignBatch(int menteeId, Iterable<String> resourceIds) async {
    final current = state.value?[menteeId] ?? <String>{};
    await setFor(menteeId, {...current, ...resourceIds});
  }
}

final resourceAssignmentsProvider =
    AsyncNotifierProvider<ResourceAssignments, Map<int, Set<String>>>(
  ResourceAssignments.new,
);

/// Resources explicitly completed by each mentee.
const _completionsKey = 'resource_completions';

class ResourceCompletions extends AsyncNotifier<Map<int, Set<String>>> {
  @override
  Future<Map<int, Set<String>>> build() async {
    final raw = await ref.read(secureStorageProvider).read(_completionsKey);
    if (raw == null) return const {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in m.entries)
          int.parse(e.key): {...(e.value as List).map((x) => '$x')},
      };
    } catch (_) {
      return const {};
    }
  }

  bool isCompleted(int? menteeId, String resourceId) {
    if (menteeId == null) return false;
    return state.value?[menteeId]?.contains(resourceId) ?? false;
  }

  Set<String> completedIdsFor(int? menteeId) => state.value?[menteeId] ?? const {};

  Future<void> markCompleted(int menteeId, String resourceId) async {
    final current = state.value?[menteeId] ?? <String>{};
    final next = {...?state.value, menteeId: {...current, resourceId}};
    state = AsyncData(next);
    await ref.read(secureStorageProvider).write(
          _completionsKey,
          jsonEncode({for (final e in next.entries) '${e.key}': e.value.toList()}),
        );
  }

  Future<void> setCompletedFor(int menteeId, Set<String> ids) async {
    final next = {...?state.value, menteeId: Set.of(ids)};
    state = AsyncData(next);
    await ref.read(secureStorageProvider).write(
          _completionsKey,
          jsonEncode({for (final e in next.entries) '${e.key}': e.value.toList()}),
        );
  }
}

final resourceCompletionsProvider =
    AsyncNotifierProvider<ResourceCompletions, Map<int, Set<String>>>(
  ResourceCompletions.new,
);
