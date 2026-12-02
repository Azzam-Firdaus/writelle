import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/writtle_avatar.dart';
import '../../../models/admin_models.dart';
import '../../profile/public_profile_screen.dart';

/// Tab 4: Scribes & Curators Directory (Author role delegation & lookup).
class AdminScribesTab extends StatelessWidget {
  final List<AdminAuthorModel> authors;
  final bool isLoading;
  final TextEditingController searchController;
  final bool isSuperAdmin;
  final bool canModerate;
  final Future<void> Function(AdminAuthorModel author) onSendWarning;
  final String? currentUserId;
  final ValueChanged<String> onSearchSubmitted;
  final VoidCallback onClearSearch;
  final Future<void> Function() onRefresh;
  final void Function(AdminAuthorModel author, String newRole) onUpdateUserRole;

  const AdminScribesTab({
    super.key,
    required this.authors,
    required this.isLoading,
    required this.searchController,
    required this.isSuperAdmin,
    required this.canModerate,
    required this.onSendWarning,
    required this.currentUserId,
    required this.onSearchSubmitted,
    required this.onClearSearch,
    required this.onRefresh,
    required this.onUpdateUserRole,
  });

  Widget _buildRoleBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.surfaceLight,
          child: TextField(
            controller: searchController,
            decoration: InputDecoration(
              hintText: 'Search scribes by pen name...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: onClearSearch,
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
            ),
            onSubmitted: onSearchSubmitted,
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : authors.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.person_search_outlined,
                        size: 48,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No scribes found',
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: onRefresh,
                  color: AppColors.accentPrimary,
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      24 + MediaQuery.paddingOf(context).bottom + 48,
                    ),
                    itemCount: authors.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index >= authors.length) {
                        return const SizedBox.shrink();
                      }
                      final author = authors[index];
                      return Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          child: ListTile(
                            leading: WrittleAvatar(
                              radius: 22,
                              avatarUrl: author.avatarUrl,
                              fallbackInitial: author.penName.isNotEmpty
                                  ? author.penName[0]
                                  : '?',
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    author.penName,
                                    style: AppTypography.storyHeading.copyWith(
                                      fontSize: 15,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (author.isSuperAdmin) ...[
                                  const SizedBox(width: 6),
                                  _buildRoleBadge(
                                    'ADMIN',
                                    AppColors.accentPrimary,
                                  ),
                                ] else if (author.isCurator) ...[
                                  const SizedBox(width: 6),
                                  _buildRoleBadge('CURATOR', AppColors.success),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              author.bio != null && author.bio!.isNotEmpty
                                  ? author.bio!
                                  : 'A quiet voice in the sanctuary',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.captionMeta,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (canModerate &&
                                    author.id != currentUserId) ...[
                                  PopupMenuButton<String>(
                                    icon: const Icon(
                                      Icons.more_vert,
                                      size: 18,
                                      color: AppColors.textSecondary,
                                    ),
                                    onSelected: (val) {
                                      if (val == 'promote') {
                                        onUpdateUserRole(author, 'curator');
                                      } else if (val == 'demote') {
                                        onUpdateUserRole(author, 'user');
                                      } else if (val == 'warn') {
                                        onSendWarning(author);
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(
                                        value: 'warn',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.warning_amber_rounded,
                                              size: 16,
                                              color: AppColors.error,
                                            ),
                                            SizedBox(width: 8),
                                            Text('Send warning'),
                                          ],
                                        ),
                                      ),
                                      if (isSuperAdmin &&
                                          author.role != 'curator' &&
                                          !author.isSuperAdmin)
                                        const PopupMenuItem(
                                          value: 'promote',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.shield_outlined,
                                                size: 16,
                                                color: AppColors.success,
                                              ),
                                              SizedBox(width: 8),
                                              Text('Appoint as Curator'),
                                            ],
                                          ),
                                        ),
                                      if (isSuperAdmin && author.isCurator)
                                        const PopupMenuItem(
                                          value: 'demote',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.person_outline,
                                                size: 16,
                                                color: AppColors.error,
                                              ),
                                              SizedBox(width: 8),
                                              Text(
                                                'Demote to Writer',
                                                style: TextStyle(
                                                  color: AppColors.error,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ] else ...[
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.chevron_right,
                                    size: 18,
                                    color: AppColors.textTertiary,
                                  ),
                                ],
                              ],
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => PublicProfileScreen(
                                    authorId: author.id,
                                    initialPenName: author.penName,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
