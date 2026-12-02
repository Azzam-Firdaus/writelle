import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/admin_models.dart';

/// Tab 0: Sanctuary Pulse (Platform Overview Metrics & Quick Actions).
class AdminPulseTab extends StatelessWidget {
  final AdminStatsModel? stats;
  final bool isLoading;
  final Future<void> Function() onRefresh;
  final void Function(int tabIndex, {String? filter}) onNavigateToTab;
  final VoidCallback onForgeRealm;

  const AdminPulseTab({
    super.key,
    required this.stats,
    required this.isLoading,
    required this.onRefresh,
    required this.onNavigateToTab,
    required this.onForgeRealm,
  });

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.uiHeadline.copyWith(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(icon, size: 18, color: accentColor),
              ],
            ),
            Text(
              value,
              style: AppTypography.displayTitle.copyWith(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              subtitle,
              style: AppTypography.captionMeta.copyWith(
                fontSize: 11,
                color: AppColors.textTertiary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.surfaceWarm,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppColors.accentPrimary, size: 20),
          ),
          title: Text(title, style: AppTypography.uiHeadline.copyWith(fontSize: 14)),
          subtitle: Text(subtitle, style: AppTypography.captionMeta),
          trailing: const Icon(Icons.chevron_right, size: 18, color: AppColors.textTertiary),
          onTap: onTap,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final data = stats ?? const AdminStatsModel();

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.accentPrimary,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          24 + MediaQuery.paddingOf(context).bottom + 48,
        ),
        children: [
          // Sanctuary Health Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderLight),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: data.pendingReports > 0
                        ? AppColors.error.withValues(alpha: 0.12)
                        : AppColors.success.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    data.pendingReports > 0
                        ? Icons.shield_outlined
                        : Icons.check_circle_outline,
                    color: data.pendingReports > 0
                        ? AppColors.error
                        : AppColors.success,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.pendingReports > 0
                            ? '${data.pendingReports} Whispers Await Moderation'
                            : 'Sanctuary is Sheltered & Serene',
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        data.pendingReports > 0
                            ? 'Curators are invited to review reported scrolls for community sanctity.'
                            : 'All scrolls comply with peace and editorial harmony.',
                        style: AppTypography.uiBody.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Platform Metrics Grid
          Text(
            'Sanctuary Metrics',
            style: AppTypography.storyHeading.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.35,
            children: [
              _buildMetricCard(
                title: 'Total Scrolls',
                value: '${data.totalStories}',
                subtitle: '${data.publishedStories} public scrolls',
                icon: Icons.menu_book_outlined,
                accentColor: AppColors.accentPrimary,
                onTap: () => onNavigateToTab(2),
              ),
              _buildMetricCard(
                title: 'Veiled Scrolls',
                value: '${data.moderatedStories}',
                subtitle: 'Held under moderation',
                icon: Icons.visibility_off_outlined,
                accentColor: AppColors.accentSubtle,
                onTap: () => onNavigateToTab(2, filter: 'moderated'),
              ),
              _buildMetricCard(
                title: 'Flagged Reports',
                value: '${data.pendingReports}',
                subtitle: '${data.totalReports} all time filed',
                icon: Icons.flag_outlined,
                accentColor: AppColors.error,
                onTap: () => onNavigateToTab(1),
              ),
              _buildMetricCard(
                title: 'Active Curators',
                value: '${data.totalCurators}',
                subtitle: 'Guardians of sanctuary',
                icon: Icons.shield_outlined,
                accentColor: AppColors.accentPrimary,
                onTap: () => onNavigateToTab(5),
              ),
              _buildMetricCard(
                title: 'Registered Scribes',
                value: '${data.totalAuthors}',
                subtitle: 'Voices in sanctuary',
                icon: Icons.people_outline,
                accentColor: AppColors.success,
                onTap: () => onNavigateToTab(5),
              ),
              _buildMetricCard(
                title: 'Realms of Thought',
                value: '${data.totalCategories}',
                subtitle: 'Story categories',
                icon: Icons.category_outlined,
                accentColor: AppColors.accentPrimary,
                onTap: () => onNavigateToTab(4),
              ),
              _buildMetricCard(
                title: 'Trash / Retained',
                value: '${data.deletedStories}',
                subtitle: 'Quarantined via reports',
                icon: Icons.delete_outline,
                accentColor: AppColors.error,
                onTap: () => onNavigateToTab(3),
              ),
            ],
          ),
          const SizedBox(height: 28),

          // Quick Operations
          Text(
            'Curator Operations',
            style: AppTypography.storyHeading.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 12),
          _buildQuickActionTile(
            title: 'Audit Moderation Queue',
            subtitle: 'Inspect tales flagged for violations',
            icon: Icons.shield_outlined,
            onTap: () => onNavigateToTab(1),
          ),
          _buildQuickActionTile(
            title: 'Inspect Trash Chamber (14d)',
            subtitle: '${data.deletedStories} discarded scrolls awaiting retention',
            icon: Icons.delete_outline,
            onTap: () => onNavigateToTab(3),
          ),
          _buildQuickActionTile(
            title: 'Audit Chronicles & Logs',
            subtitle: 'Review actions performed by curators',
            icon: Icons.history_edu_outlined,
            onTap: () => onNavigateToTab(6),
          ),
          _buildQuickActionTile(
            title: 'Forge New Realm',
            subtitle: 'Create a new topic or category for writers',
            icon: Icons.add_circle_outline,
            onTap: onForgeRealm,
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
