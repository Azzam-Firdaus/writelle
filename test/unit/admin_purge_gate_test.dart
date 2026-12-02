import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:writtle/repositories/admin_repository.dart';

/// F4-C2 regression cover for the retention purge: role gate, consolidation,
/// single-flight, cooldown and failure classification.
void main() {
  group('AdminRepository.canTriggerPurge', () {
    test('only a platform admin may trigger the global purge', () {
      expect(AdminRepository.canTriggerPurge('admin'), isTrue);
    });

    test('curator, regular user, guest and unknown roles never trigger it', () {
      expect(AdminRepository.canTriggerPurge('curator'), isFalse);
      expect(AdminRepository.canTriggerPurge('user'), isFalse);
      expect(AdminRepository.canTriggerPurge(null), isFalse);
      expect(AdminRepository.canTriggerPurge(''), isFalse);
      expect(AdminRepository.canTriggerPurge('moderator'), isFalse);
    });
  });

  group('AdminRepository.isPurgeCoolingDown', () {
    final now = DateTime(2026, 11, 29, 12);

    test('a first attempt is never cooling down', () {
      expect(
        AdminRepository.isPurgeCoolingDown(lastAttempt: null, now: now),
        isFalse,
      );
    });

    test('an attempt inside the window is cooling down', () {
      expect(
        AdminRepository.isPurgeCoolingDown(
          lastAttempt: now.subtract(const Duration(minutes: 1)),
          now: now,
        ),
        isTrue,
      );
    });

    test('the cooldown ends exactly at the window boundary', () {
      expect(
        AdminRepository.isPurgeCoolingDown(
          lastAttempt: now.subtract(const Duration(minutes: 9, seconds: 59)),
          now: now,
        ),
        isTrue,
      );
      expect(
        AdminRepository.isPurgeCoolingDown(
          lastAttempt: now.subtract(AdminRepository.purgeCooldown),
          now: now,
        ),
        isFalse,
      );
    });

    test('a backwards clock never locks the purge out permanently', () {
      expect(
        AdminRepository.isPurgeCoolingDown(
          lastAttempt: now.add(const Duration(minutes: 5)),
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('AdminRepository.classifyPurgeFailure', () {
    test('42501 is permission denied', () {
      expect(
        AdminRepository.classifyPurgeFailure(
          const PostgrestException(
            message: 'Only platform administrators can purge expired tales.',
            code: '42501',
          ),
        ),
        PurgeFailureKind.permissionDenied,
      );
    });

    test('PGRST202 is a missing RPC', () {
      expect(
        AdminRepository.classifyPurgeFailure(
          const PostgrestException(message: 'Not found', code: 'PGRST202'),
        ),
        PurgeFailureKind.rpcUnavailable,
      );
    });

    test('a "could not find the function" message is a missing RPC', () {
      expect(
        AdminRepository.classifyPurgeFailure(
          const PostgrestException(
            message: 'Could not find the function public.cleanup_expired_deleted_stories',
          ),
        ),
        PurgeFailureKind.rpcUnavailable,
      );
    });

    test('a timeout is a network failure', () {
      expect(
        AdminRepository.classifyPurgeFailure(TimeoutException('purge slow')),
        PurgeFailureKind.network,
      );
    });

    test('socket style errors are network failures (no dart:io import needed)', () {
      expect(
        AdminRepository.classifyPurgeFailure(
          Exception('SocketException: Failed host lookup: db.example'),
        ),
        PurgeFailureKind.network,
      );
    });

    test('other PostgREST codes are database failures', () {
      expect(
        AdminRepository.classifyPurgeFailure(
          const PostgrestException(message: 'canceling statement due to statement timeout', code: '57014'),
        ),
        PurgeFailureKind.database,
      );
    });

    test('anything else is unknown', () {
      expect(
        AdminRepository.classifyPurgeFailure(StateError('boom')),
        PurgeFailureKind.unknown,
      );
    });
  });

  group('AdminRepository.purgeExpiredDeletedStories', () {
    test('concurrent callers share one single-flight attempt', () async {
      final completer = Completer<dynamic>();
      var calls = 0;
      final repo = AdminRepository(purgeRpc: () {
        calls++;
        return completer.future;
      });

      final first = repo.purgeExpiredDeletedStories();
      final second = repo.purgeExpiredDeletedStories();
      expect(identical(first, second), isTrue);
      expect(calls, 1);

      completer.complete({'success': true, 'purged_count': 3});
      expect(await first, 3);
      expect(await second, 3);
      expect(calls, 1);

      // The flight is released once settled, so a later window can retry.
      expect(repo.purgeExpiredDeletedStories(), isNotNull);
    });

    test('cooldown blocks repeated attempts and then expires', () async {
      var calls = 0;
      var now = DateTime(2026, 11, 29, 12);
      final repo = AdminRepository(
        purgeRpc: () async {
          calls++;
          return {'success': true, 'purged_count': 2};
        },
        clock: () => now,
      );

      expect(await repo.purgeExpiredDeletedStories(), 2);
      expect(calls, 1);

      now = now.add(const Duration(minutes: 9));
      expect(await repo.purgeExpiredDeletedStories(), 0);
      expect(calls, 1, reason: 'still cooling down');

      now = now.add(const Duration(minutes: 2));
      expect(await repo.purgeExpiredDeletedStories(), 2);
      expect(calls, 2, reason: 'cooldown expired');
    });

    test('a failed attempt still starts the cooldown and never throws', () async {
      var calls = 0;
      var now = DateTime(2026, 11, 29, 12);
      final repo = AdminRepository(
        purgeRpc: () async {
          calls++;
          throw const PostgrestException(message: 'denied', code: '42501');
        },
        clock: () => now,
      );

      expect(await repo.purgeExpiredDeletedStories(), 0);
      expect(await repo.purgeExpiredDeletedStories(), 0);
      expect(calls, 1, reason: 'failure is rate limited too');

      now = now.add(const Duration(minutes: 11));
      expect(await repo.purgeExpiredDeletedStories(), 0);
      expect(calls, 2, reason: 'retry allowed after cooldown');
    });

    test('an unexpected payload purges nothing and does not throw', () async {
      final repo = AdminRepository(purgeRpc: () async => 'ok');
      expect(await repo.purgeExpiredDeletedStories(), 0);
    });

    test('offline mode never calls the purge runner', () async {
      var calls = 0;
      final repo = AdminRepository(
        purgeRpc: () async {
          calls++;
          return {'purged_count': 1};
        },
      );
      // Without a client the repository stays offline, so no purge is issued.
      final stats = await repo.getStats(triggerPurge: true);
      expect(stats.totalStories, greaterThanOrEqualTo(0));
      expect(calls, 0);
    });

    test('getStats defaults to no purge; the trigger is opt-in', () async {
      var calls = 0;
      final repo = AdminRepository(
        purgeRpc: () async {
          calls++;
          return {'purged_count': 1};
        },
      );
      await repo.getStats();
      await repo.getAllStoriesAdmin(statusFilter: 'all');
      await repo.getAllStoriesAdmin(statusFilter: 'deleted');
      expect(calls, 0);
    });
  });
}
