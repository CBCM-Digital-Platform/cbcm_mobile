import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/network/dio_error_mapper.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/security/offline_access.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../ai_assistant/presentation/ai_assistant_page.dart';
import '../../../resources/data/offline_downloads.dart';
import '../../../resources/data/placeholder_pdf.dart';
import '../../../resources/data/resources_providers.dart';
import '../../../resources/data/resources_repository.dart';
import '../../../resources/data/starred_resources.dart';
import '../../../resources/domain/resource_models.dart';
import '../../../resources/presentation/media_player_page.dart';
import '../../learning/data/module_completion_repository.dart';
import '../../mentorship/data/mentee_mentor_assignments_provider.dart';
import 'protected_pdf_page.dart';

String _message(Object e, String fallback) =>
    e is ApiException ? e.error.message : fallback;

Future<void> _showAccessDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Verify your access'),
      content: Text(
        'Your offline access period (${OfflineAccess.maxOfflineDays} days) '
        'has ended. Connect to the internet and try again.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// Shows how long downloaded files stay available offline.
class OfflineAccessBanner extends ConsumerWidget {
  const OfflineAccessBanner({super.key, this.padding});

  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(offlineAccessProvider);
    if (status.level == AccessLevel.checking) return const SizedBox.shrink();

    final expired = status.level == AccessLevel.expired;
    final color =
        expired ? Theme.of(context).colorScheme.error : AppColors.primary;
    final days = status.daysLeft;
    final text = expired
        ? 'Offline access has expired. Connect to the internet to verify '
            'your access.'
        : 'Offline access: $days ${days == 1 ? 'day' : 'days'} left';

    return Padding(
      padding: padding ?? const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              expired ? Icons.lock_clock : Icons.verified_user_outlined,
              size: 18,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
            if (expired)
              TextButton(
                onPressed: () =>
                    ref.read(offlineAccessProvider.notifier).verifyNow(),
                child: const Text('Verify'),
              ),
          ],
        ),
      ),
    );
  }
}

class ResourceAssignmentTile extends ConsumerStatefulWidget {
  const ResourceAssignmentTile({super.key, required this.record});
  final ResourceAssignmentRecord record;

  @override
  ConsumerState<ResourceAssignmentTile> createState() =>
      _ResourceAssignmentTileState();
}

class _ResourceAssignmentTileState
    extends ConsumerState<ResourceAssignmentTile> {
  bool _completing = false;

  Resource get _r => widget.record.resource!;

  IconData get _icon => switch (_r.kind) {
        ResourceKind.pdf || ResourceKind.presentation =>
          Icons.picture_as_pdf_outlined,
        ResourceKind.video => Icons.play_circle_outline,
        ResourceKind.audio => Icons.headphones_outlined,
        ResourceKind.unknown => Icons.insert_drive_file_outlined,
      };

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(DownloadInfo info) async {
    final r = _r;
    final isMedia = r.isMedia || r.isVideo || r.isAudio;
    if (!r.isPdf && !isMedia && r.kind != ResourceKind.presentation) {
      _snack('This file type cannot be opened in the app yet.');
      return;
    }

    final allowed =
        await ref.read(offlineAccessProvider.notifier).ensureAccess();
    if (!mounted) return;
    if (!allowed) {
      await _showAccessDialog(context);
      return;
    }

    final nav = Navigator.of(context);
    if (isMedia) {
      await nav.push(MaterialPageRoute(
        builder: (_) => MediaPlayerPage(
          title: r.title,
          contentPath: ResourcesRepository.myContentPath(r.id),
          isVideo: !r.isAudio,
        ),
      ));
      return;
    }
    if (info.status == DownloadStatus.downloaded && info.path != null) {
      await nav.push(MaterialPageRoute(
        builder: (_) => ProtectedPdfPage(
          title: r.title,
          encryptedPath: info.path,
          resourceId: '${r.id}',
        ),
      ));
      return;
    }

    _snack('Opening...');
    try {
      final res = await ref.read(dioProvider).get<List<int>>(
            ResourcesRepository.myContentPath(r.id),
            options: Options(responseType: ResponseType.bytes),
          );
      final bytes = Uint8List.fromList(res.data ?? const []);
      if (bytes.isEmpty) throw StateError('empty file');
      if (!mounted) return;
      await nav.push(MaterialPageRoute(
        builder: (_) => ProtectedPdfPage(
          title: r.title,
          bytes: bytes,
          resourceId: '${r.id}',
        ),
      ));
    } on DioException catch (e) {
      final apiEx = apiExceptionFromDio(e);
      if (apiEx.error.code == 'FILE_NOT_FOUND' ||
          e.response?.statusCode == 404) {
        final placeholder = buildPlaceholderPdf(
          title: r.title,
          category:
              r.rawCategory.isNotEmpty ? r.rawCategory : 'Training Resource',
          module: r.moduleTitle,
          thematicArea: r.thematicAreaName,
        );
        if (!mounted) return;
        _snack('Server file missing. Showing verified placeholder.');
        await nav.push(MaterialPageRoute(
          builder: (_) => ProtectedPdfPage(
            title: r.title,
            bytes: placeholder,
            resourceId: '${r.id}',
          ),
        ));
        return;
      }
      _snack(apiEx.error.message);
    } catch (_) {
      _snack(
          'Could not open this file. Check your connection, or download it first.');
    }
  }

  Future<void> _complete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Mark as completed?'),
        content: Text('Confirm that you have finished "${_r.title}".'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _completing = true);
    try {
      final cycleId = await _resolveCycleId();
      await ref
          .read(resourcesRepositoryProvider)
          .complete(_r.id, cycleId: cycleId);
      ref.invalidate(myResourcesProvider);
      ref.invalidate(myAssignedModulesProgressProvider);
      _snack('Marked as completed.');
    } catch (e) {
      _snack(_message(e, 'Could not mark as completed. Please try again.'));
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  Future<int?> _resolveCycleId() async {
    final direct = widget.record.cycleId;
    if (direct != null && direct > 0) return direct;

    final modules = ref.read(myAssignedModulesProgressProvider).value ??
        const <MenteeModuleProgress>[];
    if (_r.moduleId != null) {
      for (final m in modules) {
        if (m.moduleId == _r.moduleId && (m.cycleId ?? 0) > 0) {
          return m.cycleId;
        }
      }
    }
    if (_r.thematicAreaId != null) {
      for (final m in modules) {
        if (m.thematicAreaId == _r.thematicAreaId && (m.cycleId ?? 0) > 0) {
          return m.cycleId;
        }
      }
    }

    final assigns = await ref.read(menteeMentorAssignmentsProvider.future);
    if (_r.thematicAreaId != null) {
      for (final a in assigns) {
        if (a.thematicAreaId == _r.thematicAreaId && (a.cycleId ?? 0) > 0) {
          return a.cycleId;
        }
      }
    }
    return assigns.where((a) => (a.cycleId ?? 0) > 0).firstOrNull?.cycleId;
  }

  Widget _downloadButton(DownloadInfo info) {
    if (!_r.isPdf) return const SizedBox.shrink();
    switch (info.status) {
      case DownloadStatus.downloading:
        return SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                value: info.progress > 0 ? info.progress : null,
              ),
            ),
          ),
        );
      case DownloadStatus.downloaded:
        return PopupMenuButton<String>(
          tooltip: 'Downloaded',
          icon: const Icon(Icons.check_circle, color: AppColors.primary),
          onSelected: (value) {
            if (value == 'open') {
              _open(info);
            } else {
              ref.read(offlineDownloadsProvider.notifier).remove(_r.id);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'open', child: Text('Open')),
            PopupMenuItem(value: 'remove', child: Text('Remove download')),
          ],
        );
      case DownloadStatus.failed:
        return IconButton(
          tooltip: 'Retry',
          onPressed: () => ref.read(offlineDownloadsProvider.notifier).download(_r),
          icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.error),
        );
      case DownloadStatus.none:
        return IconButton(
          tooltip: 'Download',
          onPressed: () => ref.read(offlineDownloadsProvider.notifier).download(_r),
          icon: const Icon(Icons.download_outlined),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final scheme = Theme.of(context).colorScheme;
    final info = ref.watch(downloadInfoProvider(r.id));
    final isStarred = ref.watch(starredProvider.select((s) => s.contains(r.id)));
    final completed = widget.record.isCompleted;
    final downloaded = info.status == DownloadStatus.downloaded;

    final subtitle = [
      if (r.moduleTitle.isNotEmpty) r.moduleTitle,
      if (r.sizeLabel.isNotEmpty) r.sizeLabel,
      if (downloaded) 'Available offline',
    ].join(' • ');

    return GestureDetector(
      onTap: () => _open(info),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_icon, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (info.status == DownloadStatus.failed)
                        Text(
                          info.error ?? 'Download failed.',
                          style: TextStyle(fontSize: 12, color: scheme.error),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Star',
                  onPressed: () =>
                      ref.read(starredProvider.notifier).toggle(r.id),
                  icon: Icon(
                    isStarred ? Icons.star : Icons.star_border,
                    color: isStarred
                        ? AppColors.pageIndicator
                        : scheme.onSurfaceVariant,
                  ),
                ),
                _downloadButton(info),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (completed
                              ? AppColors.primary
                              : scheme.onSurfaceVariant)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      completed ? 'Completed' : 'Assigned',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: completed
                            ? AppColors.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AiAssistantPage(
                              initialTitle: r.title,
                              initialPrompt:
                                  'Explain the key concepts in "${r.title}"${r.moduleTitle.isNotEmpty ? ' (${r.moduleTitle})' : ''}.',
                              thematicAreaId: (r.thematicAreaId ?? 0) > 0
                                  ? r.thematicAreaId
                                  : null,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.psychology_outlined, size: 16),
                        label: const Text('Ask AI'),
                      ),
                      if (!completed)
                        TextButton(
                          onPressed: _completing ? null : _complete,
                          child: Text(
                              _completing ? 'Saving...' : 'Mark as completed'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
