import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/storage/secure_storage_provider.dart';
import '../../messaging/data/messaging_providers.dart';

class StarredResources extends Notifier<Set<int>> {
  String? _key;

  @override
  Set<int> build() {
    final idAsync = ref.watch(currentUserIdProvider);
    final id = idAsync.isLoading ? null : idAsync.value;
    _key = id == null ? null : 'starred:$id';
    if (_key != null) _load(_key!);
    return const {};
  }

  Future<void> _load(String key) async {
    final raw = await ref.read(secureStorageProvider).read(key);
    if (_key != key) return;
    state = {
      ...(raw ?? '').split(',').map(int.tryParse).whereType<int>(),
    };
  }

  Future<void> toggle(int id) async {
    final key = _key;
    if (key == null) return;
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
    await ref.read(secureStorageProvider).write(key, next.join(','));
  }
}

final starredProvider =
    NotifierProvider<StarredResources, Set<int>>(StarredResources.new);
