import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/core/services/writtle_share_service.dart';
import 'package:writtle/models/story_model.dart';

void main() {
  StoryModel createTestStory({
    required String id,
    String? userId,
    required String title,
    required String content,
    required String authorName,
    required bool isAnonymous,
  }) {
    return StoryModel(
      id: id,
      userId: userId,
      categoryId: 'cat-1',
      categoryName: 'Literature',
      categorySlug: 'literature',
      title: title,
      content: content,
      authorName: authorName,
      isAnonymous: isAnonymous,
      createdAt: DateTime.now(),
    );
  }

  group('WrittleShareService Tests', () {
    test('cleanMarkdown strips inline markers and block tokens cleanly', () {
      const raw = '==Canary highlight== and **bold truth** with *italic whisper*\n# Heading';
      final cleaned = WrittleShareService.cleanMarkdown(raw);
      expect(cleaned, 'Canary highlight and bold truth with italic whisper\nHeading');
    });

    test('extractEvocativeQuote extracts pull quotes (> or |) first', () {
      const content = '''
A regular intro line.

> In the quiet between words, stories breathe.

Another paragraph that follows.
''';
      final quote = WrittleShareService.extractEvocativeQuote(content);
      expect(quote, 'In the quiet between words, stories breathe.');
    });

    test('extractEvocativeQuote falls back to subtitle if no pull quote exists', () {
      const content = '''
## A Whisper from the Meadow

The trees were singing in the dusk.
''';
      final quote = WrittleShareService.extractEvocativeQuote(content);
      expect(quote, 'A Whisper from the Meadow');
    });

    test('buildShareText includes quote, title, author, and Google Play Store link', () {
      final story = createTestStory(
        id: 'story-123',
        userId: 'user-456',
        title: 'Echoes of Twilight',
        content: '> Words are the only garments left for our silent souls.\n\nRest of the tale.',
        authorName: 'Evelyn Vance',
        isAnonymous: false,
      );

      final shareText = WrittleShareService.buildShareText(story: story);

      expect(shareText, contains('"Words are the only garments left for our silent souls."'));
      expect(shareText, contains('📖 Echoes of Twilight'));
      expect(shareText, contains('✍️ By Evelyn Vance'));
      expect(shareText, contains(WrittleShareService.playStoreUrl));
      expect(shareText, contains('https://play.google.com/store/apps/details?id=com.writelle.sanctuary'));
    });

    test('buildShareText attributes anonymous story as "an anonymous soul"', () {
      final story = createTestStory(
        id: 'story-789',
        title: 'Veiled Solitude',
        content: 'I sat beside the misty shore and watched the fog rise.',
        authorName: 'Ghost',
        isAnonymous: true,
      );

      final shareText = WrittleShareService.buildShareText(story: story);

      expect(shareText, contains('✍️ By an anonymous soul'));
      expect(shareText, isNot(contains('✍️ By Ghost')));
      expect(shareText, contains('📖 Veiled Solitude'));
      expect(shareText, contains(WrittleShareService.playStoreUrl));
    });

    test('buildShareText respects custom quote when provided', () {
      final story = createTestStory(
        id: 'story-101',
        userId: 'user-101',
        title: 'Midnight Musings',
        content: 'General content here.',
        authorName: 'Arthur',
        isAnonymous: false,
      );

      final shareText = WrittleShareService.buildShareText(
        story: story,
        selectedQuote: '==Time is an illusion== painted by mortal longing.',
      );

      expect(shareText, contains('"Time is an illusion painted by mortal longing."'));
      expect(shareText, contains('📖 Midnight Musings'));
      expect(shareText, contains('✍️ By Arthur'));
    });

    test('extractEvocativeQuotes extracts multiple unique evocative quotes', () {
      const content = '''
## A Solitary Path Through the Pines

> Silence is not the absence of sound, but the presence of stillness.

We walked along the damp autumn path as the twilight gathered.

==The heart remembers what the mind forgets== when evening falls.

> Another quiet truth discovered in the solitude.
''';

      final quotes = WrittleShareService.extractEvocativeQuotes(content);

      expect(quotes.isNotEmpty, isTrue);
      expect(quotes.length, greaterThanOrEqualTo(2));
      expect(quotes.any((q) => q.contains('Silence is not the absence of sound')), isTrue);
      expect(quotes.any((q) => q.contains('The heart remembers what the mind forgets')), isTrue);
    });

    test('buildImageShareCaption includes title, author, and link without repeating the quote', () {
      final story = createTestStory(
        id: 'story-image-share',
        userId: 'user-777',
        title: 'Dawn Over the Moors',
        content: '> A brilliant flash of sunlight broke through the mist.\n\nMore paragraphs.',
        authorName: 'Clara Oswald',
        isAnonymous: false,
      );

      final caption = WrittleShareService.buildImageShareCaption(story: story);

      // Must contain title, author, link
      expect(caption, contains('📖 Dawn Over the Moors'));
      expect(caption, contains('✍️ By Clara Oswald'));
      expect(caption, contains(WrittleShareService.playStoreUrl));

      // Must NOT contain the quote
      expect(caption, isNot(contains('A brilliant flash of sunlight broke through the mist')));
    });

    test('buildLinkShareText handles anonymous authors gracefully', () {
      final story = createTestStory(
        id: 'story-anon-link',
        title: 'Hidden Thoughts',
        content: 'Unspoken words in the night.',
        authorName: 'Secret',
        isAnonymous: true,
      );

      final linkText = WrittleShareService.buildLinkShareText(story: story);

      expect(linkText, contains('📖 Hidden Thoughts'));
      expect(linkText, contains('✍️ By an anonymous soul'));
      expect(linkText, isNot(contains('✍️ By Secret')));
      expect(linkText, contains(WrittleShareService.playStoreUrl));
    });
  });
}
