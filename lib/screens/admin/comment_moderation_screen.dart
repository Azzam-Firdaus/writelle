import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';

class CommentModerationScreen extends StatefulWidget {
  final bool embedded;

  const CommentModerationScreen({super.key, this.embedded = false});

  @override
  State<CommentModerationScreen> createState() =>
      _CommentModerationScreenState();
}

class _CommentModerationScreenState extends State<CommentModerationScreen> {
  Future<List<Map<String, dynamic>>>? _future;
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
            if (mounted) setState(_load);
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

  void _load() {
    _future = Supabase.instance.client
        .from('story_comment_reports')
        .select(
          'id, comment_id, reason, details, status, created_at, story_comments:story_comments!story_comment_reports_comment_id_fkey(content, status, story_id)',
        )
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .then((rows) => rows.cast<Map<String, dynamic>>());
  }

  Future<void> _refresh() async {
    setState(_load);
    await _future;
  }

  Future<void> _resolve(
    Map<String, dynamic> report, {
    required bool remove,
  }) async {
    if (remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete comment?'),
          content: const Text(
            'This permanently removes the comment and all of its replies. '
            'This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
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
    }

    final client = Supabase.instance.client;
    try {
      if (remove) {
        final deleted = await client
            .from('story_comments')
            .delete()
            .eq('id', report['comment_id'])
            .select('id');
        if ((deleted as List).isEmpty) {
          throw Exception(
            'The comment could not be deleted. Run the story comment admin '
            'delete policy migration, then try again.',
          );
        }
      } else {
        await client
            .from('story_comment_reports')
            .update({'status': 'dismissed'})
            .eq('id', report['id']);
      }
      if (mounted) setState(_load);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update report: ${error.toString()}'),
          ),
        );
      }
    }
  }

  Widget _buildReports() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Comment reports could not be loaded.'),
              TextButton(
                onPressed: () => setState(_load),
                child: const Text('Try again'),
              ),
            ],
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final reports = snapshot.data!;
      if (reports.isEmpty) {
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              SizedBox(height: 180),
              Center(child: Text('No pending comment reports.')),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: reports.length,
          itemBuilder: (context, index) {
            final report = reports[index];
            final comment = report['story_comments'] as Map<String, dynamic>?;
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comment?['content'] as String? ?? 'Comment unavailable',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Reason: ${report['reason']}',
                      style: const TextStyle(color: AppColors.mutedCocoa),
                    ),
                    if ((report['details'] as String?)?.trim().isNotEmpty ??
                        false)
                      Text(
                        'Details: ${report['details']}',
                        style: const TextStyle(color: AppColors.mutedCocoa),
                      ),
                    Text(
                      'Story ID: ${comment?['story_id'] ?? 'Unknown'}',
                      style: const TextStyle(
                        color: AppColors.mutedCocoa,
                        fontSize: 12,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => _resolve(report, remove: false),
                          child: const Text('Dismiss'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _resolve(report, remove: true),
                          child: const Text('Delete comment'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final content = _buildReports();
    if (!widget.embedded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Comment Moderation')),
        body: content,
      );
    }
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: const Text(
            'Pending comment reports',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(child: content),
      ],
    );
  }
}
