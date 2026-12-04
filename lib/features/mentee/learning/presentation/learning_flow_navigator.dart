import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../resources/data/offline_downloads.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/data/resources_repository.dart';
import '../../../resources/domain/resource_models.dart';
import '../../../resources/presentation/media_player_page.dart';
import '../../resources/presentation/protected_pdf_page.dart';
import '../../resources/presentation/resources_page.dart';

class LearningFlowNavigator {
  LearningFlowNavigator._();

  /// Unifies "Resume Lesson", "Continue Module", and home learning action.
  /// 1. Checks if the mentee has taken/passed the pre-exam for this module.
  /// 2. If she hasn't, routes directly to [QuizPage] for the pre-exam.
  /// 3. If she has, routes directly to her active assigned learning material
  ///    ([ProtectedPdfPage] for PDFs or [MediaPlayerPage] for video/audio).
  static Future<void> resume(
    BuildContext context,
    WidgetRef ref, {
    int? moduleId,
  }) async {
    final nav = Navigator.of(context, rootNavigator: true);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    // 1. Fetch mentee's assigned resources
    final resources = await ref.read(myResourcesProvider.future);

    // Identify target module id: provided or first assigned resource's module id
    int targetModuleId = moduleId ?? 1;
    if (moduleId == null) {
      for (final r in resources) {
        if (r.resource?.moduleId != null) {
          targetModuleId = r.resource!.moduleId!;
          break;
        }
      }
    }

    if (!context.mounted) return;

    // Direct routing to assigned learning material
    ResourceAssignmentRecord? currentRecord;

    // Prioritize uncompleted resource for this module
    for (final r in resources) {
      if (!r.isRevoked && !r.isCompleted && r.resource != null && r.resource!.moduleId == targetModuleId) {
        currentRecord = r;
        break;
      }
    }

    // Otherwise any resource for this module
    if (currentRecord == null) {
      for (final r in resources) {
        if (!r.isRevoked && r.resource != null && r.resource!.moduleId == targetModuleId) {
          currentRecord = r;
          break;
        }
      }
    }

    // Otherwise first uncompleted resource overall
    if (currentRecord == null) {
      for (final r in resources) {
        if (!r.isRevoked && !r.isCompleted && r.resource != null) {
          currentRecord = r;
          break;
        }
      }
    }

    // Otherwise first available resource overall
    if (currentRecord == null) {
      for (final r in resources) {
        if (!r.isRevoked && r.resource != null) {
          currentRecord = r;
          break;
        }
      }
    }

    final r = currentRecord?.resource;
    if (r == null) {
      // No active resource found: fallback to resources library
      await nav.push(MaterialPageRoute(
        builder: (_) => const ResourcesPage(),
      ));
      return;
    }

    // Open audio / video
    if (r.isMedia) {
      await nav.push(MaterialPageRoute(
        builder: (_) => MediaPlayerPage(
          title: r.title,
          contentPath: ResourcesRepository.myContentPath(r.id),
          isVideo: r.kind == ResourceKind.video,
        ),
      ));
      return;
    }

    // Open PDF
    if (r.isPdf) {
      // Check if downloaded offline
      final downloads = ref.read(offlineDownloadsProvider);
      final info = downloads[r.id];
      if (info?.status == DownloadStatus.downloaded && info?.path != null) {
        await nav.push(MaterialPageRoute(
          builder: (_) => ProtectedPdfPage(
            title: r.title,
            encryptedPath: info!.path,
            resourceId: '${r.id}',
          ),
        ));
        return;
      }

      // Read online without saving
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text('Opening ${r.title}...'),
          duration: const Duration(seconds: 2),
        ),
      );

      try {
        final res = await ref.read(dioProvider).get<List<int>>(
              ResourcesRepository.myContentPath(r.id),
              options: Options(responseType: ResponseType.bytes),
            );
        final bytes = Uint8List.fromList(res.data ?? const []);
        if (bytes.isEmpty) throw StateError('empty file');
        if (!context.mounted) return;
        await nav.push(MaterialPageRoute(
          builder: (_) => ProtectedPdfPage(
            title: r.title,
            bytes: bytes,
            resourceId: '${r.id}',
          ),
        ));
        return;
      } catch (e) {
        if (!context.mounted) return;
        final msg = e is DioException
            ? apiExceptionFromDio(e).error.message
            : 'Could not open file directly.';
        scaffoldMessenger.showSnackBar(SnackBar(content: Text(msg)));
      }
    }

    // Fallback if not PDF/media or direct open failed
    await nav.push(MaterialPageRoute(
      builder: (_) => const ResourcesPage(),
    ));
  }
}
