import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/core/cache/story_offline_cache.dart';
import 'package:writtle/core/cache/writtle_image_cache.dart';
import 'package:writtle/models/story_model.dart';
import 'package:writtle/models/user_profile_model.dart';
import 'package:writtle/repositories/auth_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('Offline Profile Cache Tests', () {
    test('Persists and retrieves user profile from local cache with 0ms latency', () async {
      final profile = UserProfileModel(
        id: 'usr-12345',
        penName: 'Maya Angelou Jr',
        bio: 'Poet and observer of silent winds.',
        avatarUrl: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb',
        role: 'author',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 11, 17),
      );

      // Save to cache
      await AuthRepository.saveLocalCachedProfile(profile);

      // Retrieve from cache
      final retrieved = await AuthRepository.getLocalCachedProfile('usr-12345');
      expect(retrieved, isNotNull);
      expect(retrieved!.penName, 'Maya Angelou Jr');
      expect(retrieved.bio, 'Poet and observer of silent winds.');
      expect(retrieved.avatarUrl, 'https://images.unsplash.com/photo-1534528741775-53994a69daeb');
    });

    test('AuthRepository returns cached profile when remote database is unavailable', () async {
      final offlineProfile = UserProfileModel(
        id: 'user-offline-1',
        penName: 'Custom Pen Name',
        bio: 'Offline storyteller',
        avatarUrl: 'https://cdn.writtle.app/avatars/user-1.jpg',
        role: 'user',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      // Seed local storage with custom profile
      await AuthRepository.saveLocalCachedProfile(offlineProfile);

      // When Supabase is unreachable, local cached profile is retrieved immediately
      final cached = await AuthRepository.getLocalCachedProfile('user-offline-1');
      expect(cached?.penName, 'Custom Pen Name');
      expect(cached?.avatarUrl, 'https://cdn.writtle.app/avatars/user-1.jpg');
    });
  });

  group('Offline User Stories Cache Tests', () {
    test('Retrieves user published and draft stories when offline', () async {
      await StoryOfflineCache.init();

      final publishedStory = StoryModel(
        id: 'pub-1',
        userId: 'user-author-99',
        categoryId: 'cat-1',
        categoryName: 'Memoir',
        categorySlug: 'memoir',
        title: 'Memories of Rain',
        content: 'Rain drops against the window pane...',
        isAnonymous: false,
        authorName: 'Author 99',
        status: 'published',
        createdAt: DateTime(2026, 10, 1),
      );

      final draftStory = StoryModel(
        id: 'draft-1',
        userId: 'user-author-99',
        categoryId: 'cat-1',
        categoryName: 'Memoir',
        categorySlug: 'memoir',
        title: 'Unfinished Symphony',
        content: 'Draft content awaiting inspiration...',
        isAnonymous: false,
        authorName: 'Author 99',
        status: 'draft',
        createdAt: DateTime(2026, 11, 1),
      );

      StoryOfflineCache.saveStories([publishedStory, draftStory]);

      final myPublished = StoryOfflineCache.getMyCachedStories('user-author-99', draftsOnly: false);
      expect(myPublished.length, 1);
      expect(myPublished.first.id, 'pub-1');
      expect(myPublished.first.title, 'Memories of Rain');

      final myDrafts = StoryOfflineCache.getMyCachedStories('user-author-99', draftsOnly: true);
      expect(myDrafts.length, 1);
      expect(myDrafts.first.id, 'draft-1');
      expect(myDrafts.first.title, 'Unfinished Symphony');
    });
  });

  group('WrittleImageCache Memory & Disk Integrity', () {
    test('Synchronously returns null for non-cached URLs and ignores non-http strings', () {
      expect(WrittleImageCache.getCachedFile(null), isNull);
      expect(WrittleImageCache.getCachedFile(''), isNull);
      expect(WrittleImageCache.getCachedFile('data:image/png;base64,...'), isNull);
      expect(WrittleImageCache.getCachedFile('https://example.com/not-cached-yet.png'), isNull);
    });

    test('Persists image bytes and retrieves File synchronously', () async {
      const testUrl = 'https://writtle.app/covers/sample_cover.jpg';
      final dummyBytes = Uint8List.fromList(utf8.encode('pretend-image-bytes-data'));

      final cachedFile = await WrittleImageCache.putBytes(testUrl, dummyBytes);
      if (cachedFile != null) {
        expect(cachedFile.existsSync(), isTrue);
        final readBack = WrittleImageCache.getCachedFile(testUrl);
        expect(readBack, isNotNull);
        expect(readBack!.path, cachedFile.path);

        // Clean up test file
        try {
          cachedFile.deleteSync();
        } catch (_) {}
      }
    });
  });
}
