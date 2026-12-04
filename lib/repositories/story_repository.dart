import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/cache/cover_cache.dart';
import '../core/cache/story_offline_cache.dart';
import '../core/services/storage_cleanup.dart';
import '../models/category_model.dart';
import '../models/story_model.dart';
import 'admin_repository.dart';

/// Authoritative interaction state for one story and the signed-in reader.
class StoryInteractionSnapshot {
  final bool isLiked;
  final bool isBookmarked;
  final int likesCount;

  const StoryInteractionSnapshot({
    required this.isLiked,
    required this.isBookmarked,
    required this.likesCount,
  });
}

/// Repository for handling all story-related data operations.
/// Ref: docs/technical/DATABASE_AND_API.md
class StoryRepository {
  final SupabaseClient? _customClient;

  StoryRepository({SupabaseClient? supabase}) : _customClient = supabase;

  SupabaseClient? get _supabase {
    if (_customClient != null) return _customClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<Set<String>> _loadAdminAuthorIds(
    SupabaseClient client,
    List<dynamic> storyRows,
  ) async {
    final authorIds = storyRows
        .where((row) => (row['is_anonymous'] as bool? ?? true) == false)
        .map((row) => row['user_id'] as String?)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (authorIds.isEmpty) return <String>{};

    try {
      final rows = await client
          .from('profiles')
          .select('id')
          .inFilter('id', authorIds)
          .eq('role', 'admin')
          .timeout(const Duration(seconds: 4));
      return (rows as List)
          .map((row) => (row as Map<String, dynamic>)['id'] as String?)
          .whereType<String>()
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Standard sanctuary default categories for offline fallback and immediate render.
  static const List<CategoryModel> defaultCategories = [
    CategoryModel(
      id: '82cbf104-2f5c-4896-9510-b972198ac9fb',
      name: 'Reflections',
      slug: 'reflections',
      description: 'Introspective thoughts and personal growth',
    ),
    CategoryModel(
      id: 'c1156311-5291-40f6-b3ce-58cd37f1174e',
      name: 'Romance',
      slug: 'romance',
      description: 'Love, heartbreak, and emotional encounters',
    ),
    CategoryModel(
      id: '63b04769-7d7a-426f-9ed9-c5b7a6b48195',
      name: 'Life Lessons',
      slug: 'life-lessons',
      description: 'Experiences that shaped perspectives',
    ),
    CategoryModel(
      id: '8592825b-3ae3-45f7-a39a-f3cc7417d845',
      name: 'Fiction',
      slug: 'fiction',
      description: 'Creative storytelling and imaginative prose',
    ),
    CategoryModel(
      id: 'c2f62cee-2ea9-4b57-996c-939a4cfca442',
      name: 'Confessions',
      slug: 'confessions',
      description: 'Secrets and untold burdens shared safely',
    ),
  ];

  /// Fetches all active categories.
  Future<List<CategoryModel>> getCategories() async {
    final client = _supabase;
    if (client == null) return defaultCategories;

    try {
      final response = await client
          .from('categories')
          .select()
          .order('name', ascending: true)
          .timeout(const Duration(seconds: 7));

      final list = (response as List)
          .map((item) => CategoryModel.fromMap(item as Map<String, dynamic>))
          .toList();
      return list.isNotEmpty ? list : defaultCategories;
    } catch (e) {
      debugPrint('[StoryRepository.getCategories] Notice: $e');
      return defaultCategories;
    }
  }

  /// Creates a new category and returns the model.
  Future<CategoryModel> createCategory({
    required String name,
    String? description,
  }) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw Exception('Category name cannot be empty.');
    }

    final slug = trimmedName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    // Check if category with this name already exists
    try {
      final existing = await client
          .from('categories')
          .select()
          .ilike('name', trimmedName)
          .maybeSingle();

      if (existing != null) {
        return CategoryModel.fromMap(existing);
      }
    } catch (_) {}

    final insertData = <String, dynamic>{
      'name': trimmedName,
      'slug': slug.isEmpty
          ? 'category-${DateTime.now().millisecondsSinceEpoch}'
          : slug,
      'description': description?.trim(),
    };

    try {
      final response = await client
          .from('categories')
          .insert(insertData)
          .select()
          .single();

      return CategoryModel.fromMap(response);
    } catch (e) {
      final errStr = e.toString();
      if (errStr.contains('42501') || errStr.contains('row-level security')) {
        throw Exception(
          'Supabase database permissions do not allow adding new categories (RLS 42501). '
          'Please run the INSERT policy SQL script in the Supabase SQL Editor.',
        );
      } else if (errStr.contains('duplicate key') || errStr.contains('23505')) {
        final existing = await client
            .from('categories')
            .select()
            .ilike('name', trimmedName)
            .maybeSingle();
        if (existing != null) {
          return CategoryModel.fromMap(existing);
        }
      }
      rethrow;
    }
  }

  static bool _publicStoriesViewAvailable = true;

  /// Fetches published stories ensuring anonymity and category isolation.
  Future<List<StoryModel>> getPublicStories({
    String? categorySlug,
    int page = 0,
    int limit = 15,
  }) async {
    final client = _supabase;
    if (client == null) {
      return StoryOfflineCache.getCachedStories(
        categorySlug: categorySlug ?? 'all',
      );
    }

    final from = page * limit;
    final to = from + limit - 1;

    final isFilteringCategory =
        categorySlug != null &&
        categorySlug.isNotEmpty &&
        categorySlug.toLowerCase() != 'all';

    final allCategories = await getCategories();
    final categoryById = {for (final c in allCategories) c.id: c};
    final categoryBySlug = {
      for (final c in allCategories) c.slug.toLowerCase(): c,
    };

    CategoryModel? targetCategory;
    if (isFilteringCategory) {
      targetCategory = categoryBySlug[categorySlug.toLowerCase()];
    }

    List<dynamic> responseList = [];

    bool viewQuerySucceeded = false;

    if (_publicStoriesViewAvailable) {
      var query = client.from('public_stories_view').select();
      if (isFilteringCategory) {
        query = query.eq('category_slug', categorySlug);
      }
      try {
        final response = await query
            .order('published_at', ascending: false)
            .range(from, to)
            .timeout(const Duration(seconds: 8));
        responseList = response as List;
        viewQuerySucceeded = true;
      } catch (e) {
        final errStr = e.toString().toLowerCase();
        debugPrint('[StoryRepository] public_stories_view query notice: $e');
        if (errStr.contains('42p01') || errStr.contains('does not exist')) {
          _publicStoriesViewAvailable = false;
        }
        if (errStr.contains('socketexception') ||
            errStr.contains('host lookup') ||
            errStr.contains('timeoutexception') ||
            errStr.contains('connection refused')) {
          return StoryOfflineCache.getCachedStories(
            categorySlug: categorySlug ?? 'all',
          );
        }
      }
    }

    if (!viewQuerySucceeded) {
      try {
        var directQuery = client.from('public_stories_view').select();

        if (isFilteringCategory) {
          directQuery = directQuery.eq('category_slug', categorySlug);
        }

        final directRes = await directQuery
            .order('published_at', ascending: false)
            .range(from, to)
            .timeout(const Duration(seconds: 8));

        final rawList = directRes as List;
        final nonAnonUserIds = rawList
            .where((item) => (item['is_anonymous'] as bool? ?? true) == false)
            .map((item) => item['user_id'] as String?)
            .where((uid) => uid != null && uid.isNotEmpty)
            .cast<String>()
            .toSet()
            .toList();

        final penNames = <String, String>{};
        final avatars = <String, String>{};
        if (nonAnonUserIds.isNotEmpty) {
          try {
            final profilesRes = await client
                .from('profiles')
                .select('id, pen_name, avatar_url')
                .filter('id', 'in', nonAnonUserIds)
                .timeout(const Duration(seconds: 5));
            for (final p in profilesRes as List) {
              final pid = p['id'] as String?;
              final pname = p['pen_name'] as String?;
              final pavatar = p['avatar_url'] as String?;
              if (pid != null) {
                if (pname != null) penNames[pid] = pname;
                if (pavatar != null) avatars[pid] = pavatar;
              }
            }
          } catch (_) {}
        }

        responseList = rawList.map((item) {
          final m = Map<String, dynamic>.from(item as Map<String, dynamic>);
          final cat = m['categories'] as Map<String, dynamic>?;
          final catId = m['category_id'] as String?;
          final resolvedCat = cat != null && cat['name'] != null
              ? CategoryModel.fromMap(cat)
              : (catId != null ? categoryById[catId] : null);

          final isAnon = m['is_anonymous'] as bool? ?? true;
          final uId = m['user_id'] as String?;

          m['category_name'] =
              resolvedCat?.name ?? targetCategory?.name ?? 'Reflections';
          m['category_slug'] =
              resolvedCat?.slug ?? targetCategory?.slug ?? 'reflections';
          m['author_name'] = isAnon
              ? 'Anonymous'
              : (uId != null ? (penNames[uId] ?? 'Author') : 'Author');
          m['author_avatar_url'] = isAnon
              ? null
              : (uId != null ? avatars[uId] : null);
          if (isAnon) {
            m['user_id'] = null;
          }
          return m;
        }).toList();
      } catch (fallbackErr) {
        debugPrint(
          '[StoryRepository] Direct query fallback error: $fallbackErr',
        );
        return StoryOfflineCache.getCachedStories(
          categorySlug: categorySlug ?? 'all',
        );
      }
    }

    final adminAuthorIds = <String>{};

    final currentUserId = client.auth.currentUser?.id;
    final stories = <StoryModel>[];

    final Map<String, int> likesCountMap = {};
    final Set<String> likedStoryIds = {};
    final Set<String> bookmarkedStoryIds = {};

    if (responseList.isNotEmpty) {
      final storyIds = responseList
          .map((item) => (item as Map<String, dynamic>)['id'] as String)
          .toList();

      try {
        await Future.wait([
          () async {
            adminAuthorIds.addAll(
              await _loadAdminAuthorIds(client, responseList),
            );
          }(),
          () async {
            try {
              final likesRes = await client
                  .from('likes')
                  .select('story_id, user_id')
                  .inFilter('story_id', storyIds)
                  .timeout(const Duration(seconds: 5));
              for (final id in storyIds) {
                likesCountMap[id] = 0;
              }
              for (final item in likesRes as List) {
                final sId = item['story_id'] as String?;
                final uId = item['user_id'] as String?;
                if (sId != null) {
                  likesCountMap[sId] = (likesCountMap[sId] ?? 0) + 1;
                  if (currentUserId != null && uId == currentUserId) {
                    likedStoryIds.add(sId);
                  }
                }
              }
            } catch (_) {}
          }(),
          if (currentUserId != null)
            () async {
              try {
                final bookmarksRes = await client
                    .from('bookmarks')
                    .select('story_id')
                    .eq('user_id', currentUserId)
                    .inFilter('story_id', storyIds)
                    .timeout(const Duration(seconds: 5));
                for (final item in bookmarksRes as List) {
                  final sId = item['story_id'] as String?;
                  if (sId != null) {
                    bookmarkedStoryIds.add(sId);
                  }
                }
              } catch (_) {}
            }(),
        ]).timeout(const Duration(seconds: 6));
      } catch (e) {
        debugPrint('[StoryRepository] Batch metrics fetch notice: $e');
      }
    }

    // Ensure all non-anonymous stories have their author avatar populated even if public_stories_view returned null
    final nonAnonAuthorsNeedingAvatar = responseList
        .where((item) {
          final m = item as Map<String, dynamic>;
          final isAnon = m['is_anonymous'] as bool? ?? true;
          final avatar =
              (m['author_avatar_url'] as String?) ??
              (m['avatar_url'] as String?);
          return !isAnon && (avatar == null || avatar.trim().isEmpty);
        })
        .map((item) => (item as Map<String, dynamic>)['author_name'] as String?)
        .where(
          (name) =>
              name != null &&
              name.isNotEmpty &&
              name != 'Anonymous' &&
              name != 'Author',
        )
        .cast<String>()
        .toSet()
        .toList();

    if (nonAnonAuthorsNeedingAvatar.isNotEmpty) {
      try {
        final profilesRes = await client
            .from('profiles')
            .select('pen_name, avatar_url')
            .filter('pen_name', 'in', nonAnonAuthorsNeedingAvatar)
            .timeout(const Duration(seconds: 4));
        final penNameToAvatar = <String, String>{};
        for (final p in profilesRes as List) {
          final pname = p['pen_name'] as String?;
          final pavatar = p['avatar_url'] as String?;
          if (pname != null && pavatar != null && pavatar.isNotEmpty) {
            penNameToAvatar[pname] = pavatar;
          }
        }
        if (penNameToAvatar.isNotEmpty) {
          for (final item in responseList) {
            final m = item as Map<String, dynamic>;
            final isAnon = m['is_anonymous'] as bool? ?? true;
            final pname = m['author_name'] as String?;
            if (!isAnon &&
                pname != null &&
                penNameToAvatar.containsKey(pname)) {
              if (m['author_avatar_url'] == null ||
                  (m['author_avatar_url'] as String).isEmpty) {
                m['author_avatar_url'] = penNameToAvatar[pname];
              }
            }
          }
        }
      } catch (_) {}
    }

    for (final item in responseList) {
      final map = Map<String, dynamic>.from(item as Map<String, dynamic>);
      final storyId = map['id'] as String;
      final isLiked = likedStoryIds.contains(storyId);
      final isBookmarked = bookmarkedStoryIds.contains(storyId);

      map['author_is_admin'] =
          (map['is_anonymous'] as bool? ?? true) == false &&
          adminAuthorIds.contains(map['user_id']);
      map['likes_count'] =
          likesCountMap[storyId] ?? (map['likes_count'] as num?)?.toInt() ?? 0;

      stories.add(
        StoryModel.fromMap(map, isLiked: isLiked, isBookmarked: isBookmarked),
      );
    }

    final result = isFilteringCategory
        ? stories.where((s) {
            if (targetCategory != null) {
              return s.categoryId == targetCategory.id ||
                  s.categorySlug.toLowerCase() == categorySlug.toLowerCase();
            }
            return s.categorySlug.toLowerCase() == categorySlug.toLowerCase();
          }).toList()
        : stories;

    StoryOfflineCache.saveStories(result);
    return result;
  }

  /// Fetches the authoritative like/bookmark state and like count for a story.
  ///
  /// Story rows from `public_stories_view` do not carry the reader's personal
  /// like/bookmark state, so any screen that loads a story directly (for
  /// example from a notification) must hydrate it from here. Returns `null`
  /// when the state cannot be read, letting callers fall back to cached state.
  Future<StoryInteractionSnapshot?> fetchInteractionSnapshot(
    String storyId,
  ) async {
    final client = _supabase;
    if (client == null) return null;
    final user = client.auth.currentUser;

    try {
      final likesRes = await client
          .from('likes')
          .select('user_id')
          .eq('story_id', storyId)
          .count(CountOption.exact)
          .timeout(const Duration(seconds: 5));
      final rows = likesRes.data;
      final liked = user != null &&
          rows.any((row) => (row as Map)['user_id'] == user.id);

      var bookmarked = false;
      if (user != null) {
        final bookmark = await client
            .from('bookmarks')
            .select('id')
            .eq('story_id', storyId)
            .eq('user_id', user.id)
            .limit(1)
            .maybeSingle()
            .timeout(const Duration(seconds: 5));
        bookmarked = bookmark != null;
      }

      return StoryInteractionSnapshot(
        isLiked: liked,
        isBookmarked: bookmarked,
        likesCount: likesRes.count,
      );
    } catch (e) {
      debugPrint('[StoryRepository.fetchInteractionSnapshot] notice: $e');
      return null;
    }
  }

  /// Fetches a single story by ID with instant offline cache fallback.
  ///
  /// Set [hydrateInteractions] to false for background/realtime refreshes that
  /// do not need the reader's like/bookmark flags, avoiding two extra queries
  /// on every story update.
  Future<StoryModel?> getStoryById(
    String storyId, {
    bool hydrateInteractions = true,
  }) async {
    final cached = StoryOfflineCache.getStory(storyId);
    final client = _supabase;
    if (client == null) return cached;

    try {
      final res = await client
          .from('public_stories_view')
          .select()
          .eq('id', storyId)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));

      if (res != null) {
        final snapshot = hydrateInteractions
            ? await fetchInteractionSnapshot(storyId)
            : null;
        final map = Map<String, dynamic>.from(res);
        if (snapshot != null) {
          map['likes_count'] = snapshot.likesCount;
        }
        final story = StoryModel.fromMap(
          map,
          isLiked: snapshot?.isLiked ?? cached?.isLiked ?? false,
          isBookmarked:
              snapshot?.isBookmarked ?? cached?.isBookmarked ?? false,
        );
        StoryOfflineCache.saveStories(
          [story],
          preserveLocalInteractions: !hydrateInteractions,
        );
        return story;
      }
    } catch (_) {}

    // Moderation notifications can point to a draft or a story removed from
    // public view. Allow the signed-in owner to open only their own raw row.
    final currentUserId = client.auth.currentUser?.id;
    if (currentUserId != null) {
      try {
        final row = await client
            .from('stories')
            .select()
            .eq('id', storyId)
            .eq('user_id', currentUserId)
            .maybeSingle()
            .timeout(const Duration(seconds: 5));
        if (row != null) {
          final storyMap = Map<String, dynamic>.from(row);
          try {
            final profile = await client
                .from('profiles')
                .select('pen_name')
                .eq('id', currentUserId)
                .maybeSingle();
            storyMap['author_name'] =
                (storyMap['is_anonymous'] as bool? ?? false)
                ? 'Anonymous'
                : profile?['pen_name'] as String? ?? 'Writelle Author';
          } catch (_) {
            storyMap['author_name'] =
                (storyMap['is_anonymous'] as bool? ?? false)
                ? 'Anonymous'
                : 'Writelle Author';
          }
          final categoryId = storyMap['category_id'] as String?;
          if (categoryId != null) {
            try {
              final category = await client
                  .from('categories')
                  .select('name, slug')
                  .eq('id', categoryId)
                  .maybeSingle();
              storyMap['category_name'] = category?['name'] ?? 'General';
              storyMap['category_slug'] = category?['slug'] ?? 'general';
            } catch (_) {
              storyMap['category_name'] = 'General';
              storyMap['category_slug'] = 'general';
            }
          }
          final snapshot = hydrateInteractions
              ? await fetchInteractionSnapshot(storyId)
              : null;
          if (snapshot != null) {
            storyMap['likes_count'] = snapshot.likesCount;
          }
          final story = StoryModel.fromMap(
            storyMap,
            isLiked: snapshot?.isLiked ?? cached?.isLiked ?? false,
            isBookmarked:
                snapshot?.isBookmarked ?? cached?.isBookmarked ?? false,
          );
          StoryOfflineCache.saveStories(
            [story],
            preserveLocalInteractions: !hydrateInteractions,
          );
          return story;
        }
      } catch (_) {}
    }

    return cached;
  }

  /// Creates a new story (Draft or Published).
  Future<StoryModel> createStory({
    required String categoryId,
    required String title,
    required String content,
    required bool isAnonymous,
    required bool isDraft,
    String? coverUrl,
  }) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) {
      throw Exception('User must be logged in to create stories.');
    }

    final insertData = <String, dynamic>{
      'user_id': user.id,
      'category_id': categoryId,
      'title': title.trim(),
      'content': content.trim(),
      'is_anonymous': isAnonymous,
      'status': isDraft ? 'draft' : 'published',
    };

    if (coverUrl != null && coverUrl.trim().isNotEmpty) {
      insertData['cover_url'] = coverUrl.trim();
    }

    Map<String, dynamic> response;
    try {
      response = await client
          .from('stories')
          .insert(insertData)
          .select()
          .single();
    } catch (e) {
      // In case cover_url column is not yet added in Supabase, fallback gracefully
      if (insertData.containsKey('cover_url') &&
          e.toString().contains('cover_url')) {
        insertData.remove('cover_url');
        response = await client
            .from('stories')
            .insert(insertData)
            .select()
            .single();
      } else {
        rethrow;
      }
    }

    final createdId = response['id'] as String;
    if (coverUrl != null && coverUrl.trim().isNotEmpty) {
      CoverCache.set(createdId, coverUrl.trim());
    }

    String? userAvatarUrl;
    if (!isAnonymous) {
      try {
        final pRes = await client
            .from('profiles')
            .select('avatar_url')
            .eq('id', user.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 4));
        userAvatarUrl = pRes?['avatar_url'] as String?;
      } catch (_) {}
    }

    return StoryModel(
      id: createdId,
      userId: user.id,
      categoryId: categoryId,
      categoryName: '',
      categorySlug: '',
      title: title,
      content: content,
      isAnonymous: isAnonymous,
      authorName: isAnonymous ? 'Anonymous' : 'You',
      authorAvatarUrl: isAnonymous ? null : userAvatarUrl,
      coverUrl: coverUrl,
      publishedAt: isDraft ? null : DateTime.now(),
      createdAt: DateTime.now(),
    );
  }

  /// Uploads a local cover image picked from device gallery to Supabase Storage bucket 'story_covers'.
  /// Gracefully falls back to local file path or base64 Data URI if storage bucket is not configured.
  Future<String> uploadCoverImage(XFile imageFile) async {
    final client = _supabase;
    final bytes = await imageFile.readAsBytes();
    final ext = imageFile.name.contains('.')
        ? imageFile.name.split('.').last.toLowerCase()
        : 'jpg';
    final mimeType = ext == 'png' ? 'image/png' : 'image/jpeg';
    final userId = client?.auth.currentUser?.id ?? 'anon';
    final fileName = '${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final filePath = 'covers/$fileName';

    if (client != null) {
      try {
        await client.storage
            .from('story_covers')
            .uploadBinary(
              filePath,
              bytes,
              fileOptions: FileOptions(contentType: mimeType, upsert: true),
            );
        final publicUrl = client.storage
            .from('story_covers')
            .getPublicUrl(filePath);
        debugPrint(
          'Story cover successfully uploaded to Supabase Storage: $publicUrl',
        );
        return publicUrl;
      } catch (storageError) {
        debugPrint(
          'Supabase storage upload notice ($storageError), using resilient fallback.',
        );
      }
    }

    // Local filesystem path on device: instant preview, reliable loading & zero base64 memory bloat
    if (!kIsWeb && imageFile.path.isNotEmpty) {
      return imageFile.path;
    }

    final base64Data = base64Encode(bytes);
    return 'data:$mimeType;base64,$base64Data';
  }

  /// Checks if current user is the author of the story
  Future<bool> isStoryAuthor(String storyId) async {
    final client = _supabase;
    if (client == null) return false;
    final user = client.auth.currentUser;
    if (user == null) return false;

    try {
      final res = await client
          .from('stories')
          .select('id')
          .eq('id', storyId)
          .eq('user_id', user.id)
          .maybeSingle();
      return res != null;
    } catch (_) {
      return false;
    }
  }

  /// Deletes a story (by author, or by admin/curator)
  Future<void> deleteStory(
    String storyId, {
    bool? asAdmin,
    String? storyTitle,
  }) async {
    // Instantly evict from local caches so offline data doesn't retain deleted story
    StoryOfflineCache.removeStory(storyId);
    CoverCache.remove(storyId);

    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) {
      throw Exception('User must be logged in to delete stories.');
    }

    bool isAdmin = asAdmin ?? false;
    if (asAdmin == null) {
      try {
        final profileRes = await client
            .from('profiles')
            .select('role')
            .eq('id', user.id)
            .maybeSingle();
        final role = profileRes?['role'] as String?;
        if (role == 'admin' || role == 'curator') {
          isAdmin = true;
        }
      } catch (_) {}
    }

    // Resolve story title if deleting as admin/curator for audit trail
    String resolvedTitle = storyTitle ?? 'Untitled Tale';
    if (storyTitle == null && isAdmin) {
      try {
        final sRes = await client
            .from('stories')
            .select('title')
            .eq('id', storyId)
            .maybeSingle();
        if (sRes != null && sRes['title'] != null) {
          resolvedTitle = sRes['title'] as String;
        }
      } catch (_) {}
    }

    try {
      if (isAdmin) {
        await client.rpc(
          'soft_delete_story_admin',
          params: {'target_story_id': storyId},
        );
      } else {
        try {
          await client
              .from('stories')
              .update({
                'deleted_at': DateTime.now().toUtc().toIso8601String(),
                'status': 'archived',
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', storyId)
              .eq('user_id', user.id);
        } catch (_) {
          // Fallback if deleted_by_curator column is not yet migrated in PostgreSQL
          await client
              .from('stories')
              .update({
                'deleted_at': DateTime.now().toUtc().toIso8601String(),
                'status': 'archived',
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', storyId)
              .eq('user_id', user.id);
        }
      }
    } catch (e) {
      debugPrint('[StoryRepository.deleteStory] Soft delete update error: $e');
      rethrow;
    }

    // If an administrator or curator deletes a story, record an audit log!
    if (isAdmin) {
      try {
        final adminRepo = AdminRepository(supabase: client);
        await adminRepo.recordAuditLog(
          action: 'delete_story',
          targetType: 'story',
          targetId: storyId,
          targetTitle: resolvedTitle,
          details:
              'Scroll moved to 14-day retention trash by administrator/curator',
        );
      } catch (e) {
        debugPrint(
          '[StoryRepository] Failed to record audit log on story delete: $e',
        );
      }
    }
  }

  /// Restores a soft-deleted story from 14-day retention back to the sanctuary.
  /// Throws an exception if the story was deleted by a curator/admin for moderation.
  Future<void> restoreStory(String storyId) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) {
      throw Exception('User must be logged in to restore stories.');
    }

    // 1. Try dedicated RPC restore_soft_deleted_story (enforces deleted_by_curator = false in DB)
    try {
      await client.rpc(
        'restore_soft_deleted_story',
        params: {'target_story_id': storyId},
      );
      StoryOfflineCache.removeStory(storyId);
      return;
    } catch (e) {
      debugPrint('[StoryRepository.restoreStory] RPC notice: $e');
    }

    // 2. Direct fallback check: ensure the story was NOT deleted by a curator!
    try {
      final check = await client
          .from('stories')
          .select('deleted_by_curator, user_id, deleted_at')
          .eq('id', storyId)
          .maybeSingle();

      if (check != null) {
        if (check['deleted_by_curator'] == true) {
          throw Exception(
            'This tale was quarantined by a sanctuary curator and cannot be self-restored.',
          );
        }
        if (check['user_id'] != user.id) {
          throw Exception('You can only restore your own tales.');
        }
      }
    } catch (e) {
      if (e.toString().contains('quarantined') ||
          e.toString().contains('only restore your own')) {
        rethrow;
      }
      debugPrint('[StoryRepository.restoreStory] Pre-check notice: $e');
    }

    try {
      await client
          .from('stories')
          .update({
            'deleted_at': null,
            'status': 'draft',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', storyId)
          .eq('user_id', user.id);
      StoryOfflineCache.removeStory(storyId);
    } catch (_) {
      // Fallback if deleted_by_curator column is not present
      await client
          .from('stories')
          .update({
            'deleted_at': null,
            'status': 'draft',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', storyId)
          .eq('user_id', user.id);
      StoryOfflineCache.removeStory(storyId);
    }
  }

  /// Permanently deletes a story from the sanctuary database (hard delete).
  /// This bypasses or terminates the 14-day retention, erasing the story immediately.
  Future<void> permanentlyDeleteStory(
    String storyId, {
    bool? asAdmin,
    String? storyTitle,
  }) async {
    // 1. Instantly evict from local caches so offline data doesn't retain it
    StoryOfflineCache.removeStory(storyId);
    CoverCache.remove(storyId);

    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) {
      throw Exception('User must be logged in to delete tales.');
    }

    bool isAdmin = asAdmin ?? false;
    if (asAdmin == null) {
      try {
        final profileRes = await client
            .from('profiles')
            .select('role')
            .eq('id', user.id)
            .maybeSingle();
        final role = profileRes?['role'] as String?;
        if (role == 'admin' || role == 'curator') {
          isAdmin = true;
        }
      } catch (_) {}
    }

    // Keep the object path before the row disappears.
    String? coverUrl;
    try {
      final coverRow = await client
          .from('stories')
          .select('cover_url')
          .eq('id', storyId)
          .maybeSingle();
      coverUrl = (coverRow?['cover_url'] as String?)?.trim();
    } catch (_) {}

    if (isAdmin) {
      final adminRepo = AdminRepository(supabase: client);
      await adminRepo.permanentlyDeleteStory(storyId, storyTitle: storyTitle);
      await WrittleStorageCleanup.removeByUrl(client, coverUrl);
      return;
    }

    // 2. Try dedicated user hard-delete RPC (bypasses RLS issues and cascades)
    try {
      await client.rpc(
        'hard_delete_story_user',
        params: {'target_story_id': storyId},
      );
      await WrittleStorageCleanup.removeByUrl(client, coverUrl);
      return;
    } catch (e) {
      debugPrint('[StoryRepository.permanentlyDeleteStory] RPC notice: $e');
    }

    // 3. Fallback cascade cleanup: remove associated likes, bookmarks, reports, comments, notifications
    try {
      await Future.wait([
        client.from('likes').delete().eq('story_id', storyId),
        client.from('bookmarks').delete().eq('story_id', storyId),
        client.from('reports').delete().eq('story_id', storyId),
        client.from('story_comments').delete().eq('story_id', storyId),
        client.from('user_notifications').delete().eq('story_id', storyId),
      ]).catchError((_) => [null, null, null, null, null]);
    } catch (_) {}

    // 4. Direct hard delete with user_id authorization
    try {
      await client
          .from('stories')
          .delete()
          .eq('id', storyId)
          .eq('user_id', user.id);
      await WrittleStorageCleanup.removeByUrl(client, coverUrl);
    } catch (e) {
      debugPrint('[StoryRepository.permanentlyDeleteStory] Error: $e');
      rethrow;
    }
  }

  /// Updates an existing story (draft or published)
  Future<void> updateStory({
    required String storyId,
    required String categoryId,
    required String title,
    required String content,
    required bool isAnonymous,
    required bool isDraft,
    String? coverUrl,
  }) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) {
      throw Exception('User must be logged in to update stories.');
    }

    final normalizedCoverUrl = coverUrl?.trim();
    final hasNewCover =
        normalizedCoverUrl != null && normalizedCoverUrl.isNotEmpty;

    // Remember the previous file so it can be removed once the row points at
    // the replacement.
    String? replacedCoverUrl;
    if (hasNewCover) {
      try {
        final existing = await client
            .from('stories')
            .select('cover_url')
            .eq('id', storyId)
            .eq('user_id', user.id)
            .maybeSingle();
        replacedCoverUrl = (existing?['cover_url'] as String?)?.trim();
      } catch (_) {}
    }

    final updateData = <String, dynamic>{
      'category_id': categoryId,
      'title': title.trim(),
      'content': content.trim(),
      'is_anonymous': isAnonymous,
      'status': isDraft ? 'draft' : 'published',
      if (hasNewCover) 'cover_url': normalizedCoverUrl,
      'updated_at': DateTime.now().toIso8601String(),
    };

    try {
      await client
          .from('stories')
          .update(updateData)
          .eq('id', storyId)
          .eq('user_id', user.id);
    } catch (e) {
      if (updateData.containsKey('cover_url') &&
          e.toString().contains('cover_url')) {
        updateData.remove('cover_url');
        await client
            .from('stories')
            .update(updateData)
            .eq('id', storyId)
            .eq('user_id', user.id);
      } else {
        rethrow;
      }
    }

    if (hasNewCover && updateData.containsKey('cover_url')) {
      CoverCache.set(storyId, normalizedCoverUrl);
      if (replacedCoverUrl != null &&
          replacedCoverUrl != normalizedCoverUrl) {
        await WrittleStorageCleanup.removeByUrl(client, replacedCoverUrl);
      }
    }
  }

  static final Set<String> _inMemoryReadCache = {};

  /// Records a unique view for a story.
  /// Strictly enforces: 1 account / 1 guest device = 1 read count per story.
  /// Returns `true` only if this is the first time this user/guest reads the story.
  Future<bool> recordUniqueStoryView(String storyId) async {
    final client = _supabase;
    final userId = client?.auth.currentUser?.id;
    final cacheKey = '${userId ?? "guest"}_$storyId';

    // 1. Fast in-memory deduplication check
    if (_inMemoryReadCache.contains(cacheKey)) {
      return false;
    }

    // 2. Persistent storage deduplication check via SharedPreferences
    try {
      final storageKey = 'writtle_read_stories_${userId ?? "guest"}';
      final prefs = await SharedPreferences.getInstance();
      final readStories =
          prefs.getStringList(storageKey)?.toSet() ?? <String>{};

      if (readStories.contains(storyId)) {
        _inMemoryReadCache.add(cacheKey);
        return false;
      }

      // Mark as read in memory and persistent storage
      _inMemoryReadCache.add(cacheKey);
      readStories.add(storyId);
      await prefs.setStringList(storageKey, readStories.toList());
    } catch (_) {
      _inMemoryReadCache.add(cacheKey);
    }

    // 3. Atomically increment in database for this new unique reader
    if (client != null) {
      try {
        await client
            .rpc('increment_story_views', params: {'story_id': storyId})
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // The counter is server-owned; a failed RPC must not be replaced by a
        // direct column update (views_count is no longer client-writable).
      }
    }

    return true;
  }

  /// Runs one remote write for a like/bookmark toggle and reports whether the
  /// server actually stored it.
  ///
  /// Returns `true` only when [write] completed. A server rejection (for
  /// example RLS `42501`) means the row was not stored, so the real state is
  /// reported as `false` instead of a phantom success. Failures where the
  /// server never answered (socket, timeout, token refresh) are re-thrown so
  /// callers keep the optimistic state and hand the intent to the offline sync
  /// queue.
  @visibleForTesting
  static Future<bool> awaitWriteOutcome(
    Future<void> Function() write,
    String label,
  ) async {
    try {
      await write();
      return true;
    } on PostgrestException catch (e) {
      debugPrint('[$label] write rejected by server (${e.code}): ${e.message}');
      return false;
    }
  }

  /// Toggles like on a story. Returns new isLiked state.
  Future<bool> toggleLike(String storyId) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) throw Exception('Please log in to like stories.');

    final existing = await client
        .from('likes')
        .select('id')
        .eq('story_id', storyId)
        .eq('user_id', user.id)
        .limit(1)
        .maybeSingle();

    if (existing != null) {
      await client
          .from('likes')
          .delete()
          .eq('story_id', storyId)
          .eq('user_id', user.id);
      return false;
    } else {
      return awaitWriteOutcome(
        () => client.from('likes').upsert(
          {
            'story_id': storyId,
            'user_id': user.id,
          },
          onConflict: 'story_id,user_id',
          ignoreDuplicates: true,
        ),
        'StoryRepository.toggleLike',
      );
    }
  }

  /// Toggles bookmark on a story. Returns new isBookmarked state.
  Future<bool> toggleBookmark(String storyId) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) throw Exception('Please log in to bookmark stories.');

    final existing = await client
        .from('bookmarks')
        .select('id')
        .eq('story_id', storyId)
        .eq('user_id', user.id)
        .limit(1)
        .maybeSingle();

    if (existing != null) {
      await client
          .from('bookmarks')
          .delete()
          .eq('story_id', storyId)
          .eq('user_id', user.id);
      return false;
    } else {
      return awaitWriteOutcome(
        () => client.from('bookmarks').upsert(
          {
            'story_id': storyId,
            'user_id': user.id,
          },
          onConflict: 'story_id,user_id',
          ignoreDuplicates: true,
        ),
        'StoryRepository.toggleBookmark',
      );
    }
  }

  /// Fetches stories bookmarked by current user.
  Future<List<StoryModel>> getBookmarkedStories() async {
    final client = _supabase;
    if (client == null) {
      return StoryOfflineCache.getCachedBookmarkedStories();
    }

    final user = client.auth.currentUser;
    if (user == null) {
      return StoryOfflineCache.getCachedBookmarkedStories();
    }

    try {
      final bookmarks = await client
          .from('bookmarks')
          .select('story_id')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 8));

      final storyIds = (bookmarks as List)
          .map((b) => b['story_id'] as String)
          .toList();
      if (storyIds.isEmpty) return [];

      List<dynamic> responseList = [];
      if (_publicStoriesViewAvailable) {
        try {
          final response = await client
              .from('public_stories_view')
              .select()
              .inFilter('id', storyIds)
              .timeout(const Duration(seconds: 8));
          responseList = response as List;
        } catch (e) {
          final errStr = e.toString().toLowerCase();
          debugPrint('[StoryRepository] Bookmarks view query notice: $e');
          if (errStr.contains('42p01') || errStr.contains('does not exist')) {
            _publicStoriesViewAvailable = false;
          }
          if (errStr.contains('socketexception') ||
              errStr.contains('host lookup') ||
              errStr.contains('timeoutexception') ||
              errStr.contains('connection refused')) {
            return [];
          }
        }
      }

      if (!_publicStoriesViewAvailable || responseList.isEmpty) {
        try {
          final allCategories = await getCategories();
          final categoryById = {for (final c in allCategories) c.id: c};

          final directRes = await client
              .from('public_stories_view')
              .select()
              .inFilter('id', storyIds)
              .timeout(const Duration(seconds: 8));

          final rawList = directRes as List;
          final nonAnonUserIds = rawList
              .where((item) => (item['is_anonymous'] as bool? ?? true) == false)
              .map((item) => item['user_id'] as String?)
              .where((uid) => uid != null && uid.isNotEmpty)
              .cast<String>()
              .toSet()
              .toList();

          final penNames = <String, String>{};
          final avatars = <String, String>{};
          if (nonAnonUserIds.isNotEmpty) {
            try {
              final profilesRes = await client
                  .from('profiles')
                  .select('id, pen_name, avatar_url')
                  .filter('id', 'in', nonAnonUserIds)
                  .timeout(const Duration(seconds: 5));
              for (final p in profilesRes as List) {
                final pid = p['id'] as String?;
                final pname = p['pen_name'] as String?;
                final pavatar = p['avatar_url'] as String?;
                if (pid != null) {
                  if (pname != null) penNames[pid] = pname;
                  if (pavatar != null) avatars[pid] = pavatar;
                }
              }
            } catch (_) {}
          }

          responseList = rawList.map((item) {
            final m = Map<String, dynamic>.from(item as Map<String, dynamic>);
            final cat = m['categories'] as Map<String, dynamic>?;
            final catId = m['category_id'] as String?;
            final resolvedCat = cat != null && cat['name'] != null
                ? CategoryModel.fromMap(cat)
                : (catId != null ? categoryById[catId] : null);

            final isAnon = m['is_anonymous'] as bool? ?? true;
            final uId = m['user_id'] as String?;
            m['category_name'] = resolvedCat?.name ?? 'Reflections';
            m['category_slug'] = resolvedCat?.slug ?? 'reflections';
            m['author_name'] = isAnon
                ? 'Anonymous'
                : (uId != null ? (penNames[uId] ?? 'Author') : 'Author');
            m['author_avatar_url'] = isAnon
                ? null
                : (uId != null ? avatars[uId] : null);
            return m;
          }).toList();
        } catch (_) {
          return [];
        }
      }

      final Map<String, int> likesCountMap = {};
      final Set<String> likedStoryIds = {};

      if (storyIds.isNotEmpty) {
        try {
          await Future.wait([
            () async {
              try {
                final likesRes = await client
                    .from('likes')
                    .select('story_id, user_id')
                    .inFilter('story_id', storyIds)
                    .timeout(const Duration(seconds: 5));
                for (final id in storyIds) {
                  likesCountMap[id] = 0;
                }
                for (final item in likesRes as List) {
                  final sId = item['story_id'] as String?;
                  final uId = item['user_id'] as String?;
                  if (sId != null) {
                    likesCountMap[sId] = (likesCountMap[sId] ?? 0) + 1;
                    if (uId == user.id) {
                      likedStoryIds.add(sId);
                    }
                  }
                }
              } catch (_) {}
            }(),
          ]).timeout(const Duration(seconds: 6));
        } catch (_) {}
      }

      // Ensure non-anonymous bookmarked stories have author avatars
      final bookmarkedAuthorsNeedingAvatar = responseList
          .where((item) {
            final m = item as Map<String, dynamic>;
            final isAnon = m['is_anonymous'] as bool? ?? true;
            final avatar =
                (m['author_avatar_url'] as String?) ??
                (m['avatar_url'] as String?);
            return !isAnon && (avatar == null || avatar.trim().isEmpty);
          })
          .map(
            (item) => (item as Map<String, dynamic>)['author_name'] as String?,
          )
          .where(
            (name) =>
                name != null &&
                name.isNotEmpty &&
                name != 'Anonymous' &&
                name != 'Author',
          )
          .cast<String>()
          .toSet()
          .toList();

      if (bookmarkedAuthorsNeedingAvatar.isNotEmpty) {
        try {
          final profilesRes = await client
              .from('profiles')
              .select('pen_name, avatar_url')
              .filter('pen_name', 'in', bookmarkedAuthorsNeedingAvatar)
              .timeout(const Duration(seconds: 4));
          final penNameToAvatar = <String, String>{};
          for (final p in profilesRes as List) {
            final pname = p['pen_name'] as String?;
            final pavatar = p['avatar_url'] as String?;
            if (pname != null && pavatar != null && pavatar.isNotEmpty) {
              penNameToAvatar[pname] = pavatar;
            }
          }
          if (penNameToAvatar.isNotEmpty) {
            for (final item in responseList) {
              final m = item as Map<String, dynamic>;
              final isAnon = m['is_anonymous'] as bool? ?? true;
              final pname = m['author_name'] as String?;
              if (!isAnon &&
                  pname != null &&
                  penNameToAvatar.containsKey(pname)) {
                if (m['author_avatar_url'] == null ||
                    (m['author_avatar_url'] as String).isEmpty) {
                  m['author_avatar_url'] = penNameToAvatar[pname];
                }
              }
            }
          }
        } catch (_) {}
      }

      final adminAuthorIds = await _loadAdminAuthorIds(client, responseList);

      return responseList
          .where((item) {
            final m = item as Map<String, dynamic>;
            final status = m['status'] as String?;
            final deletedAt = m['deleted_at'];
            if (deletedAt != null) return false;
            if (status != null && status != 'published') return false;
            return true;
          })
          .map((item) {
            final map = Map<String, dynamic>.from(item as Map<String, dynamic>);
            final storyId = map['id'] as String;
            map['author_is_admin'] =
                (map['is_anonymous'] as bool? ?? true) == false &&
                adminAuthorIds.contains(map['user_id']);
            map['likes_count'] =
                likesCountMap[storyId] ??
                (map['likes_count'] as num?)?.toInt() ??
                0;
            final isLiked = likedStoryIds.contains(storyId);
            return StoryModel.fromMap(
              map,
              isLiked: isLiked,
              isBookmarked: true,
            );
          })
          .where((story) => !story.isDeleted)
          .toList();
    } catch (e) {
      debugPrint('[StoryRepository.getBookmarkedStories] error: $e');
      return StoryOfflineCache.getCachedBookmarkedStories();
    }
  }

  /// Submits a report for a story.
  Future<void> reportStory(
    String storyId,
    String reason,
    String? details,
  ) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) throw Exception('Please log in to report.');

    try {
      await client.from('reports').insert({
        'story_id': storyId,
        'reporter_id': user.id,
        'reason': reason,
        'details': details?.trim(),
      });
    } on PostgrestException catch (e) {
      // 23505 = Postgres unique violation (unique_story_report)
      if (e.code == '23505' || e.message.contains('unique_story_report')) {
        throw Exception('You have already submitted a report for this story.');
      }
      // If RLS blocked SELECT returning on inserted row (42501)
      if (e.code == '42501' ||
          e.message.contains('row-level security') ||
          e.message.contains('violates row-level security')) {
        debugPrint(
          '[StoryRepository.reportStory] Notice: RLS SELECT restricted on reports, but insert succeeded.',
        );
        return;
      }
      rethrow;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('23505') || msg.contains('unique_story_report')) {
        throw Exception('You have already submitted a report for this story.');
      }
      if (msg.contains('row-level security') || msg.contains('42501')) {
        debugPrint(
          '[StoryRepository.reportStory] Notice: RLS SELECT restricted on reports, but insert succeeded.',
        );
        return;
      }
      rethrow;
    }
  }

  /// Fetches public published stories by a specific author
  Future<List<StoryModel>> getStoriesByAuthor(String authorId) async {
    final client = _supabase;
    if (client == null) return [];

    try {
      final response = await client
          .from('public_stories_view')
          .select()
          .eq('user_id', authorId)
          .order('published_at', ascending: false);

      final currentUserId = client.auth.currentUser?.id;
      final stories = <StoryModel>[];
      final storyList = response as List;
      final nonAnonStoryIds = storyList
          .where((item) => (item['is_anonymous'] as bool? ?? false) == false)
          .map((item) => item['id'] as String)
          .toList();

      final Map<String, int> likesCountMap = {};
      final Set<String> userLikedStoryIds = {};
      final Set<String> userBookmarkedStoryIds = {};

      if (nonAnonStoryIds.isNotEmpty) {
        await Future.wait([
          () async {
            try {
              final likesRes = await client
                  .from('likes')
                  .select('story_id, user_id')
                  .inFilter('story_id', nonAnonStoryIds);
              for (final id in nonAnonStoryIds) {
                likesCountMap[id] = 0;
              }
              for (final item in likesRes as List) {
                final sId = item['story_id'] as String?;
                final uId = item['user_id'] as String?;
                if (sId != null) {
                  likesCountMap[sId] = (likesCountMap[sId] ?? 0) + 1;
                  if (currentUserId != null && uId == currentUserId) {
                    userLikedStoryIds.add(sId);
                  }
                }
              }
            } catch (_) {}
          }(),
          if (currentUserId != null)
            () async {
              try {
                final bookmarksRes = await client
                    .from('bookmarks')
                    .select('story_id')
                    .eq('user_id', currentUserId)
                    .inFilter('story_id', nonAnonStoryIds);
                for (final item in bookmarksRes as List) {
                  final sId = item['story_id'] as String?;
                  if (sId != null) {
                    userBookmarkedStoryIds.add(sId);
                  }
                }
              } catch (_) {}
            }(),
        ]);
      }

      // Fetch author profile to get pen name and avatar
      String authorPenName = 'Author';
      String? authorAvatarUrl;
      var authorIsAdmin = false;
      try {
        final pRes = await client
            .from('profiles')
            .select('pen_name, avatar_url, role')
            .eq('id', authorId)
            .maybeSingle();
        if (pRes != null) {
          if (pRes['pen_name'] != null) {
            authorPenName = pRes['pen_name'] as String;
          }
          authorAvatarUrl = pRes['avatar_url'] as String?;
          authorIsAdmin = pRes['role'] == 'admin';
        }
      } catch (_) {}

      for (final item in storyList) {
        final map = item as Map<String, dynamic>;
        final isAnon = map['is_anonymous'] as bool? ?? false;

        // Honor pure anonymity
        if (isAnon) continue;

        final storyId = map['id'] as String;
        final isLiked = userLikedStoryIds.contains(storyId);
        final isBookmarked = userBookmarkedStoryIds.contains(storyId);
        final likesCount =
            likesCountMap[storyId] ??
            (map['likes_count'] as num?)?.toInt() ??
            0;

        final catName = map['category_name'] as String? ?? 'General';
        final catSlug = map['category_slug'] as String? ?? 'general';

        final dbCover = map['cover_url'] as String?;
        final resolvedCover = (dbCover != null && dbCover.trim().isNotEmpty)
            ? dbCover.trim()
            : CoverCache.get(storyId);

        stories.add(
          StoryModel(
            id: storyId,
            userId: authorId,
            categoryId: map['category_id'] as String,
            categoryName: catName,
            categorySlug: catSlug,
            title: map['title'] as String,
            content: map['content'] as String,
            isAnonymous: false,
            authorName: authorPenName,
            authorIsAdmin: authorIsAdmin,
            authorAvatarUrl: authorAvatarUrl,
            publishedAt: map['published_at'] != null
                ? DateTime.parse(map['published_at'] as String)
                : null,
            createdAt: DateTime.parse(map['created_at'] as String),
            viewsCount: (map['views_count'] as num?)?.toInt() ?? 0,
            likesCount: likesCount,
            isLiked: isLiked,
            isBookmarked: isBookmarked,
            coverUrl: resolvedCover,
          ),
        );
      }

      return stories;
    } catch (_) {
      return [];
    }
  }
}
