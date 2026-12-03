import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/writtle_auth_guard.dart';
import '../../core/widgets/writtle_avatar.dart';
import '../../models/story_comment_model.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/story_comment_repository.dart';

class StoryCommentsSection extends ConsumerStatefulWidget {
  final String storyId;
  final String? focusCommentId;

  const StoryCommentsSection({
    super.key,
    required this.storyId,
    this.focusCommentId,
  });

  @override
  ConsumerState<StoryCommentsSection> createState() =>
      _StoryCommentsSectionState();
}

class _StoryCommentsSectionState extends ConsumerState<StoryCommentsSection> {
  final _controller = TextEditingController();
  final _repo = StoryCommentRepository();
  final _focusKey = GlobalKey();
  List<StoryCommentModel> _comments = [];
  final Set<String> _expandedThreads = {};
  String? _replyTo;
  String? _replyName;
  bool _loading = true;
  bool _sending = false;
  bool _didFocusComment = false;
  String? _error;
  String? _submitError;
  String? _notice;
  bool _noticeIsError = false;
  Timer? _noticeTimer;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    final channel = _channel;
    if (channel != null) {
      try {
        Supabase.instance.client.removeChannel(channel);
      } catch (_) {}
    }
    _controller.dispose();
    super.dispose();
  }

  /// Keeps the sheet in sync with every account: new, hidden, and deleted
  /// comments arrive without closing and reopening the discussion.
  void _subscribe() {
    try {
      _channel = Supabase.instance.client
          .channel('story-comments-${widget.storyId}-${identityHashCode(this)}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'story_comments',
            callback: (payload) {
              final storyId = payload.newRecord['story_id'] as String?;
              if (storyId != null && storyId != widget.storyId) return;
              _load();
            },
          )
          .subscribe();
    } catch (_) {}
  }

  /// Shows feedback inside the sheet. A root ScaffoldMessenger SnackBar would
  /// render behind the modal bottom sheet until the discussion is closed.
  void _showNotice(String message, {bool isError = false}) {
    _noticeTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _notice = message;
      _noticeIsError = isError;
    });
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  Future<void> _load() async {
    try {
      final comments = _pruneOrphanedComments(
        await _repo.getComments(widget.storyId),
      );
      if (!mounted) return;
      final focusedThreadId = widget.focusCommentId == null
          ? null
          : _threadRootId(widget.focusCommentId!, comments);
      setState(() {
        _comments = comments;
        if (focusedThreadId != null) {
          _expandedThreads.add(focusedThreadId);
        }
        _error = null;
        _loading = false;
      });
      if (!_didFocusComment && widget.focusCommentId != null) {
        _didFocusComment = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _focusKey.currentContext;
          if (mounted && target != null) {
            Scrollable.ensureVisible(
              target,
              alignment: 0.25,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
            );
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Comments could not be loaded.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    if (_controller.text.trim().isEmpty) {
      setState(() => _submitError = 'Write a comment before posting.');
      return;
    }
    final replyThreadId = _replyTo == null
        ? null
        : _threadRootId(_replyTo!, _comments);
    setState(() {
      _sending = true;
      _submitError = null;
    });
    try {
      await _repo.addComment(
        storyId: widget.storyId,
        content: _controller.text,
        parentId: _replyTo,
      );
      _controller.clear();
      setState(() {
        if (replyThreadId != null) _expandedThreads.add(replyThreadId);
        _replyTo = null;
        _replyName = null;
      });
      await _load();
    } catch (error) {
      if (mounted) {
        setState(
          () => _submitError = _submitErrorMessage(
            error,
            isReply: _replyTo != null,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete(StoryCommentModel comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete comment?'),
        content: const Text(
          'This removes your comment and any replies attached to it. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _repo.deleteComment(comment.id);
      await _load();
      if (!mounted) return;
      final stillThere = _comments.any((c) => c.id == comment.id);
      _showNotice(
        stillThere
            ? 'Comment could not be deleted. Run the Supabase delete '
                  'policy SQL, then try again.'
            : 'Comment deleted.',
        isError: stillThere,
      );
    } catch (error) {
      if (mounted) _showNotice(_message(error), isError: true);
    }
  }

  Future<void> _report(StoryCommentModel comment) async {
    if (ref.read(authRepositoryProvider).currentUser == null) {
      WrittleAuthGuard.showAuthPrompt(
        context,
        title: 'Sign in to report',
        message: 'Please sign in to report a comment to our moderation team.',
      );
      return;
    }

    const reasons = [
      'Spam',
      'Harassment',
      'Inappropriate content',
      'Hate speech',
      'Other',
    ];
    String selectedReason = reasons.first;
    final detailsController = TextEditingController();
    bool isSubmitting = false;
    bool isSubmitted = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: Text(isSubmitted ? 'Report received' : 'Report comment'),
            content: isSubmitted
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: AppColors.success,
                        size: 42,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Thank you. The report has been submitted.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Our moderation team will review this comment. '
                        'Your identity stays private.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiaryColor(context),
                          height: 1.5,
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (dialogError != null) ...[
                          Text(
                            dialogError!,
                            style: const TextStyle(color: AppColors.error),
                          ),
                          const SizedBox(height: 10),
                        ],
                        const Text('Why are you reporting this comment?'),
                        const SizedBox(height: 8),
                        DropdownButton<String>(
                          value: selectedReason,
                          isExpanded: true,
                          items: [
                            for (final reason in reasons)
                              DropdownMenuItem(
                                value: reason,
                                child: Text(reason),
                              ),
                          ],
                          onChanged: isSubmitting
                              ? null
                              : (value) {
                                  if (value != null) {
                                    setDialogState(
                                      () => selectedReason = value,
                                    );
                                  }
                                },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: detailsController,
                          enabled: !isSubmitting,
                          maxLines: 2,
                          maxLength: 500,
                          decoration: const InputDecoration(
                            hintText: 'Additional details (optional)...',
                            counterText: '',
                          ),
                        ),
                      ],
                    ),
                  ),
            actions: [
              if (isSubmitted)
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Close'),
                )
              else ...[
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          setDialogState(() {
                            isSubmitting = true;
                            dialogError = null;
                          });
                          try {
                            await _repo.reportComment(
                              comment.id,
                              selectedReason,
                              details: detailsController.text.trim(),
                            );
                            if (ctx.mounted) {
                              setDialogState(() => isSubmitted = true);
                            }
                          } catch (error) {
                            if (ctx.mounted) {
                              setDialogState(() {
                                isSubmitting = false;
                                dialogError = _message(error);
                              });
                            }
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Submit report'),
                ),
              ],
            ],
          );
        },
      ),
    );
    detailsController.dispose();
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  Widget _noticeBanner() {
    final color = _noticeIsError ? AppColors.error : AppColors.success;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                _noticeIsError
                    ? Icons.error_outline
                    : Icons.check_circle_outline,
                size: 18,
                color: color,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(_notice!, style: TextStyle(color: color)),
              ),
            ),
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              onPressed: () => setState(() => _notice = null),
              icon: Icon(Icons.close, size: 16, color: color),
            ),
          ],
        ),
      ),
    );
  }

  String? _threadRootId(String commentId, List<StoryCommentModel> comments) {
    final byId = {for (final comment in comments) comment.id: comment};
    var current = byId[commentId];
    if (current == null) return null;
    while (current!.parentId != null) {
      final parent = byId[current.parentId];
      if (parent == null) break;
      current = parent;
    }
    return current.id;
  }

  /// Keeps only comments whose ancestor chain reaches a visible root. Replies
  /// to a hidden parent are never rendered, so counting them would leave the
  /// header total stuck after moderation.
  List<StoryCommentModel> _pruneOrphanedComments(
    List<StoryCommentModel> comments,
  ) {
    final byId = {for (final comment in comments) comment.id: comment};
    return comments.where((comment) {
      final seen = <String>{comment.id};
      var parentId = comment.parentId;
      while (parentId != null) {
        if (!seen.add(parentId)) return false;
        final parent = byId[parentId];
        if (parent == null) return false;
        parentId = parent.parentId;
      }
      return true;
    }).toList();
  }

  List<StoryCommentModel> _repliesTo(String parentId) =>
      _comments.where((comment) => comment.parentId == parentId).toList();

  List<StoryCommentModel> _descendantsOf(String parentId) {
    final descendants = <StoryCommentModel>[];
    void collect(String id) {
      for (final reply in _repliesTo(id)) {
        descendants.add(reply);
        collect(reply.id);
      }
    }

    collect(parentId);
    return descendants;
  }

  String _submitErrorMessage(Object error, {required bool isReply}) {
    if (error is PostgrestException) {
      if (error.code == '42P01' || error.code == 'PGRST205') {
        return 'Comments are not enabled in Supabase yet. Run the story comments migration.';
      }
      if (error.code == '42501') {
        if (isReply) {
          return 'Supabase rejected this reply. Run the latest story comments RLS fix migration in your project, then try again.';
        }
        return 'Supabase blocked this comment. Check the story_comments INSERT permission and row security policy. (${error.code})';
      }
      if (error.code == '42P17') {
        return 'The comment row security policy needs its Supabase fix. Run the story comments RLS fix migration, then try again.';
      }
      return '${error.message} (${error.code})';
    }
    return _message(error);
  }

  String _timeLabel(DateTime createdAt) {
    final elapsed = DateTime.now().difference(createdAt.toLocal());
    if (elapsed.inMinutes < 1) return 'now';
    if (elapsed.inHours < 1) return '${elapsed.inMinutes}m';
    if (elapsed.inDays < 1) return '${elapsed.inHours}h';
    if (elapsed.inDays < 7) return '${elapsed.inDays}d';
    return '${createdAt.toLocal().month}/${createdAt.toLocal().day}';
  }

  void _startReply(StoryCommentModel comment) {
    if (ref.read(authRepositoryProvider).currentUser == null) {
      WrittleAuthGuard.showAuthPrompt(
        context,
        title: 'Sign in to reply',
        message: 'Sign in to join the conversation on this story.',
      );
      return;
    }
    setState(() {
      _replyTo = comment.id;
      _replyName = comment.authorName;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authStateProvider);
    final userId = ref.watch(authRepositoryProvider).currentUser?.id;
    final roots = _comments
        .where((comment) => comment.parentId == null)
        .toList();
    if (widget.focusCommentId != null) {
      final threadId = _threadRootId(widget.focusCommentId!, _comments);
      if (threadId != null) {
        final threadIndex = roots.indexWhere((root) => root.id == threadId);
        if (threadIndex > 0) roots.insert(0, roots.removeAt(threadIndex));
      }
    }
    final surface = Theme.of(context).brightness == Brightness.dark
        ? AppColors.surfaceDark
        : AppColors.pureWhite;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.mutedCocoa.withValues(alpha: .35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                child: Row(
                  children: [
                    Text(
                      'Comments',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    if (!_loading && _error == null)
                      Text(
                        '${_comments.length}',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: AppColors.mutedCocoa),
                      ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Close comments',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_notice != null) _noticeBanner(),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: TextButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Try loading comments again'),
                        ),
                      )
                    : roots.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.mode_comment_outlined,
                                size: 30,
                                color: AppColors.mutedCocoa,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Start the conversation',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Share a thoughtful note about this story.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        itemCount: roots.length,
                        itemBuilder: (context, index) =>
                            _commentTile(roots[index], userId),
                      ),
              ),
              const Divider(height: 1),
              if (_replyTo != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Replying to $_replyName',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.mutedCocoa),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cancel reply',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() {
                          _replyTo = null;
                          _replyName = null;
                        }),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_submitError != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 18,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _submitError!,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (userId == null)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => WrittleAuthGuard.showAuthPrompt(
                            context,
                            title: 'Sign in to comment',
                            message: 'Join the discussion by signing in to Writelle.',
                            onSuccess: _load,
                          ),
                          icon: const Icon(Icons.login),
                          label: const Text('Sign in to comment'),
                        ),
                      )
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 2000,
                              textCapitalization: TextCapitalization.sentences,
                              onChanged: (_) {
                                if (_submitError != null) {
                                  setState(() => _submitError = null);
                                }
                              },
                              decoration: InputDecoration(
                                hintText: _replyTo == null
                                    ? 'Write a comment…'
                                    : 'Write a reply…',
                                counterText: '',
                                filled: true,
                                fillColor:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? AppColors.surfaceWarmDark
                                    : AppColors.softParchment,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: _replyTo == null
                                ? 'Post comment'
                                : 'Post reply',
                            onPressed: _sending ? null : _send,
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.burntSienna,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(44, 44),
                            ),
                            icon: _sending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.arrow_upward_rounded),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _commentTile(StoryCommentModel comment, String? userId) {
    final replies = _repliesTo(comment.id);
    final descendants = _descendantsOf(comment.id);
    final isExpanded = _expandedThreads.contains(comment.id);
    return KeyedSubtree(
      key: widget.focusCommentId == comment.id ? _focusKey : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: [
            _commentBody(comment, userId, canReply: true),
            if (isExpanded) ...[
              for (final reply in replies)
                _replyBranch(reply, userId, depth: 1),
              if (replies.isNotEmpty)
                _threadToggle(comment, label: 'Hide replies', expanding: false),
            ] else if (replies.isNotEmpty)
              _threadToggle(
                comment,
                label: descendants.length == 1
                    ? 'View 1 reply'
                    : 'View ${descendants.length} replies',
                expanding: true,
              ),
            const SizedBox(height: 12),
            const Divider(height: 1),
          ],
        ),
      ),
    );
  }

  Widget _threadToggle(
    StoryCommentModel comment, {
    required String label,
    required bool expanding,
  }) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 44),
        child: TextButton.icon(
          onPressed: () => setState(() {
            if (expanding) {
              _expandedThreads.add(comment.id);
            } else {
              _expandedThreads.remove(comment.id);
            }
          }),
          icon: Icon(
            expanding ? Icons.subdirectory_arrow_right : Icons.expand_less,
            size: 17,
          ),
          label: Text(label),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.mutedCocoa,
            minimumSize: const Size(44, 36),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        ),
      ),
    );
  }

  Widget _replyBranch(
    StoryCommentModel comment,
    String? userId, {
    required int depth,
  }) {
    final children = _repliesTo(comment.id);
    final indent = (depth * 26.0).clamp(26.0, 78.0).toDouble();
    return Padding(
      padding: EdgeInsets.only(left: indent, top: 12),
      child: KeyedSubtree(
        key: widget.focusCommentId == comment.id ? _focusKey : null,
        child: Column(
          children: [
            _commentBody(comment, userId, canReply: true),
            for (final child in children)
              _replyBranch(child, userId, depth: depth + 1),
          ],
        ),
      ),
    );
  }

  Widget _commentBody(
    StoryCommentModel comment,
    String? userId, {
    bool canReply = false,
  }) {
    final initial = comment.authorName.trim().isEmpty
        ? 'R'
        : comment.authorName.trim().characters.first.toUpperCase();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WrittleAvatar(
          avatarUrl: comment.authorAvatarUrl,
          radius: 17,
          fallbackInitial: initial,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      comment.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    _timeLabel(comment.createdAt),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AppColors.mutedCocoa),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(comment.content),
              if (canReply)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _startReply(comment),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: AppColors.mutedCocoa,
                    ),
                    child: const Text('Reply'),
                  ),
                ),
            ],
          ),
        ),
        _actions(comment, userId),
      ],
    );
  }

  Widget _actions(StoryCommentModel comment, String? userId) {
    final isOwn = comment.userId == userId;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 20, color: AppColors.mutedCocoa),
      constraints: const BoxConstraints(minWidth: 160),
      padding: EdgeInsets.zero,
      tooltip: 'Comment actions',
      onSelected: (action) {
        if (action == 'report') {
          _report(comment);
        } else if (action == 'delete') {
          _delete(comment);
        }
      },
      itemBuilder: (_) => [
        if (isOwn)
          const PopupMenuItem(value: 'delete', child: Text('Delete comment'))
        else
          const PopupMenuItem(value: 'report', child: Text('Report')),
      ],
    );
  }
}
