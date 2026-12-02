import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/story_model.dart';
import '../widgets/writtle_editorial_content.dart';
import '../widgets/writtle_share_modal.dart';
import '../widgets/writtle_share_options_sheet.dart';

/// Editorial Sharing Service for Writelle.
/// Crafts elegant Substack & Medium-inspired share snippets with
/// evocative quotes, author attribution, and Google Play Store link.
class WrittleShareService {
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.writelle.sanctuary';

  /// Cleans markdown tokens (==highlight==, **bold**, *italic*, # heading, etc.)
  /// leaving clean, beautiful plain text for sharing.
  static String cleanMarkdown(String raw) {
    if (raw.trim().isEmpty) return '';

    var cleaned = raw
        .replaceAllMapped(RegExp(r'==([\s\S]*?)=='), (m) => m[1] ?? '')
        .replaceAllMapped(RegExp(r'\*\*([\s\S]*?)\*\*'), (m) => m[1] ?? '')
        .replaceAllMapped(RegExp(r'\*([\s\S]*?)\*'), (m) => m[1] ?? '');

    final lines = cleaned.split('\n');
    final processedLines = lines.map((line) {
      var l = line.trim();
      l = l.replaceFirst(RegExp(r'^#{1,6}\s*'), '');
      l = l.replaceFirst(RegExp(r'^(>|\|\t?)\s*'), '');
      return l;
    }).toList();

    return processedLines.join('\n').trim();
  }

  /// Extracts an evocative quote from the story content.
  /// Prioritizes:
  /// 1. Standfirst / pull-quotes (> or |)
  /// 2. Subtitle or first narrative paragraph
  static String extractEvocativeQuote(String content, {int maxLength = 160}) {
    if (content.trim().isEmpty) return '';

    final lines = content.split('\n');

    // 1. Look for explicit blockquote lines
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('> ') ||
          trimmed.startsWith('| ') ||
          trimmed.startsWith('|\t')) {
        final quote = cleanMarkdown(trimmed);
        if (quote.isNotEmpty) {
          return _truncateAtWord(quote, maxLength);
        }
      }
    }

    // 2. Fall back to subtitle / first narrative sentence
    final subtitle = WrittleEditorialParser.extractSubtitle(content);
    final cleaned = cleanMarkdown(subtitle);
    if (cleaned.isNotEmpty) {
      return _truncateAtWord(cleaned, maxLength);
    }

    return '';
  }

  /// Extracts multiple evocative quotes from story content for quote card flipping.
  static List<String> extractEvocativeQuotes(
    String content, {
    int maxQuotes = 4,
  }) {
    if (content.trim().isEmpty) return [];

    final quotes = <String>[];
    final lines = content.split('\n');

    // 1. Explicit blockquotes (> or |)
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('> ') ||
          trimmed.startsWith('| ') ||
          trimmed.startsWith('|\t')) {
        final quote = cleanMarkdown(trimmed);
        if (quote.isNotEmpty && !quotes.contains(quote)) {
          quotes.add(_truncateAtWord(quote, 180));
          if (quotes.length >= maxQuotes) return quotes;
        }
      }
    }

    // 2. Highlighted text ==...==
    final highlightMatches = RegExp(r'==([\s\S]*?)==').allMatches(content);
    for (final m in highlightMatches) {
      final text = m.group(1)?.trim() ?? '';
      if (text.length > 15) {
        final quote = cleanMarkdown(text);
        if (quote.isNotEmpty && !quotes.contains(quote)) {
          quotes.add(_truncateAtWord(quote, 180));
          if (quotes.length >= maxQuotes) return quotes;
        }
      }
    }

    // 3. Subtitle / heading
    final subtitle = WrittleEditorialParser.extractSubtitle(content);
    final cleanSub = cleanMarkdown(subtitle);
    if (cleanSub.isNotEmpty && !quotes.contains(cleanSub)) {
      quotes.add(_truncateAtWord(cleanSub, 180));
      if (quotes.length >= maxQuotes) return quotes;
    }

    // 4. First narrative sentence
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty &&
          !trimmed.startsWith('#') &&
          !trimmed.startsWith('>') &&
          !trimmed.startsWith('|')) {
        final quote = cleanMarkdown(trimmed);
        if (quote.isNotEmpty && !quotes.contains(quote)) {
          quotes.add(_truncateAtWord(quote, 180));
          break;
        }
      }
    }

    return quotes;
  }

  /// Truncates text cleanly at word boundaries with an ellipsis if it exceeds maxLength.
  static String _truncateAtWord(String text, int maxLength) {
    if (text.length <= maxLength) return text;
    final truncated = text.substring(0, maxLength);
    final lastSpace = truncated.lastIndexOf(' ');
    if (lastSpace > 40) {
      return '${truncated.substring(0, lastSpace)}...';
    }
    return '$truncated...';
  }

  /// Composes the shared attribution block for every text-based share snippet:
  /// clean title, author attribution, sanctuary invitation, and Play Store link.
  static String _composeAttribution(StoryModel story) {
    final buffer = StringBuffer();

    final cleanTitle = cleanMarkdown(story.title);
    buffer.writeln('📖 $cleanTitle');

    final authorLabel = story.isAnonymous
        ? 'an anonymous soul'
        : (story.authorName.trim().isNotEmpty
              ? story.authorName.trim()
              : 'a fellow writer');
    buffer.writeln('✍️ By $authorLabel');
    buffer.writeln();

    buffer.writeln('Read the full tale in the Writelle sanctuary:');
    buffer.write(playStoreUrl);

    return buffer.toString();
  }

  /// Formats the literary Substack/Medium-style share snippet.
  static String buildShareText({
    required StoryModel story,
    String? selectedQuote,
  }) {
    final buffer = StringBuffer();

    // 1. Evocative Quote / Pull-quote
    final quote = (selectedQuote != null && selectedQuote.trim().isNotEmpty)
        ? cleanMarkdown(selectedQuote.trim())
        : extractEvocativeQuote(story.content);

    if (quote.isNotEmpty) {
      buffer.writeln('"$quote"');
      buffer.writeln();
    }

    // 2. Story title, author attribution, sanctuary link
    buffer.write(_composeAttribution(story));

    return buffer.toString();
  }

  /// Safely extracts the render box bounds for iPad / tablet share sheet origin.
  static Rect? _getSharePositionOrigin(BuildContext context) {
    try {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null &&
          box.hasSize &&
          box.size.width > 0 &&
          box.size.height > 0) {
        return box.localToGlobal(Offset.zero) & box.size;
      }
    } catch (_) {
      // Fallback if context is not mounted or has no valid render box
    }
    return null;
  }

  /// Formats the link share snippet (Title, Author attribution, and Play Store sanctuary link).
  static String buildLinkShareText({required StoryModel story}) {
    return _composeAttribution(story);
  }

  /// Formats the caption when sharing a visual quote card image file.
  /// Strictly contains story title, author attribution, and Play Store sanctuary link
  /// without repeating the quote text (as the quote is already inside the visual card).
  static String buildImageShareCaption({required StoryModel story}) {
    return buildLinkShareText(story: story);
  }

  /// Opens the native OS Share Sheet with direct story link.
  static Future<ShareResult> shareStoryLink({
    required BuildContext context,
    required StoryModel story,
  }) async {
    final shareText = buildLinkShareText(story: story);
    final cleanTitle = cleanMarkdown(story.title);
    final origin = _getSharePositionOrigin(context);

    return await SharePlus.instance.share(
      ShareParams(
        text: shareText,
        title: cleanTitle.isNotEmpty ? cleanTitle : 'Writelle Story',
        subject: cleanTitle.isNotEmpty ? cleanTitle : 'Writelle Story',
        sharePositionOrigin: origin,
      ),
    );
  }

  /// Displays the Share Options modal sheet (Share Link vs. Create Visual Quote Card).
  static Future<void> showShareOptions(
    BuildContext context,
    StoryModel story, {
    bool isInsideReader = false,
  }) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => WrittleShareOptionsSheet(
        story: story,
        isInsideReader: isInsideReader,
      ),
    );
  }

  /// Displays the Medium-inspired Quote Card Share Modal Bottom Sheet.
  static Future<void> showShareModal(
    BuildContext context,
    StoryModel story, {
    String? initialQuote,
  }) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) =>
          WrittleShareModal(story: story, initialQuote: initialQuote),
    );
  }
}
