import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/story_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'writtle_editorial_content.dart';

/// Editorial Quote Card (Medium & Substack inspired) for Writelle.
/// Renders an evocative passage on Warm Parchment paper texture,
/// suitable for sharing to Instagram Stories, WhatsApp Status, and X.
class WrittleShareCard extends StatelessWidget {
  final StoryModel story;
  final String quote;

  const WrittleShareCard({
    super.key,
    required this.story,
    required this.quote,
  });

  /// Sanitizes quote text by stripping block markers and balancing markdown tags.
  static String sanitizeParagraph(String raw) {
    if (raw.trim().isEmpty) return '';
    var text = raw.trim();

    // Strip leading block markers (> or | or #)
    text = text.replaceFirst(RegExp(r'^(>|\|\t?|#+)\s*'), '');

    // Balance any unmatched == markers if selection clipped midway
    final eqCount = '=='.allMatches(text).length;
    if (eqCount % 2 != 0) {
      text = text.replaceAll('==', '');
    }

    // Balance any unmatched ** markers if clipped
    final starCount = RegExp(r'\*\*').allMatches(text).length;
    if (starCount % 2 != 0) {
      text = text.replaceAll('**', '');
    }

    return text;
  }

  @override
  Widget build(BuildContext context) {
    final authorLabel = story.isAnonymous
        ? 'an anonymous soul'
        : (story.authorName.trim().isNotEmpty ? story.authorName.trim() : 'a fellow writer');

    // Split multi-paragraph quotes cleanly
    final rawQuote = quote.isNotEmpty ? quote : story.title;
    final paragraphs = rawQuote
        .split(RegExp(r'\n\s*\n'))
        .map((p) => sanitizeParagraph(p))
        .where((p) => p.isNotEmpty)
        .toList();

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 380),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF7F0), // Warm Parchment sanctuary paper
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE5DDD0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.espresso.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 28, 26, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Multi-Paragraph Evocative Quote (Large Serif with inline formatting, NO literal == or **)
              for (int i = 0; i < paragraphs.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    children: WrittleEditorialParser.parseInlineSpans(
                      paragraphs[i],
                      GoogleFonts.sourceSerif4(
                        fontSize: rawQuote.length > 140 ? 17.0 : 19.5,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w500,
                        height: 1.55,
                        color: AppColors.espresso,
                      ),
                      isDark: false,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 22),

              // 2. Classical Editorial Flourish / Divider
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 0.8,
                      color: const Color(0xFFDDD4C5),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '❦',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.burntSienna.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 0.8,
                      color: const Color(0xFFDDD4C5),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // 3. Story Title & Author attribution
              Text(
                story.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.storyHeading.copyWith(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  height: 1.3,
                  color: AppColors.espresso,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'by $authorLabel',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                  color: AppColors.mutedCocoa,
                ),
              ),

              const SizedBox(height: 18),

              // 4. Writelle Sanctuary Watermark
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.auto_stories_outlined,
                    size: 13,
                    color: AppColors.burntSienna,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Writelle',
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: AppColors.burntSienna,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      '• Sanctuary of Stories',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.4,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
