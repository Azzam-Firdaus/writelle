import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/cache/story_offline_cache.dart';
import '../core/services/connectivity_service.dart';
import '../core/services/offline_sync_service.dart';
import '../models/category_model.dart';
import '../models/story_model.dart';
import '../repositories/block_repository.dart';
import '../repositories/follow_repository.dart';
import '../repositories/story_repository.dart';
import 'auth_provider.dart';

final storyRepositoryProvider = Provider<StoryRepository>((ref) {
  return StoryRepository();
});

/// Fetches list of categories with persistent memory.
final categoriesProvider = FutureProvider<List<CategoryModel>>((ref) async {
  final repo = ref.watch(storyRepositoryProvider);
  return await repo.getCategories();
});

/// Category filter state notifier.
class SelectedCategoryNotifier extends Notifier<String> {
  @override
  String build() => 'all';

  void setCategory(String slug) {
    state = slug;
  }
}

/// Currently selected category filter slug ('all' means no filter).
final selectedCategoryProvider =
    NotifierProvider<SelectedCategoryNotifier, String>(SelectedCategoryNotifier.new);

/// Notifier tracking offline status for calm ambient operation.
/// Listens to real-time connectivity changes and automatically triggers data sync
/// across all sanctuary tabs when internet access is restored.
class OfflineModeNotifier extends Notifier<bool> {
  StreamSubscription<bool>? _connectivitySub;

  @override
  bool build() {
    final connectivityService = ref.watch(connectivityServiceProvider);

    _connectivitySub?.cancel();
    _connectivitySub =
        connectivityService.onConnectivityChanged.listen((isOnline) {
      if (!isOnline) {
        setOffline(true);
      } else {
        if (state == true) {
          // Transitioned from offline to online: trigger auto-sync!
          setOffline(false);
          // 1. Flush queued offline mutations against Supabase
          OfflineSyncService.instance.flushQueue();

          // 2. Refresh all active data providers
          ref.invalidate(feedStoriesProvider);
          ref.invalidate(exploreStoriesProvider);
          ref.invalidate(bookmarkedStoriesProvider);
          ref.invalidate(categoriesProvider);
          ref.invalidate(currentUserProfileProvider);
          ref.invalidate(myPublishedStoriesProvider);
          ref.invalidate(myDraftStoriesProvider);
          ref.invalidate(myTrashStoriesProvider);
          ref.invalidate(searchAuthorsProvider);

          final currentUserId = ref.read(currentUserIdProvider);
          if (currentUserId != null) {
            ref.invalidate(userFollowStatsProvider(currentUserId));
            ref.invalidate(userFollowersProvider(currentUserId));
            ref.invalidate(userFollowingProvider(currentUserId));
          }
        } else {
          setOffline(false);
        }
      }
    });

    ref.onDispose(() {
      _connectivitySub?.cancel();
    });

    return !connectivityService.isOnline;
  }

  void setOffline(bool isOffline) {
    if (state != isOffline) {
      state = isOffline;
    }
  }
}

/// Tracks whether app is operating in offline mode.
final isOfflineModeProvider =
    NotifierProvider<OfflineModeNotifier, bool>(OfflineModeNotifier.new);

/// State notifier managing home feed stories with Stale-While-Revalidate diffing and real-time synchronization.
class FeedStoriesNotifier extends AsyncNotifier<List<StoryModel>> {
  @override
  Future<List<StoryModel>> build() async {
    ref.watch(currentUserIdProvider);
    final repo = ref.watch(storyRepositoryProvider);
    final categorySlug = ref.watch(selectedCategoryProvider);
    final blockedAuthorsAsync = ref.watch(blockedAuthorsProvider);
    final blockedAuthorIds = blockedAuthorsAsync.value ?? <String>{};

    // 1. Instant offline / cold-start cache resolution (0ms delay)
    final cached = StoryOfflineCache.getCachedStories(categorySlug: categorySlug);
    if (cached.isNotEmpty) {
      final filteredCached = blockedAuthorIds.isEmpty
          ? cached
          : cached.where((story) => !blockedAuthorIds.contains(story.userId)).toList();
      state = AsyncData(filteredCached);
    }

    // 2. Fetch remote stories in background
    try {
      final remote = await repo.getPublicStories(categorySlug: categorySlug);
      final filteredRemote = blockedAuthorIds.isEmpty
          ? remote
          : remote.where((story) => !blockedAuthorIds.contains(story.userId)).toList();

      StoryOfflineCache.reconcileStoriesForCategory(categorySlug, filteredRemote);

      // Smart Diffing: update state whenever remote results differ (including empty lists)
      if (!_areStoryListsEqual(state.value, filteredRemote)) {
        state = AsyncData(filteredRemote);
      }
      ref.read(isOfflineModeProvider.notifier).setOffline(false);
    } catch (e) {
      debugPrint('[FeedStoriesNotifier.build] Remote fetch notice: $e');
      ref.read(isOfflineModeProvider.notifier).setOffline(true);
      if (!state.hasValue) {
        state = AsyncData(cached);
      }
    }

    return state.value ?? [];
  }

  /// Structural diff to prevent redundant UI rebuilds when content is unchanged.
  static bool _areStoryListsEqual(List<StoryModel>? a, List<StoryModel>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].likesCount != b[i].likesCount ||
          a[i].viewsCount != b[i].viewsCount ||
          a[i].isLiked != b[i].isLiked ||
          a[i].isBookmarked != b[i].isBookmarked ||
          a[i].authorIsAdmin != b[i].authorIsAdmin ||
          a[i].title != b[i].title ||
          a[i].publishedAt != b[i].publishedAt) {
        return false;
      }
    }
    return true;
  }

  /// Real-time: smoothly prepends a newly published story to the top of the feed.
  void handleRealtimeStoryInsert(StoryModel story) {
    final current = state.value;
    if (current == null) return;
    if (current.any((s) => s.id == story.id)) return;

    final categorySlug = ref.read(selectedCategoryProvider);
    if (categorySlug != 'all' && story.categorySlug.toLowerCase() != categorySlug.toLowerCase()) {
      return;
    }

    final blocked = ref.read(blockedAuthorsProvider).value ?? <String>{};
    if (story.userId != null && blocked.contains(story.userId)) return;

    final updated = [story, ...current];
    state = AsyncData(updated);
    StoryOfflineCache.saveStories([story]);
  }

  /// Real-time: updates a story in-place or removes it if deleted/un-published.
  void handleRealtimeStoryUpdate(StoryModel story) {
    final current = state.value;
    if (current == null) return;
    final index = current.indexWhere((s) => s.id == story.id);
    if (index == -1) return;

    if (story.isDeleted || story.status != 'published') {
      final updated = List<StoryModel>.from(current)..removeAt(index);
      state = AsyncData(updated);
      StoryOfflineCache.removeStory(story.id);
      return;
    }

    final updated = List<StoryModel>.from(current);
    updated[index] = story;
    state = AsyncData(updated);
    StoryOfflineCache.saveStories([story]);
  }

  /// Real-time: removes a deleted story from the feed.
  void handleRealtimeStoryDelete(String storyId) {
    final current = state.value;
    if (current == null) return;
    final updated = current.where((s) => s.id != storyId).toList();
    if (updated.length != current.length) {
      state = AsyncData(updated);
      StoryOfflineCache.removeStory(storyId);
    }
  }

  /// Real-time: updates the likesCount on the feed story model in-place.
  void handleRealtimeLikeChange(String storyId, int delta) {
    final current = state.value;
    if (current == null) return;
    final index = current.indexWhere((s) => s.id == storyId);
    if (index == -1) return;

    final target = current[index];
    final newCount = (target.likesCount + delta) < 0 ? 0 : (target.likesCount + delta);
    final updatedStory = target.copyWith(likesCount: newCount);

    final updatedList = List<StoryModel>.from(current);
    updatedList[index] = updatedStory;
    state = AsyncData(updatedList);
    StoryOfflineCache.updateLikesCount(storyId, newCount);
  }

  /// Real-time: updates the viewsCount (reads count) on the feed story model in-place.
  void handleRealtimeViewsChange(String storyId, int newViewsCount) {
    final current = state.value;
    if (current == null) return;
    final index = current.indexWhere((s) => s.id == storyId);
    if (index == -1) return;

    final target = current[index];
    if (target.viewsCount == newViewsCount) return;

    final updatedStory = target.copyWith(viewsCount: newViewsCount);
    final updatedList = List<StoryModel>.from(current);
    updatedList[index] = updatedStory;
    state = AsyncData(updatedList);
    StoryOfflineCache.updateViewsCount(storyId, newViewsCount);
  }
}

/// Primary feed stories provider using AsyncNotifier.
final feedStoriesProvider =
    AsyncNotifierProvider<FeedStoriesNotifier, List<StoryModel>>(FeedStoriesNotifier.new);

/// State notifier managing exploration stories with diffing and real-time synchronization.
class ExploreStoriesNotifier extends AsyncNotifier<List<StoryModel>> {
  @override
  Future<List<StoryModel>> build() async {
    ref.watch(currentUserIdProvider);
    final repo = ref.watch(storyRepositoryProvider);
    final blockedAuthorsAsync = ref.watch(blockedAuthorsProvider);
    final blockedAuthorIds = blockedAuthorsAsync.value ?? <String>{};

    final cached = StoryOfflineCache.getCachedStories(categorySlug: 'all');
    if (cached.isNotEmpty) {
      final filteredCached = blockedAuthorIds.isEmpty
          ? cached
          : cached.where((story) => !blockedAuthorIds.contains(story.userId)).toList();
      state = AsyncData(filteredCached);
    }

    try {
      final remote = await repo.getPublicStories(categorySlug: 'all');
      final filtered = blockedAuthorIds.isEmpty
          ? remote
          : remote.where((story) => !blockedAuthorIds.contains(story.userId)).toList();

      final seenIds = <String>{};
      final uniqueStories = filtered.where((s) => seenIds.add(s.id)).toList();

      if (uniqueStories.isNotEmpty) {
        StoryOfflineCache.saveStories(uniqueStories);
        if (!_areStoryListsEqual(state.value, uniqueStories)) {
          state = AsyncData(uniqueStories);
        }
      } else if (!state.hasValue) {
        state = const AsyncData([]);
      }
      ref.read(isOfflineModeProvider.notifier).setOffline(false);
    } catch (e) {
      debugPrint('[ExploreStoriesNotifier.build] Remote fetch notice: $e');
      ref.read(isOfflineModeProvider.notifier).setOffline(true);
      if (!state.hasValue) {
        state = AsyncData(cached);
      }
    }

    return state.value ?? [];
  }

  static bool _areStoryListsEqual(List<StoryModel>? a, List<StoryModel>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].likesCount != b[i].likesCount ||
          a[i].viewsCount != b[i].viewsCount ||
          a[i].isLiked != b[i].isLiked ||
          a[i].isBookmarked != b[i].isBookmarked ||
          a[i].authorIsAdmin != b[i].authorIsAdmin ||
          a[i].title != b[i].title) {
        return false;
      }
    }
    return true;
  }

  void handleRealtimeStoryInsert(StoryModel story) {
    final current = state.value;
    if (current == null || current.any((s) => s.id == story.id)) return;
    final blocked = ref.read(blockedAuthorsProvider).value ?? <String>{};
    if (story.userId != null && blocked.contains(story.userId)) return;
    state = AsyncData([story, ...current]);
  }

  void handleRealtimeStoryUpdate(StoryModel story) {
    final current = state.value;
    if (current == null) return;
    final index = current.indexWhere((s) => s.id == story.id);
    if (index == -1) return;
    if (story.isDeleted || story.status != 'published') {
      state = AsyncData(List<StoryModel>.from(current)..removeAt(index));
      return;
    }
    final updated = List<StoryModel>.from(current);
    updated[index] = story;
    state = AsyncData(updated);
  }

  void handleRealtimeStoryDelete(String storyId) {
    final current = state.value;
    if (current == null) return;
    final updated = current.where((s) => s.id != storyId).toList();
    if (updated.length != current.length) state = AsyncData(updated);
  }

  void handleRealtimeLikeChange(String storyId, int delta) {
    final current = state.value;
    if (current == null) return;
    final index = current.indexWhere((s) => s.id == storyId);
    if (index == -1) return;
    final target = current[index];
    final newCount = (target.likesCount + delta) < 0 ? 0 : (target.likesCount + delta);
    final updated = List<StoryModel>.from(current)..[index] = target.copyWith(likesCount: newCount);
    state = AsyncData(updated);
  }

  void handleRealtimeViewsChange(String storyId, int newViewsCount) {
    final current = state.value;
    if (current == null) return;
    final index = current.indexWhere((s) => s.id == storyId);
    if (index == -1) return;
    final target = current[index];
    if (target.viewsCount == newViewsCount) return;
    final updated = List<StoryModel>.from(current)..[index] = target.copyWith(viewsCount: newViewsCount);
    state = AsyncData(updated);
  }
}

final exploreStoriesProvider =
    AsyncNotifierProvider<ExploreStoriesNotifier, List<StoryModel>>(ExploreStoriesNotifier.new);

/// Fetches user's bookmarked stories with offline cache support.
final bookmarkedStoriesProvider = FutureProvider<List<StoryModel>>((ref) async {
  ref.watch(currentUserIdProvider);
  final isAuth = ref.watch(isAuthenticatedProvider);
  if (!isAuth) return [];

  final blockedAuthorsAsync = ref.watch(blockedAuthorsProvider);
  final blockedAuthorIds = blockedAuthorsAsync.value ?? <String>{};
  final repo = ref.watch(storyRepositoryProvider);

  // 1. Instant offline resolution from local disk cache
  final cached = StoryOfflineCache.getCachedBookmarkedStories();
  final filteredCached = blockedAuthorIds.isEmpty
      ? cached
      : cached.where((story) => !blockedAuthorIds.contains(story.userId)).toList();

  final isOnline = ref.watch(connectivityServiceProvider).isOnline;
  if (!isOnline) {
    return filteredCached;
  }

  try {
    final stories = await repo.getBookmarkedStories();
    final filteredRemote = blockedAuthorIds.isEmpty
        ? stories
        : stories.where((story) => !blockedAuthorIds.contains(story.userId)).toList();

    StoryOfflineCache.saveBookmarkedStories(filteredRemote);
    return filteredRemote;
  } catch (e) {
    debugPrint('[bookmarkedStoriesProvider] Remote fetch notice: $e');
    return filteredCached;
  }
});
