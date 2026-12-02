import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/admin_models.dart';
import 'admin_filter_chip.dart';

/// Tab 1: Moderation Chamber (Flagged Whisper Reports & Rapid Moderation Deck).
class AdminModerationTab extends StatelessWidget {
  final List<AdminReportModel> reports;
  final bool isLoading;
  final String statusFilter;
  final ValueChanged<String> onStatusFilterChanged;
  final Future<void> Function() onRefresh;
  final void Function(AdminReportModel report) onReadTale;
  final void Function(AdminReportModel report, String status) onUpdateStatus;
  final void Function(String storyId, String title, bool unmoderate)
  onModerateStory;
  final void Function(AdminReportModel report) onDeleteStory;
  final void Function(String storyId, String title) onRestoreStory;
  final void Function(String storyId, String title) onPermanentDeleteStory;

  const AdminModerationTab({
    super.key,
    required this.reports,
    required this.isLoading,
    required this.statusFilter,
    required this.onStatusFilterChanged,
    required this.onRefresh,
    required this.onReadTale,
    required this.onUpdateStatus,
    required this.onModerateStory,
    required this.onDeleteStory,
    required this.onRestoreStory,
    required this.onPermanentDeleteStory,
  });

  Widget _buildReportCard(BuildContext context, AdminReportModel report) {
    Color reasonColor;
    String reasonLabel;
    switch (report.reason.toLowerCase()) {
      case 'spam':
        reasonColor = AppColors.accentSubtle;
        reasonLabel = 'Spam & Solicitation';
      case 'harassment':
        reasonColor = AppColors.error;
        reasonLabel = 'Harassment';
      case 'hate_speech':
        reasonColor = Colors.purple.shade700;
        reasonLabel = 'Hate Speech';
      case 'explicit_content':
      case 'explicit':
        reasonColor = Colors.red.shade900;
        reasonLabel = 'Explicit Content';
      default:
        reasonColor = AppColors.textSecondary;
        reasonLabel = 'Rule Violation';
    }

    final isStoryModerated = report.storyStatus == 'moderated';
    final authorLabel = report.isStoryAnonymous
        ? 'Anonymous · account: ${report.moderationAuthorName ?? "Unknown"}'
        : report.storyAuthor ?? 'Unknown';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: report.status == 'pending'
              ? AppColors.error.withValues(alpha: 0.3)
              : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: reasonColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    reasonLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: reasonColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (report.isStoryDeleted) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.error.withValues(alpha: 0.3),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 10,
                            color: AppColors.error,
                          ),
                          SizedBox(width: 3),
                          Text(
                            'TRASH (14D)',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: report.status == 'pending'
                          ? AppColors.error.withValues(alpha: 0.1)
                          : (report.status == 'reviewed'
                                ? AppColors.success.withValues(alpha: 0.1)
                                : AppColors.surfaceWarm),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      report.status.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: report.status == 'pending'
                            ? AppColors.error
                            : (report.status == 'reviewed'
                                  ? AppColors.success
                                  : AppColors.textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            report.storyTitle,
            style: AppTypography.storyHeading.copyWith(fontSize: 17),
          ),
          const SizedBox(height: 4),
          Text(
            'Author: $authorLabel • Status: ${report.storyStatus ?? "published"}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.captionMeta.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (report.details != null && report.details!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surfaceWarm,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '“${report.details}”',
                style: AppTypography.uiBody.copyWith(
                  fontStyle: FontStyle.italic,
                  fontSize: 13,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 10),

          // Structured Action Deck (Responsive to prevent RenderFlex overflow)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Tier 1: Inspection & Triage (Responsive Wrap)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      side: const BorderSide(color: AppColors.borderLight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(
                      Icons.auto_stories_outlined,
                      size: 14,
                      color: AppColors.textPrimary,
                    ),
                    label: const Text(
                      'Read Tale',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    onPressed: () => onReadTale(report),
                  ),
                  if (report.status == 'pending') ...[
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accentPrimary.withValues(
                          alpha: 0.12,
                        ),
                        foregroundColor: AppColors.accentPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 14),
                      label: const Text(
                        'Mark Reviewed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () => onUpdateStatus(report, 'reviewed'),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 14),
                      label: const Text(
                        'Dismiss',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () => onUpdateStatus(report, 'dismissed'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),

              // Tier 2: Moderation & Admin Direct Story Deletion / Trash Recovery
              if (report.isStoryDeleted)
                Row(
                  children: [
                    // Restore to Sanctuary
                    Expanded(
                      flex: 3,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.restore_outlined, size: 15),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Restore to Sanctuary',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        onPressed: () =>
                            onRestoreStory(report.storyId, report.storyTitle),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Admin Permanent Deletion
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(
                          Icons.delete_forever_outlined,
                          size: 15,
                        ),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Purge Forever',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        onPressed: () => onPermanentDeleteStory(
                          report.storyId,
                          report.storyTitle,
                        ),
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    // Shield / Unveil Tale
                    Expanded(
                      flex: 3,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isStoryModerated
                              ? AppColors.success
                              : AppColors.burntSienna,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: Icon(
                          isStoryModerated
                              ? Icons.lock_open_outlined
                              : Icons.shield_outlined,
                          size: 15,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isStoryModerated
                                ? 'Unveil Tale'
                                : 'Shield & Moderate',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        onPressed: () => onModerateStory(
                          report.storyId,
                          report.storyTitle,
                          isStoryModerated,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Admin Direct Story Deletion
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 15),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Delete Story',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        onPressed: () => onDeleteStory(report),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter Header
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          color: AppColors.surfaceLight,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                AdminFilterChip(
                  label: 'Pending',
                  value: 'pending',
                  activeValue: statusFilter,
                  onSelected: onStatusFilterChanged,
                ),
                const SizedBox(width: 8),
                AdminFilterChip(
                  label: 'Reviewed',
                  value: 'reviewed',
                  activeValue: statusFilter,
                  onSelected: onStatusFilterChanged,
                ),
                const SizedBox(width: 8),
                AdminFilterChip(
                  label: 'Dismissed',
                  value: 'dismissed',
                  activeValue: statusFilter,
                  onSelected: onStatusFilterChanged,
                ),
                const SizedBox(width: 8),
                AdminFilterChip(
                  label: 'All Reports',
                  value: 'all',
                  activeValue: statusFilter,
                  onSelected: onStatusFilterChanged,
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),

        // Reports List
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : reports.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.done_all,
                        size: 48,
                        color: AppColors.success,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No reports in this chamber',
                        style: AppTypography.storyHeading.copyWith(
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'The sanctuary remains undisturbed.',
                        style: AppTypography.uiBody.copyWith(
                          color: AppColors.textSecondary,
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
                    itemCount: reports.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      if (index >= reports.length) {
                        return const SizedBox.shrink();
                      }
                      final report = reports[index];
                      return _buildReportCard(context, report);
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
