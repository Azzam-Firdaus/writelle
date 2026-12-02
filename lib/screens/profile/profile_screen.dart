import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/story_card.dart';
import '../../core/widgets/writtle_ambient_background.dart';
import '../../models/story_model.dart';
import '../../models/user_profile_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/feed_provider.dart';
import '../../providers/story_interaction_provider.dart';
import '../../repositories/follow_repository.dart';
import '../auth/login_screen.dart';
import '../editor/story_editor_screen.dart';
import '../reader/story_reader_screen.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';
import 'widgets/profile_header_card.dart';
import 'widgets/profile_settings_sheet.dart';
import 'widgets/profile_trash_tab.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  RealtimeChannel? _realtimeChannel;
  Timer? _heartbeatTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        if (_tabController.index == 0) {
          ref.invalidate(myPublishedStoriesProvider);
        } else if (_tabController.index == 1) {
          ref.invalidate(myDraftStoriesProvider);
        } else if (_tabController.index == 2) {
          ref.invalidate(myTrashStoriesProvider);
        }
      }
    });
    _setupRealtimeSubscriptions();
    _startHeartbeat();
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    // 15-second heartbeat ensures resilient background parity without battery or network churn
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        if (_tabController.index == 0) {
          ref.invalidate(myPublishedStoriesProvider);
        } else if (_tabController.index == 1) {
          ref.invalidate(myDraftStoriesProvider);
        } else if (_tabController.index == 2) {
          ref.invalidate(myTrashStoriesProvider);
        }
      }
    });
  }

  void _setupRealtimeSubscriptions() {
    if (_realtimeChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_realtimeChannel!);
      } catch (_) {}
    }

    try {
      final client = Supabase.instance.client;
      final currentUserId = client.auth.currentUser?.id;
      if (currentUserId == null) return;

      final channelName =
          'profile_sync_${currentUserId}_${DateTime.now().millisecondsSinceEpoch}';

      _realtimeChannel = client
          .channel(channelName)
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'stories',
            callback: (payload) {
              debugPrint(
                '[ProfileScreen] Real-time story change received: ${payload.eventType}',
              );
              if (mounted) {
                ref.invalidate(myPublishedStoriesProvider);
                ref.invalidate(myDraftStoriesProvider);
                ref.invalidate(myTrashStoriesProvider);
                ref.invalidate(feedStoriesProvider);
                ref.invalidate(exploreStoriesProvider);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'likes',
            callback: (_) {
              if (mounted) {
                ref.invalidate(myPublishedStoriesProvider);
                ref.invalidate(myDraftStoriesProvider);
                ref.invalidate(feedStoriesProvider);
                ref.invalidate(exploreStoriesProvider);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'bookmarks',
            callback: (_) {
              if (mounted) {
                ref.invalidate(myPublishedStoriesProvider);
                ref.invalidate(myDraftStoriesProvider);
                ref.invalidate(bookmarkedStoriesProvider);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'follows',
            callback: (_) {
              if (mounted) {
                ref.invalidate(userFollowStatsProvider(currentUserId));
                ref.invalidate(userFollowersProvider(currentUserId));
                ref.invalidate(userFollowingProvider(currentUserId));
              }
            },
          )
          .subscribe((status, [error]) {
            debugPrint(
              '[ProfileScreen] Real-time channel status: $status, error: $error',
            );
          });
    } catch (_) {}
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    if (_realtimeChannel != null) {
      try {
        Supabase.instance.client.removeChannel(_realtimeChannel!);
      } catch (_) {}
    }
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openEditProfile(UserProfileModel? profile) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(initialProfile: profile),
      ),
    );
    if (mounted) {
      ref.invalidate(currentUserProfileProvider);
      ref.invalidate(myPublishedStoriesProvider);
    }
  }

  Future<void> _openEditor(StoryModel story) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StoryEditorScreen(initialStory: story)),
    );
    ref.invalidate(myPublishedStoriesProvider);
    ref.invalidate(myDraftStoriesProvider);
    ref.invalidate(feedStoriesProvider);
    ref.invalidate(exploreStoriesProvider);
  }

  Future<void> _confirmDeleteStory(
    StoryModel story, {
    required bool isDraft,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(isDraft ? 'Discard Draft?' : 'Erase Tale?'),
        content: Text(
          isDraft
              ? 'Discard this draft? It will be safely retained in your trash for 14 days before permanent erasure.'
              : 'Move "${story.title}" to trash? It will be safely kept for 14 days and can be restored before permanent erasure.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Erase'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        final repo = ref.read(storyRepositoryProvider);
        await repo.deleteStory(
          story.id,
          asAdmin: false,
          storyTitle: story.title,
        );
        ref.read(storyInteractionProvider.notifier).removeStory(story.id);

        ref.invalidate(myPublishedStoriesProvider);
        ref.invalidate(myDraftStoriesProvider);
        ref.invalidate(myTrashStoriesProvider);
        ref.invalidate(feedStoriesProvider);
        ref.invalidate(exploreStoriesProvider);
        ref.invalidate(bookmarkedStoriesProvider);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isDraft ? 'Draft discarded.' : 'Tale returned to silence.',
              ),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Could not erase: $e')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authStateProvider);
    ref.watch(storyInteractionProvider);
    ref.listen<String?>(currentUserIdProvider, (previous, next) {
      if (next != null && next != previous) {
        _setupRealtimeSubscriptions();
      }
    });
    final isAuth = ref.watch(isAuthenticatedProvider);
    final authRepo = ref.watch(authRepositoryProvider);

    if (!isAuth) {
      return const LoginScreen(isEmbedded: true);
    }

    final currentUserId = authRepo.currentUser?.id;
    final profileAsync = ref.watch(currentUserProfileProvider);
    final publishedAsync = ref.watch(myPublishedStoriesProvider);
    final followStatsAsync = currentUserId != null
        ? ref.watch(userFollowStatsProvider(currentUserId))
        : null;
    final followStats =
        followStatsAsync?.value ??
        const FollowStats(followers: 0, following: 0);

    return Scaffold(
      backgroundColor: AppColors.background(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Profile',
          style: AppTypography.pageHeader.copyWith(
            color: AppColors.textPrimaryColor(context),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.settings_outlined,
              color: AppColors.textPrimaryColor(context),
            ),
            tooltip: 'Settings',
            onPressed: () {
              ProfileSettingsSheet.show(
                context,
                ref,
                profile: profileAsync.value,
                onOpenEditProfile: _openEditProfile,
              );
            },
          ),
        ],
      ),
      body: WrittleAmbientBackground(
        variant: AmbientVariant.profile,
        child: Column(
          children: [
            if ((profileAsync.isLoading && !profileAsync.hasValue) ||
                (publishedAsync.isLoading && !publishedAsync.hasValue))
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColors.burntSienna,
                  backgroundColor: Colors.transparent,
                ),
              ),
            Expanded(
              child: NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  return [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20.0,
                          vertical: 8.0,
                        ),
                        child: profileAsync.when(
                          skipLoadingOnReload: true,
                          skipLoadingOnRefresh: true,
                          loading: () => const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24.0),
                              child: CircularProgressIndicator(
                                color: AppColors.burntSienna,
                              ),
                            ),
                          ),
                          error: (err, _) => Center(
                            child: Text('Could not load profile: $err'),
                          ),
                          data: (profile) {
                            final penName =
                                (profile != null && profile.penName.isNotEmpty)
                                ? profile.penName
                                : 'Writelle Author';
                            final publishedCount =
                                publishedAsync.value?.length ?? 0;

                            return ProfileHeaderCard(
                              profile: profile,
                              publishedCount: publishedCount,
                              followStats: followStats,
                              onEditProfile: () => _openEditProfile(profile),
                              onNavigateToFollowList: (initialIndex) {
                                if (currentUserId == null) return;
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => FollowListScreen(
                                      userId: currentUserId,
                                      penName: penName,
                                      initialIndex: initialIndex,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),

                    // TabBar as pinned header: [ Writings | Drafts | Trash (14d) ]
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _SliverTabBarDelegate(
                        TabBar(
                          controller: _tabController,
                          labelColor: AppColors.burntSienna,
                          unselectedLabelColor: AppColors.mutedCocoa,
                          indicatorColor: AppColors.burntSienna,
                          indicatorWeight: 2.5,
                          labelStyle: AppTypography.uiBodyMedium.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          tabs: const [
                            Tab(text: 'Writings'),
                            Tab(text: 'Drafts'),
                            Tab(text: 'Trash (14d)'),
                          ],
                        ),
                        backgroundColor: AppColors.background(context),
                      ),
                    ),
                  ];
                },
                body: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildPublishedList(),
                    _buildDraftsList(),
                    const ProfileTrashTab(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPublishedList() {
    final publishedAsync = ref.watch(myPublishedStoriesProvider);

    return RefreshIndicator(
      color: AppColors.burntSienna,
      onRefresh: () {
        final userId = ref.read(authRepositoryProvider).currentUser?.id;
        if (userId != null) ref.invalidate(userFollowStatsProvider(userId));
        return ref
            .refresh(myPublishedStoriesProvider.future)
            .then<void>((_) {});
      },
      child: publishedAsync.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 240,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.burntSienna),
              ),
            ),
          ],
        ),
        error: (err, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 240,
              child: Center(child: Text('Could not load writings: $err')),
            ),
          ],
        ),
        data: (stories) {
          if (stories.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(
                  height: 320,
                  child: EmptyStateWidget(
                    icon: Icons.auto_stories_outlined,
                    title: 'No writings shared yet',
                    message: 'Stories you release to the world will find their quiet sanctuary here.',
                  ),
                ),
              ],
            );
          }

          final interactionNotifier = ref.read(
            storyInteractionProvider.notifier,
          );
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            itemCount: stories.length,
            itemBuilder: (context, index) {
              final story = interactionNotifier.getEffectiveStory(
                stories[index],
              );
              return StoryCard(
                key: ValueKey('published_${story.id}'),
                story: story,
                trailing: PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert,
                    size: 18,
                    color: AppColors.mutedCocoa,
                  ),
                  padding: EdgeInsets.zero,
                  onSelected: (val) {
                    if (val == 'edit') {
                      _openEditor(story);
                    } else if (val == 'delete') {
                      _confirmDeleteStory(story, isDraft: false);
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Edit Tale'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppColors.error,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Erase Tale',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                showBookmark: true,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StoryReaderScreen(story: story),
                    ),
                  );
                },
                onCommentTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StoryReaderScreen(
                        story: story,
                        openCommentsOnEnter: true,
                      ),
                    ),
                  );
                },
                onLikeTap: () {
                  interactionNotifier.toggleLike(story, context: context);
                },
                onBookmarkTap: () {
                  interactionNotifier.toggleBookmark(story, context: context);
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDraftsList() {
    final draftsAsync = ref.watch(myDraftStoriesProvider);

    return RefreshIndicator(
      color: AppColors.burntSienna,
      onRefresh: () =>
          ref.refresh(myDraftStoriesProvider.future).then<void>((_) {}),
      child: draftsAsync.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 240,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.burntSienna),
              ),
            ),
          ],
        ),
        error: (err, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 240,
              child: Center(child: Text('Could not load drafts: $err')),
            ),
          ],
        ),
        data: (stories) {
          if (stories.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(
                  height: 320,
                  child: EmptyStateWidget(
                    icon: Icons.edit_note,
                    title: 'Parchment is clear',
                    message: 'Whispers and tales preserved in progress will wait quietly here.',
                  ),
                ),
              ],
            );
          }

          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            itemCount: stories.length,
            itemBuilder: (context, index) {
              final draft = stories[index];
              return StoryCard(
                key: ValueKey('draft_${draft.id}'),
                story: draft,
                showActions: false,
                trailing: PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert,
                    size: 18,
                    color: AppColors.mutedCocoa,
                  ),
                  padding: EdgeInsets.zero,
                  onSelected: (val) {
                    if (val == 'edit') {
                      _openEditor(draft);
                    } else if (val == 'delete') {
                      _confirmDeleteStory(draft, isDraft: true);
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Resume Crafting'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppColors.error,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Discard Draft',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                onTap: () => _openEditor(draft),
              );
            },
          );
        },
      ),
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final Color backgroundColor;

  _SliverTabBarDelegate(this.tabBar, {required this.backgroundColor});

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(color: backgroundColor, child: tabBar);
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor;
  }
}
