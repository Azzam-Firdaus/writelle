import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/cache/story_offline_cache.dart';
import '../core/services/connectivity_service.dart';
import '../core/services/offline_sync_service.dart';
import '../models/story_model.dart';
import 'feed_provider.dart';

/// In-memory state tracking optimistic interactions per story.
class StoryInteractionState {
  final bool? isLiked;
  final int? likesCount;
  final int? viewsCount;
  final bool? isBookmarked;
  final StoryModel? cachedStory;

  const StoryInteractionState({
    this.isLiked,
    this.likesCount,
    this.viewsCount,
    this.isBookmarked,
    this.cachedStory,
  });

  StoryInteractionState copyWith({
    bool? isLiked,
    int? likesCount,
    int? viewsCount,
    bool? isBookmarked,
    StoryModel? cachedStory,
  }) {
    return StoryInteractionState(
      isLiked: isLiked ?? this.isLiked,
      likesCount: likesCount ?? this.likesCount,
      viewsCount: viewsCount ?? this.viewsCount,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      cachedStory: cachedStory ?? this.cachedStory,
    );
  }
}

/// Global story interaction notifier managing instant (0ms) cross-tab state consistency.
class StoryInteractionNotifier extends Notifier<Map<String, StoryInteractionState>> {
  @override
  Map<String, StoryInteractionState> build() {
    return const {};
  }

  /// Returns the story with any in-memory interaction overrides applied.
  StoryModel getEffectiveStory(StoryModel story) {
    final overrideState = state[story.id];
    if (overrideState == null) return story;
    return story.copyWith(
      isLiked: overrideState.isLiked ?? story.isLiked,
      likesCount: overrideState.likesCount ?? story.likesCount,
      viewsCount: overrideState.viewsCount ?? story.viewsCount,
      isBookmarked: overrideState.isBookmarked ?? story.isBookmarked,
    );
  }

  /// Removes a story from in-memory interaction overrides (e.g. when deleted).
  void removeStory(String storyId) {
    if (!state.containsKey(storyId)) return;
    final next = Map<String, StoryInteractionState>.from(state);
    next.remove(storyId);
    state = next;
  }

  /// Realtime update from server when views/reads count changes.
  void notifyRemoteViewsCount(String storyId, int viewsCount) {
    final current = state[storyId];
    final cleanCount = viewsCount < 0 ? 0 : viewsCount;
    state = {
      ...state,
      storyId: (current ?? const StoryInteractionState()).copyWith(
        viewsCount: cleanCount,
        cachedStory: current?.cachedStory?.copyWith(viewsCount: cleanCount),
      ),
    };
    StoryOfflineCache.updateViewsCount(storyId, cleanCount);
  }

  /// Optimistically increments reads/views count when current user opens a tale.
  int incrementViewsCount(String storyId, {int? fallbackCurrentViews}) {
    final current = state[storyId];
    final currentViews = current?.viewsCount ??
        fallbackCurrentViews ??
        StoryOfflineCache.getStory(storyId)?.viewsCount ??
        0;
    final newCount = currentViews + 1;
    state = {
      ...state,
      storyId: (current ?? const StoryInteractionState()).copyWith(
        viewsCount: newCount,
        cachedStory: current?.cachedStory?.copyWith(viewsCount: newCount),
      ),
    };
    StoryOfflineCache.updateViewsCount(storyId, newCount);
    return newCount;
  }

  /// Realtime update from server when a peer user toggles like on a story.
  void notifyRemoteLikeDelta(String storyId, int delta) {
    final current = state[storyId];
    final currentCount = current?.likesCount ?? StoryOfflineCache.getStory(storyId)?.likesCount ?? 0;
    final newCount = (currentCount + delta) < 0 ? 0 : (currentCount + delta);

    state = {
      ...state,
      storyId: (current ?? const StoryInteractionState()).copyWith(
        likesCount: newCount,
        cachedStory: current?.cachedStory?.copyWith(likesCount: newCount),
      ),
    };
    StoryOfflineCache.updateLikesCount(storyId, newCount);
  }

  /// Toggles like optimistically with zero-delay UI update and resilient offline sync.
  Future<bool> toggleLike(StoryModel story, {BuildContext? context}) async {
    final current = state[story.id];
    final currentLiked = current?.isLiked ?? story.isLiked;
    final currentCount = current?.likesCount ?? story.likesCount;

    final newLiked = !currentLiked;
    final newCount = newLiked
        ? currentCount + 1
        : (currentCount > 0 ? currentCount - 1 : 0);

    final optimisticStory = (current?.cachedStory ?? story).copyWith(
      isLiked: newLiked,
      likesCount: newCount,
    );

    // 1. Optimistic instant state update across all tabs & persistent disk cache
    state = {
      ...state,
      story.id: (current ?? const StoryInteractionState()).copyWith(
        isLiked: newLiked,
        likesCount: newCount,
        isBookmarked: current?.isBookmarked ?? story.isBookmarked,
        cachedStory: optimisticStory,
      ),
    };
    StoryOfflineCache.updateLikeStatus(story.id, newLiked, newCount);

    // 2. If offline, enqueue into OfflineSyncService for background sync upon reconnect
    if (!WrittleConnectivityService.instance.isOnline) {
      OfflineSyncService.instance.enqueueLike(
        storyId: story.id,
        desiredLiked: newLiked,
      );
      return newLiked;
    }

    // 3. Online: attempt persistence to Supabase
    try {
      final repo = ref.read(storyRepositoryProvider);
      final serverLiked = await repo.toggleLike(story.id);

      // If server returned state differs, silently reconcile
      if (serverLiked != newLiked) {
        final existing = state[story.id] ?? const StoryInteractionState();
        final reconciledCount = serverLiked ? currentCount + 1 : currentCount;
        state = {
          ...state,
          story.id: existing.copyWith(
            isLiked: serverLiked,
            likesCount: reconciledCount,
          ),
        };
        StoryOfflineCache.updateLikeStatus(story.id, serverLiked, reconciledCount);
      }
      return serverLiked;
    } catch (e) {
      debugPrint('[StoryInteractionNotifier] toggleLike online fallback notice: $e. Enqueueing offline.');
      // Enqueue to offline sync instead of reverting UI state
      OfflineSyncService.instance.enqueueLike(
        storyId: story.id,
        desiredLiked: newLiked,
      );
      return newLiked;
    }
  }

  /// Toggles bookmark optimistically with zero-delay UI update and resilient offline sync.
  Future<bool> toggleBookmark(StoryModel story, {BuildContext? context}) async {
    final current = state[story.id];
    final currentBookmarked = current?.isBookmarked ?? story.isBookmarked;

    final newBookmarked = !currentBookmarked;
    final optimisticStory = (current?.cachedStory ?? story).copyWith(
      isBookmarked: newBookmarked,
    );

    // 1. Optimistic instant state update across all tabs & persistent disk cache
    state = {
      ...state,
      story.id: (current ?? const StoryInteractionState()).copyWith(
        isLiked: current?.isLiked ?? story.isLiked,
        likesCount: current?.likesCount ?? story.likesCount,
        isBookmarked: newBookmarked,
        cachedStory: optimisticStory,
      ),
    };
    StoryOfflineCache.updateBookmarkStatus(story.id, newBookmarked, story: optimisticStory);

    // 2. If offline, enqueue into OfflineSyncService for background sync upon reconnect
    if (!WrittleConnectivityService.instance.isOnline) {
      OfflineSyncService.instance.enqueueBookmark(
        storyId: story.id,
        desiredBookmarked: newBookmarked,
      );
      return newBookmarked;
    }

    // 3. Online: attempt persistence to Supabase
    try {
      final repo = ref.read(storyRepositoryProvider);
      final serverBookmarked = await repo.toggleBookmark(story.id);

      // If server returned state differs, silently reconcile
      if (serverBookmarked != newBookmarked) {
        final existing = state[story.id] ?? const StoryInteractionState();
        state = {
          ...state,
          story.id: existing.copyWith(
            isBookmarked: serverBookmarked,
          ),
        };
        StoryOfflineCache.updateBookmarkStatus(story.id, serverBookmarked, story: story);
      }
      return serverBookmarked;
    } catch (e) {
      debugPrint('[StoryInteractionNotifier] toggleBookmark online fallback notice: $e. Enqueueing offline.');
      OfflineSyncService.instance.enqueueBookmark(
        storyId: story.id,
        desiredBookmarked: newBookmarked,
      );
      return newBookmarked;
    }
  }
}

/// Global provider for real-time cross-tab story interaction states.
final storyInteractionProvider =
    NotifierProvider<StoryInteractionNotifier, Map<String, StoryInteractionState>>(
  StoryInteractionNotifier.new,
);
