import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/story_model.dart';
import '../../screens/reader/story_reader_screen.dart';
import '../services/writtle_share_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Modal bottom sheet giving readers two distinct sharing paths:
/// 1. Direct link sharing (WhatsApp, Telegram, X, or system share sheet)
/// 2. Visual quote card creation (via text highlighting inside the story reader)
class WrittleShareOptionsSheet extends StatelessWidget {
  final StoryModel story;
  final bool isInsideReader;

  const WrittleShareOptionsSheet({
    super.key,
    required this.story,
    this.isInsideReader = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF221C18) : const Color(0xFFFAF7F0);
    final borderColor = isDark ? const Color(0xFF332922) : const Color(0xFFE5DDD0);

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(color: borderColor, width: 1.2),
          left: BorderSide(color: borderColor, width: 1.2),
          right: BorderSide(color: borderColor, width: 1.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Drag Handle
              Center(
                child: Container(
                  width: 38,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF4A3B32) : const Color(0xFFD6CDC1),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 2. Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Share Tale',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.2,
                            color: AppColors.textPrimaryColor(context),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          story.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.captionMeta.copyWith(
                            color: AppColors.textSecondaryColor(context),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: AppColors.textSecondaryColor(context),
                    ),
                    splashRadius: 18,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 3. Option 1: Share Story Link
              _buildOptionTile(
                context,
                icon: Icons.link_rounded,
                title: 'Share Story Link',
                subtitle: 'Send reading link directly via WhatsApp, Telegram, X, or copy link',
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop();
                  WrittleShareService.shareStoryLink(
                    context: context,
                    story: story,
                  );
                },
              ),
              const SizedBox(height: 10),

              // 4. Option 2: Create Visual Quote Card
              _buildOptionTile(
                context,
                icon: Icons.format_quote_rounded,
                title: 'Create Visual Quote Card',
                subtitle: 'Highlight and block any sentence in the story to craft a quote card',
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.of(context).pop();
                  if (isInsideReader) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Highlight and select any text in the story, then tap 'Share as Quote'."),
                        duration: Duration(seconds: 4),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StoryReaderScreen(
                          story: story,
                          showQuoteGuideOnEnter: true,
                        ),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tileBg = isDark
        ? const Color(0xFF2A221C)
        : const Color(0xFFF4EFE6);
    final tileBorder = isDark
        ? const Color(0xFF382F26)
        : const Color(0xFFE2D8C7);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: tileBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tileBorder, width: 1.0),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.burntSienna.withValues(alpha: isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                color: AppColors.burntSienna,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.uiBody.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryColor(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.captionMeta.copyWith(
                      fontSize: 12,
                      height: 1.35,
                      color: AppColors.textSecondaryColor(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textSecondaryColor(context).withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}
