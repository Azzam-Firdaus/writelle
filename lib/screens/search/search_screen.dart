import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/follow_toggle_action.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/story_card.dart';
import '../../core/widgets/writtle_ambient_background.dart';
import '../../core/widgets/writtle_avatar.dart';
import '../../core/widgets/writtle_paper_surface.dart';
import '../../core/widgets/writtle_story_skeleton.dart';
import '../profile/widgets/profile_admin_badge.dart';
import '../profile/widgets/profile_follow_button.dart';
import '../../models/category_model.dart';
import '../../models/story_model.dart';
import '../../models/user_profile_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/feed_provider.dart';
import '../../providers/story_interaction_provider.dart';
import '../../repositories/follow_repository.dart';
import '../../repositories/story_repository.dart';
import '../profile/public_profile_screen.dart';
import '../reader/story_reader_screen.dart';

enum SearchScope {
  stories('Chronicles', Icons.auto_stories_outlined),
  authors('Scribes', Icons.people_outline);

  final String label;
  final IconData icon;
  const SearchScope(this.label, this.icon);
}

enum StorySortOption {
  latest('Newest'),
  mostLiked('Most Beloved');

  final String label;
  const StorySortOption(this.label);
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _searchController = TextEditingController();
  SearchScope _selectedScope = SearchScope.stories;
  StorySortOption _selectedSort = StorySortOption.latest;
  String _selectedCategorySlug = 'all';
  Timer? _debounceTimer;

  void _onSearchChanged(String _) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() {});
    });
  }

  void _onSearchClear() {
    _debounceTimer?.cancel();
    _searchController.clear();
    setState(() {});
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(storyInteractionProvider);
    final storiesAsync = ref.watch(exploreStoriesProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final categories =
        (categoriesAsync.value != null && categoriesAsync.value!.isNotEmpty)
        ? categoriesAsync.value!
        : StoryRepository.defaultCategories;

    return WrittleAmbientBackground(
      variant: AmbientVariant.explore,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: Navigator.canPop(context)
              ? IconButton(
                  icon: Icon(
                    Icons.arrow_back_ios_new,
                    size: 18,
                    color: AppColors.textPrimaryColor(context),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                )
              : null,
          title: Text(
            'Explore',
            style: AppTypography.pageHeader.copyWith(
              color: AppColors.textPrimaryColor(context),
            ),
          ),
          actions: [
            if (_searchController.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.clear, size: 20),
                tooltip: 'Clear inquiry',
                onPressed: _onSearchClear,
              ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Refined Search Input on Tactile Paper Surface
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: WrittlePaperSurface(
                variant: PaperSurfaceVariant.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 2,
                ),
                borderRadius: 14,
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  style: AppTypography.uiHeadline.copyWith(
                    fontWeight: FontWeight.normal,
                    fontSize: 14.5,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Seek tales, authors, or whispered truths...',
                    hintStyle: AppTypography.uiBody.copyWith(
                      color: AppColors.textTertiaryColor(context),
                      fontSize: 13.5,
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      color: AppColors.burntSienna,
                      size: 20,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: _onSearchClear,
                          )
                        : null,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),

            // 2. Scope Switcher (Chronicles vs Scribes)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Row(
                children: SearchScope.values.map((scope) {
                  final isSelected = _selectedScope == scope;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: InkWell(
                      onTap: () => setState(() => _selectedScope = scope),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.burntSienna
                              : AppColors.softParchment,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.burntSienna
                                : AppColors.borderLight,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              scope.icon,
                              size: 14,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.textPrimaryColor(context),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              scope.label,
                              style: AppTypography.captionMeta.copyWith(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.textPrimaryColor(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            if (_selectedScope == SearchScope.stories) ...[
              // 3. Compact Sort & Category Filter Row
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18.0,
                  vertical: 4.0,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        ...StorySortOption.values.map((sort) {
                          final isSelected = _selectedSort == sort;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6.0),
                            child: InkWell(
                              onTap: () => setState(() => _selectedSort = sort),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppColors.espresso
                                      : AppColors.softParchment,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppColors.espresso
                                        : AppColors.borderLight,
                                  ),
                                ),
                                child: Text(
                                  sort.label,
                                  style: AppTypography.captionMeta.copyWith(
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.textPrimaryColor(context),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(width: 4),
                        _buildCategoryDropdown(context, categories),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ],

            Divider(
              height: 1,
              thickness: 1,
              color: AppColors.borderColor(context).withValues(alpha: 0.7),
            ),

            // 5. Results Content (Stories or Authors)
            Expanded(
              child: _selectedScope == SearchScope.stories
                  ? _buildStoriesContent(storiesAsync)
                  : _buildAuthorsContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryDropdown(
    BuildContext context,
    List<CategoryModel> categories,
  ) {
    final isCustomActive = _selectedCategorySlug != 'all';
    final activeCat = categories.cast<CategoryModel?>().firstWhere(
      (c) => c?.slug.toLowerCase() == _selectedCategorySlug.toLowerCase(),
      orElse: () => null,
    );
    final activeName =
        activeCat?.name ??
        (_selectedCategorySlug == 'all'
            ? 'All Categories'
            : _selectedCategorySlug);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<String>(
          tooltip: 'Select Category',
          initialValue: _selectedCategorySlug,
          color: AppColors.surface(context),
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: AppColors.borderColor(context).withValues(alpha: 0.5),
            ),
          ),
          onSelected: (slug) {
            HapticFeedback.lightImpact();
            setState(() => _selectedCategorySlug = slug);
          },
          itemBuilder: (ctx) => [
            PopupMenuItem<String>(
              value: 'all',
              height: 38,
              child: Row(
                children: [
                  Icon(
                    Icons.all_inclusive_rounded,
                    size: 16,
                    color: _selectedCategorySlug == 'all'
                        ? AppColors.burntSienna
                        : AppColors.mutedCocoa,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'All Categories',
                      style: AppTypography.captionMeta.copyWith(
                        fontSize: 12.5,
                        fontWeight: _selectedCategorySlug == 'all'
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _selectedCategorySlug == 'all'
                            ? AppColors.burntSienna
                            : AppColors.textPrimaryColor(context),
                      ),
                    ),
                  ),
                  if (_selectedCategorySlug == 'all')
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: AppColors.burntSienna,
                    ),
                ],
              ),
            ),
            if (categories.isNotEmpty) const PopupMenuDivider(height: 8),
            ...categories.map((cat) {
              final isSelected =
                  _selectedCategorySlug.toLowerCase() == cat.slug.toLowerCase();
              return PopupMenuItem<String>(
                value: cat.slug,
                height: 38,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        cat.name,
                        style: AppTypography.captionMeta.copyWith(
                          fontSize: 12.5,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? AppColors.burntSienna
                              : AppColors.textPrimaryColor(context),
                        ),
                      ),
                    ),
                    if (isSelected)
                      const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: AppColors.burntSienna,
                      ),
                  ],
                ),
              );
            }),
          ],
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isCustomActive
                  ? AppColors.burntSienna
                  : AppColors.softParchment,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isCustomActive
                    ? AppColors.burntSienna
                    : AppColors.borderLight,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  activeName,
                  style: AppTypography.captionMeta.copyWith(
                    fontSize: 11,
                    fontWeight: isCustomActive
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: isCustomActive
                        ? Colors.white
                        : AppColors.textPrimaryColor(context),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 15,
                  color: isCustomActive
                      ? Colors.white
                      : AppColors.textSecondaryColor(context),
                ),
              ],
            ),
          ),
        ),
        if (isCustomActive) ...[
          const SizedBox(width: 4),
          InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _selectedCategorySlug = 'all');
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.burntSienna.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close,
                size: 11,
                color: AppColors.burntSienna,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStoriesContent(AsyncValue<List<StoryModel>> storiesAsync) {
    final interactionNotifier = ref.read(storyInteractionProvider.notifier);
    return storiesAsync.when(
      skipLoadingOnReload: true,
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12.0),
        child: WrittleStorySkeleton(count: 3),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Sanctuary chronicles are momentarily quiet.',
                textAlign: TextAlign.center,
                style: AppTypography.storyHeading.copyWith(
                  fontSize: 16,
                  color: AppColors.textPrimaryColor(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Please check your network connection and reload.',
                textAlign: TextAlign.center,
                style: AppTypography.captionMeta.copyWith(
                  color: AppColors.textSecondaryColor(context),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => ref.refresh(exploreStoriesProvider),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reload'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.burntSienna,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
      data: (allStories) {
        final query = _searchController.text.trim().toLowerCase();

        // 1. Deduplicate by unique story ID to guarantee no duplicate cards or buttons
        final seenIds = <String>{};
        final uniqueStories = allStories
            .where((s) => seenIds.add(s.id))
            .toList();

        var filtered = uniqueStories.where((s) {
          if (_selectedCategorySlug != 'all' &&
              s.categorySlug.toLowerCase() !=
                  _selectedCategorySlug.toLowerCase()) {
            return false;
          }
          if (query.isEmpty) return true;
          return s.title.toLowerCase().contains(query) ||
              s.authorName.toLowerCase().contains(query) ||
              s.categoryName.toLowerCase().contains(query) ||
              s.content.toLowerCase().contains(query);
        }).toList();

        switch (_selectedSort) {
          case StorySortOption.latest:
            filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          case StorySortOption.mostLiked:
            filtered.sort((a, b) => b.likesCount.compareTo(a.likesCount));
        }

        if (filtered.isEmpty) {
          return RefreshIndicator(
            color: AppColors.burntSienna,
            backgroundColor: AppColors.softParchment,
            onRefresh: () async {
              ref.invalidate(exploreStoriesProvider);
              ref.invalidate(categoriesProvider);
              await ref.read(exploreStoriesProvider.future);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 48),
                child: EmptyStateWidget(
                  icon: Icons.search_off_outlined,
                  title: 'No echoes discovered',
                  message: query.isNotEmpty
                      ? 'No stories match your inquiry "$query". Seek another truth or explore different topics.'
                      : 'No stories dwell under this topic yet.',
                ),
              ),
            ),
          );
        }

        return RefreshIndicator(
          color: AppColors.burntSienna,
          backgroundColor: AppColors.softParchment,
          onRefresh: () async {
            ref.invalidate(exploreStoriesProvider);
            ref.invalidate(categoriesProvider);
            await ref.read(exploreStoriesProvider.future);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (storiesAsync.isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 2,
                        ),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: AppColors.burntSienna,
                          backgroundColor: Colors.transparent,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                      child: Row(
                        children: [
                          Text(
                            '${filtered.length} CHRONICLES FOUND',
                            style: AppTypography.kicker.copyWith(
                              color: AppColors.mutedCocoa,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final story = interactionNotifier.getEffectiveStory(
                    filtered[index],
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
                        interactionNotifier.toggleBookmark(
                          story,
                          context: context,
                        );
                      },
                    ),
                  );
                }, childCount: filtered.length),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAuthorsContent() {
    final query = _searchController.text.trim();
    final currentUserId = ref.watch(authRepositoryProvider).currentUser?.id;
    final authorsAsync = ref.watch(searchAuthorsProvider(query));

    return authorsAsync.when(
      skipLoadingOnReload: true,
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(color: AppColors.burntSienna),
        ),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Could not seek authors right now.',
                textAlign: TextAlign.center,
                style: AppTypography.storyHeading.copyWith(
                  fontSize: 16,
                  color: AppColors.textPrimaryColor(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Please check your connection and tap reload.',
                textAlign: TextAlign.center,
                style: AppTypography.captionMeta.copyWith(
                  color: AppColors.textSecondaryColor(context),
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => ref.refresh(searchAuthorsProvider(query)),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reload'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.burntSienna,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
      data: (authors) {
        if (authors.isEmpty) {
          return RefreshIndicator(
            color: AppColors.burntSienna,
            backgroundColor: AppColors.softParchment,
            onRefresh: () async {
              ref.invalidate(searchAuthorsProvider(query));
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 48),
                child: EmptyStateWidget(
                  icon: Icons.person_search_outlined,
                  title: 'No scribes discovered',
                  message: query.isNotEmpty
                      ? 'No author matches "$query". Search another pen name.'
                      : 'Enter a pen name above to explore sanctuary authors.',
                ),
              ),
            ),
          );
        }

        return RefreshIndicator(
          color: AppColors.burntSienna,
          backgroundColor: AppColors.softParchment,
          onRefresh: () async {
            ref.invalidate(searchAuthorsProvider(query));
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            itemCount: authors.length + 1,
            itemBuilder: (context, idx) {
              if (idx == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
                  child: Text(
                    '${authors.length} AUTHORS IN SANCTUARY',
                    style: AppTypography.kicker.copyWith(
                      color: AppColors.mutedCocoa,
                      fontSize: 10,
                    ),
                  ),
                );
              }

              final UserProfileModel author = authors[idx - 1];
              final isMe = author.id == currentUserId;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: WrittlePaperSurface(
                  key: ValueKey('author_card_${author.id}'),
                  variant: PaperSurfaceVariant.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  borderRadius: 14,
                  child: InkWell(
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PublicProfileScreen(
                            authorId: author.id,
                            initialPenName: author.penName,
                          ),
                        ),
                      );
                      if (context.mounted) {
                        ref.invalidate(exploreStoriesProvider);
                        ref.invalidate(searchAuthorsProvider(query));
                        ref.invalidate(isFollowingTargetProvider(author.id));
                        ref.invalidate(userFollowStatsProvider(author.id));
                      }
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Row(
                      children: [
                        WrittleAvatar(
                          avatarUrl: author.avatarUrl,
                          radius: 22,
                          fallbackInitial: author.penName.isNotEmpty
                              ? author.penName[0]
                              : 'W',
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      isMe ? 'You' : author.penName,
                                      style: AppTypography.storyHeading
                                          .copyWith(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (!isMe && author.isSuperAdmin) ...[
                                    const SizedBox(width: 4),
                                    const ProfileAdminBadge(),
                                  ],
                                ],
                              ),
                              if (author.bio != null &&
                                  author.bio!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  author.bio!,
                                  style: AppTypography.uiBody.copyWith(
                                    fontSize: 12,
                                    color: AppColors.textTertiary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _AuthorFollowButton(authorId: author.id),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _AuthorFollowButton extends ConsumerStatefulWidget {
  final String authorId;
  const _AuthorFollowButton({required this.authorId});

  @override
  ConsumerState<_AuthorFollowButton> createState() =>
      _AuthorFollowButtonState();
}

class _AuthorFollowButtonState extends ConsumerState<_AuthorFollowButton> {
  bool _isToggling = false;

  @override
  Widget build(BuildContext context) {
    final authRepo = ref.watch(authRepositoryProvider);
    final currentUserId = authRepo.currentUser?.id;

    if (currentUserId == widget.authorId) {
      return const SizedBox.shrink();
    }

    final isFollowingAsync = ref.watch(
      isFollowingTargetProvider(widget.authorId),
    );
    final isFollowing = isFollowingAsync.value ?? false;

    return ProfileFollowButton(
      width: 88,
      isFollowing: isFollowing,
      isLoading: _isToggling,
      onPressed: () {
        final messenger = ScaffoldMessenger.of(context);
        FollowToggleAction.run(
          ref: ref,
          context: context,
          currentUserId: currentUserId,
          targetUserId: widget.authorId,
          isFollowing: isFollowing,
          promptGuest: true,
          onStart: () => setState(() => _isToggling = true),
          onFinish: () {
            if (mounted) setState(() => _isToggling = false);
          },
          onError: (e) {
            if (mounted) {
              messenger.showSnackBar(
                SnackBar(content: Text('Could not update connection: $e')),
              );
            }
          },
          invalidateProviders: () {
            // FollowToggleAction only reaches here for a signed-in user.
            final uid = currentUserId!;
            ref.invalidate(isFollowingTargetProvider(widget.authorId));
            ref.invalidate(userFollowStatsProvider(widget.authorId));
            ref.invalidate(userFollowStatsProvider(uid));
            ref.invalidate(userFollowersProvider(widget.authorId));
            ref.invalidate(userFollowingProvider(widget.authorId));
            ref.invalidate(userFollowersProvider(uid));
            ref.invalidate(userFollowingProvider(uid));
          },
        );
      },
    );
  }
}
