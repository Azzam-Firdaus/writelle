import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:writtle/repositories/story_repository.dart';

/// Batch G1 — H1 regression guard.
///
/// `toggleLike` / `toggleBookmark` route every INSERT through
/// [StoryRepository.awaitWriteOutcome]. That helper is the single place where
/// a rejected write used to be reported as success, so it is exercised here
/// without a Supabase client or a network call.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StoryRepository.awaitWriteOutcome', () {
    test('a stored row is reported as success', () async {
      final result = await StoryRepository.awaitWriteOutcome(
        () async {},
        'test.write',
      );

      expect(result, isTrue);
    });

    test('a server rejection is never reported as success', () async {
      final result = await StoryRepository.awaitWriteOutcome(
        () async => throw const PostgrestException(
          message: 'new row violates row-level security policy for table "likes"',
          code: '42501',
        ),
        'test.write',
      );

      expect(result, isFalse, reason: 'a rejected INSERT must not look saved');
      expect(result, isNot(isTrue));
    });

    test('any other PostgREST rejection is also reported as failure', () async {
      final result = await StoryRepository.awaitWriteOutcome(
        () async => throw const PostgrestException(
          message: 'insert or update on table "bookmarks" violates foreign key constraint',
          code: '23503',
        ),
        'test.write',
      );

      expect(result, isFalse);
    });

    test('a transport failure propagates so the caller can queue it offline', () async {
      await expectLater(
        StoryRepository.awaitWriteOutcome(
          () async => throw const SocketException('Network is unreachable'),
          'test.write',
        ),
        throwsA(isA<SocketException>()),
        reason: 'offline intents must reach the offline sync queue',
      );
    });

    test('a timeout propagates instead of being reported as success', () async {
      await expectLater(
        StoryRepository.awaitWriteOutcome(
          () async => throw TimeoutException('write timed out'),
          'test.write',
        ),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}
