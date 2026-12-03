import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/story_model.dart';
import 'cover_cache.dart';
import 'writtle_image_cache.dart';

/// Robust, persistent local cache for stories.
/// Enables seamless, zero-lag offline reading and instant cold-start feed loading.
class StoryOfflineCache {
  static final Map<String, StoryModel> _memoryCache = {};
  static final List<String> _feedOrder = [];
  static final List<String> _bookmarkedOrder = [];
  static const String _storyPrefix = 'writtle_story_offline_';
  static const String _feedOrderKey = 'writtle_offline_feed_order';
  static const String _bookmarkedOrderKey = 'writtle_offline_bookmarked_order';
  static const int _maxCachedStories = 150;
  static bool _initialized = false;

  /// Initializes the in-memory cache from persistent storage.
  static Future<void> init() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final orderJson = prefs.getString(_feedOrderKey);
      if (orderJson != null && orderJson.isNotEmpty) {
        final List<dynamic> ids = jsonDecode(orderJson) as List<dynamic>;
        _feedOrder.clear();
        _feedOrder.addAll(ids.cast<String>());
      }

      final bookmarkJson = prefs.getString(_bookmarkedOrderKey);
      if (bookmarkJson != null && bookmarkJson.isNotEmpty) {
        final List<dynamic> bIds = jsonDecode(bookmarkJson) as List<dynamic>;
        _bookmarkedOrder.clear();
        _bookmarkedOrder.addAll(bIds.cast<String>());
      }

      final keys = prefs.getKeys().where((k) => k.startsWith(_storyPrefix));
      for (final key in keys) {
        final storyId = key.replaceFirst(_storyPrefix, '');
        final jsonStr = prefs.getString(key);
        if (jsonStr != null && jsonStr.isNotEmpty) {
          try {
            final map = jsonDecode(jsonStr) as Map<String, dynamic>;
            final story = StoryModel.fromMap(
              map,
              isLiked: map['is_liked'] as bool? ?? false,
              isBookmarked: map['is_bookmarked'] as bool? ?? false,
            );
            _memoryCache[storyId] = story;
            if (story.isBookmarked && !_bookmarkedOrder.contains(storyId)) {
              _bookmarkedOrder.add(storyId);
            }
          } catch (e) {
            debugPrint('[StoryOfflineCache.init] Error parsing story $storyId: $e');
          }
        }
      }
      _initialized = true;
    } catch (e) {
      debugPrint('[StoryOfflineCache.init] Storage notice: $e');
    }
  }

  /// Saves a list of stories to memory and persistent disk cache.
  static void saveStories(List<StoryModel> stories, {bool preserveLocalInteractions = true}) {
    if (stories.isEmpty) return;

    final storiesToPersist = <StoryModel>[];
    for (final story in stories) {
      var toSave = story;
      if (preserveLocalInteractions && _memoryCache.containsKey(story.id)) {
        final existing = _memoryCache[story.id]!;
        toSave = story.copyWith(
          isLiked: story.isLiked || existing.isLiked,
          isBookmarked: story.isBookmarked || existing.isBookmarked,
        );
      }
      _memoryCache[toSave.id] = toSave;
      storiesToPersist.add(toSave);
      if (!_feedOrder.contains(toSave.id)) {
        _feedOrder.add(toSave.id);
      }
      if (toSave.isBookmarked && !_bookmarkedOrder.contains(toSave.id)) {
        _bookmarkedOrder.add(toSave.id);
      }
    }

    // Keep cache bounded within memory & disk limits
    if (_feedOrder.length > _maxCachedStories) {
      final toRemove = _feedOrder.sublist(0, _feedOrder.length - _maxCachedStories);
      _feedOrder.removeRange(0, _feedOrder.length - _maxCachedStories);
      SharedPreferences.getInstance().then((prefs) {
        for (final id in toRemove) {
          _memoryCache.remove(id);
          prefs.remove('$_storyPrefix$id');
        }
      }).catchError((_) {});
    }

    // Background disk write. Persist the merged story so locally-toggled
    // like/bookmark state survives an app restart instead of reverting to the
    // stale remote snapshot.
    SharedPreferences.getInstance().then((prefs) {
      for (final story in storiesToPersist) {
        final jsonStr = jsonEncode(story.toMap());
        prefs.setString('$_storyPrefix${story.id}', jsonStr);
      }
      prefs.setString(_feedOrderKey, jsonEncode(_feedOrder));
    }).catchError((e) {
      debugPrint('[StoryOfflineCache.saveStories] Disk write notice: $e');
    });

    // Auto-cache images to persistent disk in background (Instagram-style offline reliability)
    for (final story in stories) {
      if (story.coverUrl != null &&
          (story.coverUrl!.startsWith('http://') || story.coverUrl!.startsWith('https://'))) {
        WrittleImageCache.fetchAndCache(story.coverUrl!);
      }
      if (story.authorAvatarUrl != null &&
          (story.authorAvatarUrl!.startsWith('http://') || story.authorAvatarUrl!.startsWith('https://'))) {
        WrittleImageCache.fetchAndCache(story.authorAvatarUrl!);
      }
    }
  }

  /// Retrieves cached stories matching the category filter, ordered chronologically.
  static List<StoryModel> getCachedStories({String categorySlug = 'all'}) {
    final isAll = categorySlug.toLowerCase() == 'all';
    final stories = _memoryCache.values.where((s) {
      if (s.isDeleted || s.status != 'published') return false;
      if (isAll) return true;
      return s.categorySlug.toLowerCase() == categorySlug.toLowerCase();
    }).toList();

    stories.sort((a, b) {
      final aDate = a.publishedAt ?? a.createdAt;
      final bDate = b.publishedAt ?? b.createdAt;
      return bDate.compareTo(aDate);
    });

    return stories;
  }

  /// Retrieves cached stories written by a specific user (for offline profile tabs).
  static List<StoryModel> getMyCachedStories(String userId, {bool draftsOnly = false}) {
    final targetStatus = draftsOnly ? 'draft' : 'published';
    final stories = _memoryCache.values.where((s) {
      if (s.isDeleted) return false;
      if (s.userId != userId) return false;
      return s.status == targetStatus;
    }).toList();

    stories.sort((a, b) {
      final aDate = a.publishedAt ?? a.createdAt;
      final bDate = b.publishedAt ?? b.createdAt;
      return bDate.compareTo(aDate);
    });

    return stories;
  }

  /// Retrieves an individual story by ID.
  static StoryModel? getStory(String id) {
    return _memoryCache[id];
  }

  /// Updates both like state and likesCount for a story in-place in offline cache.
  static void updateLikeStatus(String storyId, bool isLiked, int newCount) {
    final existing = _memoryCache[storyId];
    if (existing != null) {
      final clamped = newCount < 0 ? 0 : newCount;
      final updated = existing.copyWith(
        isLiked: isLiked,
        likesCount: clamped,
      );
      _memoryCache[storyId] = updated;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString('$_storyPrefix$storyId', jsonEncode(updated.toMap()));
      }).catchError((_) {});
    }
  }

  /// Updates the cached likesCount for a story.
  static void updateLikesCount(String storyId, int newCount) {
    final existing = _memoryCache[storyId];
    if (existing != null) {
      final clamped = newCount < 0 ? 0 : newCount;
      final updated = existing.copyWith(likesCount: clamped);
      _memoryCache[storyId] = updated;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString('$_storyPrefix$storyId', jsonEncode(updated.toMap()));
      }).catchError((_) {});
    }
  }

  /// Updates the cached viewsCount for a story.
  static void updateViewsCount(String storyId, int newCount) {
    final existing = _memoryCache[storyId];
    if (existing != null) {
      final clamped = newCount < 0 ? 0 : newCount;
      final updated = existing.copyWith(viewsCount: clamped);
      _memoryCache[storyId] = updated;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString('$_storyPrefix$storyId', jsonEncode(updated.toMap()));
      }).catchError((_) {});
    }
  }

  /// Reconciles cached stories for a category against a fresh remote response.
  /// Any story belonging to this category that is no longer returned by remote
  /// (e.g. deleted or moderated on server) is immediately purged from memory and disk.
  static void reconcileStoriesForCategory(String categorySlug, List<StoryModel> freshStories) {
    final freshIds = freshStories.map((s) => s.id).toSet();
    final isAll = categorySlug.toLowerCase() == 'all';

    final staleIds = _memoryCache.values
        .where((s) {
          if (!isAll && s.categorySlug.toLowerCase() != categorySlug.toLowerCase()) {
            return false;
          }
          return !freshIds.contains(s.id);
        })
        .map((s) => s.id)
        .toList();

    for (final id in staleIds) {
      removeStory(id);
      CoverCache.remove(id);
    }

    if (freshStories.isNotEmpty) {
      saveStories(freshStories);
    }
  }

  /// Retrieves cached bookmarked stories for offline reading (Keepsakes Sanctuary).
  static List<StoryModel> getCachedBookmarkedStories() {
    final results = <StoryModel>[];
    final seen = <String>{};

    for (final id in _bookmarkedOrder) {
      final story = _memoryCache[id];
      if (story != null && !story.isDeleted && seen.add(id)) {
        results.add(story.copyWith(isBookmarked: true));
      }
    }

    // Also pick up any stories in memory marked as bookmarked that might have been loaded
    for (final story in _memoryCache.values) {
      if (story.isBookmarked && !story.isDeleted && seen.add(story.id)) {
        results.add(story);
      }
    }

    results.sort((a, b) {
      final aDate = a.publishedAt ?? a.createdAt;
      final bDate = b.publishedAt ?? b.createdAt;
      return bDate.compareTo(aDate);
    });

    return results;
  }

  /// Saves a list of bookmarked stories to memory and persistent disk cache.
  static void saveBookmarkedStories(List<StoryModel> stories) {
    if (stories.isEmpty) return;

    final updatedStories = stories.map((s) => s.copyWith(isBookmarked: true)).toList();
    saveStories(updatedStories);

    for (final s in updatedStories) {
      if (!_bookmarkedOrder.contains(s.id)) {
        _bookmarkedOrder.add(s.id);
      }
    }

    SharedPreferences.getInstance().then((prefs) {
      prefs.setString(_bookmarkedOrderKey, jsonEncode(_bookmarkedOrder));
    }).catchError((e) {
      debugPrint('[StoryOfflineCache.saveBookmarkedStories] Disk write notice: $e');
    });
  }

  /// Updates the bookmark status for a story in-place in offline cache.
  static void updateBookmarkStatus(String storyId, bool isBookmarked, {StoryModel? story}) {
    final existing = _memoryCache[storyId] ?? story;
    if (existing != null) {
      final updated = existing.copyWith(isBookmarked: isBookmarked);
      _memoryCache[storyId] = updated;

      if (isBookmarked) {
        if (!_bookmarkedOrder.contains(storyId)) {
          _bookmarkedOrder.insert(0, storyId);
        }
      } else {
        _bookmarkedOrder.remove(storyId);
      }

      SharedPreferences.getInstance().then((prefs) {
        prefs.setString('$_storyPrefix$storyId', jsonEncode(updated.toMap()));
        prefs.setString(_bookmarkedOrderKey, jsonEncode(_bookmarkedOrder));
      }).catchError((_) {});
    }
  }

  /// Removes a story from cache (e.g. upon deletion or moderation removal).
  static void removeStory(String storyId) {
    _memoryCache.remove(storyId);
    _feedOrder.remove(storyId);
    _bookmarkedOrder.remove(storyId);
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove('$_storyPrefix$storyId');
      prefs.setString(_feedOrderKey, jsonEncode(_feedOrder));
      prefs.setString(_bookmarkedOrderKey, jsonEncode(_bookmarkedOrder));
    }).catchError((_) {});
  }

  /// Clears in-memory and disk cache (for testing/clean slate).
  @visibleForTesting
  static Future<void> clear() async {
    _memoryCache.clear();
    _feedOrder.clear();
    _bookmarkedOrder.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_storyPrefix));
      for (final k in keys) {
        await prefs.remove(k);
      }
      await prefs.remove(_feedOrderKey);
      await prefs.remove(_bookmarkedOrderKey);
    } catch (_) {}
  }
}
