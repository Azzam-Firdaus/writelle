import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Quiet editorial category metadata shared by story cards and the reader.
class StoryCategoryLabel extends StatelessWidget {
  final String categoryName;
  final double fontSize;
  final bool onImage;
  final int maxLines;

  const StoryCategoryLabel({
    super.key,
    required this.categoryName,
    this.fontSize = 12,
    this.onImage = false,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: categoryName,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: onImage ? AppColors.canaryYellow : AppColors.burntSienna,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              categoryName,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.storyHeading.copyWith(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                height: 1.2,
                letterSpacing: 0,
                color: onImage ? Colors.white : AppColors.burntSienna,
                shadows: onImage
                    ? const [
                        Shadow(
                          color: Color(0x99000000),
                          offset: Offset(0, 1),
                          blurRadius: 3,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
