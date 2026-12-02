import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/story_model.dart';
import '../../providers/story_interaction_provider.dart';
import 'writtle_action_pills.dart';
import 'writtle_auth_guard.dart';

/// Shared ProviderScope-aware Like pill used by story cards.
///
/// Reads the optimistic interaction state from [storyInteractionProvider] when a
/// [ProviderScope] is available, and falls back to the raw [StoryModel] values
/// when the widget is rendered standalone (e.g. widget tests).
class WrittleScopedLikePill extends StatelessWidget {
  final StoryModel story;
  final bool isAuth;
  final VoidCallback? onLikeTap;
  final double iconSize;
  final double countFontSize;
  final double compactWidth;
  final double compactHeight;

  /// Prefix for the pill [ValueKey] so several cards can render the same story
  /// without sharing element state. Keep the host's existing prefix.
  final String keyPrefix;

  const WrittleScopedLikePill({
    super.key,
    required this.story,
    required this.isAuth,
    this.onLikeTap,
    this.iconSize = 14,
    this.countFontSize = 11.5,
    this.compactWidth = 48,
    this.compactHeight = 44,
    this.keyPrefix = 'like_',
  });

  @override
  Widget build(BuildContext context) {
    bool hasProviderScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasProviderScope = true;
    } catch (_) {
      hasProviderScope = false;
    }

    if (!hasProviderScope) {
      return WrittleLikePill(
        key: ValueKey('$keyPrefix${story.id}'),
        isLiked: story.isLiked,
        likesCount: story.likesCount,
        onBeforeTap: () => isAuth,
        onTap: onLikeTap,
        isCompact: true,
        iconSize: iconSize,
        countFontSize: countFontSize,
        compactWidth: compactWidth,
        compactHeight: compactHeight,
      );
    }

    return Consumer(
      builder: (context, ref, _) {
        final interaction = ref.watch(
          storyInteractionProvider.select((m) => m[story.id]),
        );
        final effectiveLiked = interaction?.isLiked ?? story.isLiked;
        final effectiveCount = interaction?.likesCount ?? story.likesCount;

        return WrittleLikePill(
          key: ValueKey('$keyPrefix${story.id}'),
          isLiked: effectiveLiked,
          likesCount: effectiveCount,
          onBeforeTap: () => isAuth,
          onTap: () {
            if (!isAuth) {
              WrittleAuthGuard.showAuthPrompt(
                context,
                title: 'Like Story',
                message:
                    'Please sign in or create an account to like this story.',
              );
              return;
            }
            if (onLikeTap != null) {
              onLikeTap!();
            } else {
              ref
                  .read(storyInteractionProvider.notifier)
                  .toggleLike(story, context: context);
            }
          },
          isCompact: true,
          iconSize: iconSize,
          countFontSize: countFontSize,
          compactWidth: compactWidth,
          compactHeight: compactHeight,
        );
      },
    );
  }
}

/// Shared ProviderScope-aware Bookmark pill used by story cards.
///
/// Supports both host callbacks (`onBookmarkTap`, then `onBookmarkToggle`) and a
/// final fallback to [storyInteractionProvider]'s notifier when neither is set.
class WrittleScopedBookmarkPill extends StatelessWidget {
  final StoryModel story;
  final bool isAuth;
  final VoidCallback? onBookmarkTap;
  final VoidCallback? onBookmarkToggle;
  final double iconSize;
  final double compactWidth;
  final double compactHeight;

  /// Prefix for the pill [ValueKey] so several cards can render the same story
  /// without sharing element state. Keep the host's existing prefix.
  final String keyPrefix;

  const WrittleScopedBookmarkPill({
    super.key,
    required this.story,
    required this.isAuth,
    this.onBookmarkTap,
    this.onBookmarkToggle,
    this.iconSize = 14,
    this.compactWidth = 48,
    this.compactHeight = 44,
    this.keyPrefix = 'bookmark_',
  });

  @override
  Widget build(BuildContext context) {
    bool hasProviderScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasProviderScope = true;
    } catch (_) {
      hasProviderScope = false;
    }

    if (!hasProviderScope) {
      return WrittleBookmarkPill(
        key: ValueKey('$keyPrefix${story.id}'),
        isBookmarked: story.isBookmarked,
        onBeforeTap: () => isAuth,
        onTap: onBookmarkTap ?? onBookmarkToggle,
        isCompact: true,
        iconSize: iconSize,
        compactWidth: compactWidth,
        compactHeight: compactHeight,
      );
    }

    return Consumer(
      builder: (context, ref, _) {
        final isBookmarked = ref.watch(
          storyInteractionProvider.select(
            (m) => m[story.id]?.isBookmarked ?? story.isBookmarked,
          ),
        );

        return WrittleBookmarkPill(
          key: ValueKey('$keyPrefix${story.id}'),
          isBookmarked: isBookmarked,
          onBeforeTap: () => isAuth,
          onTap: () {
            if (!isAuth) {
              WrittleAuthGuard.showAuthPrompt(
                context,
                title: 'Save to Keepsakes',
                message: 'Please sign in or create an account to preserve this story in your keepsakes.',
              );
              return;
            }
            if (onBookmarkTap != null) {
              onBookmarkTap!();
            } else if (onBookmarkToggle != null) {
              onBookmarkToggle!();
            } else {
              ref
                  .read(storyInteractionProvider.notifier)
                  .toggleBookmark(story, context: context);
            }
          },
          isCompact: true,
          iconSize: iconSize,
          compactWidth: compactWidth,
          compactHeight: compactHeight,
        );
      },
    );
  }
}
