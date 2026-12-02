import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/follow_repository.dart';
import '../widgets/writtle_auth_guard.dart';

/// Shared Follow/Unfollow interaction logic for the author follow buttons.
///
/// UI remains owned by each host widget. This helper only encapsulates the
/// behavior that was duplicated across screens: guest handling, the repository
/// follow/unfollow call, the loading lifecycle, error reporting, and provider
/// invalidation.
///
/// Provider invalidation is delegated to [invalidateProviders] so every screen
/// keeps its exact dependency set (search/list: full set, reader: two
/// providers). Error handling is delegated to [onError] so screens that surface
/// a SnackBar and screens that fail silently stay unchanged.
class FollowToggleAction {
  const FollowToggleAction._();

  /// Runs one Follow/Unfollow toggle.
  ///
  /// Returns early without any side effect when:
  /// - [currentUserId] is null (a guest). When [promptGuest] is true the auth
  ///   prompt is shown first; otherwise the tap is ignored.
  /// - [currentUserId] equals [targetUserId] (an author cannot follow self).
  ///
  /// Otherwise it calls [onStart], performs the repository toggle, invokes
  /// [invalidateProviders] on success, reports failures through [onError], and
  /// always calls [onFinish] via `finally`.
  static Future<void> run({
    required WidgetRef ref,
    required BuildContext context,
    required String? currentUserId,
    required String targetUserId,
    required bool isFollowing,
    required bool promptGuest,
    required VoidCallback onStart,
    required VoidCallback onFinish,
    required void Function(Object error) onError,
    required VoidCallback invalidateProviders,
    String authTitle = 'Follow Author',
    String authMessage =
        'Please sign in or create an account to follow this author.',
  }) async {
    if (currentUserId == null) {
      if (promptGuest) {
        WrittleAuthGuard.showAuthPrompt(
          context,
          title: authTitle,
          message: authMessage,
        );
      }
      return;
    }

    if (currentUserId == targetUserId) return;

    onStart();
    try {
      final repo = ref.read(followRepositoryProvider);
      if (isFollowing) {
        await repo.unfollow(
          followerId: currentUserId,
          followingId: targetUserId,
        );
      } else {
        await repo.follow(
          followerId: currentUserId,
          followingId: targetUserId,
        );
      }
      invalidateProviders();
    } catch (error) {
      onError(error);
    } finally {
      onFinish();
    }
  }
}
