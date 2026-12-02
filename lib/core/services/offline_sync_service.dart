import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'connectivity_service.dart';

/// Represents a queued offline mutation to be synchronized to Supabase when connectivity restores.
class OfflineSyncAction {
  final String id;
  final String type; // 'like', 'bookmark', 'follow'
  final String targetId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  const OfflineSyncAction({
    required this.id,
    required this.type,
    required this.targetId,
    required this.payload,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type,
        'target_id': targetId,
        'payload': payload,
        'created_at': createdAt.toIso8601String(),
      };

  factory OfflineSyncAction.fromMap(Map<String, dynamic> map) {
    return OfflineSyncAction(
      id: map['id'] as String,
      type: map['type'] as String,
      targetId: map['target_id'] as String,
      payload: Map<String, dynamic>.from(map['payload'] as Map? ?? {}),
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

/// Service managing offline actions (Instagram-grade optimistic queue).
/// Safely stores offline interactions in persistent disk storage and
/// automatically flushes them against Supabase in background when internet reconnects.
class OfflineSyncService {
  OfflineSyncService._internal() {
    _init();
  }

  static final OfflineSyncService instance = OfflineSyncService._internal();

  static const String _queueKey = 'writtle_offline_sync_queue';
  final List<OfflineSyncAction> _queue = [];
  bool _isFlushing = false;
  bool _initialized = false;
  StreamSubscription<bool>? _connectivitySub;

  List<OfflineSyncAction> get pendingActions => List.unmodifiable(_queue);
  int get pendingCount => _queue.length;

  static bool get _hasBinding {
    try {
      // Accessing `instance` throws when the binding has not been initialized.
      WidgetsBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _init() async {
    if (_initialized) return;
    if (!_hasBinding) {
      _initialized = true;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_queueKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final list = jsonDecode(jsonStr) as List<dynamic>;
        _queue.clear();
        for (final item in list) {
          try {
            _queue.add(OfflineSyncAction.fromMap(item as Map<String, dynamic>));
          } catch (_) {}
        }
      }
      _initialized = true;
    } catch (e) {
      debugPrint('[OfflineSyncService] Init storage notice: $e');
    }

    // Auto-listen to connectivity reconnection
    _connectivitySub?.cancel();
    _connectivitySub = WrittleConnectivityService.instance.onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        flushQueue();
      }
    });
  }

  Future<void> _saveQueue() async {
    if (!_hasBinding) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _queue.map((a) => a.toMap()).toList();
      await prefs.setString(_queueKey, jsonEncode(list));
    } catch (e) {
      debugPrint('[OfflineSyncService] Save queue notice: $e');
    }
  }

  /// Enqueue an optimistic Like toggle.
  Future<void> enqueueLike({
    required String storyId,
    required bool desiredLiked,
  }) async {
    await _init();
    // Collapse redundant operations for same story
    _queue.removeWhere((a) => a.type == 'like' && a.targetId == storyId);
    _queue.add(OfflineSyncAction(
      id: 'like_${storyId}_${DateTime.now().millisecondsSinceEpoch}',
      type: 'like',
      targetId: storyId,
      payload: {'desiredLiked': desiredLiked},
      createdAt: DateTime.now(),
    ));
    await _saveQueue();
  }

  /// Enqueue an optimistic Bookmark toggle.
  Future<void> enqueueBookmark({
    required String storyId,
    required bool desiredBookmarked,
  }) async {
    await _init();
    _queue.removeWhere((a) => a.type == 'bookmark' && a.targetId == storyId);
    _queue.add(OfflineSyncAction(
      id: 'bookmark_${storyId}_${DateTime.now().millisecondsSinceEpoch}',
      type: 'bookmark',
      targetId: storyId,
      payload: {'desiredBookmarked': desiredBookmarked},
      createdAt: DateTime.now(),
    ));
    await _saveQueue();
  }

  /// Enqueue an optimistic Follow / Unfollow connection.
  Future<void> enqueueFollow({
    required String followerId,
    required String followingId,
    required bool isFollowing,
  }) async {
    await _init();
    _queue.removeWhere((a) =>
        a.type == 'follow' &&
        a.payload['followerId'] == followerId &&
        a.payload['followingId'] == followingId);
    _queue.add(OfflineSyncAction(
      id: 'follow_${followerId}_${followingId}_${DateTime.now().millisecondsSinceEpoch}',
      type: 'follow',
      targetId: followingId,
      payload: {
        'followerId': followerId,
        'followingId': followingId,
        'isFollowing': isFollowing,
      },
      createdAt: DateTime.now(),
    ));
    await _saveQueue();
  }

  /// Flushes pending offline actions against remote Supabase database.
  /// Handles silent reconciliation for deleted content and retries on timeouts.
  Future<void> flushQueue({SupabaseClient? client}) async {
    if (_isFlushing) return;
    await _init();
    if (_queue.isEmpty) return;

    if (!WrittleConnectivityService.instance.isOnline) return;

    _isFlushing = true;
    final targetClient = client ?? (() {
      try {
        return Supabase.instance.client;
      } catch (_) {
        return null;
      }
    })();

    if (targetClient == null) {
      _isFlushing = false;
      return;
    }

    final user = targetClient.auth.currentUser;
    final List<OfflineSyncAction> remaining = [];

    for (final action in List<OfflineSyncAction>.from(_queue)) {
      try {
        if (action.type == 'like') {
          if (user != null) {
            final storyId = action.targetId;
            final desiredLiked = action.payload['desiredLiked'] as bool? ?? true;
            if (desiredLiked) {
              await targetClient.from('likes').upsert({
                'story_id': storyId,
                'user_id': user.id,
              }, onConflict: 'story_id,user_id').timeout(const Duration(seconds: 6));
            } else {
              await targetClient
                  .from('likes')
                  .delete()
                  .eq('story_id', storyId)
                  .eq('user_id', user.id)
                  .timeout(const Duration(seconds: 6));
            }
          }
        } else if (action.type == 'bookmark') {
          if (user != null) {
            final storyId = action.targetId;
            final desiredBookmarked = action.payload['desiredBookmarked'] as bool? ?? true;
            if (desiredBookmarked) {
              await targetClient.from('bookmarks').upsert({
                'story_id': storyId,
                'user_id': user.id,
              }, onConflict: 'story_id,user_id').timeout(const Duration(seconds: 6));
            } else {
              await targetClient
                  .from('bookmarks')
                  .delete()
                  .eq('story_id', storyId)
                  .eq('user_id', user.id)
                  .timeout(const Duration(seconds: 6));
            }
          }
        } else if (action.type == 'follow') {
          final followerId = action.payload['followerId'] as String?;
          final followingId = action.payload['followingId'] as String?;
          final isFollowing = action.payload['isFollowing'] as bool? ?? true;
          if (followerId != null && followingId != null) {
            if (isFollowing) {
              await targetClient.from('follows').upsert({
                'follower_id': followerId,
                'following_id': followingId,
              }, onConflict: 'follower_id,following_id').timeout(const Duration(seconds: 6));
            } else {
              await targetClient
                  .from('follows')
                  .delete()
                  .eq('follower_id', followerId)
                  .eq('following_id', followingId)
                  .timeout(const Duration(seconds: 6));
            }
          }
        }
      } catch (e) {
        final errStr = e.toString().toLowerCase();
        // If content was permanently removed or violates constraint, discard quietly (silent reconciliation)
        if (errStr.contains('foreign key') ||
            errStr.contains('violates foreign key') ||
            errStr.contains('23503')) {
          debugPrint('[OfflineSyncService] Content no longer exists, discarding action: ${action.id}');
        } else if (errStr.contains('socketexception') ||
            errStr.contains('timeout') ||
            errStr.contains('host lookup')) {
          // Network interruption: keep action to retry later
          remaining.add(action);
          break; // Stop flushing this round
        } else {
          // Other unexpected errors: discard to avoid infinite loop
          debugPrint('[OfflineSyncService] Action failed ($errStr), discarding: ${action.id}');
        }
      }
    }

    _queue.clear();
    _queue.addAll(remaining);
    await _saveQueue();
    _isFlushing = false;
  }

  /// Clears queue (for test cleanup).
  @visibleForTesting
  Future<void> clear() async {
    _queue.clear();
    await _saveQueue();
  }

  /// Cancels background subscriptions (for test cleanup).
  @visibleForTesting
  void dispose() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }
}
