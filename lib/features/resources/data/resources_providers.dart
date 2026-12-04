import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_provider.dart';
import '../domain/resource_models.dart';
import 'resources_repository.dart';

final resourcesRepositoryProvider = Provider<ResourcesRepository>(
  (ref) => ResourcesRepository(ref.watch(dioProvider)),
);

/// Mentee: her active and completed resources. Material a mentee must never
/// see (facilitator guide, examination files, answer keys) is dropped even if
/// the server were to send it.
final myResourcesProvider =
    FutureProvider.autoDispose<List<ResourceAssignmentRecord>>((ref) async {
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

/// Mentor: the resources of ONE thematic area.
final mentorCatalogProvider =
    FutureProvider.autoDispose.family<List<Resource>, int>(
  (ref, thematicAreaId) => ref
      .watch(resourcesRepositoryProvider)
      .mentorCatalog(thematicAreaId: thematicAreaId),
);

/// Mentor: everything granted to one mentee (active, completed, revoked).
final menteeResourceHistoryProvider =
    FutureProvider.autoDispose.family<List<ResourceAssignmentRecord>, int>(
  (ref, menteeId) =>
      ref.watch(resourcesRepositoryProvider).menteeHistory(menteeId),
);
