import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/admin_models.dart';
import 'admin_filter_chip.dart';

/// Tab 5: Chronicles & Audit Logs (Curator operational audit trail).
class AdminAuditLogsTab extends StatelessWidget {
  final List<CuratorAuditLogModel> auditLogs;
  final bool isLoading;
  final String typeFilter;
  final ValueChanged<String> onTypeFilterChanged;
  final Future<void> Function() onRefresh;

  const AdminAuditLogsTab({
    super.key,
    required this.auditLogs,
    required this.isLoading,
    required this.typeFilter,
    required this.onTypeFilterChanged,
    required this.onRefresh,
  });

  String _formatTimestamp(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  Widget _buildAuditLogCard(CuratorAuditLogModel log) {
    IconData actionIcon;
    Color actionColor;
    String actionTitle;

    switch (log.action) {
      case 'moderate_story':
        actionIcon = Icons.visibility_off_outlined;
        actionColor = AppColors.error;
        actionTitle = 'Sheltered Story';
      case 'restore_story':
        actionIcon = Icons.visibility_outlined;
        actionColor = AppColors.success;
        actionTitle = 'Restored Story';
      case 'delete_story':
        actionIcon = Icons.delete_outline;
        actionColor = AppColors.error;
        actionTitle = 'Moved to Trash';
      case 'permanent_delete_story':
        actionIcon = Icons.delete_forever_outlined;
        actionColor = AppColors.error;
        actionTitle = 'Permanently Purged';
      case 'review_report':
        actionIcon = Icons.check_circle_outline;
        actionColor = AppColors.success;
        actionTitle = 'Reviewed Report';
      case 'dismiss_report':
        actionIcon = Icons.cancel_outlined;
        actionColor = AppColors.textSecondary;
        actionTitle = 'Dismissed Report';
      case 'create_category':
        actionIcon = Icons.add_circle_outline;
        actionColor = AppColors.accentPrimary;
        actionTitle = 'Forged Realm';
      case 'update_category':
        actionIcon = Icons.edit_outlined;
        actionColor = AppColors.accentSubtle;
        actionTitle = 'Refined Realm';
      case 'delete_category':
        actionIcon = Icons.folder_delete_outlined;
        actionColor = AppColors.error;
        actionTitle = 'Dissolved Realm';
      case 'assign_curator':
        actionIcon = Icons.verified_user_outlined;
        actionColor = AppColors.success;
        actionTitle = 'Appointed Curator';
      case 'demote_curator':
        actionIcon = Icons.person_remove_outlined;
        actionColor = AppColors.error;
        actionTitle = 'Revoked Curator';
      default:
        actionIcon = Icons.info_outline;
        actionColor = AppColors.accentPrimary;
        actionTitle = 'Platform Action';
    }

    final timeStr = _formatTimestamp(log.createdAt);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: actionColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(actionIcon, size: 18, color: actionColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      actionTitle,
                      style: AppTypography.uiHeadline.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: actionColor,
                      ),
                    ),
                    Text(
                      timeStr,
                      style: AppTypography.captionMeta.copyWith(fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                RichText(
                  text: TextSpan(
                    style: AppTypography.uiBody.copyWith(fontSize: 13),
                    children: [
                      TextSpan(
                        text: log.curatorName,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      ),
                      const TextSpan(text: ' executed on '),
                      TextSpan(
                        text: log.targetTitle ?? log.targetId ?? 'item',
                        style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.accentPrimary),
                      ),
                    ],
                  ),
                ),
                if (log.details != null && log.details!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    log.details!,
                    style: AppTypography.captionMeta.copyWith(
                      color: AppColors.textSecondary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter Chips
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          color: AppColors.surfaceLight,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                AdminFilterChip(
                  label: 'All Actions',
                  value: 'all',
                  activeValue: typeFilter,
                  onSelected: onTypeFilterChanged,
                ),
                const SizedBox(width: 8),
                AdminFilterChip(
                  label: 'Stories',
                  value: 'story',
                  activeValue: typeFilter,
                  onSelected: onTypeFilterChanged,
                ),
                const SizedBox(width: 8),
                AdminFilterChip(
                  label: 'Reports',
                  value: 'report',
                  activeValue: typeFilter,
                  onSelected: onTypeFilterChanged,
                ),
                const SizedBox(width: 8),
                AdminFilterChip(
                  label: 'Realms',
                  value: 'category',
                  activeValue: typeFilter,
                  onSelected: onTypeFilterChanged,
                ),
                const SizedBox(width: 8),
                AdminFilterChip(
                  label: 'Curators',
                  value: 'user',
                  activeValue: typeFilter,
                  onSelected: onTypeFilterChanged,
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),

        // Logs List
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : auditLogs.isEmpty
                  ? RefreshIndicator(
                      onRefresh: onRefresh,
                      color: AppColors.accentPrimary,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        children: [
                          Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.history_edu_outlined, size: 48, color: AppColors.textTertiary),
                                const SizedBox(height: 12),
                                Text(
                                  'No audit logs recorded yet',
                                  style: AppTypography.storyHeading.copyWith(fontSize: 16),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Curator actions will be chronicled here in real-time.',
                                  style: AppTypography.uiBody.copyWith(color: AppColors.textSecondary),
                                ),
                                const SizedBox(height: 16),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textPrimary,
                                    side: const BorderSide(color: AppColors.borderLight),
                                  ),
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Refresh Logs'),
                                  onPressed: onRefresh,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: onRefresh,
                      color: AppColors.accentPrimary,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          16,
                          16,
                          24 + MediaQuery.paddingOf(context).bottom + 48,
                        ),
                        itemCount: auditLogs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          if (index >= auditLogs.length) return const SizedBox.shrink();
                          final log = auditLogs[index];
                          return _buildAuditLogCard(log);
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
