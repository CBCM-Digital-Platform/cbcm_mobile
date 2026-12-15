import '../../../core/network/json_read.dart';

enum ResourceKind { pdf, presentation, audio, video, unknown }

/// Server categories. POWERPOINT_PRESENTATION is the "Training Materials" category.
enum ResourceCategory {
  participantManual,
  training,
  facilitatorGuide,
  examination,
  answerKey,
  unknown,
}

enum AssignmentStatus { active, completed, revoked, unknown }

ResourceKind _parseKind(String? type, String? mime, String? title) {
  final t = (type ?? '').toLowerCase().trim();
  final m = (mime ?? '').toLowerCase().trim();
  final name = (title ?? '').toLowerCase().trim();

  if (t == 'video' ||
      t == 'mp4' ||
      t == 'mkv' ||
      t == 'mov' ||
      t == 'avi' ||
      t == 'webm' ||
      m.startsWith('video/') ||
      name.endsWith('.mp4') ||
      name.endsWith('.mkv') ||
      name.endsWith('.mov') ||
      name.endsWith('.webm') ||
      name.contains('video') ||
      name.contains('demonstration') ||
      name.contains('walkthrough')) {
    return ResourceKind.video;
  }

  if (t == 'audio' ||
      t == 'mp3' ||
      t == 'wav' ||
      t == 'm4a' ||
      t == 'aac' ||
      t == 'ogg' ||
      m.startsWith('audio/') ||
      name.endsWith('.mp3') ||
      name.endsWith('.wav') ||
      name.endsWith('.m4a') ||
      name.endsWith('.aac') ||
      name.endsWith('.ogg') ||
      name.contains('audio') ||
      name.contains('recording') ||
      name.contains('podcast')) {
    return ResourceKind.audio;
  }

  if (t == 'pdf' || m == 'application/pdf' || name.endsWith('.pdf')) {
    return ResourceKind.pdf;
  }

  if (t == 'presentation' ||
      t == 'pptx' ||
      t == 'ppt' ||
      t.contains('presentation') ||
      t.contains('powerpoint') ||
      m.contains('presentation') ||
      m.contains('powerpoint') ||
      name.endsWith('.pptx') ||
      name.endsWith('.ppt')) {
    return ResourceKind.presentation;
  }

  return ResourceKind.unknown;
}

ResourceCategory _category(String? s) => switch (s) {
      'PARTICIPANT_MANUAL' => ResourceCategory.participantManual,
      'POWERPOINT_PRESENTATION' => ResourceCategory.training,
      'FACILITATOR_GUIDE' => ResourceCategory.facilitatorGuide,
      'EXAMINATION' => ResourceCategory.examination,
      'ANSWER_KEY' => ResourceCategory.answerKey,
      _ => ResourceCategory.unknown,
    };

AssignmentStatus _status(String? s) => switch (s?.toLowerCase()) {
      'active' => AssignmentStatus.active,
      'completed' => AssignmentStatus.completed,
      'revoked' => AssignmentStatus.revoked,
      _ => AssignmentStatus.unknown,
    };

class Resource {
  const Resource({
    required this.id,
    required this.title,
    required this.kind,
    required this.category,
    required this.rawCategory,
    required this.isRequired,
    this.examinationStage,
    this.thematicAreaId,
    this.thematicAreaName = '',
    this.moduleId,
    this.moduleTitle = '',
    this.sizeBytes = 0,
    this.mimeType = '',
  });

  final int id;
  final String title;
  final ResourceKind kind;
  final ResourceCategory category;
  final String rawCategory;
  final bool isRequired;
  final String? examinationStage;
  final int? thematicAreaId;
  final String thematicAreaName;
  final int? moduleId;
  final String moduleTitle;
  final int sizeBytes; 
  final String mimeType;

  bool get isMedia =>
      kind == ResourceKind.audio ||
      kind == ResourceKind.video ||
      mimeType.toLowerCase().startsWith('video/') ||
      mimeType.toLowerCase().startsWith('audio/');

  bool get isVideo =>
      kind == ResourceKind.video ||
      mimeType.toLowerCase().startsWith('video/');

  bool get isAudio =>
      kind == ResourceKind.audio ||
      mimeType.toLowerCase().startsWith('audio/');

  bool get isPdf =>
      kind == ResourceKind.pdf ||
      mimeType.toLowerCase() == 'application/pdf' ||
      title.toLowerCase().endsWith('.pdf');

  String get sizeLabel {
    if (sizeBytes <= 0) return '';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).round()} KB';
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Null when the server sent no id (we never invent one).
  static Resource? tryParse(Map<String, dynamic> j) {
    final id = asInt(j['id']);
    if (id == null) return null;
    final thematic = asMap(pick(j, ['thematicArea', 'thematic_area']));
    final module = asMap(j['module']);
    final file = asMap(j['file']);
    final rawCategory = asString(j['category']) ?? '';
    final mimeType = asString(file?['mimeType']) ?? '';
    final title = asString(j['title']) ?? 'Untitled';
    final kind = _parseKind(asString(j['type']), mimeType, title);
    return Resource(
      id: id,
      title: title,
      kind: kind,
      category: _category(rawCategory),
      rawCategory: rawCategory,
      isRequired:
          asBool(pick(j, ['isRequired', 'is_required'])) ?? false,
      examinationStage:
          asString(pick(j, ['examinationStage', 'examination_stage'])),
      thematicAreaId: asInt(pick(j, ['thematicAreaId', 'thematic_area_id'])) ??
          asInt(thematic?['id']),
      thematicAreaName: asString(thematic?['name']) ?? '',
      moduleId: asInt(pick(j, ['moduleId', 'module_id'])) ??
          asInt(module?['id']),
      moduleTitle: asString(module?['title']) ?? '',
      sizeBytes: asInt(file?['sizeBytes']) ?? 0,
      mimeType: mimeType,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': kind.name,
        'category': rawCategory,
        'isRequired': isRequired,
        'examinationStage': examinationStage,
        'thematicAreaId': thematicAreaId,
        if (thematicAreaName.isNotEmpty)
          'thematicArea': {'id': thematicAreaId, 'name': thematicAreaName},
        'moduleId': moduleId,
        if (moduleTitle.isNotEmpty)
          'module': {'id': moduleId, 'title': moduleTitle},
        'file': {'sizeBytes': sizeBytes, 'mimeType': mimeType},
      };
}

/// One resource given to one mentee under one mentor-mentee assignment.
class ResourceAssignmentRecord {
  const ResourceAssignmentRecord({
    required this.id,
    required this.resourceId,
    required this.status,
    this.assignmentId,
    this.cycleId,
    this.menteeId,
    this.mentorId,
    this.assignedAt,
    this.completedAt,
    this.revokedAt,
    this.resource,
  });

  /// The id used to revoke (POST /learning/resource-assignments/{id}/revoke).
  final int id;
  final int resourceId;
  final AssignmentStatus status;

  /// The mentor-mentee assignment this grant belongs to.
  final int? assignmentId;
  final int? cycleId;
  final int? menteeId;
  final int? mentorId;
  final DateTime? assignedAt;
  final DateTime? completedAt;
  final DateTime? revokedAt;
  final Resource? resource;

  bool get isRevoked => status == AssignmentStatus.revoked;
  bool get isCompleted =>
      status == AssignmentStatus.completed || completedAt != null;
  bool get isActive => status == AssignmentStatus.active;

  static ResourceAssignmentRecord? tryParse(Map<String, dynamic> j) {
    final id = asInt(j['id']);
    final res = asMap(j['resource']);
    final resource = res == null ? null : Resource.tryParse(res);
    final resourceId =
        asInt(pick(j, ['resourceId', 'resource_id'])) ?? resource?.id;
    if (id == null || resourceId == null) return null;
    return ResourceAssignmentRecord(
      id: id,
      resourceId: resourceId,
      status: _status(asString(j['status'])),
      assignmentId: asInt(pick(j, ['assignmentId', 'assignment_id'])),
      cycleId: asInt(pick(j, ['cycleId', 'cycle_id'])) ??
          asInt(asMap(j['cycle'])?['id']) ??
          asInt(asMap(j['assignment'])?['cycleId']) ??
          asInt(asMap(j['assignment'])?['cycle_id']),
      menteeId: asInt(pick(j, ['menteeId', 'mentee_id'])),
      mentorId: asInt(pick(j, ['mentorId', 'mentor_id'])),
      assignedAt: asDate(pick(j, ['assignedAt', 'assigned_at'])),
      completedAt: asDate(pick(j, ['completedAt', 'completed_at'])),
      revokedAt: asDate(pick(j, ['revokedAt', 'revoked_at'])),
      resource: resource,
    );
  }
}

/// Result of granting several resources: what worked and what did not.
class GrantOutcome {
  const GrantOutcome({required this.granted, required this.failed});
  final List<int> granted;
  final Map<int, String> failed; // resourceId -> server message
  bool get allOk => failed.isEmpty;
}
