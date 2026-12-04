import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/api_response.dart';
import '../../core/theme/colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../routing/app_routes.dart';
import 'data/news_repository.dart';

String _plain(String s) => s
    .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
    .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .trim();

class NewsPage extends ConsumerStatefulWidget {
  const NewsPage({super.key});
  @override
  ConsumerState<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends ConsumerState<NewsPage> {
  String? _category;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(publishedNewsProvider(_category));
    final all = ref.watch(publishedNewsProvider(null)).value ?? const [];
    final cats = {for (final a in all) if (a.category.isNotEmpty) a.category}.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: const Text('News & Updates'),
        actions: [TextButton(onPressed: () => context.go(AppRoutes.login), child: const Text('Login'))],
      ),
      body: Column(
        children: [
          if (cats.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final c in [null, ...cats])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c ?? 'All'),
                        selected: _category == c,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        labelStyle: _category == c ? const TextStyle(color: Colors.white) : null,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(publishedNewsProvider(_category).future),
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(32),
                  children: [
                    const SizedBox(height: 60),
                    Text(e is ApiException ? e.error.message : 'Could not load news.', textAlign: TextAlign.center),
                    TextButton(onPressed: () => ref.invalidate(publishedNewsProvider(_category)), child: const Text('Retry')),
                  ],
                ),
                data: (items) => items.isEmpty
                    ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [SizedBox(height: 80), Center(child: Text('No published news yet.'))])
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _NewsCard(article: items[i], onTap: () => _openArticle(items[i])),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openArticle(NewsArticle preview) {
    final key = preview.slug.isNotEmpty ? preview.slug : '${preview.id}';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.95,
        builder: (_, scroll) => Consumer(
          builder: (ctx, ref, _) {
            final detail = ref.watch(newsArticleProvider(key));
            final a = detail.value ?? preview;
            final body = _plain(a.content.isNotEmpty ? a.content : a.summary);
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                _ArticleMeta(article: a, imageHeight: 190),
                const SizedBox(height: 10),
                Text(a.title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                if (detail.isLoading) const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
                if (body.isNotEmpty) Text(body, style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(height: 1.55)),
                const SizedBox(height: 20),
                AppButton(label: 'Login to Continue', onPressed: () { Navigator.pop(ctx); context.go(AppRoutes.login); }),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({required this.article, required this.onTap});
  final NewsArticle article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ArticleMeta(article: article, imageHeight: 150),
            const SizedBox(height: 8),
            Text(article.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
            if (article.summary.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(_plain(article.summary), maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ArticleMeta extends StatelessWidget {
  const _ArticleMeta({required this.article, required this.imageHeight});
  final NewsArticle article;
  final double imageHeight;

  @override
  Widget build(BuildContext context) {
    final d = article.publishedAt;
    final date = d == null ? '' : '${d.day}/${d.month}/${d.year}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (article.coverImageUrl.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(article.coverImageUrl, width: double.infinity, height: imageHeight, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          ),
          const SizedBox(height: 10),
        ],
        if (article.category.isNotEmpty || date.isNotEmpty)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (article.category.isNotEmpty)
                Chip(label: Text(article.category, style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.bold)), backgroundColor: AppColors.primary.withValues(alpha: 0.12), visualDensity: VisualDensity.compact, side: BorderSide.none),
              if (date.isNotEmpty) Text(date, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
      ],
    );
  }
}
