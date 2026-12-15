import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_provider.dart';
import '../../messaging/data/messaging_providers.dart';
import '../domain/resource_models.dart';
import 'resources_repository.dart';

final resourcesRepositoryProvider = Provider<ResourcesRepository>(
  (ref) => ResourcesRepository(ref.watch(dioProvider)),
);

/// Mentee: her active and completed resources. Material a mentee must never
/// see (facilitator guide, examination files, answer keys) is dropped even if
/// the server were to send it.
final myResourcesProvider =
    FutureProvider<List<ResourceAssignmentRecord>>((ref) async {
  ref.watch(currentUserIdProvider);
  const hidden = {
    ResourceCategory.facilitatorGuide,
    ResourceCategory.examination,
    ResourceCategory.answerKey,
  };
  final all = await ref.watch(resourcesRepositoryProvider).myResources();
  return [
    for (final a in all)
      if (!a.isRevoked &&
          !(a.resource != null && hidden.contains(a.resource!.category)))
        a,
  ];
});

/// Mentee: metadata for one currently assigned resource.
final myResourceProvider =
    FutureProvider.autoDispose.family<Resource?, int>(
  (ref, resourceId) =>
      ref.watch(resourcesRepositoryProvider).myResource(resourceId),
);

/// Mentor: the resources of ONE thematic area.
final mentorCatalogProvider =
    FutureProvider.autoDispose.family<List<Resource>, int>(
  (ref, thematicAreaId) => ref
      .watch(resourcesRepositoryProvider)
      .mentorCatalog(thematicAreaId: thematicAreaId),
);

/// Mentee: total published resources in ONE module (used to gate module completion).
final moduleTotalResourcesCountProvider =
    FutureProvider.family<int?, int>((ref, moduleId) async {
  ref.watch(currentUserIdProvider);
  return ref.watch(resourcesRepositoryProvider).moduleResourceCount(moduleId);
});

/// Mentee: Participant Manuals for ONE thematic area (auto-unlocked after Pre-Exam).
final participantManualsProvider =
    FutureProvider.family<List<Resource>, int>((ref, thematicAreaId) async {
  ref.watch(currentUserIdProvider);
  try {
    final manuals = await ref
        .watch(resourcesRepositoryProvider)
        .participantManuals(thematicAreaId: thematicAreaId);
    debugPrint(
        '[MANUALS] area=$thematicAreaId manuals=${manuals.length}');
    return manuals;
  } catch (_) {
    return const [];
  }
});

/// Mentor: everything granted to one mentee (active, completed, revoked).
final menteeResourceHistoryProvider =
    FutureProvider.autoDispose.family<List<ResourceAssignmentRecord>, int>(
  (ref, menteeId) =>
      ref.watch(resourcesRepositoryProvider).menteeHistory(menteeId),
);

/// Mentor: assignment history (active, completed, revoked) for one resource
/// within a module across the mentor's currently assigned mentees.
final resourceAssignmentHistoryProvider = FutureProvider.autoDispose
    .family<List<ResourceAssignmentRecord>, ({int moduleId, int resourceId})>(
  (ref, arg) => ref
      .watch(resourcesRepositoryProvider)
      .resourceAssignmentHistory(
        moduleId: arg.moduleId,
        resourceId: arg.resourceId,
      ),
);
