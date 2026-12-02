import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Open editorial tab for browsing story categories.
class CategoryChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final bool showLeadingDivider;

  const CategoryChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.showLeadingDivider = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedColor = isDark
        ? AppColors.accentPrimaryDark
        : AppColors.burntSienna;
    final labelColor = isDark
        ? AppColors.textSecondaryDark
        : AppColors.mutedCocoa;

    return Padding(
      padding: const EdgeInsets.only(right: 22),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLeadingDivider)
            Padding(
              padding: const EdgeInsets.only(right: 22),
              child: Container(
                width: 1,
                height: 18,
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
          Semantics(
            button: true,
            selected: isSelected,
            label: label,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(2),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeInOut,
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.only(top: 10, bottom: 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isSelected ? selectedColor : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Center(
                  child: Text(
                    label,
                    style: AppTypography.uiBodyMedium.copyWith(
                      fontSize: isSelected ? 14 : 13.5,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      letterSpacing: 0,
                      color: isSelected
                          ? (isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.espresso)
                          : labelColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
