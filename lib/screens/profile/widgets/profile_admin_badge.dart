import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

class ProfileAdminBadge extends StatelessWidget {
  const ProfileAdminBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Writelle administrator',
      child: const Icon(
        Icons.diamond_outlined,
        size: 14,
        color: AppColors.burntSienna,
      ),
    );
  }
}
