import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// High-performance, Instagram-style persistent disk cache for remote images
/// (Story covers and user avatars).
///
/// Images downloaded once are preserved permanently on the local device,
/// allowing instant (0ms) rendering and 100% offline viewing without internet.
class WrittleImageCache {
  static final Map<String, String> _diskPathMemoryMap = {};
  static Directory? _cacheDir;
  static bool _initialized = false;

  /// Initializes the local disk cache directory.
  static Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      final baseDir = await getApplicationSupportDirectory().catchError((_) async {
        return await getTemporaryDirectory();
      });
      final dir = Directory('${baseDir.path}/writtle_image_cache');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      _cacheDir = dir;

      // Scan existing cached files into in-memory lookup table for zero-latency lookups
      final entities = dir.listSync();
      for (final entity in entities) {
        if (entity is File) {
          final filename = entity.uri.pathSegments.last;
          if (filename.startsWith('img_')) {
            final key = filename.replaceFirst('img_', '');
            _diskPathMemoryMap[key] = entity.path;
          }
        }
      }
      _initialized = true;
    } catch (e) {
      debugPrint('[WrittleImageCache.init] Storage notice: $e');
    }
  }

  /// Generates a deterministic, filesystem-safe key for a given URL.
  static String _generateKey(String url) {
    return md5.convert(utf8.encode(url.trim())).toString();
  }

  /// Synchronously checks if a cached file exists for this URL.
  /// Returns the cached [File] or null if not yet cached.
  static File? getCachedFile(String? url) {
    if (url == null || url.trim().isEmpty || kIsWeb) return null;
    final cleanUrl = url.trim();
    if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
      return null;
    }

    final key = _generateKey(cleanUrl);
    final cachedPath = _diskPathMemoryMap[key];
    if (cachedPath != null) {
      final file = File(cachedPath);
      if (file.existsSync()) {
        return file;
      } else {
        _diskPathMemoryMap.remove(key);
      }
    }

    // Direct filesystem probe if not in memory map yet
    if (_cacheDir != null) {
      final candidate = File('${_cacheDir!.path}/img_$key');
      if (candidate.existsSync()) {
        _diskPathMemoryMap[key] = candidate.path;
        return candidate;
      }
    }

    return null;
  }

  /// Persists raw image bytes to disk cache for a given URL.
  static Future<File?> putBytes(String url, Uint8List bytes) async {
    if (kIsWeb || bytes.isEmpty) return null;
    try {
      if (_cacheDir == null) await init();
      if (_cacheDir == null) return null;

      final key = _generateKey(url);
      final file = File('${_cacheDir!.path}/img_$key');
      await file.writeAsBytes(bytes, flush: true);
      _diskPathMemoryMap[key] = file.path;
      return file;
    } catch (e) {
      debugPrint('[WrittleImageCache.putBytes] Error: $e');
      return null;
    }
  }

  /// Downloads and caches a remote image in the background (fire-and-forget).
  static Future<File?> fetchAndCache(String url) async {
    if (kIsWeb) return null;
    final existing = getCachedFile(url);
    if (existing != null) return existing;

    try {
      final uri = Uri.parse(url.trim());
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final request = await client.getUrl(uri);
      final response = await request.close();

      if (response.statusCode == 200) {
        final bytesBuilder = BytesBuilder();
        await for (final chunk in response) {
          bytesBuilder.add(chunk);
        }
        final bytes = bytesBuilder.takeBytes();
        return await putBytes(url, bytes);
      }
    } catch (_) {
      // Offline or network error - silently skip
    }
    return null;
  }

}
