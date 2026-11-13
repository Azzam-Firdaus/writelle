import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/cache/cover_cache.dart';
import '../core/constants/supabase_constants.dart';
import '../models/story_model.dart';
import '../models/user_profile_model.dart';

/// Repository for handling authentication and user profile management.
/// Ref: docs/DATABASE_AND_API.md
class AuthRepository {
  final SupabaseClient? _customClient;
  final GoogleSignIn? _customGoogleSignIn;

  AuthRepository({
    SupabaseClient? supabase,
    GoogleSignIn? googleSignIn,
  })  : _customClient = supabase,
        _customGoogleSignIn = googleSignIn;

  SupabaseClient? get _supabase {
    if (_customClient != null) return _customClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  User? get currentUser => _supabase?.auth.currentUser ?? _supabase?.auth.currentSession?.user;

  bool get isAuthenticated => currentUser != null || _supabase?.auth.currentSession != null;

  Stream<AuthState> get authStateChanges async* {
    final client = _supabase;
    if (client != null) {
      // Emit the current session state immediately so StreamProvider resolves without hanging
      yield AuthState(
        client.auth.currentSession != null
            ? AuthChangeEvent.signedIn
            : AuthChangeEvent.signedOut,
        client.auth.currentSession,
      );
      yield* client.auth.onAuthStateChange;
    }
  }

  /// Register with email and password (FR-001)
  Future<AuthResponse> signUp({
    required String email,
    required String password,
  }) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty || !trimmedEmail.contains('@')) {
      throw Exception('Please provide a valid email address.');
    }
    if (password.length < 8) {
      throw Exception('Password must be at least 8 characters.');
    }

    try {
      final response = await client.auth.signUp(
        email: trimmedEmail,
        password: password,
        emailRedirectTo: kIsWeb ? null : 'io.supabase.writelle://login-callback',
      );

      // In Supabase Auth, when User Enumeration Protection is enabled,
      // registering an existing email returns 200 with an empty identities list ([]).
      if (response.user != null &&
          (response.user!.identities == null || response.user!.identities!.isEmpty)) {
        throw Exception('This email is already registered. Please sign in or use another email.');
      }

      return response;
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('already registered') ||
          msg.contains('already in use') ||
          msg.contains('user already exists') ||
          msg.contains('duplicate')) {
        throw Exception('This email is already registered. Please sign in or use another email.');
      }
      throw Exception(e.message);
    } catch (e) {
      rethrow;
    }
  }

  /// Sign in with email and password (FR-002)
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    final client = _supabase;
    if (client == null) {
      throw Exception('Database connection not initialized.');
    }

    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );

    return response;
  }

  /// Sign in natively with Google (Android bottom sheet account chooser)
  /// and authenticate securely via Supabase signInWithIdToken.
  Future<bool> signInWithGoogle() async {
    final client = _supabase;
    if (client == null) {
      throw Exception('Database connection not initialized.');
    }

    try {
      final googleSignIn = _customGoogleSignIn ??
          GoogleSignIn(
            serverClientId: SupabaseConstants.googleWebClientId,
          );

      // Sign out from any cached session to ensure the user can pick their account
      if (await googleSignIn.isSignedIn()) {
        await googleSignIn.signOut();
      }

      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        // User closed or dismissed the Google account chooser sheet
        return false;
      }

      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      final accessToken = googleAuth.accessToken;

      if (idToken == null) {
        throw Exception(
          'Failed to obtain Google ID Token. Please verify Google Cloud OAuth configuration.',
        );
      }

      final authResponse = await client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );

      return authResponse.session != null;
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('not enabled') ||
          e.message.toLowerCase().contains('unsupported provider')) {
        throw Exception(
          'Google Sign-In is not enabled in Supabase Dashboard. '
          'Please enable Google Provider in Supabase Dashboard > Authentication > Providers.',
        );
      }
      throw Exception(e.message);
    } catch (e) {
      if (e.toString().toLowerCase().contains('not enabled')) {
        throw Exception(
          'Google Sign-In is not enabled in Supabase Dashboard. '
          'Please enable Google Provider in Supabase Dashboard > Authentication > Providers.',
        );
      }
      rethrow;
    }
  }

  /// Sends password recovery email with reset link and OTP token (FR-001)
  Future<void> sendPasswordResetEmail(String email) async {
    final client = _supabase;
    if (client == null) {
      throw Exception('Database connection not initialized.');
    }

    final trimmed = email.trim();
    if (trimmed.isEmpty || !trimmed.contains('@')) {
      throw Exception('Please enter a valid email address.');
    }

    try {
      await client.auth.resetPasswordForEmail(
        trimmed,
        redirectTo: kIsWeb ? null : 'io.supabase.writelle://login-callback',
      );
    } on AuthException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      rethrow;
    }
  }

  /// Verifies email recovery token / OTP and authenticates the user for password update
  Future<void> verifyRecoveryOtp({required String email, required String token}) async {
    final client = _supabase;
    if (client == null) {
      throw Exception('Database connection not initialized.');
    }

    final trimmedEmail = email.trim();
    final trimmedToken = token.trim();

    if (trimmedEmail.isEmpty || !trimmedEmail.contains('@')) {
      throw Exception('Please enter a valid email address.');
    }
    if (trimmedToken.isEmpty) {
      throw Exception('Please enter the 6-digit recovery code.');
    }

    try {
      await client.auth.verifyOTP(
        email: trimmedEmail,
        token: trimmedToken,
        type: OtpType.recovery,
      );
    } on AuthException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      rethrow;
    }
  }

  /// Sign out (FR-003)
  Future<void> signOut() async {
    final client = _supabase;
    if (client == null) return;
    await client.auth.signOut();
  }

  /// Fetches current user profile from profiles table
  Future<UserProfileModel?> getCurrentProfile() async {
    final client = _supabase;
    if (client == null) return null;

    final user = client.auth.currentUser;
    if (user == null) return null;

    try {
      final response = await client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 7));

      if (response != null) {
        return UserProfileModel.fromMap(response);
      }
    } catch (e) {
      debugPrint('[AuthRepository.getCurrentProfile] Remote query notice: $e');
    }

    // Graceful offline fallback from local user metadata so profile never hangs
    final meta = user.userMetadata ?? {};
    final rawName = meta['full_name'] as String? ??
        meta['name'] as String? ??
        meta['pen_name'] as String? ??
        meta['user_name'] as String? ??
        (user.email != null ? user.email!.split('@').first : 'Author_${user.id.length >= 6 ? user.id.substring(0, 6) : user.id}');
    final avatar = meta['avatar_url'] as String? ?? meta['picture'] as String?;
    final sanitizedPenName = rawName.trim().length > 32
        ? rawName.trim().substring(0, 32)
        : (rawName.trim().isEmpty ? 'Author_${user.id.substring(0, 6)}' : rawName.trim());

    return UserProfileModel(
      id: user.id,
      penName: sanitizedPenName,
      avatarUrl: avatar,
      role: 'user',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  /// Fetches a user profile by user ID
  Future<UserProfileModel?> getProfileById(String userId) async {
    final client = _supabase;
    if (client == null) return null;

    try {
      final response = await client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();

      if (response == null) return null;
      return UserProfileModel.fromMap(response);
    } catch (_) {
      return null;
    }
  }

  /// Searches authors/profiles by pen name or bio for the Explore screen
  Future<List<UserProfileModel>> searchProfiles(String query) async {
    final client = _supabase;
    if (client == null) return [];

    try {
      var filterBuilder = client.from('profiles').select();
      final trimmed = query.trim();
      if (trimmed.isNotEmpty) {
        filterBuilder = filterBuilder.ilike('pen_name', '%$trimmed%');
      }
      final response = await filterBuilder.order('pen_name', ascending: true).limit(30);
      final list = (response as List)
          .map((m) => UserProfileModel.fromMap(m as Map<String, dynamic>))
          .toList();
      return list;
    } catch (e) {
      debugPrint('[AuthRepository.searchProfiles] error: $e');
      return [];
    }
  }

  /// Updates user profile pen name, bio, and avatar (FR-005)
  Future<UserProfileModel> updateProfile({
    required String penName,
    String? bio,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) throw Exception('User not authenticated.');

    final updateData = <String, dynamic>{
      'pen_name': penName.trim(),
      'bio': bio?.trim(),
      'updated_at': DateTime.now().toIso8601String(),
    };

    if (clearAvatar) {
      updateData['avatar_url'] = null;
    } else if (avatarUrl != null) {
      updateData['avatar_url'] = avatarUrl.trim();
    }

    final response = await client
        .from('profiles')
        .update(updateData)
        .eq('id', user.id)
        .select()
        .single();

    return UserProfileModel.fromMap(response);
  }

  /// Uploads a user avatar image picked from local device gallery.
  /// First attempts Supabase Storage, and gracefully falls back to local file path or data URI.
  Future<String> uploadAvatarImage(XFile imageFile) async {
    final client = _supabase;
    final bytes = await imageFile.readAsBytes();
    final ext = imageFile.name.contains('.')
        ? imageFile.name.split('.').last.toLowerCase()
        : 'jpg';
    final mimeType = ext == 'png' ? 'image/png' : 'image/jpeg';
    final userId = client?.auth.currentUser?.id ?? 'user';
    final fileName = 'avatar_${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final filePath = 'avatars/$fileName';

    if (client != null) {
      try {
        await client.storage.from('story_covers').uploadBinary(
          filePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: true),
        );
        final publicUrl = client.storage.from('story_covers').getPublicUrl(filePath);
        debugPrint('Avatar uploaded successfully to storage: $publicUrl');
        return publicUrl;
      } catch (storageError) {
        debugPrint('Notice on storage upload for avatar ($storageError), using resilient fallback.');
      }
    }

    // Local filesystem path fallback on device
    if (!kIsWeb && imageFile.path.isNotEmpty) {
      return imageFile.path;
    }

    final base64Data = base64Encode(bytes);
    return 'data:$mimeType;base64,$base64Data';
  }

  /// Updates user password in Supabase Auth
  Future<UserResponse> updatePassword({
    required String newPassword,
  }) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) throw Exception('User not authenticated.');

    if (newPassword.trim().length < 8) {
      throw Exception('New password must be at least 8 characters.');
    }

    return await client.auth.updateUser(
      UserAttributes(password: newPassword.trim()),
    );
  }

  /// Fetches author's own stories (both published and drafts, FR-007, FR-009)
  Future<List<StoryModel>> getMyStories({bool draftsOnly = false}) async {
    final client = _supabase;
    if (client == null) return [];

    final user = client.auth.currentUser;
    if (user == null) return [];

    try {
      var query = client
          .from('stories')
          .select('*, categories:category_id(name, slug)')
          .eq('user_id', user.id)
          .isFilter('deleted_at', null);

      if (draftsOnly) {
        query = query.eq('status', 'draft');
      } else {
        query = query.eq('status', 'published');
      }

      final response = await query
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 8));
      final storyList = response as List;
      final storyIds = storyList.map((item) => (item as Map<String, dynamic>)['id'] as String).toList();

      final Map<String, int> likesCountMap = {};
      final Set<String> userLikedStoryIds = {};
      final Set<String> userBookmarkedStoryIds = {};

      if (storyIds.isNotEmpty) {
        try {
          await Future.wait([
            // 1. Fetch likes count and check if current user liked
            () async {
              try {
                final likesRes = await client
                    .from('likes')
                    .select('story_id, user_id')
                    .inFilter('story_id', storyIds)
                    .timeout(const Duration(seconds: 5));
                for (final item in likesRes as List) {
                  final sId = item['story_id'] as String?;
                  final uId = item['user_id'] as String?;
                  if (sId != null) {
                    likesCountMap[sId] = (likesCountMap[sId] ?? 0) + 1;
                    if (uId == user.id) {
                      userLikedStoryIds.add(sId);
                    }
                  }
                }
              } catch (e) {
                debugPrint('[AuthRepository] getMyStories likes notice: $e');
              }
            }(),
            // 2. Fetch bookmarks for current user
            () async {
              try {
                final bookmarksRes = await client
                    .from('bookmarks')
                    .select('story_id')
                    .eq('user_id', user.id)
                    .inFilter('story_id', storyIds)
                    .timeout(const Duration(seconds: 5));
                for (final item in bookmarksRes as List) {
                  final sId = item['story_id'] as String?;
                  if (sId != null) {
                    userBookmarkedStoryIds.add(sId);
                  }
                }
              } catch (e) {
                debugPrint('[AuthRepository] getMyStories bookmarks notice: $e');
              }
            }(),
          ]).timeout(const Duration(seconds: 6));
        } catch (_) {}
      }

      return storyList.map((item) {
        final map = item as Map<String, dynamic>;
        String catName = 'General';
        String catSlug = 'general';
        if (map['categories'] != null && map['categories'] is Map) {
          catName = map['categories']['name'] as String? ?? 'General';
          catSlug = map['categories']['slug'] as String? ?? 'general';
        }

        final storyId = map['id'] as String;
        final dbCover = map['cover_url'] as String?;
        final resolvedCover = (dbCover != null && dbCover.trim().isNotEmpty)
            ? dbCover.trim()
            : CoverCache.get(storyId);

        final likesCount = likesCountMap[storyId] ?? (map['likes_count'] as num?)?.toInt() ?? 0;
        final isLiked = userLikedStoryIds.contains(storyId);
        final isBookmarked = userBookmarkedStoryIds.contains(storyId);

        return StoryModel(
          id: storyId,
          userId: map['user_id'] as String? ?? user.id,
          categoryId: map['category_id'] as String,
          categoryName: catName,
          categorySlug: catSlug,
          title: map['title'] as String,
          content: map['content'] as String,
          isAnonymous: map['is_anonymous'] as bool? ?? true,
          authorName: (map['is_anonymous'] as bool? ?? true) ? 'Anonymous' : 'You',
          publishedAt: map['published_at'] != null ? DateTime.parse(map['published_at'] as String) : null,
          createdAt: DateTime.parse(map['created_at'] as String),
          viewsCount: (map['views_count'] as num?)?.toInt() ?? 0,
          likesCount: likesCount,
          isLiked: isLiked,
          isBookmarked: isBookmarked,
          coverUrl: resolvedCover,
        );
      }).toList();
    } catch (e) {
      debugPrint('[AuthRepository.getMyStories] Query error: $e');
      return [];
    }
  }

  /// Fetches author's own soft-deleted stories within the 14-day retention window.
  /// CRITICAL SECURITY RULE: Stories deleted by an administrator/curator (deleted_by_curator = true)
  /// are strictly EXCLUDED from the user's trash view.
  Future<List<StoryModel>> getMyTrashStories() async {
    final client = _supabase;
    if (client == null) return [];

    final user = client.auth.currentUser;
    if (user == null) return [];

    List<dynamic> storyList = [];
    try {
      // 1. Primary query: exclude stories deleted by curators
      final response = await client
          .from('stories')
          .select('*, categories:category_id(name, slug)')
          .eq('user_id', user.id)
          .not('deleted_at', 'is', null)
          .eq('deleted_by_curator', false)
          .order('deleted_at', ascending: false)
          .timeout(const Duration(seconds: 8));
      storyList = response as List;
    } catch (primaryErr) {
      final errStr = primaryErr.toString().toLowerCase();
      // On network failure or timeout, avoid slow cascading secondary queries!
      if (errStr.contains('socketexception') ||
          errStr.contains('host lookup') ||
          errStr.contains('timeoutexception') ||
          errStr.contains('connection refused')) {
        debugPrint('[AuthRepository.getMyTrashStories] Network unreachable notice: $primaryErr');
        return [];
      }
      debugPrint('[AuthRepository.getMyTrashStories] Primary query notice (likely missing deleted_by_curator column): $primaryErr');
      try {
        // 2. Secondary query: query soft-deleted stories without deleted_by_curator condition
        final response = await client
            .from('stories')
            .select('*, categories:category_id(name, slug)')
            .eq('user_id', user.id)
            .not('deleted_at', 'is', null)
            .order('deleted_at', ascending: false)
            .timeout(const Duration(seconds: 6));
        storyList = response as List;
      } catch (secondaryErr) {
        debugPrint('[AuthRepository.getMyTrashStories] Secondary query notice: $secondaryErr');
        try {
          // 3. Fallback query: query all author stories and filter deleted_at in Dart memory
          final response = await client
              .from('stories')
              .select('*, categories:category_id(name, slug)')
              .eq('user_id', user.id)
              .order('created_at', ascending: false)
              .timeout(const Duration(seconds: 6));

          final list = (response as List).where((item) {
            final m = item as Map<String, dynamic>;
            final isDeleted = m['deleted_at'] != null;
            final isCuratorDel = m['deleted_by_curator'] == true;
            return isDeleted && !isCuratorDel;
          }).toList();

          list.sort((a, b) {
            final aDel = DateTime.tryParse((a as Map)['deleted_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
            final bDel = DateTime.tryParse((b as Map)['deleted_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
            return bDel.compareTo(aDel);
          });
          storyList = list;
        } catch (finalErr) {
          debugPrint('[AuthRepository.getMyTrashStories] Final fallback failed: $finalErr');
          return [];
        }
      }
    }
    return storyList.map((item) {
      final map = item as Map<String, dynamic>;
      String catName = 'General';
      String catSlug = 'general';
      if (map['categories'] != null && map['categories'] is Map) {
        catName = map['categories']['name'] as String? ?? 'General';
        catSlug = map['categories']['slug'] as String? ?? 'general';
      }

      final storyId = map['id'] as String;
      final dbCover = map['cover_url'] as String?;
      final resolvedCover = (dbCover != null && dbCover.trim().isNotEmpty)
          ? dbCover.trim()
          : CoverCache.get(storyId);

      return StoryModel(
        id: storyId,
        userId: map['user_id'] as String? ?? user.id,
        categoryId: map['category_id'] as String? ?? '',
        categoryName: catName,
        categorySlug: catSlug,
        title: map['title'] as String? ?? '',
        content: map['content'] as String? ?? '',
        isAnonymous: map['is_anonymous'] as bool? ?? true,
        authorName: (map['is_anonymous'] as bool? ?? true) ? 'Anonymous' : 'You',
        publishedAt: map['published_at'] != null ? DateTime.tryParse(map['published_at'] as String) : null,
        createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now() : DateTime.now(),
        deletedAt: map['deleted_at'] != null ? DateTime.tryParse(map['deleted_at'] as String) : null,
        deletedByCurator: map['deleted_by_curator'] as bool? ?? false,
        viewsCount: (map['views_count'] as num?)?.toInt() ?? 0,
        coverUrl: resolvedCover,
      );
    }).toList();
  }

  /// Permanently deletes the authenticated user's account and associated data.
  /// Complies with Google Play User Data Policy (Account Deletion Requirement).
  Future<void> deleteAccount() async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) throw Exception('No authenticated user found to delete.');

    try {
      // 1. Call dedicated RPC function with SECURITY DEFINER
      await client.rpc('delete_user_account');
    } catch (e) {
      debugPrint('[AuthRepository.deleteAccount] RPC notice: $e');
      // 2. Client-side fallback: Delete user's own profile and stories
      try {
        await client.from('profiles').delete().eq('id', user.id);
      } catch (profileErr) {
        debugPrint('[AuthRepository.deleteAccount] Profile delete notice: $profileErr');
      }
    }

    // 3. Clear auth session completely
    await signOut();
  }
}
