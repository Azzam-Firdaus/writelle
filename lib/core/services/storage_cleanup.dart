import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Removes files that the app has replaced or deleted.
///
/// Covers and avatars share the `story_covers` bucket, so a public URL is the
/// only handle the database keeps. This helper turns that URL back into an
/// object path and deletes it, ignoring anything that is not a bucket URL
/// (local file paths, data URIs, or already-deleted objects).
class WrittleStorageCleanup {
  static const String bucket = 'story_covers';

  static String? pathFromPublicUrl(String? url) {
    final value = url?.trim();
    if (value == null || value.isEmpty) return null;

    final uri = Uri.tryParse(value);
    if (uri == null) return null;

    // .../storage/v1/object/public/story_covers/covers/file.jpg
    // .../storage/v1/object/sign/story_covers/avatars/file.jpg?token=...
    final segments = uri.pathSegments;
    final storageIndex = segments.indexOf('storage');
    if (storageIndex < 0) return null;
    if (segments.length < storageIndex + 5) return null;
    if (segments[storageIndex + 1] != 'v1') return null;
    if (segments[storageIndex + 2] != 'object') return null;

    final access = segments[storageIndex + 3];
    if (access != 'public' && access != 'sign') return null;
    if (segments[storageIndex + 4] != bucket) return null;

    final path = segments.sublist(storageIndex + 5).join('/');
    return path.isEmpty ? null : path;
  }

  static Future<void> removeByUrl(
    SupabaseClient? client,
    String? url,
  ) async {
    final path = pathFromPublicUrl(url);
    if (client == null || path == null) return;

    try {
      await client.storage.from(bucket).remove([path]);
    } catch (error) {
      // A missing object or a policy rejection must never break the edit that
      // triggered the cleanup.
      debugPrint('[WrittleStorageCleanup] Could not remove $path: $error');
    }
  }

  static Future<void> removeAll(
    SupabaseClient? client,
    Iterable<String?> urls,
  ) {
    final paths = <String>{};
    for (final url in urls) {
      final path = pathFromPublicUrl(url);
      if (path != null) paths.add(path);
    }
    return removePaths(client, paths);
  }

  /// Deletes object paths that did not come from a URL (for example a list
  /// returned by a server-side storage audit).
  static Future<void> removePaths(
    SupabaseClient? client,
    Iterable<String> paths,
  ) async {
    final cleanPaths = paths
        .map((path) => path.trim())
        .where((path) => path.isNotEmpty)
        .toSet();
    if (client == null || cleanPaths.isEmpty) return;

    try {
      await client.storage.from(bucket).remove(cleanPaths.toList());
    } catch (error) {
      debugPrint('[WrittleStorageCleanup] Could not remove files: $error');
    }
  }
}
