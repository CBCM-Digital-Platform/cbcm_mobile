import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/network/dio_provider.dart';

class NewsArticle {
  const NewsArticle({
    required this.id,
    required this.title,
    required this.slug,
    required this.summary,
    this.content = '',
    required this.coverImageUrl,
    required this.category,
    this.publishedAt,
  });

  final int id;
  final String title;
  final String slug;
  final String summary;
  final String content;
  final String coverImageUrl;
  final String category;
  final DateTime? publishedAt;

  factory NewsArticle.fromJson(Map<String, dynamic> json, {String baseUrl = ''}) {
    var cover = '${json['cover_image_url'] ?? json['coverImageUrl'] ?? ''}'.trim();
    if (cover.isNotEmpty && !cover.startsWith('http')) {
      final uri = Uri.tryParse(baseUrl);
      if (uri != null) {
        final origin = '${uri.scheme}://${uri.authority}';
        cover = cover.startsWith('/') ? '$origin$cover' : '$origin/$cover';
      }
    }
    return NewsArticle(
      id: int.tryParse('${json['id'] ?? ''}') ?? 0,
      title: '${json['title'] ?? ''}'.trim(),
      slug: '${json['slug'] ?? ''}'.trim(),
      summary: '${json['summary'] ?? ''}'.trim(),
      content: '${json['content'] ?? json['body'] ?? ''}'.trim(),
      coverImageUrl: cover,
      category: '${json['category'] ?? ''}'.trim(),
      publishedAt: DateTime.tryParse('${json['published_at'] ?? json['publishedAt'] ?? ''}')?.toLocal(),
    );
  }
}

class NewsRepository {
  NewsRepository(this._dio);
  final Dio _dio;

  /// GET /api/v1/news
  Future<List<NewsArticle>> listPublished({int page = 1, int limit = 20, String? category}) async {
    try {
      final res = await _dio.get(ApiEndpoints.news, queryParameters: {
        'page': page,
        'limit': limit,
        if (category != null && category.isNotEmpty) 'category': category,
      });
      final raw = res.data is Map && res.data['data'] != null ? res.data['data'] : res.data;
      final list = raw is Map ? raw['items'] : raw;
      if (list is! List) return const [];
      return [
        for (final item in list)
          if (item is Map) NewsArticle.fromJson(Map<String, dynamic>.from(item), baseUrl: _dio.options.baseUrl),
      ];
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }

  /// GET /api/v1/news/{id}
  Future<NewsArticle> getArticle(String idOrSlug) async {
    try {
      final res = await _dio.get('${ApiEndpoints.news}/$idOrSlug');
      final raw = res.data is Map && res.data['data'] != null ? res.data['data'] : res.data;
      return NewsArticle.fromJson(Map<String, dynamic>.from(raw as Map), baseUrl: _dio.options.baseUrl);
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
  }
}

final newsRepositoryProvider = Provider((ref) => NewsRepository(ref.watch(dioProvider)));

final publishedNewsProvider = FutureProvider.autoDispose.family<List<NewsArticle>, String?>(
  (ref, category) => ref.watch(newsRepositoryProvider).listPublished(category: category),
);

final newsArticleProvider = FutureProvider.autoDispose.family<NewsArticle, String>(
  (ref, idOrSlug) => ref.watch(newsRepositoryProvider).getArticle(idOrSlug),
);
