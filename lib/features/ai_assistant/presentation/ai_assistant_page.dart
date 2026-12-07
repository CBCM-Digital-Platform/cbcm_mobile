import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_response.dart';
import '../../../core/theme/colors.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_drawer.dart';
import '../../../core/widgets/main_app_bar.dart';
import '../../resources/data/resources_providers.dart';
import '../data/ai_repository.dart';

class AiAssistantPage extends ConsumerStatefulWidget {
  const AiAssistantPage({
    super.key,
    this.initialTitle,
    this.initialPrompt,
    this.thematicAreaId,
    this.cycleId,
  });

  final String? initialTitle;
  final String? initialPrompt;
  final int? thematicAreaId;
  final int? cycleId;

  @override
  ConsumerState<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _PendingMessage {
  _PendingMessage({required this.text});
  final String text;
  bool sending = true;
  String? error;
}

class _AiAssistantPageState extends ConsumerState<AiAssistantPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  int? _conversationId;
  bool _isNewChat = false;
  bool _sending = false;
  String? _contextTitle;
  int? _thematicAreaId;
  final Map<int, bool> _feedback = {};
  final List<_PendingMessage> _pending = [];

  @override
  void initState() {
    super.initState();
    _contextTitle = widget.initialTitle;
    _thematicAreaId = widget.thematicAreaId;
    if (widget.initialPrompt != null && widget.initialPrompt!.trim().isNotEmpty) {
      _isNewChat = true;
      _input.text = widget.initialPrompt!.trim();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset, _PendingMessage? retrying]) async {
    final text = (retrying?.text ?? preset ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    if (preset == null && retrying == null) _input.clear();

    final pending = retrying ?? _PendingMessage(text: text);
    setState(() {
      _sending = true;
      pending.sending = true;
      pending.error = null;
      if (retrying == null) _pending.add(pending);
    });
    _scrollToBottom();

    try {
      final repo = ref.read(aiRepositoryProvider);
      var convId = _conversationId;
      if (convId == null) {
        final rawTitle = _contextTitle?.trim().isNotEmpty == true
            ? _contextTitle!.trim()
            : text;
        final title =
            rawTitle.length > 48 ? '${rawTitle.substring(0, 48)}...' : rawTitle;
        final conv = await repo.createConversation(
          title: title,
          thematicAreaId: _thematicAreaId,
          cycleId: widget.cycleId,
        );
        convId = conv.id;
        if (mounted) {
          setState(() {
            _conversationId = convId;
            _isNewChat = false;
          });
        }
        ref.invalidate(aiConversationsProvider('active'));
      } else if (retrying != null) {
        // If the previous attempt timed out, check whether the server actually finished it.
        final existing = await repo.listMessages(convId);
        if (existing.isNotEmpty &&
            !existing.last.isUser &&
            existing.any((m) => m.isUser && m.content.trim() == text)) {
          if (mounted) setState(() => _pending.remove(pending));
          ref.invalidate(aiMessagesProvider(convId));
          _scrollToBottom();
          return;
        }
      }
      await repo.sendMessage(convId, text);
      if (mounted) setState(() => _pending.remove(pending));
      ref.invalidate(aiMessagesProvider(convId));
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        setState(() {
          pending.sending = false;
          pending.error = e is ApiException
              ? e.error.message
              : 'Failed to send. Check your connection.';
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _editPending(_PendingMessage p) {
    setState(() => _pending.remove(p));
    _input.text = p.text;
    _input.selection = TextSelection.collapsed(offset: p.text.length);
  }

  Future<void> _sendFeedback(AiMessage msg, bool isPositive) async {
    setState(() => _feedback[msg.id] = isPositive);
    try {
      await ref
          .read(aiRepositoryProvider)
          .submitFeedback(msg.id, isPositive: isPositive);
      _snack('Feedback saved.');
    } catch (e) {
      _snack(e is ApiException ? e.error.message : 'Could not save feedback.');
    }
  }

  Future<void> _archive(AiConversation c) async {
    final title = c.title.isNotEmpty ? c.title : 'Conversation #${c.id}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: Text('Are you sure you want to delete "$title"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(d).colorScheme.error,
            ),
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await ref.read(aiRepositoryProvider).archiveConversation(c.id);
      if (_conversationId == c.id && mounted) {
        setState(() {
          _conversationId = null;
          _isNewChat = true;
        });
      }
      ref.invalidate(aiConversationsProvider('active'));
      try {
        await ref.read(aiConversationsProvider('active').future);
      } catch (_) {}
      _snack('Conversation deleted.');
    } catch (e) {
      _snack(e is ApiException ? e.error.message : 'Could not delete chat.');
    }
  }

  void _pickMaterial() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (_, ref, _) {
          final async = ref.watch(myResourcesProvider);
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            maxChildSize: 0.85,
            builder: (_, scroll) => Column(
              children: [
                const ListTile(
                  title: Text('Ask about a Learning Material',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                const Divider(height: 1),
                Expanded(
                  child: async.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(
                      child: Text(e is ApiException
                          ? e.error.message
                          : 'Could not load materials.'),
                    ),
                    data: (list) {
                      final items =
                          list.where((r) => r.resource != null).toList();
                      if (items.isEmpty) {
                        return const Center(
                          child: Text('No learning materials assigned yet.'),
                        );
                      }
                      return ListView.builder(
                        controller: scroll,
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final r = items[i].resource!;
                          return ListTile(
                            leading: const Icon(Icons.menu_book_outlined,
                                color: AppColors.primary),
                            title: Text(r.title,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: r.moduleTitle.isNotEmpty
                                ? Text(r.moduleTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)
                                : null,
                            onTap: () {
                              Navigator.pop(ctx);
                              setState(() {
                                _conversationId = null;
                                _isNewChat = true;
                                _contextTitle = r.title;
                                _thematicAreaId = (r.thematicAreaId ?? 0) > 0
                                    ? r.thematicAreaId
                                    : null;
                                _input.text =
                                    'Explain the key concepts in "${r.title}"${r.moduleTitle.isNotEmpty ? ' (${r.moduleTitle})' : ''}.';
                                _input.selection = TextSelection.collapsed(
                                    offset: _input.text.length);
                              });
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openHistory() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (_, ref, _) {
          final async = ref.watch(aiConversationsProvider('active'));
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.65,
            maxChildSize: 0.9,
            builder: (_, scroll) => Column(
              children: [
                ListTile(
                  title: const Text('AI Conversations',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  trailing: TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('New Chat'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _conversationId = null;
                        _isNewChat = true;
                      });
                    },
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: async.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(
                      child: Text(e is ApiException
                          ? e.error.message
                          : 'Could not load conversations.'),
                    ),
                    data: (list) => list.isEmpty
                        ? const Center(child: Text('No conversations yet.'))
                        : ListView.builder(
                            controller: scroll,
                            itemCount: list.length,
                            itemBuilder: (_, i) {
                              final c = list[i];
                              return ListTile(
                                selected: c.id == _conversationId,
                                leading: const Icon(Icons.psychology_outlined,
                                    color: AppColors.primary),
                                title: Text(
                                  c.title.isNotEmpty
                                      ? c.title
                                      : 'Conversation #${c.id}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      size: 20),
                                  onPressed: () async {
                                    Navigator.pop(ctx);
                                    await _archive(c);
                                  },
                                ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  setState(() {
                                    _conversationId = c.id;
                                    _isNewChat = false;
                                  });
                                },
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(aiStatusProvider);
    final convs = ref.watch(aiConversationsProvider('active')).value ?? const [];
    final activeId = _isNewChat
        ? null
        : (_conversationId ?? (convs.isNotEmpty ? convs.first.id : null));
    if (!_isNewChat && _conversationId == null && activeId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isNewChat && _conversationId == null) {
          setState(() => _conversationId = activeId);
        }
      });
    }

    final messagesAsync =
        activeId != null ? ref.watch(aiMessagesProvider(activeId)) : null;
    final configured = statusAsync.value?.configured ?? true;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: const AppDrawer(),
      appBar: MainAppBar(
        title: 'AI Assistant',
        actions: [
          IconButton(
            tooltip: 'History',
            icon: const Icon(Icons.history),
            onPressed: _openHistory,
          ),
          IconButton(
            tooltip: 'New Chat',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () => setState(() {
              _conversationId = null;
              _isNewChat = true;
            }),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (statusAsync.hasValue && !configured)
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.errorContainer,
                padding: const EdgeInsets.all(10),
                child: const Text(
                  'AI Assistant is not configured on the server.',
                  textAlign: TextAlign.center,
                ),
              ),
            Expanded(
              child: activeId == null && _pending.isEmpty
                  ? _EmptyChatView(onPrompt: _send)
                  : activeId == null
                      ? _buildMessageList(const [])
                      : messagesAsync!.when(
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (e, _) => Center(
                            child: Text(e is ApiException
                                ? e.error.message
                                : 'Could not load messages.'),
                          ),
                          data: (msgs) =>
                              msgs.isEmpty && _pending.isEmpty
                                  ? _EmptyChatView(onPrompt: _send)
                                  : _buildMessageList(msgs),
                        ),
            ),
            if (_sending) const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Ask about a Learning Material',
                    onPressed: configured && !_sending ? _pickMaterial : null,
                    icon: const Icon(Icons.menu_book_outlined,
                        color: AppColors.primary),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: configured && !_sending,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Ask a clinical mentorship question...',
                        filled: true,
                        fillColor: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary),
                    onPressed: configured && !_sending ? () => _send() : null,
                    icon: const Icon(Icons.send, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(List<AiMessage> msgs) {
    final total = msgs.length + _pending.length;
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      itemCount: total,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        if (i < msgs.length) {
          final m = msgs[i];
          return _MessageBubble(
            message: m,
            feedback: _feedback[m.id],
            onFeedback: m.isUser ? null : (pos) => _sendFeedback(m, pos),
          );
        }
        final p = _pending[i - msgs.length];
        return _PendingBubble(
          pending: p,
          onRetry: _sending ? null : () => _send(null, p),
          onEdit: _sending ? null : () => _editPending(p),
        );
      },
    );
  }
}

class _PendingBubble extends StatelessWidget {
  const _PendingBubble({
    required this.pending,
    this.onRetry,
    this.onEdit,
  });

  final _PendingMessage pending;
  final VoidCallback? onRetry;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final errColor = Theme.of(context).colorScheme.error;
    final failed = pending.error != null;

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.84,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: failed
                    ? errColor.withValues(alpha: 0.14)
                    : AppColors.primary.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(16),
                border: failed ? Border.all(color: errColor) : null,
              ),
              child: Text(
                pending.text,
                style: TextStyle(
                  color: failed ? Theme.of(context).colorScheme.onSurface : Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 4),
            if (pending.sending)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 11,
                    height: 11,
                    child: CircularProgressIndicator(strokeWidth: 1.8),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Thinking... (first reply may take a moment)',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              )
            else if (failed)
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: [
                  Text(
                    pending.error!,
                    style: TextStyle(fontSize: 11.5, color: errColor),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh, size: 15),
                    label: const Text('Retry', style: TextStyle(fontSize: 12)),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChatView extends StatelessWidget {
  const _EmptyChatView({required this.onPrompt});
  final ValueChanged<String> onPrompt;

  static const _prompts = [
    'What are the key steps for active management of the third stage of labor?',
    'Summarize postpartum hemorrhage warning signs.',
    'How should I prepare for an OSCE clinical assessment?',
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 24),
        const Icon(Icons.psychology, size: 52, color: AppColors.primary),
        const SizedBox(height: 12),
        Text(
          'CBCM AI Assistant',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          'Ask clinical mentorship questions grounded in approved CBCM guidelines.',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        for (final p in _prompts) ...[
          ActionChip(
            label: Text(p, maxLines: 2, overflow: TextOverflow.ellipsis),
            onPressed: () => onPrompt(p),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    this.feedback,
    this.onFeedback,
  });

  final AiMessage message;
  final bool? feedback;
  final ValueChanged<bool>? onFeedback;

  static final _noSourcesPattern = RegExp(
    r'(?:sources?\s*:?\s*)?no relevant approved cbcm knowledge sources were retrieved for this query\.?',
    caseSensitive: false,
  );

  (String body, bool noSources) _formatAssistantText(String raw) {
    final hasNoSources = _noSourcesPattern.hasMatch(raw);
    var cleaned = raw.replaceAll(_noSourcesPattern, '').trim();
    // Clean up markdown headings/bold markers so plain Text reads naturally.
    cleaned = cleaned
        .replaceAll(RegExp(r'\*\*(.*?)\*\*'), r'$1')
        .replaceAll(RegExp(r'^#{1,4}\s+', multiLine: true), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return (cleaned, hasNoSources);
  }

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final (assistantText, noSources) =
        isUser ? (message.content, false) : _formatAssistantText(message.content);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.84,
        ),
        child: isUser
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  message.content,
                  style: const TextStyle(color: Colors.white),
                ),
              )
            : AppCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (assistantText.isNotEmpty)
                      Text(assistantText, style: const TextStyle(height: 1.45))
                    else if (noSources)
                      Text(
                        'I could not find an approved CBCM guideline matching that question yet.',
                        style: TextStyle(
                          height: 1.45,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (noSources && assistantText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'No approved CBCM knowledge sources matched this query.',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (message.citations.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final c in message.citations)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                c.pageNumber != null
                                    ? '${c.title} (p.${c.pageNumber})'
                                    : c.title,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (onFeedback != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            iconSize: 18,
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              feedback == true
                                  ? Icons.thumb_up
                                  : Icons.thumb_up_outlined,
                              color: feedback == true ? AppColors.primary : null,
                            ),
                            onPressed: () => onFeedback!(true),
                          ),
                          IconButton(
                            iconSize: 18,
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              feedback == false
                                  ? Icons.thumb_down
                                  : Icons.thumb_down_outlined,
                              color: feedback == false
                                  ? Theme.of(context).colorScheme.error
                                  : null,
                            ),
                            onPressed: () => onFeedback!(false),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
