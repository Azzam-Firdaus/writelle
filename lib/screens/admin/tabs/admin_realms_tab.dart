import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/category_model.dart';

/// Tab 3: Realms of Thought (Categories CMS).
class AdminRealmsTab extends StatelessWidget {
  final List<CategoryModel> categories;
  final bool isLoading;
  final Future<void> Function() onRefresh;
  final VoidCallback onForgeRealm;
  final void Function(CategoryModel category) onEditRealm;
  final void Function(CategoryModel category) onDeleteRealm;

  const AdminRealmsTab({
    super.key,
    required this.categories,
    required this.isLoading,
    required this.onRefresh,
    required this.onForgeRealm,
    required this.onEditRealm,
    required this.onDeleteRealm,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: AppColors.surfaceLight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${categories.length} Realms Defined',
                style: AppTypography.uiHeadline.copyWith(fontSize: 14),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Forge Realm', style: TextStyle(fontSize: 13)),
                onPressed: onForgeRealm,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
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
                    itemCount: categories.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index >= categories.length) return const SizedBox.shrink();
                      final category = categories[index];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceWarm,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.folder_open_outlined, color: AppColors.accentPrimary, size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    category.name,
                                    style: AppTypography.storyHeading.copyWith(fontSize: 16),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Slug: #${category.slug}',
                                    style: AppTypography.captionMeta.copyWith(
                                      color: AppColors.accentPrimary,
                                      fontSize: 11,
                                    ),
                                  ),
                                  if (category.description != null && category.description!.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      category.description!,
                                      style: AppTypography.captionMeta.copyWith(color: AppColors.textSecondary),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
                              tooltip: 'Refine Realm',
                              onPressed: () => onEditRealm(category),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.error),
                              tooltip: 'Dissolve Realm',
                              onPressed: () => onDeleteRealm(category),
                            ),
                          ],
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
