import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/network/dio_provider.dart';

class AiStatus {
  const AiStatus({
    required this.configured,
    required this.model,
    required this.embeddingModel,
    required this.embeddingDimensions,
    required this.userContextSharing,
  });

  final bool configured;
  final String model;
  final String embeddingModel;
  final int embeddingDimensions;
  final bool userContextSharing;

  factory AiStatus.fromJson(Map<String, dynamic> json) {
    final gate = json['privacyGate'] is Map
        ? json['privacyGate'] as Map
        : const <dynamic, dynamic>{};
    return AiStatus(
      configured: json['configured'] == true,
      model: '${json['model'] ?? ''}',
      embeddingModel: '${json['embeddingModel'] ?? ''}',
      embeddingDimensions: int.tryParse('${json['embeddingDimensions'] ?? 0}') ?? 0,
      userContextSharing: gate['userContextSharing'] == true,
    );
  }
}

class AiConversation {
  const AiConversation({
    required this.id,
    required this.title,
    required this.status,
    this.createdAt,
    this.lastMessageAt,
  });

  final int id;
  final String title;
  final String status;
  final DateTime? createdAt;
  final DateTime? lastMessageAt;

  factory AiConversation.fromJson(Map<String, dynamic> json) {
    return AiConversation(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      title: '${json['title'] ?? ''}'.trim(),
      status: '${json['status'] ?? 'active'}'.trim(),
      createdAt: DateTime.tryParse('${json['createdAt'] ?? json['created_at'] ?? ''}')?.toLocal(),
      lastMessageAt: DateTime.tryParse('${json['lastMessageAt'] ?? json['last_message_at'] ?? ''}')?.toLocal(),
    );
  }
}

class AiCitation {
  const AiCitation({
    required this.title,
    this.snippet = '',
    this.documentId,
    this.chunkId,
    this.pageNumber,
    this.sectionHeading,
    this.url,
  });

  final String title;
  final String snippet;
  final int? documentId;
  final int? chunkId;
  final int? pageNumber;
  final String? sectionHeading;
  final String? url;

  factory AiCitation.fromJson(Map<String, dynamic> json) {
    return AiCitation(
      title: '${json['title'] ?? json['documentTitle'] ?? json['source'] ?? 'Reference'}'.trim(),
      snippet: '${json['snippet'] ?? json['excerpt'] ?? json['content'] ?? ''}'.trim(),
      documentId: int.tryParse('${json['documentId'] ?? json['document_id'] ?? ''}'),
      chunkId: int.tryParse('${json['chunkId'] ?? json['chunk_id'] ?? ''}'),
      pageNumber: int.tryParse('${json['pageNumber'] ?? json['page_number'] ?? ''}'),
      sectionHeading: json['sectionHeading']?.toString(),
      url: json['url']?.toString(),
    );
  }
}

class AiMessage {
  const AiMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    this.citations = const [],
    this.safetyNotice = false,
    this.createdAt,
  });

  final int id;
  final int conversationId;
  final String role;
  final String content;
  final List<AiCitation> citations;
  final bool safetyNotice;
  final DateTime? createdAt;

  bool get isUser => role == 'user';

  factory AiMessage.fromJson(Map<String, dynamic> json) {
    final rawCitations = json['citations'];
    return AiMessage(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      conversationId: int.tryParse('${json['conversationId'] ?? json['conversation_id'] ?? 0}') ?? 0,
      role: '${json['role'] ?? 'assistant'}'.trim().toLowerCase(),
      content: '${json['content'] ?? json['text'] ?? json['message'] ?? ''}'.trim(),
      citations: [
        if (rawCitations is List)
          for (final c in rawCitations)
            if (c is Map) AiCitation.fromJson(Map<String, dynamic>.from(c)),
      ],
      safetyNotice: json['safetyNotice'] == true,
      createdAt: DateTime.tryParse('${json['createdAt'] ?? json['created_at'] ?? ''}')?.toLocal(),
    );
  }
}

class AiSendMessageResult {
  const AiSendMessageResult({
    required this.conversationId,
    required this.userMessageId,
    required this.assistantMessage,
  });

  final int conversationId;
  final int userMessageId;
  final AiMessage assistantMessage;

  factory AiSendMessageResult.fromJson(Map<String, dynamic> json) {
    final convId = int.tryParse('${json['conversationId'] ?? 0}') ?? 0;
    final msgMap = json['assistantMessage'] is Map
        ? Map<String, dynamic>.from(json['assistantMessage'] as Map)
        : const <String, dynamic>{};
    return AiSendMessageResult(
      conversationId: convId,
      userMessageId: int.tryParse('${json['userMessageId'] ?? 0}') ?? 0,
      assistantMessage: AiMessage.fromJson({
        ...msgMap,
        'conversationId': msgMap['conversationId'] ?? convId,
      }),
    );
  }
}

class AiRepository {
  AiRepository(this._dio);
  final Dio _dio;

  /// GET /api/v1/ai/status
  Future<AiStatus> getStatus() async {
    try {
      final res = await _dio.get(ApiEndpoints.aiStatus);
      final raw = res.data is Map && res.data['data'] is Map ? res.data['data'] : res.data;
      return AiStatus.fromJson(Map<String, dynamic>.from(raw as Map));
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/ai/conversations
  Future<List<AiConversation>> listConversations({
    int page = 1,
    int limit = 20,
    String? status,
  }) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.aiConversations,
        queryParameters: {
          'page': page,
          'limit': limit,
          if (status != null && status.isNotEmpty) 'status': status,
        },
      );
      final raw = res.data is Map && res.data['data'] != null
          ? res.data['data']
          : res.data;
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map)
            AiConversation.fromJson(Map<String, dynamic>.from(item)),
      ];
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/ai/conversations/{id}
  Future<AiConversation> getConversation(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.aiConversation('$id'));
      final raw = res.data is Map && res.data['data'] is Map
          ? res.data['data']
          : res.data;
      return AiConversation.fromJson(Map<String, dynamic>.from(raw as Map));
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// POST /api/v1/ai/conversations
  Future<AiConversation> createConversation({
    String? title,
    int? thematicAreaId,
    int? cycleId,
  }) async {
    try {
      final body = <String, dynamic>{
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
        'thematicAreaId': ?thematicAreaId,
        'cycleId': ?cycleId,
      };
      final res = await _dio.post(
        ApiEndpoints.aiConversations,
        data: body.isEmpty ? const <String, dynamic>{} : body,
      );
      final raw = res.data is Map && res.data['data'] is Map ? res.data['data'] : res.data;
      return AiConversation.fromJson(Map<String, dynamic>.from(raw as Map));
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// DELETE /api/v1/ai/conversations/{id}
  Future<void> archiveConversation(int id) async {
    try {
      await _dio.delete(ApiEndpoints.aiConversation('$id'));
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/ai/conversations/{id}/messages
  Future<List<AiMessage>> listMessages(
    int conversationId, {
    int? limit,
    int? beforeId,
  }) async {
    try {
      final query = <String, dynamic>{
        'limit': ?limit,
        'before_id': ?beforeId,
      };
      final res = await _dio.get(
        ApiEndpoints.aiConversationMessages('$conversationId'),
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = res.data is Map && res.data['data'] != null
          ? res.data['data']
          : res.data;
      final list = raw is Map ? (raw['items'] ?? raw['messages']) : raw;
      if (list is! List) return const [];
      return [
        for (final item in list)
          if (item is Map)
            AiMessage.fromJson(Map<String, dynamic>.from(item)),
      ];
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// POST /api/v1/ai/conversations/{id}/messages
  Future<AiSendMessageResult> sendMessage(
    int conversationId,
    String content,
  ) async {
    try {
      final res = await _dio.post(
        ApiEndpoints.aiConversationMessages('$conversationId'),
        data: {'content': content.trim()},
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      );
      final raw = res.data is Map && res.data['data'] is Map
          ? res.data['data']
          : res.data;
      return AiSendMessageResult.fromJson(Map<String, dynamic>.from(raw as Map));
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// POST /api/v1/ai/messages/{messageId}/feedback
  Future<void> submitFeedback(
    int messageId, {
    required bool isPositive,
    String? comment,
  }) async {
    try {
      await _dio.post(
        ApiEndpoints.aiMessageFeedback('$messageId'),
        data: {
          'rating': isPositive ? 'up' : 'down',
          if (comment != null && comment.trim().isNotEmpty)
            'comment': comment.trim(),
        },
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/ai/usage
  Future<Map<String, dynamic>> getUsage({
    String? startDate,
    String? endDate,
  }) async {
    try {
      final query = <String, dynamic>{
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      };
      final res = await _dio.get(
        ApiEndpoints.aiUsage,
        queryParameters: query.isEmpty ? null : query,
      );
      final raw = res.data is Map && res.data['data'] is Map
          ? res.data['data']
          : res.data;
      return raw is Map ? Map<String, dynamic>.from(raw) : const {};
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }
}

class AiUsageQuery {
  const AiUsageQuery({this.startDate, this.endDate});
  final String? startDate;
  final String? endDate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiUsageQuery &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode => Object.hash(startDate, endDate);
}

final aiRepositoryProvider = Provider((ref) => AiRepository(ref.watch(dioProvider)));

final aiStatusProvider = FutureProvider.autoDispose<AiStatus>(
  (ref) => ref.watch(aiRepositoryProvider).getStatus(),
);

final aiConversationsProvider =
    FutureProvider.autoDispose.family<List<AiConversation>, String?>(
  (ref, status) =>
      ref.watch(aiRepositoryProvider).listConversations(status: status),
);

final aiConversationProvider =
    FutureProvider.autoDispose.family<AiConversation, int>(
  (ref, id) => ref.watch(aiRepositoryProvider).getConversation(id),
);

final aiMessagesProvider =
    FutureProvider.autoDispose.family<List<AiMessage>, int>(
  (ref, conversationId) =>
      ref.watch(aiRepositoryProvider).listMessages(conversationId),
);

final aiUsageProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, AiUsageQuery>(
  (ref, q) => ref
      .watch(aiRepositoryProvider)
      .getUsage(startDate: q.startDate, endDate: q.endDate),
);
