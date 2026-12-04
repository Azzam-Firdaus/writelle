import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/cache/cover_cache.dart';
import '../core/cache/story_offline_cache.dart';
import '../core/cache/writtle_image_cache.dart';
import '../core/constants/supabase_constants.dart';
import '../core/services/storage_cleanup.dart';
import '../models/story_model.dart';
import '../models/user_profile_model.dart';

/// Repository for handling authentication and user profile management.
/// Ref: docs/technical/DATABASE_AND_API.md
class AuthRepository {
  final SupabaseClient? _customClient;
  final GoogleSignIn? _customGoogleSignIn;

  AuthRepository({SupabaseClient? supabase, GoogleSignIn? googleSignIn})
    : _customClient = supabase,
      _customGoogleSignIn = googleSignIn;

  SupabaseClient? get _supabase {
    if (_customClient != null) return _customClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  User? get currentUser =>
      _supabase?.auth.currentUser ?? _supabase?.auth.currentSession?.user;

  bool get isAuthenticated =>
      currentUser != null || _supabase?.auth.currentSession != null;

  /// Whether the signed-in account can change its password in-app.
  /// Google-only accounts have no email/password credential to update, so
  /// the Change Password entry is hidden for them.
  bool get canChangePassword {
    final user = currentUser;
    if (user == null) return false;

    final providers = user.appMetadata['providers'];
    if (providers is List && providers.isNotEmpty) {
      return providers.contains('email');
    }

    final identities = user.identities;
    if (identities != null && identities.isNotEmpty) {
      return identities.any((identity) => identity.provider == 'email');
    }

    return user.appMetadata['provider'] == 'email';
  }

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
    String? penName,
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

    final trimmedPenName = penName?.trim();
    final hasPenName = trimmedPenName != null && trimmedPenName.isNotEmpty;

    try {
      final response = await client.auth.signUp(
        email: trimmedEmail,
        password: password,
        emailRedirectTo: kIsWeb
            ? null
            : 'io.supabase.writelle://login-callback',
        // Stored immediately so the profile keeps the chosen moniker even when
        // Supabase requires email confirmation (no session yet to update it).
        data: hasPenName
            ? {'pen_name': trimmedPenName, 'full_name': trimmedPenName}
            : null,
      );

      // In Supabase Auth, when User Enumeration Protection is enabled,
      // registering an existing email returns 200 with an empty identities list ([]).
      if (response.user != null &&
          (response.user!.identities == null ||
              response.user!.identities!.isEmpty)) {
        throw Exception(
          'This email is already registered. Please sign in or use another email.',
        );
      }

      return response;
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('already registered') ||
          msg.contains('already in use') ||
          msg.contains('user already exists') ||
          msg.contains('duplicate')) {
        throw Exception(
          'This email is already registered. Please sign in or use another email.',
        );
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
      final googleSignIn =
          _customGoogleSignIn ??
          GoogleSignIn(
            clientId: kIsWeb ? SupabaseConstants.googleWebClientId : null,
            serverClientId: kIsWeb ? null : SupabaseConstants.googleWebClientId,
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
  Future<void> verifyRecoveryOtp({
    required String email,
    required String token,
  }) async {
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

  static String? _cachedUserId;
  static const String _cachedUserIdKey = 'writtle_last_auth_user_id';

  /// Preloads cached auth user ID from persistent storage for offline cold-start resilience.
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _cachedUserId = prefs.getString(_cachedUserIdKey);
    } catch (_) {}
  }

  /// Returns cached user ID for offline session support.
  String? get cachedUserId => _cachedUserId;

  static Future<void> persistCachedUserId(String? userId) async {
    _cachedUserId = userId;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (userId != null && userId.isNotEmpty) {
        await prefs.setString(_cachedUserIdKey, userId);
      } else {
        await prefs.remove(_cachedUserIdKey);
      }
    } catch (_) {}
  }

  /// Sign out (FR-003)
  Future<void> signOut() async {
    await persistCachedUserId(null);
    final client = _supabase;
    if (client == null) return;
    await client.auth.signOut();
  }

  static final Map<String, UserProfileModel> _localProfileCache = {};
  static const String _profileCachePrefix = 'writtle_profile_cached_';

  /// Saves user profile to local memory and persistent SharedPreferences cache.
  static Future<void> saveLocalCachedProfile(UserProfileModel profile) async {
    _localProfileCache[profile.id] = profile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_profileCachePrefix${profile.id}',
        jsonEncode(profile.toMap()),
      );
    } catch (_) {}
  }

  /// Retrieves user profile from memory or persistent disk cache.
  static Future<UserProfileModel?> getLocalCachedProfile(String userId) async {
    if (_localProfileCache.containsKey(userId)) {
      return _localProfileCache[userId];
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString('$_profileCachePrefix$userId');
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final profile = UserProfileModel.fromMap(
          jsonDecode(jsonStr) as Map<String, dynamic>,
        );
        _localProfileCache[userId] = profile;
        return profile;
      }
    } catch (_) {}
    return null;
  }

  /// Fetches current user profile from profiles table, with instant local cache-first fallback
  Future<UserProfileModel?> getCurrentProfile() async {
    final client = _supabase;
    if (client == null) {
      if (_cachedUserId != null) {
        return await getLocalCachedProfile(_cachedUserId!);
      }
      return null;
    }

    final user = client.auth.currentUser;
    final effectiveId = user?.id ?? _cachedUserId;
    if (effectiveId == null) return null;

    if (user != null) {
      persistCachedUserId(user.id);
    }

    // 1. Instant local disk/memory cache retrieval (0ms latency for offline mode)
    final localCached = await getLocalCachedProfile(effectiveId);

    // If client is offline, return cached profile immediately
    if (user == null) {
      return localCached;
    }

    try {
      final response = await client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));

      if (response != null) {
        final profile = UserProfileModel.fromMap(response);
        // Repair legacy placeholder names so a new identity follows the Google
        // display name or the email account name instead of `Author_xxxxxx`.
        final healedProfile = await _healPlaceholderPenName(profile, user);
        final effectiveProfile = healedProfile ?? profile;
        // Persist fresh profile to disk cache
        await saveLocalCachedProfile(effectiveProfile);
        // Pre-cache avatar in background if present
        final avatarUrl = effectiveProfile.avatarUrl;
        if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
          WrittleImageCache.fetchAndCache(avatarUrl.trim());
        }
        return effectiveProfile;
      }
    } catch (e) {
      debugPrint('[AuthRepository.getCurrentProfile] Remote query notice: $e');
    }

    // 2. If remote query failed (offline / timeout) but we have a saved local profile, return it!
    // This prevents falling back to the raw Google OAuth name/avatar when offline.
    if (localCached != null) {
      return localCached;
    }

    // 3. Graceful fallback from local user metadata only for brand new accounts with no saved profile yet
    final meta = user.userMetadata ?? {};
    final rawName =
        meta['full_name'] as String? ??
        meta['name'] as String? ??
        meta['pen_name'] as String? ??
        meta['user_name'] as String? ??
        (user.email != null
            ? user.email!.split('@').first
            : 'Author_${user.id.length >= 6 ? user.id.substring(0, 6) : user.id}');
    final avatar = meta['avatar_url'] as String? ?? meta['picture'] as String?;
    final sanitizedPenName = rawName.trim().length > 32
        ? rawName.trim().substring(0, 32)
        : (rawName.trim().isEmpty
              ? 'Author_${user.id.substring(0, 6)}'
              : rawName.trim());

    final fallbackProfile = UserProfileModel(
      id: user.id,
      penName: sanitizedPenName,
      avatarUrl: avatar,
      role: 'user',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await saveLocalCachedProfile(fallbackProfile);
    if (avatar != null && avatar.trim().isNotEmpty) {
      WrittleImageCache.fetchAndCache(avatar.trim());
    }
    return fallbackProfile;
  }

  static final RegExp _placeholderPenNamePattern = RegExp(
    r'^Author_[A-Za-z0-9]{6}$',
  );

  /// Derives the default identity from the provider used to sign in:
  /// Google display name first, then the local part of the email address.
  String? _deriveDefaultPenName(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final metaName =
        meta['full_name'] ??
        meta['name'] ??
        meta['user_name'] ??
        meta['pen_name'];
    final email = user.email;
    final raw = (metaName is String && metaName.trim().isNotEmpty)
        ? metaName.trim()
        : (email != null && email.contains('@')
              ? email.split('@').first.trim()
              : null);
    if (raw == null || raw.isEmpty) return null;
    return raw.length > 24 ? raw.substring(0, 24) : raw;
  }

  /// Replaces legacy placeholder pen names with the provider-derived default.
  /// User-chosen names are never overwritten.
  Future<UserProfileModel?> _healPlaceholderPenName(
    UserProfileModel profile,
    User user,
  ) async {
    final client = _supabase;
    if (client == null) return null;

    final currentName = profile.penName.trim();
    final isPlaceholder =
        currentName.isEmpty ||
        currentName == 'Anonymous Writer' ||
        _placeholderPenNamePattern.hasMatch(currentName);
    if (!isPlaceholder) return null;

    final derivedName = _deriveDefaultPenName(user);
    if (derivedName == null || derivedName == currentName) return null;

    Future<UserProfileModel?> applyPenName(String penName) async {
      try {
        final response = await client
            .from('profiles')
            .update({
              'pen_name': penName,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', profile.id)
            .select()
            .single();
        return UserProfileModel.fromMap(response);
      } catch (_) {
        return null;
      }
    }

    final healed = await applyPenName(derivedName);
    if (healed != null) return healed;

    // Collision with an existing pen name: keep it recognisable and unique.
    final base = derivedName.length > 20
        ? derivedName.substring(0, 20)
        : derivedName;
    final suffix = profile.id.length >= 6
        ? profile.id.substring(0, 6)
        : profile.id;
    return applyPenName('${base}_$suffix');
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
      final response = await filterBuilder
          .order('pen_name', ascending: true)
          .limit(30);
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

    final replacingAvatar =
        clearAvatar || (avatarUrl != null && avatarUrl.trim().isNotEmpty);
    String? previousAvatarUrl;
    if (replacingAvatar) {
      try {
        final existing = await client
            .from('profiles')
            .select('avatar_url')
            .eq('id', user.id)
            .maybeSingle();
        previousAvatarUrl = (existing?['avatar_url'] as String?)?.trim();
      } catch (_) {}
    }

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

    final updatedProfile = UserProfileModel.fromMap(response);
    if (replacingAvatar &&
        previousAvatarUrl != null &&
        previousAvatarUrl != updatedProfile.avatarUrl) {
      await WrittleStorageCleanup.removeByUrl(client, previousAvatarUrl);
    }
    await saveLocalCachedProfile(updatedProfile);
    if (updatedProfile.avatarUrl != null &&
        updatedProfile.avatarUrl!.trim().isNotEmpty) {
      WrittleImageCache.fetchAndCache(updatedProfile.avatarUrl!.trim());
    }

    return updatedProfile;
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
    final fileName =
        'avatar_${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final filePath = 'avatars/$fileName';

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
        debugPrint('Avatar uploaded successfully to storage: $publicUrl');
        return publicUrl;
      } catch (storageError) {
        debugPrint(
          'Notice on storage upload for avatar ($storageError), using resilient fallback.',
        );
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
  Future<UserResponse> updatePassword({required String newPassword}) async {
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

  /// Updates user email in Supabase Auth (triggers verification email to new address)
  Future<UserResponse> updateEmail({required String newEmail}) async {
    final client = _supabase;
    if (client == null) throw Exception('Database connection not initialized.');

    final user = client.auth.currentUser;
    if (user == null) throw Exception('User not authenticated.');

    final trimmedEmail = newEmail.trim();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailRegex.hasMatch(trimmedEmail)) {
      throw Exception('Please enter a valid email address.');
    }

    if (user.email != null &&
        user.email!.trim().toLowerCase() == trimmedEmail.toLowerCase()) {
      throw Exception('New email must be different from your current email.');
    }

    return await client.auth.updateUser(
      UserAttributes(email: trimmedEmail),
    );
  }

  /// Fetches author's own stories (both published and drafts, FR-007, FR-009)
  Future<List<StoryModel>> getMyStories({bool draftsOnly = false}) async {
    final client = _supabase;
    final user = client?.auth.currentUser;
    final effectiveUserId = user?.id ?? _cachedUserId;
    if (effectiveUserId == null) return [];

    if (client == null || user == null) {
      return StoryOfflineCache.getMyCachedStories(
        effectiveUserId,
        draftsOnly: draftsOnly,
      );
    }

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
      final storyIds = storyList
          .map((item) => (item as Map<String, dynamic>)['id'] as String)
          .toList();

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
                for (final id in storyIds) {
                  likesCountMap[id] = 0;
                }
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
                debugPrint(
                  '[AuthRepository] getMyStories bookmarks notice: $e',
                );
              }
            }(),
          ]).timeout(const Duration(seconds: 6));
        } catch (_) {}
      }

      // Fetch author profile (avatar) to attach to non-anonymous stories
      String? userAvatarUrl;
      var userPenName =
          (user.userMetadata?['pen_name'] as String?)?.trim() ?? '';
      var userIsAdmin = false;
      try {
        final profileRes = await client
            .from('profiles')
            .select('avatar_url, role, pen_name')
            .eq('id', user.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 4));
        if (profileRes != null && profileRes['avatar_url'] != null) {
          userAvatarUrl = profileRes['avatar_url'] as String?;
        }
        final profilePenName = (profileRes?['pen_name'] as String?)?.trim();
        if (profilePenName != null && profilePenName.isNotEmpty) {
          userPenName = profilePenName;
        }
        userIsAdmin = profileRes?['role'] == 'admin';
      } catch (_) {}

      final stories = storyList.map((item) {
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

        final likesCount =
            likesCountMap[storyId] ??
            (map['likes_count'] as num?)?.toInt() ??
            0;
        final isLiked = userLikedStoryIds.contains(storyId);
        final isBookmarked = userBookmarkedStoryIds.contains(storyId);
        final isAnon = map['is_anonymous'] as bool? ?? true;

        return StoryModel(
          id: storyId,
          userId: map['user_id'] as String? ?? user.id,
          categoryId: map['category_id'] as String,
          categoryName: catName,
          categorySlug: catSlug,
          title: map['title'] as String,
          content: map['content'] as String,
          isAnonymous: isAnon,
          authorName: isAnon
              ? 'Anonymous'
              : userPenName.isNotEmpty
              ? userPenName
              : 'Anonymous Writer',
          authorIsAdmin: !isAnon && userIsAdmin,
          authorAvatarUrl: isAnon ? null : userAvatarUrl,
          publishedAt: map['published_at'] != null
              ? DateTime.parse(map['published_at'] as String)
              : null,
          createdAt: DateTime.parse(map['created_at'] as String),
          viewsCount: (map['views_count'] as num?)?.toInt() ?? 0,
          likesCount: likesCount,
          isLiked: isLiked,
          isBookmarked: isBookmarked,
          coverUrl: resolvedCover,
        );
      }).toList();

      // Persist author stories for offline access
      StoryOfflineCache.saveStories(stories);
      return stories;
    } catch (e) {
      debugPrint('[AuthRepository.getMyStories] Query error: $e');
      return StoryOfflineCache.getMyCachedStories(
        user.id,
        draftsOnly: draftsOnly,
      );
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
        debugPrint(
          '[AuthRepository.getMyTrashStories] Network unreachable notice: $primaryErr',
        );
        return [];
      }
      debugPrint(
        '[AuthRepository.getMyTrashStories] Primary query notice (likely missing deleted_by_curator column): $primaryErr',
      );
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
        debugPrint(
          '[AuthRepository.getMyTrashStories] Secondary query notice: $secondaryErr',
        );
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
            final aDel =
                DateTime.tryParse((a as Map)['deleted_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final bDel =
                DateTime.tryParse((b as Map)['deleted_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
            return bDel.compareTo(aDel);
          });
          storyList = list;
        } catch (finalErr) {
          debugPrint(
            '[AuthRepository.getMyTrashStories] Final fallback failed: $finalErr',
          );
          return [];
        }
      }
    }
    // Fetch author profile (avatar) to attach to non-anonymous trash stories
    String? userAvatarUrl;
    try {
      final profileRes = await client
          .from('profiles')
          .select('avatar_url')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      if (profileRes != null && profileRes['avatar_url'] != null) {
        userAvatarUrl = profileRes['avatar_url'] as String?;
      }
    } catch (_) {}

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

      final isAnon = map['is_anonymous'] as bool? ?? true;

      return StoryModel(
        id: storyId,
        userId: map['user_id'] as String? ?? user.id,
        categoryId: map['category_id'] as String? ?? '',
        categoryName: catName,
        categorySlug: catSlug,
        title: map['title'] as String? ?? '',
        content: map['content'] as String? ?? '',
        isAnonymous: isAnon,
        authorName: isAnon ? 'Anonymous' : 'You',
        authorAvatarUrl: isAnon ? null : userAvatarUrl,
        publishedAt: map['published_at'] != null
            ? DateTime.tryParse(map['published_at'] as String)
            : null,
        createdAt: map['created_at'] != null
            ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
            : DateTime.now(),
        deletedAt: map['deleted_at'] != null
            ? DateTime.tryParse(map['deleted_at'] as String)
            : null,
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

    // Collect storage files before the rows disappear.
    String? avatarUrl;
    final coverUrls = <String?>[];
    try {
      final profile = await client
          .from('profiles')
          .select('avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      avatarUrl = (profile?['avatar_url'] as String?)?.trim();
    } catch (_) {}
    try {
      final stories = await client
          .from('stories')
          .select('cover_url')
          .eq('user_id', user.id);
      for (final story in stories as List) {
        coverUrls.add(((story as Map)['cover_url'] as String?)?.trim());
      }
    } catch (_) {}

    var accountDeleted = false;
    try {
      // 1. Call dedicated RPC function with SECURITY DEFINER
      await client.rpc('delete_user_account');
      accountDeleted = true;
    } catch (e) {
      debugPrint('[AuthRepository.deleteAccount] RPC notice: $e');
      // 2. Client-side fallback: Delete user's own profile and stories
      try {
        await client.from('profiles').delete().eq('id', user.id);
        accountDeleted = true;
      } catch (profileErr) {
        debugPrint(
          '[AuthRepository.deleteAccount] Profile delete notice: $profileErr',
        );
      }
    }

    if (accountDeleted) {
      await WrittleStorageCleanup.removeByUrl(client, avatarUrl);
      await WrittleStorageCleanup.removeAll(client, coverUrls);
    }

    // 3. Clear auth session completely
    await signOut();
  }
}
