import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/category_chip.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/story_card.dart';
import '../../core/widgets/writtle_ambient_background.dart';
import '../../core/widgets/writtle_app_bar.dart';
import '../../core/widgets/writtle_auth_guard.dart';
import '../../core/widgets/writtle_edit_ethos_sheet.dart';
import '../../core/widgets/writtle_featured_story.dart';
import '../../core/widgets/writtle_paper_surface.dart';
import '../../core/widgets/writtle_section_header.dart';
import '../../core/widgets/writtle_story_skeleton.dart';
import '../../models/story_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/ethos_provider.dart';
import '../../providers/feed_provider.dart';
import '../../providers/story_interaction_provider.dart';
import '../../repositories/story_repository.dart';
import '../editor/story_editor_screen.dart';
import '../reader/story_reader_screen.dart';
import '../notifications/widgets/notification_bell_button.dart';
import '../search/search_screen.dart';

class HomeFeedScreen extends ConsumerWidget {
  const HomeFeedScreen({super.key});

  /// Resolves the Hero centerpiece story under the Hybrid Minimum Spotlight policy:
  /// - When a story enters the spotlight, it is guaranteed a minimum duration (default 15 minutes)
  ///   without being immediately evicted by rapid successive publications.
  /// - Any newer stories published during this active window queue at the top of Recent Chronicles.
  /// - Once the active window expires, the newest available story takes over the spotlight.
  /// - When the feed is quiet, the latest story remains comfortably featured.
  static StoryModel resolveSpotlightHero(
    List<StoryModel> stories, {
    Duration window = const Duration(minutes: 15),
    DateTime? now,
  }) {
    if (stories.isEmpty) {
      throw ArgumentError('Stories list cannot be empty');
    }
    if (stories.length == 1) return stories.first;

    final currentTime = now ?? DateTime.now();

    // Disregard future-dated stories for spotlight evaluation
    final validStories = stories.where((s) {
      final t = s.publishedAt ?? s.createdAt;
      return !t.isAfter(currentTime);
    }).toList();

    if (validStories.isEmpty) return stories.first;

    // Sort chronologically: oldest to newest
    validStories.sort((a, b) {
      final aTime = a.publishedAt ?? a.createdAt;
      final bTime = b.publishedAt ?? b.createdAt;
      return aTime.compareTo(bTime);
    });

    StoryModel currentHero = validStories.first;
    DateTime heroExpiry = (currentHero.publishedAt ?? currentHero.createdAt)
        .add(window);

    while (heroExpiry.isBefore(currentTime) ||
        heroExpiry.isAtSameMomentAs(currentTime)) {
      // Find latest story published at or before heroExpiry
      final candidates = validStories.where((s) {
        final t = s.publishedAt ?? s.createdAt;
        final currentHeroTime =
            currentHero.publishedAt ?? currentHero.createdAt;
        return s.id != currentHero.id &&
            !t.isBefore(currentHeroTime) &&
            (t.isBefore(heroExpiry) || t.isAtSameMomentAs(heroExpiry));
      }).toList();

      if (candidates.isNotEmpty) {
        final nextHero = candidates.last;
        currentHero = nextHero;
        heroExpiry = heroExpiry.add(window);
      } else {
        // No story published during this window; advance to next story published after heroExpiry
        final futureStories = validStories.where((s) {
          final t = s.publishedAt ?? s.createdAt;
          return t.isAfter(heroExpiry);
        }).toList();

        if (futureStories.isNotEmpty) {
          currentHero = futureStories.first;
          heroExpiry = (currentHero.publishedAt ?? currentHero.createdAt).add(
            window,
          );
        } else {
          // No newer stories up to currentTime; currentHero holds spot
          break;
        }
      }
    }

    return currentHero;
  }

  String _generatePoeticGreeting(String? rawName) {
    final hour = DateTime.now().hour;
    final trimmed = rawName?.trim();
    final hasName =
        trimmed != null && trimmed.isNotEmpty && trimmed != 'Anonymous Writer';

    if (hour >= 5 && hour < 12) {
      // Dawn & Morning (05:00 - 11:59)
      return hasName
          ? 'Peace to your dawn, $trimmed'
          : 'Peace to your dawn, gentle soul';
    } else if (hour >= 12 && hour < 17) {
      // Afternoon (12:00 - 16:59)
      return hasName
          ? 'May quiet words find you, $trimmed'
          : 'May quiet words find you, wanderer';
    } else if (hour >= 17 && hour < 21) {
      // Twilight & Dusk (17:00 - 20:59)
      return hasName
          ? 'Soft twilight to you, $trimmed'
          : 'Soft twilight, quiet reader';
    } else {
      // Night (21:00 - 04:59)
      return hasName
          ? 'Stillness of the night, $trimmed'
          : 'Stillness of the night, nightfarer';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final selectedCategory = ref.watch(selectedCategoryProvider);
    final storiesAsync = ref.watch(feedStoriesProvider);
    final categories =
        (categoriesAsync.value != null && categoriesAsync.value!.isNotEmpty)
        ? categoriesAsync.value!
        : StoryRepository.defaultCategories;
    final penName = ref.watch(
      currentUserProfileProvider.select((p) => p.value?.penName),
    );
    final authRepo = ref.watch(authRepositoryProvider);

    final rawName =
        penName ??
        authRepo.currentUser?.userMetadata?['pen_name'] as String? ??
        (authRepo.currentUser?.email != null
            ? authRepo.currentUser!.email!.split('@').first
            : null);

    final poeticGreeting = _generatePoeticGreeting(rawName);

    return WrittleAmbientBackground(
      variant: AmbientVariant.home,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: WrittleAppBar(
          title: 'Writelle',
          isBrandTitle: true,
          poeticGreeting: poeticGreeting,
          actions: const [NotificationBellButton()],
        ),
        body: RefreshIndicator(
          color: AppColors.burntSienna,
          backgroundColor: AppColors.softParchment,
          onRefresh: () async {
            await ref.read(feedStoriesProvider.notifier).build();
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            slivers: [
              // 1. Scrollable editorial category index
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        CategoryChip(
                          label: 'All Tales',
                          isSelected: selectedCategory == 'all',
                          onTap: () {
                            ref
                                .read(selectedCategoryProvider.notifier)
                                .setCategory('all');
                          },
                        ),
                        ...categories.map(
                          (cat) => CategoryChip(
                            label: cat.name,
                            isSelected: selectedCategory == cat.slug,
                            showLeadingDivider: true,
                            onTap: () {
                              ref
                                  .read(selectedCategoryProvider.notifier)
                                  .setCategory(cat.slug);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Dynamic Story Content Slivers
              ..._buildStorySlivers(
                context,
                ref,
                storiesAsync,
                selectedCategory,
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildStorySlivers(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<StoryModel>> storiesAsync,
    String selectedCategory,
  ) {
    final ethos = ref.watch(ethosProvider);
    final bool isAdmin = ref.watch(
      currentUserProfileProvider.select((p) => p.value?.isSuperAdmin == true),
    );
    final interactionNotifier = ref.read(storyInteractionProvider.notifier);

    // When initial loading (no data yet), show calm editorial shimmer skeleton
    if (storiesAsync.isLoading && !storiesAsync.hasValue) {
      return [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 8.0),
            child: WrittleStorySkeleton(count: 3),
          ),
        ),
      ];
    }

    // When error and no data available
    if (storiesAsync.hasError && !storiesAsync.hasValue) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: AppColors.softParchment,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.wifi_off,
                      size: 36,
                      color: AppColors.burntSienna,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'The Sanctuary is momentarily quiet',
                    style: AppTypography.storyHeading.copyWith(
                      fontSize: 18,
                      color: AppColors.textPrimaryColor(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Could not connect to the literary feed. Please check your network and try again.',
                    textAlign: TextAlign.center,
                    style: AppTypography.uiBody.copyWith(
                      color: AppColors.textSecondaryColor(context),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => ref.refresh(feedStoriesProvider),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.burntSienna,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Reconnect'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    final rawStories = storiesAsync.value ?? [];
    final stories = rawStories.where((s) {
      if (s.isDeleted || s.status != 'published') return false;
      if (selectedCategory.toLowerCase() == 'all') return true;
      return s.categorySlug.toLowerCase() == selectedCategory.toLowerCase();
    }).toList();

    // Empty state for current filter
    if (stories.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyStateWidget(
            icon: Icons.auto_stories_outlined,
            title: 'A quiet parchment awaits...',
            message: selectedCategory == 'all'
                ? 'No tales have been whispered yet. Be the first soul to write onto the parchment.'
                : 'No stories found in this topic yet. Share your voice or explore other collections.',
            action: ElevatedButton(
              onPressed: () {
                if (!WrittleAuthGuard.check(
                  context,
                  ref,
                  title: 'Pen a Story',
                  message: 'Please sign in or create an account to start writing stories in Writelle.',
                )) {
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const StoryEditorScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.burntSienna,
                foregroundColor: Colors.white,
              ),
              child: const Text('Pen a Story'),
            ),
          ),
        ),
      ];
    }

    // Hybrid Minimum Spotlight:
    // Guarantees at least 15 minutes of hero spotlight before newer arrivals take over.
    // Remaining stories (including newer arrivals waiting their turn) flow into Recent Chronicles.
    final heroStory = resolveSpotlightHero(stories);
    final remainingStories = stories
        .where((s) => s.id != heroStory.id)
        .toList();

    return [
      // Subtle loading progress line if updating category in background
      if (storiesAsync.isLoading)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.burntSienna,
              backgroundColor: Colors.transparent,
            ),
          ),
        ),

      // 4. Featured Hero Centerpiece
      const SliverToBoxAdapter(
        child: WrittleSectionHeader(
          kicker: 'FEATURED TALE',
          title: 'Curated for this Hour',
          padding: EdgeInsets.fromLTRB(20, 14, 20, 6),
        ),
      ),
      SliverToBoxAdapter(
        child: Builder(
          builder: (context) {
            final effectiveHero = interactionNotifier.getEffectiveStory(
              heroStory,
            );
            return WrittleFeaturedStory(
              story: effectiveHero,
              showBookmark: true,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => StoryReaderScreen(story: effectiveHero),
                  ),
                );
              },
              onCommentTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => StoryReaderScreen(
                      story: effectiveHero,
                      openCommentsOnEnter: true,
                    ),
                  ),
                );
              },
              onLikeTap: () {
                interactionNotifier.toggleLike(effectiveHero, context: context);
              },
              onBookmarkTap: () {
                interactionNotifier.toggleBookmark(
                  effectiveHero,
                  context: context,
                );
              },
            );
          },
        ),
      ),

      // 5. Contrast Feature Panel: Dark Espresso Philosophy Card
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
          child: WrittlePaperSurface(
            variant: PaperSurfaceVariant.espresso,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            borderRadius: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.burntSienna.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.edit_note_rounded,
                        size: 18,
                        color: AppColors.warmSand,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      ethos.header,
                      style: AppTypography.kicker.copyWith(
                        color: AppColors.warmSand,
                        fontSize: 10,
                        letterSpacing: 1.2,
                      ),
                    ),
                    if (isAdmin) ...[
                      const Spacer(),
                      InkWell(
                        onTap: () => WrittleEditEthosSheet.show(context),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.burntSienna.withValues(
                              alpha: 0.20,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.warmSand.withValues(alpha: 0.25),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.edit_outlined,
                                size: 12,
                                color: AppColors.warmSand,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Edit',
                                style: AppTypography.captionMeta.copyWith(
                                  color: AppColors.warmSand,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  ethos.quote,
                  style: AppTypography.pullQuote.copyWith(
                    color: AppColors.warmIvory,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        ethos.subtext,
                        style: AppTypography.captionMeta.copyWith(
                          color: AppColors.warmSand.withValues(alpha: 0.7),
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () {
                        if (!WrittleAuthGuard.check(
                          context,
                          ref,
                          title: 'Pen a Story',
                          message: 'Please sign in or create an account to start writing stories in Writelle.',
                        )) {
                          return;
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const StoryEditorScreen(),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.burntSienna,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.draw_outlined,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              ethos.buttonLabel,
                              style: AppTypography.buttonText.copyWith(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),

      // 6. Recent Stories Section Header
      if (remainingStories.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: WrittleSectionHeader(
            kicker: 'VOICES & REFLECTIONS',
            title: 'Recent Chronicles',
            subtitle: 'Latest submissions shared with the sanctuary',
            actionText: 'Explore More',
            onActionTap: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SearchScreen()));
            },
          ),
        ),

        // 7. Editorial Story Cards
        SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            final story = interactionNotifier.getEffectiveStory(
              remainingStories[index],
            );
            return RepaintBoundary(
              child: StoryCard(
                story: story,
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
              ),
            );
          }, childCount: remainingStories.length),
        ),
      ],

      const SliverToBoxAdapter(child: SizedBox(height: 32)),
    ];
  }
}
