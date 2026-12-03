import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../repositories/story_repository.dart';
import '../reader/story_reader_screen.dart';

/// Curator queue for comments flagged by readers.
///
/// Reads the pending `story_comment_reports` queue, resolves the comment
/// author and story title for context, and lets a moderator either dismiss
/// the report or remove the comment from the story.
class CommentModerationScreen extends StatefulWidget {
  final bool embedded;

  const CommentModerationScreen({super.key, this.embedded = false});

  @override
  State<CommentModerationScreen> createState() =>
      _CommentModerationScreenState();
}

class _CommentModerationScreenState extends State<CommentModerationScreen> {
  List<_ReportItem>? _reports;
  Object? _error;
  bool _loading = true;
  final Set<String> _busyReportIds = <String>{};
  final Set<String> _openingReportIds = <String>{};
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = Supabase.instance.client
        .channel('admin-comment-reports-${identityHashCode(this)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'story_comment_reports',
          callback: (_) {
            if (mounted) _load(showLoading: false);
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<void> _load({bool showLoading = true}) async {
    if (showLoading && _reports == null && mounted) {
      setState(() => _loading = true);
    }
    try {
      final items = await _fetchReports();
      if (!mounted) return;
      setState(() {
        _reports = items;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<List<_ReportItem>> _fetchReports() async {
    final client = Supabase.instance.client;
    final rows = await client
        .from('story_comment_reports')
        .select(
          'id, comment_id, reason, details, status, created_at, '
          'story_comments:story_comments!story_comment_reports_comment_id_fkey'
          '(id, content, status, story_id, user_id, created_at)',
        )
        .eq('status', 'pending')
        .order('created_at', ascending: false);

    final reportRows = (rows as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();

    final userIds = <String>{};
    final storyIds = <String>{};
    for (final row in reportRows) {
      final comment = row['story_comments'];
      if (comment is Map) {
        final userId = comment['user_id'];
        final storyId = comment['story_id'];
        if (userId is String) userIds.add(userId);
        if (storyId is String) storyIds.add(storyId);
      }
    }

    final authorNames = <String, String>{};
    if (userIds.isNotEmpty) {
      try {
        final profiles = await client
            .from('profiles')
            .select('id, pen_name')
            .inFilter('id', userIds.toList());
        for (final profile in profiles as List) {
          final map = profile as Map<String, dynamic>;
          final id = map['id'] as String?;
          if (id == null) continue;
          final penName = map['pen_name'] as String?;
          if (penName != null && penName.trim().isNotEmpty) {
            authorNames[id] = penName.trim();
          }
        }
      } catch (_) {
        // Author context is helpful, but the queue must still render.
      }
    }

    final storyTitles = <String, String>{};
    if (storyIds.isNotEmpty) {
      try {
        final stories = await client
            .from('stories')
            .select('id, title')
            .inFilter('id', storyIds.toList());
        for (final story in stories as List) {
          final map = story as Map<String, dynamic>;
          final id = map['id'] as String?;
          final title = map['title'] as String?;
          if (id != null && title != null && title.trim().isNotEmpty) {
            storyTitles[id] = title.trim();
          }
        }
      } catch (_) {
        // Story title is optional context.
      }
    }

    return reportRows.map((row) {
      final comment = row['story_comments'];
      final commentMap = comment is Map
          ? Map<String, dynamic>.from(comment)
          : const <String, dynamic>{};
      final userId = commentMap['user_id'] as String?;
      final storyId = commentMap['story_id'] as String?;
      return _ReportItem(
        reportId: row['id'] as String,
        commentId: row['comment_id'] as String,
        reason: (row['reason'] as String?) ?? '',
        details: row['details'] as String?,
        createdAt: _parseDate(row['created_at']),
        commentContent: commentMap['content'] as String?,
        commentStatus: commentMap['status'] as String?,
        storyId: storyId,
        storyTitle: storyId == null ? null : storyTitles[storyId],
        authorName:
            (userId == null ? null : authorNames[userId]) ?? 'Unknown reader',
      );
    }).toList();
  }

  Future<void> _resolve(_ReportItem report, {required bool remove}) async {
    if (_busyReportIds.contains(report.reportId)) return;

    if (remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Remove this comment?',
            style: AppTypography.storyHeading.copyWith(fontSize: 20),
          ),
          content: Text(
            'The comment and every reply beneath it will be removed from the '
            'story. This cannot be undone.',
            style: AppTypography.uiBody.copyWith(
              color: AppColors.textSecondaryColor(context),
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep comment'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Remove comment'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _busyReportIds.add(report.reportId));
    final client = Supabase.instance.client;
    try {
      if (remove) {
        final deleted = await client
            .from('story_comments')
            .delete()
            .eq('id', report.commentId)
            .select('id');
        if ((deleted as List).isEmpty) {
          throw Exception(
            'The comment could not be deleted. Check that the admin delete '
            'policy is applied, then try again.',
          );
        }
      } else {
        await client
            .from('story_comment_reports')
            .update({'status': 'dismissed'})
            .eq('id', report.reportId);
      }
      if (!mounted) return;
      setState(() {
        _busyReportIds.remove(report.reportId);
        _reports = _reports
            ?.where((item) => item.reportId != report.reportId)
            .toList();
      });
      _showMessage(
        remove ? 'Comment removed from the story.' : 'Report dismissed.',
      );
      _load(showLoading: false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyReportIds.remove(report.reportId));
      _showMessage(
        remove
            ? 'Could not remove the comment. ${_cleanError(error)}'
            : 'Could not dismiss the report. ${_cleanError(error)}',
      );
    }
  }

  Future<void> _openStory(_ReportItem report) async {
    if (_openingReportIds.contains(report.reportId)) return;
    final storyId = report.storyId;
    if (storyId == null || storyId.isEmpty) {
      _showMessage('The story for this comment is no longer available.');
      return;
    }

    setState(() => _openingReportIds.add(report.reportId));
    try {
      final story = await StoryRepository().getStoryById(storyId);
      if (!mounted) return;
      if (story == null) {
        _showMessage('This story is no longer available.');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => StoryReaderScreen(
            story: story,
            focusCommentId: report.commentId,
            openCommentsOnEnter: true,
          ),
        ),
      );
      if (mounted) _load(showLoading: false);
    } catch (error) {
      if (mounted) {
        _showMessage('Could not open the story. ${_cleanError(error)}');
      }
    } finally {
      if (mounted) {
        setState(() => _openingReportIds.remove(report.reportId));
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _cleanError(Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    return raw.isEmpty ? 'Please try again.' : raw;
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildBody();
    if (!widget.embedded) {
      return Scaffold(
        backgroundColor: AppColors.background(context),
        appBar: AppBar(
          backgroundColor: AppColors.background(context),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: AppColors.textPrimaryColor(context),
            ),
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text(
            'Comment Moderation',
            style: AppTypography.pageHeader.copyWith(
              fontSize: 24,
              color: AppColors.textPrimaryColor(context),
            ),
          ),
        ),
        body: SafeArea(top: false, child: content),
      );
    }
    return content;
  }

  Widget _buildBody() {
    if (_loading && _reports == null) {
      return const _QueueSkeleton();
    }
    if (_error != null && _reports == null) {
      return _QueueError(onRetry: _load);
    }

    final reports = _reports ?? const <_ReportItem>[];
    if (reports.isEmpty) {
      return _QueueEmpty(onRefresh: _refresh);
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      color: AppColors.burntSienna,
      backgroundColor: AppColors.surface(context),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              _QueueHeader(count: reports.length, onRefresh: _refresh),
              const SizedBox(height: 6),
              for (final report in reports)
                _ReportCard(
                  key: ValueKey(report.reportId),
                  report: report,
                  busy: _busyReportIds.contains(report.reportId),
                  opening: _openingReportIds.contains(report.reportId),
                  onOpen: () => _openStory(report),
                  onDismiss: () => _resolve(report, remove: false),
                  onRemove: () => _resolve(report, remove: true),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh() => _load(showLoading: false);
}

// ---------------------------------------------------------------------------
// Header and states
// ---------------------------------------------------------------------------

class _QueueHeader extends StatelessWidget {
  const _QueueHeader({required this.count, required this.onRefresh});

  final int count;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final label = count == 1
        ? '1 report awaits review'
        : '$count reports await review';
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.storyHeading.copyWith(
                    fontSize: 22,
                    color: AppColors.textPrimaryColor(context),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Flagged by readers. Dismiss the report, or remove the '
                  'comment from its story.',
                  style: AppTypography.uiBody.copyWith(
                    fontSize: 13,
                    height: 1.5,
                    color: AppColors.textSecondaryColor(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Refresh queue',
            onPressed: onRefresh,
            icon: Icon(
              Icons.refresh_rounded,
              size: 21,
              color: AppColors.textSecondaryColor(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueEmpty extends StatelessWidget {
  const _QueueEmpty({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.burntSienna,
      backgroundColor: AppColors.surface(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.deepOlive.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.done_all_rounded,
                      size: 30,
                      color: AppColors.deepOlive,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'The queue is clear',
                    textAlign: TextAlign.center,
                    style: AppTypography.storyHeading.copyWith(
                      fontSize: 22,
                      color: AppColors.textPrimaryColor(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No flagged comments need attention right now. New reports '
                    'arrive here in real time as readers submit them.',
                    textAlign: TextAlign.center,
                    style: AppTypography.uiBody.copyWith(
                      fontSize: 13.5,
                      height: 1.55,
                      color: AppColors.textSecondaryColor(context),
                    ),
                  ),
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    onPressed: onRefresh,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.burntSienna,
                      side: BorderSide(
                        color: AppColors.burntSienna.withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Refresh queue'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueError extends StatelessWidget {
  const _QueueError({required this.onRetry});

  final Future<void> Function({bool showLoading}) onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  size: 28,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'The queue did not load',
                textAlign: TextAlign.center,
                style: AppTypography.storyHeading.copyWith(
                  fontSize: 22,
                  color: AppColors.textPrimaryColor(context),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Reports could not be reached. Check the connection, then try '
                'loading the queue again.',
                textAlign: TextAlign.center,
                style: AppTypography.uiBody.copyWith(
                  fontSize: 13.5,
                  height: 1.55,
                  color: AppColors.textSecondaryColor(context),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => onRetry(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.burntSienna,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QueueSkeleton extends StatelessWidget {
  const _QueueSkeleton();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
          children: const [
            _SkeletonBlock(width: 210, height: 24),
            SizedBox(height: 10),
            _SkeletonBlock(width: 320, height: 13),
            SizedBox(height: 26),
            _SkeletonCard(),
            SizedBox(height: 14),
            _SkeletonCard(),
          ],
        ),
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.warmSand.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SkeletonBlock(width: 96, height: 22),
          SizedBox(height: 16),
          _SkeletonBlock(width: double.infinity, height: 14),
          SizedBox(height: 9),
          _SkeletonBlock(width: 260, height: 14),
          SizedBox(height: 20),
          _SkeletonBlock(width: 180, height: 12),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Report card
// ---------------------------------------------------------------------------

class _ReportCard extends StatefulWidget {
  const _ReportCard({
    super.key,
    required this.report,
    required this.busy,
    required this.opening,
    required this.onOpen,
    required this.onDismiss,
    required this.onRemove,
  });

  final _ReportItem report;
  final bool busy;
  final bool opening;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;
  final VoidCallback onRemove;

  @override
  State<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends State<_ReportCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final content = report.commentContent?.trim();
    final hasContent = content != null && content.isNotEmpty;
    final showToggle = hasContent && content.length > 260;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: widget.busy ? null : widget.onOpen,
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: _ReasonTag(reason: report.reason)),
                        const SizedBox(width: 12),
                        Text(
                          _relativeTime(report.createdAt),
                          style: AppTypography.captionMeta.copyWith(
                            fontSize: 11.5,
                            color: AppColors.textTertiaryColor(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 13),
                    if (hasContent)
                      Text(
                        _expanded
                            ? content
                            : (showToggle
                                  ? '${content.substring(0, 250).trimRight()}…'
                                  : content),
                        style: AppTypography.storyBody.copyWith(
                          fontSize: 16.5,
                          height: 1.55,
                          color: AppColors.textPrimaryColor(context),
                        ),
                      )
                    else
                      Text(
                        'This comment is no longer available.',
                        style: AppTypography.uiBody.copyWith(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: AppColors.textTertiaryColor(context),
                        ),
                      ),
                    if (showToggle) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => setState(() => _expanded = !_expanded),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.burntSienna,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 0,
                            vertical: 4,
                          ),
                          minimumSize: const Size(0, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          _expanded ? 'Show less' : 'Read full comment',
                          style: AppTypography.uiBodyMedium.copyWith(
                            fontSize: 13,
                            color: AppColors.burntSienna,
                          ),
                        ),
                      ),
                    ],
                    if (report.hasDetails) ...[
                      const SizedBox(height: 12),
                      Text(
                        "Reporter's note",
                        style: AppTypography.captionMeta.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                          color: AppColors.textTertiaryColor(context),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        report.details!.trim(),
                        style: AppTypography.uiBody.copyWith(
                          fontSize: 13,
                          height: 1.5,
                          color: AppColors.textSecondaryColor(context),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    _ReportMeta(report: report),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1, color: AppColors.hairline),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      TextButton.icon(
                        onPressed: widget.busy || widget.opening
                            ? null
                            : widget.onOpen,
                        icon: widget.opening
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.open_in_new, size: 16),
                        label: const Text('View in story'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.burntSienna,
                          disabledForegroundColor: AppColors.burntSienna
                              .withValues(alpha: 0.45),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                      ),
                      if (report.commentStatus == 'hidden') ...[
                        const _StatusTag(),
                        const SizedBox(width: 2),
                      ],
                      TextButton(
                        onPressed: widget.busy ? null : widget.onDismiss,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textSecondaryColor(
                            context,
                          ),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: const Text('Dismiss report'),
                      ),
                      FilledButton(
                        onPressed: widget.busy ? null : widget.onRemove,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.error.withValues(
                            alpha: 0.10,
                          ),
                          foregroundColor: AppColors.error,
                          disabledBackgroundColor: AppColors.error.withValues(
                            alpha: 0.06,
                          ),
                          disabledForegroundColor: AppColors.error.withValues(
                            alpha: 0.45,
                          ),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                        ),
                        child: widget.busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.error,
                                ),
                              )
                            : const Text('Remove comment'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportMeta extends StatelessWidget {
  const _ReportMeta({required this.report});

  final _ReportItem report;

  @override
  Widget build(BuildContext context) {
    final storyLabel = report.storyTitle?.trim();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.warmSand.withValues(alpha: 0.7),
            shape: BoxShape.circle,
          ),
          child: Text(
            _initials(report.authorName),
            style: AppTypography.uiBodyMedium.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.espresso,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            report.authorName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.captionMeta.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondaryColor(context),
            ),
          ),
        ),
        if (storyLabel != null && storyLabel.isNotEmpty) ...[
          Text(
            '  on  ',
            style: AppTypography.captionMeta.copyWith(
              fontSize: 12.5,
              color: AppColors.textTertiaryColor(context),
            ),
          ),
          Flexible(
            child: Text(
              storyLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.pullQuote.copyWith(
                fontSize: 13,
                height: 1.3,
                color: AppColors.textSecondaryColor(context),
              ),
            ),
          ),
        ] else ...[
          Text(
            '  on an unavailable story',
            style: AppTypography.captionMeta.copyWith(
              fontSize: 12.5,
              color: AppColors.textTertiaryColor(context),
            ),
          ),
        ],
      ],
    );
  }
}

class _ReasonTag extends StatelessWidget {
  const _ReasonTag({required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.burntSienna.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        _humanizeReason(reason),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.uiBodyMedium.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AppColors.burntSienna,
        ),
      ),
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.deepOlive.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'Hidden',
        style: AppTypography.uiBodyMedium.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.deepOlive,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Data and helpers
// ---------------------------------------------------------------------------

class _ReportItem {
  const _ReportItem({
    required this.reportId,
    required this.commentId,
    required this.reason,
    required this.details,
    required this.createdAt,
    required this.commentContent,
    required this.commentStatus,
    required this.storyId,
    required this.storyTitle,
    required this.authorName,
  });

  final String reportId;
  final String commentId;
  final String reason;
  final String? details;
  final DateTime createdAt;
  final String? commentContent;
  final String? commentStatus;
  final String? storyId;
  final String? storyTitle;
  final String authorName;

  bool get hasDetails => details != null && details!.trim().isNotEmpty;
}

DateTime _parseDate(Object? value) {
  if (value is String) {
    return DateTime.tryParse(value)?.toLocal() ?? DateTime.now();
  }
  return DateTime.now();
}

String _humanizeReason(String reason) {
  final normalized = reason.replaceAll('_', ' ').trim();
  if (normalized.isEmpty) return 'Reported';
  return normalized
      .split(RegExp(r'\s+'))
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  if (parts.length == 1) {
    return parts.first.substring(0, 1).toUpperCase();
  }
  return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
}

String _relativeTime(DateTime value) {
  final difference = DateTime.now().difference(value);
  if (difference.isNegative || difference.inMinutes < 1) return 'Just now';
  if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
  if (difference.inHours < 24) return '${difference.inHours}h ago';
  if (difference.inDays < 7) return '${difference.inDays}d ago';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${value.day} ${months[value.month - 1]} ${value.year}';
}
