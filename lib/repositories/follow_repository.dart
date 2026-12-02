import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/services/connectivity_service.dart';
import '../core/services/offline_sync_service.dart';
import '../models/user_profile_model.dart';
import '../providers/auth_provider.dart';

/// In-memory, SharedPreferences-cached, and Supabase-synced repository for managing follows.
/// Supports resilient offline caching that survives app restarts with graceful remote Supabase persistence.
class FollowRepository {
  final SupabaseClient? _supabase;

  static const String _prefFollowingPrefix = 'writtle_following_';
  static const String _prefFollowersPrefix = 'writtle_followers_';

  // In-memory cache for fast, reactive, offline-friendly follow relationships
  // Key: followerId -> Set of followingIds
  static final Map<String, Set<String>> _followingMap = {};
  // Key: followingId -> Set of followerIds
  static final Map<String, Set<String>> _followersMap = {};

  FollowRepository({SupabaseClient? supabase})
      : _supabase = supabase ??
            (() {
              try {
                return Supabase.instance.client;
              } catch (_) {
                return null;
              }
            })();

  /// Checks if a user is following another user
  Future<bool> isFollowing({
    required String followerId,
    required String followingId,
  }) async {
    // 1. Try Supabase query first for accurate status
    if (_supabase != null) {
      try {
        final res = await _supabase
            .from('follows')
            .select('id')
            .eq('follower_id', followerId)
            .eq('following_id', followingId)
            .maybeSingle()
            .timeout(const Duration(seconds: 8));

        final isF = res != null;
        _updateLocalCache(followerId, followingId, isF);
        return isF;
      } catch (e) {
        debugPrint('[FollowRepository] Supabase isFollowing notice: $e');
      }
    }

    // 2. Fallback to memory cache
    final cached = _followingMap[followerId]?.contains(followingId);
    if (cached != null) return cached;

    // 3. Fallback to persistent SharedPreferences
    final persisted = await _loadFollowingFromPrefs(followerId);
    return persisted.contains(followingId);
  }

  /// Follow a user
  Future<void> follow({
    required String followerId,
    required String followingId,
  }) async {
    if (followerId == followingId) return;

    // 1. Update local cache and persistent SharedPreferences immediately
    _updateLocalCache(followerId, followingId, true);

    // 2. Try remote persistence if online
    bool remoteSuccess = false;
    if (_supabase != null && WrittleConnectivityService.instance.isOnline) {
      try {
        await _supabase.from('follows').upsert({
          'follower_id': followerId,
          'following_id': followingId,
        }, onConflict: 'follower_id,following_id').timeout(const Duration(seconds: 8));
        remoteSuccess = true;
      } catch (e) {
        debugPrint('[FollowRepository] Remote follow upsert fallback: $e');
        try {
          await _supabase.from('follows').insert({
            'follower_id': followerId,
            'following_id': followingId,
          }).timeout(const Duration(seconds: 8));
          remoteSuccess = true;
        } catch (e2) {
          debugPrint('[FollowRepository] Remote follow insert fallback: $e2');
        }
      }
    }

    // 3. If offline or remote failed, enqueue for background sync
    if (!remoteSuccess) {
      OfflineSyncService.instance.enqueueFollow(
        followerId: followerId,
        followingId: followingId,
        isFollowing: true,
      );
    }
  }

  /// Unfollow a user
  Future<void> unfollow({
    required String followerId,
    required String followingId,
  }) async {
    // 1. Update local cache and persistent SharedPreferences immediately
    _updateLocalCache(followerId, followingId, false);

    // 2. Try remote persistence if online
    bool remoteSuccess = false;
    if (_supabase != null && WrittleConnectivityService.instance.isOnline) {
      try {
        await _supabase
            .from('follows')
            .delete()
            .eq('follower_id', followerId)
            .eq('following_id', followingId)
            .timeout(const Duration(seconds: 8));
        remoteSuccess = true;
      } catch (e) {
        debugPrint('[FollowRepository] Remote follow delete fallback: $e');
      }
    }

    // 3. If offline or remote failed, enqueue for background sync
    if (!remoteSuccess) {
      OfflineSyncService.instance.enqueueFollow(
        followerId: followerId,
        followingId: followingId,
        isFollowing: false,
      );
    }
  }

  /// Gets total followers count for a user (Readers)
  Future<int> getFollowersCount(String userId) async {
    if (_supabase != null) {
      try {
        final res = await _supabase
            .from('follows')
            .select('follower_id')
            .eq('following_id', userId)
            .timeout(const Duration(seconds: 8));
        final ids = (res as List)
            .map((e) => e['follower_id']?.toString())
            .whereType<String>()
            .toSet();
        _followersMap[userId] = ids;
        _saveFollowersToPrefs(userId, ids);
        return ids.length;
      } catch (e) {
        debugPrint('[FollowRepository.getFollowersCount] notice: $e');
      }
    }
    final local = await _loadFollowersFromPrefs(userId);
    return local.length;
  }

  /// Gets total following count for a user (Following)
  Future<int> getFollowingCount(String userId) async {
    if (_supabase != null) {
      try {
        final res = await _supabase
            .from('follows')
            .select('following_id')
            .eq('follower_id', userId)
            .timeout(const Duration(seconds: 8));
        final ids = (res as List)
            .map((e) => e['following_id']?.toString())
            .whereType<String>()
            .toSet();
        _followingMap[userId] = ids;
        _saveFollowingToPrefs(userId, ids);
        return ids.length;
      } catch (e) {
        debugPrint('[FollowRepository.getFollowingCount] notice: $e');
      }
    }
    final local = await _loadFollowingFromPrefs(userId);
    return local.length;
  }

  /// Gets list of user profiles who are following [userId] (Readers)
  Future<List<UserProfileModel>> getFollowers(String userId) async {
    final List<String> followerIds = [];

    // Query remote Supabase database if available
    if (_supabase != null) {
      try {
        final res = await _supabase
            .from('follows')
            .select('follower_id')
            .eq('following_id', userId)
            .timeout(const Duration(seconds: 8));
        final remoteIds = <String>{};
        for (final row in (res as List)) {
          final id = row['follower_id']?.toString();
          if (id != null && id.isNotEmpty) {
            remoteIds.add(id);
          }
        }
        _followersMap[userId] = remoteIds;
        _saveFollowersToPrefs(userId, remoteIds);
        followerIds.addAll(remoteIds);
      } catch (e) {
        debugPrint('[FollowRepository] Supabase getFollowers query notice: $e');
      }
    }

    if (followerIds.isEmpty) {
      final persisted = await _loadFollowersFromPrefs(userId);
      followerIds.addAll(persisted);
    }

    if (followerIds.isEmpty) return [];

    return await _fetchProfilesByIds(followerIds);
  }

  /// Gets list of user profiles whom [userId] is following (Following)
  Future<List<UserProfileModel>> getFollowing(String userId) async {
    final List<String> followingIds = [];

    // Query remote Supabase database if available
    if (_supabase != null) {
      try {
        final res = await _supabase
            .from('follows')
            .select('following_id')
            .eq('follower_id', userId)
            .timeout(const Duration(seconds: 8));
        final remoteIds = <String>{};
        for (final row in (res as List)) {
          final id = row['following_id']?.toString();
          if (id != null && id.isNotEmpty) {
            remoteIds.add(id);
          }
        }
        _followingMap[userId] = remoteIds;
        _saveFollowingToPrefs(userId, remoteIds);
        followingIds.addAll(remoteIds);
      } catch (e) {
        debugPrint('[FollowRepository] Supabase getFollowing query notice: $e');
      }
    }

    if (followingIds.isEmpty) {
      final persisted = await _loadFollowingFromPrefs(userId);
      followingIds.addAll(persisted);
    }

    if (followingIds.isEmpty) return [];

    return await _fetchProfilesByIds(followingIds);
  }

  Future<List<UserProfileModel>> _fetchProfilesByIds(List<String> ids) async {
    if (ids.isEmpty) return [];

    final client = _supabase;
    return FollowRepository.fetchProfilesByIdsWithBatches(
      ids: ids,
      fetchBatch: client == null
          ? null
          : (batchIds) async {
              final res = await client
                  .from('profiles')
                  .select()
                  .inFilter('id', batchIds);
              return res as List;
            },
    );
  }

  /// Resolves profiles for [ids] with at most two batch queries: one for every
  /// requested id, then a single retry for the ids the first batch missed.
  ///
  /// Results are returned in the exact order of [ids]. Any id still unresolved
  /// after the retry keeps the original placeholder profile so the caller shape
  /// and UI stay stable. When [fetchBatch] is null (no Supabase client) no query
  /// runs and every id falls back to a placeholder.
  @visibleForTesting
  static Future<List<UserProfileModel>> fetchProfilesByIdsWithBatches({
    required List<String> ids,
    required Future<List<dynamic>> Function(List<String> batchIds)? fetchBatch,
  }) async {
    final foundProfiles = <String, UserProfileModel>{};

    Future<void> collect(List<String> batchIds) async {
      if (fetchBatch == null || batchIds.isEmpty) return;
      try {
        final rows = await fetchBatch(batchIds);
        for (final row in rows) {
          try {
            final model = UserProfileModel.fromMap(
              Map<String, dynamic>.from(row as Map),
            );
            foundProfiles[model.id] = model;
          } catch (e) {
            debugPrint('[FollowRepository] Profile parse error: $e');
          }
        }
      } catch (e) {
        debugPrint('[FollowRepository] Fetch profiles batch notice: $e');
      }
    }

    await collect(ids);
    final missingIds = ids
        .where((id) => !foundProfiles.containsKey(id))
        .toList(growable: false);
    await collect(missingIds);

    // Preserve the original ordering of incoming IDs with graceful fallback
    final List<UserProfileModel> result = [];
    var placeholderCount = 0;
    for (final id in ids) {
      final profile = foundProfiles[id];
      if (profile != null) {
        result.add(profile);
      } else {
        placeholderCount++;
        result.add(UserProfileModel(
          id: id,
          penName: 'Author_${id.length > 6 ? id.substring(0, 6) : id}',
          bio: 'A fellow writer wandering the sanctuary.',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ));
      }
    }

    if (placeholderCount > 0) {
      debugPrint(
        '[FollowRepository] Placeholder profiles used for unresolved members: '
        '$placeholderCount of ${ids.length}',
      );
    }

    return result;
  }

  void _updateLocalCache(String followerId, String followingId, bool isFollowing) {
    _followingMap.putIfAbsent(followerId, () => <String>{});
    _followersMap.putIfAbsent(followingId, () => <String>{});

    if (isFollowing) {
      _followingMap[followerId]!.add(followingId);
      _followersMap[followingId]!.add(followerId);
    } else {
      _followingMap[followerId]!.remove(followingId);
      _followersMap[followingId]!.remove(followerId);
    }

    _persistFollowChange(followerId, followingId, isFollowing);
  }

  static Future<SharedPreferences?> _getPrefs() async {
    try {
      return await SharedPreferences.getInstance().timeout(const Duration(milliseconds: 300));
    } catch (_) {
      return null;
    }
  }

  static Future<void> _persistFollowChange(String followerId, String followingId, bool isFollowing) async {
    try {
      final prefs = await _getPrefs();
      if (prefs == null) return;
      final followingKey = '$_prefFollowingPrefix$followerId';
      final followersKey = '$_prefFollowersPrefix$followingId';

      final currentFollowing = (prefs.getStringList(followingKey) ?? []).toSet();
      final currentFollowers = (prefs.getStringList(followersKey) ?? []).toSet();

      if (isFollowing) {
        currentFollowing.add(followingId);
        currentFollowers.add(followerId);
      } else {
        currentFollowing.remove(followingId);
        currentFollowers.remove(followerId);
      }

      await Future.wait([
        prefs.setStringList(followingKey, currentFollowing.toList()),
        prefs.setStringList(followersKey, currentFollowers.toList()),
      ]);
    } catch (_) {}
  }

  static Future<void> _saveFollowingToPrefs(String userId, Set<String> ids) async {
    try {
      final prefs = await _getPrefs();
      if (prefs == null) return;
      await prefs.setStringList('$_prefFollowingPrefix$userId', ids.toList());
    } catch (_) {}
  }

  static Future<void> _saveFollowersToPrefs(String userId, Set<String> ids) async {
    try {
      final prefs = await _getPrefs();
      if (prefs == null) return;
      await prefs.setStringList('$_prefFollowersPrefix$userId', ids.toList());
    } catch (_) {}
  }

  static Future<Set<String>> _loadFollowingFromPrefs(String userId) async {
    try {
      final prefs = await _getPrefs();
      if (prefs == null) return _followingMap[userId] ?? {};
      final list = prefs.getStringList('$_prefFollowingPrefix$userId');
      if (list != null) {
        _followingMap[userId] = list.toSet();
        return _followingMap[userId]!;
      }
    } catch (_) {}
    return _followingMap[userId] ?? {};
  }

  static Future<Set<String>> _loadFollowersFromPrefs(String userId) async {
    try {
      final prefs = await _getPrefs();
      if (prefs == null) return _followersMap[userId] ?? {};
      final list = prefs.getStringList('$_prefFollowersPrefix$userId');
      if (list != null) {
        _followersMap[userId] = list.toSet();
        return _followersMap[userId]!;
      }
    } catch (_) {}
    return _followersMap[userId] ?? {};
  }
}

final followRepositoryProvider = Provider<FollowRepository>((ref) {
  return FollowRepository();
});

class FollowStats {
  final int followers;
  final int following;

  const FollowStats({required this.followers, required this.following});
}

/// Provider for user's followers and following counts
final userFollowStatsProvider =
    FutureProvider.family<FollowStats, String>((ref, userId) async {
  final repo = ref.watch(followRepositoryProvider);
  final followers = await repo.getFollowersCount(userId);
  final following = await repo.getFollowingCount(userId);
  return FollowStats(followers: followers, following: following);
});

/// Provider to check if current user follows target author
final isFollowingTargetProvider =
    FutureProvider.family<bool, String>((ref, targetUserId) async {
  final authRepo = ref.watch(authRepositoryProvider);
  final currentUserId = authRepo.currentUser?.id;
  if (currentUserId == null) return false;

  final repo = ref.watch(followRepositoryProvider);
  return await repo.isFollowing(
    followerId: currentUserId,
    followingId: targetUserId,
  );
});

/// Provider for list of user's readers / followers
final userFollowersProvider =
    FutureProvider.family<List<UserProfileModel>, String>((ref, userId) async {
  final repo = ref.watch(followRepositoryProvider);
  return await repo.getFollowers(userId);
});

/// Provider for list of accounts user is following
final userFollowingProvider =
    FutureProvider.family<List<UserProfileModel>, String>((ref, userId) async {
  final repo = ref.watch(followRepositoryProvider);
  return await repo.getFollowing(userId);
});
