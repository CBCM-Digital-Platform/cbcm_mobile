import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../routing/app_routes.dart';
import '../../../assessments/data/assessments_repository.dart';
import '../../../logbook/data/logbook_providers.dart';
import '../../../resources/data/resources_providers.dart';
import '../../learning/presentation/learning_flow_navigator.dart';

class MenteeActivityItem {
  const MenteeActivityItem({
    required this.id,
    required this.title,
    required this.description,
    required this.timestamp,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
    required this.tag,
    required this.tagColor,
    required this.tagBgColor,
    required this.type,
    this.targetId,
    this.extra,
  });

  final String id;
  final String title;
  final String description;
  final DateTime timestamp;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;
  final String tag;
  final Color tagColor;
  final Color tagBgColor;
  final String type; // 'logbook_approved', 'logbook_revision', 'resource_assigned', 'assessment_received'
  final int? targetId;
  final dynamic extra;

  String timeAgo() {
    final now = DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
  }
}

final menteeRecentActivityProvider =
    FutureProvider.autoDispose<List<MenteeActivityItem>>((ref) async {
  final items = <MenteeActivityItem>[];

  // 1. Logbook entries (Approved or Sent to Revision)
  try {
    final logbookEntries = await ref.watch(menteeLogbookEntriesProvider.future);
    for (final entry in logbookEntries) {
      final status = entry.status.toLowerCase();
      if (status == 'approved') {
        items.add(MenteeActivityItem(
          id: 'logbook_${entry.id}',
          title: 'Clinical Procedure Approved',
          description: '${entry.procedureName} has been approved by your mentor.',
          timestamp: entry.approvedAt ?? entry.createdAt ?? DateTime.now(),
          icon: Icons.check_circle_outline_rounded,
          iconColor: const Color(0xFF16A34A),
          iconBgColor: const Color(0xFFDCFCE7),
          tag: 'Approved',
          tagColor: const Color(0xFF15803D),
          tagBgColor: const Color(0xFFDCFCE7),
          type: 'logbook_approved',
          targetId: entry.id,
          extra: entry,
        ));
      } else if (status == 'needs_revision' || status == 'revision' || status == 'rejected') {
        items.add(MenteeActivityItem(
          id: 'logbook_${entry.id}',
          title: 'Logbook Returned for Revision',
          description: '${entry.procedureName} requires your attention: "${entry.mentorFeedback?.isNotEmpty == true ? entry.mentorFeedback : 'Please update log details.'}"',
          timestamp: entry.submittedAt ?? entry.createdAt ?? DateTime.now(),
          icon: Icons.edit_note_rounded,
          iconColor: const Color(0xFFD97706),
          iconBgColor: const Color(0xFFFEF3C7),
          tag: 'Needs Revision',
          tagColor: const Color(0xFFB45309),
          tagBgColor: const Color(0xFFFEF3C7),
          type: 'logbook_revision',
          targetId: entry.id,
          extra: entry,
        ));
      }
    }
  } catch (_) {}

  // 2. Practical Assessments Received from Mentor
  try {
    final assessments = await ref.watch(assessmentsProvider(null).future);
    for (final a in assessments) {
      final isFinalized = a.status.toLowerCase() == 'finalized';
      final score = a.aggregateScore != null ? '${a.aggregateScore!.round()}%' : 'Score Pending';
      items.add(MenteeActivityItem(
        id: 'assessment_${a.id}',
        title: 'Practical Assessment Received',
        description: 'Mentor completed evaluation for "${a.area.isNotEmpty ? a.area : 'Clinical Practical'}". Score: $score.',
        timestamp: a.finalizedAt ?? a.createdAt,
        icon: Icons.assignment_turned_in_outlined,
        iconColor: const Color(0xFF2563EB),
        iconBgColor: const Color(0xFFDBEAFE),
        tag: isFinalized ? 'Score: $score' : 'In Review',
        tagColor: const Color(0xFF1D4ED8),
        tagBgColor: const Color(0xFFDBEAFE),
        type: 'assessment_received',
        targetId: a.id,
        extra: a,
      ));
    }
  } catch (_) {}

  // 3. Learning Resources Assigned by Mentor
  try {
    final resources = await ref.watch(myResourcesProvider.future);
    for (final r in resources) {
      if (r.resource != null && r.assignedAt != null) {
        final title = r.resource!.title;
        final module = r.resource!.moduleTitle.isNotEmpty ? ' (${r.resource!.moduleTitle})' : '';
        items.add(MenteeActivityItem(
          id: 'resource_${r.id}',
          title: 'Learning Resource Assigned',
          description: 'New clinical material granted: "$title"$module.',
          timestamp: r.assignedAt!,
          icon: Icons.folder_shared_outlined,
          iconColor: const Color(0xFF7C3AED),
          iconBgColor: const Color(0xFFF3E8FF),
          tag: 'Assigned',
          tagColor: const Color(0xFF6D28D9),
          tagBgColor: const Color(0xFFF3E8FF),
          type: 'resource_assigned',
          targetId: r.resourceId,
          extra: r.resource,
        ));
      }
    }
  } catch (_) {}

  // Sort descending by timestamp
  items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return items;
});

void onMenteeActivityTap(BuildContext context, WidgetRef ref, MenteeActivityItem item) {
  switch (item.type) {
    case 'logbook_approved':
    case 'logbook_revision':
      context.push(AppRoutes.menteeLogbook);
      break;
    case 'assessment_received':
      context.push(AppRoutes.assessments);
      break;
    case 'resource_assigned':
      LearningFlowNavigator.resume(context, ref);
      break;
  }
}
