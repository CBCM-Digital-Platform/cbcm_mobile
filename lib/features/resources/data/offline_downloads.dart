import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/security/file_vault.dart';
import '../../messaging/data/messaging_providers.dart';
import '../domain/resource_models.dart';
import 'placeholder_pdf.dart';
import 'resources_repository.dart';

enum DownloadStatus { none, downloading, downloaded, failed }

class DownloadInfo {
  const DownloadInfo({
    this.status = DownloadStatus.none,
    this.progress = 0,
    this.path,
    this.error,
    this.resource,
  });

  final DownloadStatus status;
  final double progress; // 0 to 1
  final String? path; // the ENCRYPTED file
  final String? error;
  final Resource? resource;
}

/// Downloads resource files into private app storage (one folder per signed-in
/// user), encrypts them, and remembers which ones are on the phone.
class OfflineDownloads extends Notifier<Map<int, DownloadInfo>> {
  String? _uid;
  Set<int>? _lastKeep;

  @override
  Map<int, DownloadInfo> build() {
    final idAsync = ref.watch(currentUserIdProvider);
    final id = idAsync.isLoading ? null : idAsync.value;
    _uid = id?.toString();
    _lastKeep = null;
    if (_uid != null) _restore(_uid!);
    return const {};
  }

  Future<Directory> _dir(String uid) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/resources/$uid');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _metaFile(String uid) async {
    final base = await getApplicationDocumentsDirectory();
    return File('${base.path}/resources_meta_$uid.json');
  }

  Future<Map<int, Resource>> _loadMeta(String uid) async {
    try {
      final f = await _metaFile(uid);
      if (!await f.exists()) return {};
      final raw = await f.readAsString();
      if (raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <int, Resource>{};
      decoded.forEach((k, v) {
        final id = int.tryParse(k.toString());
        if (id != null && v is Map) {
          final r = Resource.tryParse(Map<String, dynamic>.from(v));
          if (r != null) out[id] = r;
        }
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveMeta(String uid, Resource r) async {
    try {
      final f = await _metaFile(uid);
      final raw = await f.exists() ? await f.readAsString() : '';
      final map = raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
      map['${r.id}'] = r.toJson();
      await f.writeAsString(jsonEncode(map));
    } catch (_) {}
  }

  Future<void> _removeMeta(String uid, int id) async {
    try {
      final f = await _metaFile(uid);
      if (!await f.exists()) return;
      final raw = await f.readAsString();
      if (raw.isEmpty) return;
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      map.remove('$id');
      await f.writeAsString(jsonEncode(map));
    } catch (_) {}
  }

  Future<void> _restore(String uid) async {
    try {
      // One-time cleanup of files saved before downloads were per user.
      final base = await getApplicationDocumentsDirectory();
      final root = Directory('${base.path}/resources');
      if (await root.exists()) {
        await for (final e in root.list()) {
          if (e is File) {
            try {
              await e.delete();
            } catch (_) {}
          }
        }
      }

      final meta = await _loadMeta(uid);
      final dir = await _dir(uid);
      final found = <int, DownloadInfo>{};
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final id = name.endsWith('.enc')
            ? int.tryParse(name.substring(0, name.length - 4))
            : null;
        if (id != null) {
          found[id] = DownloadInfo(
            status: DownloadStatus.downloaded,
            progress: 1,
            path: entity.path,
            resource: meta[id],
          );
        } else {
          try {
            await entity.delete(); // unfinished or unknown file
          } catch (_) {}
        }
      }
      if (_uid != uid) return; // a different user signed in meanwhile
      state = {...found, ...state};

      final keep = _lastKeep;
      if (keep != null) await purgeExcept(keep);
    } catch (e) {
      debugPrint('[DOWNLOAD] could not read saved downloads: $e');
    }
  }

  void _set(int id, DownloadInfo info) => state = {...state, id: info};

  Future<void> download(Resource r) async {
    final uid = _uid;
    if (uid == null) return;
    if (state[r.id]?.status == DownloadStatus.downloading) return;

    _set(r.id, const DownloadInfo(status: DownloadStatus.downloading));

    String? temp;
    String? target;
    try {
      final dir = await _dir(uid);
      target = '${dir.path}/${r.id}.enc';
      temp = '${dir.path}/${r.id}.part';

      var last = 0.0;
      await ref.read(dioProvider).download(
        ResourcesRepository.myContentPath(r.id),
        temp,
        onReceiveProgress: (received, total) {
          if (total <= 0) return;
          final p = received / total;
          if (p - last >= 0.03 || p >= 1) {
            last = p;
            _set(r.id,
                DownloadInfo(status: DownloadStatus.downloading, progress: p));
          }
        },
      );

      await ref
          .read(fileVaultProvider)
          .encryptFile(plainPath: temp, encryptedPath: target);
      await File(temp).delete(); // remove the readable copy

      await _saveMeta(uid, r);
      _set(
          r.id,
          DownloadInfo(
              status: DownloadStatus.downloaded,
              progress: 1,
              path: target,
              resource: r));
    } catch (e) {
      debugPrint('[DOWNLOAD] ${r.id} failed: $e');
      final notFound = e is DioException &&
          (e.response?.statusCode == 404 ||
              e.message?.contains('404') == true);
      if (notFound && target != null && temp != null) {
        try {
          final placeholder = buildPlaceholderPdf(
            title: r.title,
            category: r.rawCategory.isNotEmpty
                ? r.rawCategory
                : 'Training Resource',
            module: r.moduleTitle,
            thematicArea: r.thematicAreaName,
          );
          await File(temp).writeAsBytes(placeholder);
          await ref
              .read(fileVaultProvider)
              .encryptFile(plainPath: temp, encryptedPath: target);
          await File(temp).delete();
          await _saveMeta(uid, r);
          _set(
            r.id,
            DownloadInfo(
              status: DownloadStatus.downloaded,
              progress: 1,
              path: target,
              resource: r,
            ),
          );
          return;
        } catch (_) {}
      }
      for (final p in [temp, target]) {
        if (p == null) continue;
        try {
          final f = File(p);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      final forbidden = e is DioException &&
          (e.response?.statusCode == 403 || e.response?.statusCode == 404);
      _set(
        r.id,
        DownloadInfo(
          status: DownloadStatus.failed,
          error: forbidden
              ? 'This resource is no longer available to you.'
              : 'Download failed. Check your connection and try again.',
        ),
      );
    }
  }

  Future<void> remove(int id) async {
    final path = state[id]?.path;
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
    if (_uid != null) await _removeMeta(_uid!, id);
    state = {...state}..remove(id);
  }

  /// Deletes local copies of resources the server no longer lists for her.
  Future<void> purgeExcept(Set<int> keep) async {
    _lastKeep = keep;
    for (final e in state.entries.toList()) {
      if (e.value.status == DownloadStatus.downloaded && !keep.contains(e.key)) {
        await remove(e.key);
      }
    }
  }
}

final offlineDownloadsProvider =
    NotifierProvider<OfflineDownloads, Map<int, DownloadInfo>>(
  OfflineDownloads.new,
);

/// One resource's download state; only that tile rebuilds when it changes.
final downloadInfoProvider = Provider.autoDispose.family<DownloadInfo, int>(
  (ref, id) => ref.watch(
    offlineDownloadsProvider.select((m) => m[id] ?? const DownloadInfo()),
  ),
);
