import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/utils/follow_toggle_action.dart';
import 'package:writtle/repositories/follow_repository.dart';

/// Records follow/unfollow calls so the shared action can be verified without
/// touching Supabase or SharedPreferences.
class _FakeFollowRepository extends FollowRepository {
  bool throwOnToggle = false;
  int followCalls = 0;
  int unfollowCalls = 0;
  String? lastFollowerId;
  String? lastFollowingId;

  @override
  Future<void> follow({
    required String followerId,
    required String followingId,
  }) async {
    if (throwOnToggle) throw Exception('toggle failed');
    followCalls++;
    lastFollowerId = followerId;
    lastFollowingId = followingId;
  }

  @override
  Future<void> unfollow({
    required String followerId,
    required String followingId,
  }) async {
    if (throwOnToggle) throw Exception('toggle failed');
    unfollowCalls++;
    lastFollowerId = followerId;
    lastFollowingId = followingId;
  }
}

void main() {
  testWidgets(
    'FollowToggleAction follows, unfollows, invalidates once, and always finishes',
    (tester) async {
      final repo = _FakeFollowRepository();
      late WidgetRef ref;
      late BuildContext context;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [followRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Consumer(
              builder: (ctx, r, _) {
                context = ctx;
                ref = r;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      var started = 0;
      var finished = 0;
      var invalidated = 0;
      Object? capturedError;

      Future<void> run({
        required String? currentUserId,
        required String targetUserId,
        required bool isFollowing,
        required bool promptGuest,
      }) {
        return FollowToggleAction.run(
          ref: ref,
          context: context,
          currentUserId: currentUserId,
          targetUserId: targetUserId,
          isFollowing: isFollowing,
          promptGuest: promptGuest,
          onStart: () => started++,
          onFinish: () => finished++,
          onError: (error) => capturedError = error,
          invalidateProviders: () => invalidated++,
        );
      }

      // 1. Follow path: repository receives both ids, providers invalidated once.
      await run(
        currentUserId: 'user-1',
        targetUserId: 'author-9',
        isFollowing: false,
        promptGuest: true,
      );
      expect(repo.followCalls, 1);
      expect(repo.unfollowCalls, 0);
      expect(repo.lastFollowerId, 'user-1');
      expect(repo.lastFollowingId, 'author-9');
      expect(invalidated, 1);
      expect(capturedError, isNull);
      expect(started, 1);
      expect(finished, 1);

      // 2. Unfollow path.
      await run(
        currentUserId: 'user-1',
        targetUserId: 'author-9',
        isFollowing: true,
        promptGuest: true,
      );
      expect(repo.unfollowCalls, 1);
      expect(invalidated, 2);
      expect(started, 2);
      expect(finished, 2);

      // 3. Self-target is a no-op: no loading, no invalidation.
      await run(
        currentUserId: 'same-id',
        targetUserId: 'same-id',
        isFollowing: false,
        promptGuest: true,
      );
      expect(repo.followCalls, 1);
      expect(started, 2);
      expect(finished, 2);
      expect(invalidated, 2);

      // 4. Guest without prompt is a silent no-op.
      await run(
        currentUserId: null,
        targetUserId: 'author-9',
        isFollowing: false,
        promptGuest: false,
      );
      expect(repo.followCalls, 1);
      expect(started, 2);
      expect(invalidated, 2);

      // 5. Repository failure: error reported, no invalidation, loading ends.
      repo.throwOnToggle = true;
      await run(
        currentUserId: 'user-1',
        targetUserId: 'author-9',
        isFollowing: false,
        promptGuest: true,
      );
      expect(capturedError, isA<Exception>());
      expect(invalidated, 2);
      expect(started, 3);
      expect(finished, 3);
    },
  );
}
