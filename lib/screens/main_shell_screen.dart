import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/services/connectivity_service.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/widgets/writtle_auth_guard.dart';
import '../providers/auth_provider.dart';
import '../providers/feed_provider.dart';
import '../providers/story_interaction_provider.dart';
import '../repositories/follow_repository.dart';
import 'bookmarks/bookmarks_screen.dart';
import 'editor/story_editor_screen.dart';
import 'feed/home_feed_screen.dart';
import 'profile/profile_screen.dart';
import 'search/search_screen.dart';

class MainShellScreen extends ConsumerStatefulWidget {
  const MainShellScreen({super.key});

  @override
  ConsumerState<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends ConsumerState<MainShellScreen> {
  int _currentScreenIndex = 0;
  DateTime? _lastBackPressTime;
  RealtimeChannel? _globalRealtimeChannel;

  final List<Widget> _screens = const [
    RepaintBoundary(child: HomeFeedScreen()),
    RepaintBoundary(child: SearchScreen()),
    RepaintBoundary(child: BookmarksScreen()),
    RepaintBoundary(child: ProfileScreen()),
  ];

  StreamSubscription<bool>? _connectivitySub;
  bool _wasOffline = false;

  @override
  void initState() {
    super.initState();
    _setupGlobalRealtime();
    _initConnectivitySync();
  }

  void _initConnectivitySync() {
    final connectivity = WrittleConnectivityService.instance;
    _wasOffline = !connectivity.isOnline;
    _connectivitySub = connectivity.onConnectivityChanged.listen((isOnline) {
      if (!isOnline) {
        _wasOffline = true;
      } else {
        if (_wasOffline) {
          _wasOffline = false;
          _syncAllSanctuaryData();
        }
      }
    });
  }

  /// Automatically synchronizes all sanctuary data and restores real-time channels
  /// as soon as an internet connection is re-established.
  void _syncAllSanctuaryData() {
    if (!mounted) return;
    debugPrint('[MainShellScreen] Internet restored: auto-syncing sanctuary & reconnecting realtime...');

    // 1. Invalidate and re-fetch all active sanctuary tabs
    ref.invalidate(feedStoriesProvider);
    ref.invalidate(exploreStoriesProvider);
    ref.invalidate(bookmarkedStoriesProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(currentUserProfileProvider);
    ref.invalidate(myPublishedStoriesProvider);
    ref.invalidate(myDraftStoriesProvider);
    ref.invalidate(myTrashStoriesProvider);
    ref.invalidate(searchAuthorsProvider);

    // 2. Re-establish live Supabase Realtime channel
    _setupGlobalRealtime();
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    if (_globalRealtimeChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_globalRealtimeChannel!);
      } catch (_) {}
    }
    super.dispose();
  }

  void _setupGlobalRealtime() {
    if (_globalRealtimeChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_globalRealtimeChannel!);
      } catch (_) {}
      _globalRealtimeChannel = null;
    }
    try {
      final client = Supabase.instance.client;
      final channelName = 'public:global_feed_realtime_${DateTime.now().millisecondsSinceEpoch}';

      _globalRealtimeChannel = client
          .channel(channelName)
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'likes',
            callback: (payload) {
              final myId = client.auth.currentUser?.id;
              final recordUserId = payload.newRecord['user_id'] ?? payload.oldRecord['user_id'];
              // Skip if current user triggered it (already handled instantly via optimistic state)
              if (myId != null && recordUserId == myId) return;

              final storyId = (payload.newRecord['story_id'] ?? payload.oldRecord['story_id']) as String?;
              if (storyId == null || storyId.isEmpty) return;

              final delta = payload.eventType == PostgresChangeEvent.delete ? -1 : 1;
              ref.read(storyInteractionProvider.notifier).notifyRemoteLikeDelta(storyId, delta);
              ref.read(feedStoriesProvider.notifier).handleRealtimeLikeChange(storyId, delta);
              ref.read(exploreStoriesProvider.notifier).handleRealtimeLikeChange(storyId, delta);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'bookmarks',
            callback: (payload) {
              final myId = client.auth.currentUser?.id;
              final recordUserId = payload.newRecord['user_id'] ?? payload.oldRecord['user_id'];
              if (myId != null && recordUserId != myId) return;

              final storyId = (payload.newRecord['story_id'] ?? payload.oldRecord['story_id']) as String?;
              if (storyId == null || storyId.isEmpty) return;

              ref.invalidate(bookmarkedStoriesProvider);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'stories',
            callback: (payload) async {
              try {
                if (payload.eventType == PostgresChangeEvent.delete) {
                  final storyId = payload.oldRecord['id'] as String?;
                  if (storyId != null) {
                    ref.read(feedStoriesProvider.notifier).handleRealtimeStoryDelete(storyId);
                    ref.read(exploreStoriesProvider.notifier).handleRealtimeStoryDelete(storyId);
                  }
                  return;
                }

                final record = payload.newRecord;
                final storyId = record['id'] as String?;
                if (storyId == null) return;

                final deletedAt = record['deleted_at'];
                final status = record['status'] as String? ?? 'published';
                if (deletedAt != null || status != 'published') {
                  ref.read(feedStoriesProvider.notifier).handleRealtimeStoryDelete(storyId);
                  ref.read(exploreStoriesProvider.notifier).handleRealtimeStoryDelete(storyId);
                  return;
                }

                // If views_count changed on an update, sync reads count in-place instantly across all widgets and screens
                if (payload.eventType == PostgresChangeEvent.update && record['views_count'] != null) {
                  final newViews = (record['views_count'] as num).toInt();
                  ref.read(storyInteractionProvider.notifier).notifyRemoteViewsCount(storyId, newViews);
                  ref.read(feedStoriesProvider.notifier).handleRealtimeViewsChange(storyId, newViews);
                  ref.read(exploreStoriesProvider.notifier).handleRealtimeViewsChange(storyId, newViews);
                }

                final story = await ref
                    .read(storyRepositoryProvider)
                    .getStoryById(storyId, hydrateInteractions: false);
                if (story != null && mounted) {
                  if (payload.eventType == PostgresChangeEvent.insert) {
                    ref.read(feedStoriesProvider.notifier).handleRealtimeStoryInsert(story);
                    ref.read(exploreStoriesProvider.notifier).handleRealtimeStoryInsert(story);
                  } else if (payload.eventType == PostgresChangeEvent.update) {
                    ref.read(feedStoriesProvider.notifier).handleRealtimeStoryUpdate(story);
                    ref.read(exploreStoriesProvider.notifier).handleRealtimeStoryUpdate(story);
                  }
                }
              } catch (e) {
                debugPrint('[MainShellScreen] Realtime story processing notice: $e');
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'profiles',
            callback: (payload) {
              final myId = client.auth.currentUser?.id;
              final changedId = (payload.newRecord['id'] ?? payload.oldRecord['id']) as String?;
              ref.invalidate(searchAuthorsProvider);
              if (myId != null && changedId == myId) {
                ref.invalidate(currentUserProfileProvider);
              }
              if (changedId != null) {
                ref.invalidate(userFollowStatsProvider(changedId));
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'follows',
            callback: (payload) {
              final followerId = (payload.newRecord['follower_id'] ?? payload.oldRecord['follower_id']) as String?;
              final followingId = (payload.newRecord['following_id'] ?? payload.oldRecord['following_id']) as String?;
              if (followingId != null) {
                ref.invalidate(isFollowingTargetProvider(followingId));
                ref.invalidate(userFollowStatsProvider(followingId));
                ref.invalidate(userFollowersProvider(followingId));
              }
              if (followerId != null) {
                ref.invalidate(userFollowStatsProvider(followerId));
                ref.invalidate(userFollowingProvider(followerId));
              }
              ref.invalidate(searchAuthorsProvider);
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('[MainShellScreen] Global Realtime setup notice: $e');
    }
  }

  void _onWritePressed() {
    final isAuth = ref.read(isAuthenticatedProvider);
    if (!isAuth) {
      WrittleAuthGuard.showAuthPrompt(
        context,
        title: 'Pen a Story',
        message: 'Please sign in or create an account to start writing and sharing your stories in the sanctuary.',
        onSuccess: () {
          if (mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const StoryEditorScreen()),
            );
          }
        },
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const StoryEditorScreen()),
    );
  }

  int get _navBarIndex {
    switch (_currentScreenIndex) {
      case 0:
        return 0; // Home
      case 1:
        return 1; // Explore
      case 2:
        return 3; // Keepsakes
      case 3:
        return 4; // Profile
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(isAuthenticatedProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navBgColor = isDark ? AppColors.espresso : AppColors.pureWhite;
    final borderColor = isDark ? AppColors.mutedCocoa.withValues(alpha: 0.3) : AppColors.warmSand.withValues(alpha: 0.6);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        // 1. If currently on a tab other than Home, return to Home tab first
        if (_currentScreenIndex != 0) {
          setState(() => _currentScreenIndex = 0);
          return;
        }

        // 2. If already on Home tab, require double-tap within 2s to exit cleanly
        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Press back again to exit Writelle'),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        // Cleanly minimize app without tearing down route tree
        SystemNavigator.pop();
      },
      child: Scaffold(
        body: IndexedStack(
          index: _currentScreenIndex,
          children: _screens,
        ),
      bottomNavigationBar: RepaintBoundary(
        child: Container(
          decoration: BoxDecoration(
            color: navBgColor,
            border: Border(
              top: BorderSide(
                color: borderColor,
                width: 1,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.espresso.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: BottomNavigationBar(
              currentIndex: _navBarIndex,
              backgroundColor: navBgColor,
              selectedItemColor: AppColors.burntSienna,
              unselectedItemColor: AppColors.mutedCocoa,
              type: BottomNavigationBarType.fixed,
              elevation: 0,
              selectedFontSize: 11,
              unselectedFontSize: 11,
              selectedLabelStyle: AppTypography.uiBodyMedium.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                letterSpacing: 0.3,
              ),
              unselectedLabelStyle: AppTypography.captionMeta.copyWith(
                fontSize: 11,
              ),
              onTap: (navIndex) {
                if (navIndex == 2) {
                  _onWritePressed();
                } else if (navIndex == 0) {
                  setState(() => _currentScreenIndex = 0);
                } else if (navIndex == 1) {
                  setState(() => _currentScreenIndex = 1);
                } else if (navIndex == 3) {
                  setState(() => _currentScreenIndex = 2);
                } else if (navIndex == 4) {
                  setState(() => _currentScreenIndex = 3);
                }
              },
              items: [
                const BottomNavigationBarItem(
                  icon: Icon(Icons.home_outlined),
                  activeIcon: Icon(Icons.home),
                  label: 'Home',
                ),
                const BottomNavigationBarItem(
                  icon: Icon(Icons.search),
                  activeIcon: Icon(Icons.search),
                  label: 'Explore',
                ),
                BottomNavigationBarItem(
                  icon: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.burntSienna,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.burntSienna.withValues(alpha: 0.35),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.edit,
                      color: AppColors.warmIvory,
                      size: 15,
                    ),
                  ),
                  label: 'Pen',
                ),
                const BottomNavigationBarItem(
                  icon: Icon(Icons.bookmark_border),
                  activeIcon: Icon(Icons.bookmark),
                  label: 'Keepsakes',
                ),
                const BottomNavigationBarItem(
                  icon: Icon(Icons.person_outline),
                  activeIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
}
