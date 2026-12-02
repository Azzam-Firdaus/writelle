import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Reusable filter chip pill for Admin CMS chambers.
class AdminFilterChip extends StatelessWidget {
  final String label;
  final String value;
  final String activeValue;
  final ValueChanged<String> onSelected;

  const AdminFilterChip({
    super.key,
    required this.label,
    required this.value,
    required this.activeValue,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = activeValue == value;
    return InkWell(
      onTap: () => onSelected(value),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.accentPrimary : AppColors.surfaceWarm,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.accentPrimary : AppColors.borderLight,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
