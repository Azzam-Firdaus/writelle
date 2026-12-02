import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../models/story_model.dart';
import '../reader/story_reader_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Future<List<Map<String, dynamic>>>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = Supabase.instance.client
        .from('user_notifications')
        .select('id, story_id, message, created_at, read_at')
        .order('created_at', ascending: false)
        .limit(100)
        .then((rows) => rows.cast<Map<String, dynamic>>());
  }

  Future<void> _openNotification(Map<String, dynamic> item) async {
    final client = Supabase.instance.client;
    if (item['read_at'] == null) {
      await client.from('user_notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', item['id']);
    }
    final storyId = item['story_id'] as String?;
    if (storyId != null && mounted) {
      try {
        final row = await client.from('public_stories_view').select().eq('id', storyId).maybeSingle();
        if (row != null && mounted) {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoryReaderScreen(story: StoryModel.fromMap(row))));
        }
      } catch (_) {}
    }
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Center(child: Text('Notifications could not be loaded.'));
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final items = snapshot.data!;
            if (items.isEmpty) return const Center(child: Text('You are all caught up.'));
            return ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = items[index];
                final unread = item['read_at'] == null;
                return ListTile(
                  leading: Icon(Icons.chat_bubble_outline, color: unread ? AppColors.burntSienna : AppColors.mutedCocoa),
                  title: Text(item['message'] as String, style: TextStyle(fontWeight: unread ? FontWeight.w600 : FontWeight.normal)),
                  subtitle: Text((item['created_at'] as String).substring(0, 10)),
                  onTap: () => _openNotification(item),
                );
              },
            );
          },
        ),
      );
}
