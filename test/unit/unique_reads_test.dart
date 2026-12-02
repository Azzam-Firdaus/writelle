import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:writtle/repositories/story_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('StoryRepository.recordUniqueStoryView enforces 1 read per account/guest', () async {
    final repo = StoryRepository();

    // First read for story-123 as guest
    final firstRead = await repo.recordUniqueStoryView('story-123');
    expect(firstRead, isTrue, reason: 'First time reading story-123 should count as a unique read');

    // Second read for story-123 as guest
    final secondRead = await repo.recordUniqueStoryView('story-123');
    expect(secondRead, isFalse, reason: 'Re-reading story-123 should NOT increment read count');

    // Third read for story-123 as guest
    final thirdRead = await repo.recordUniqueStoryView('story-123');
    expect(thirdRead, isFalse, reason: 'Multiple re-reads must remain deduplicated');

    // Different story should still be counted once
    final differentStory = await repo.recordUniqueStoryView('story-456');
    expect(differentStory, isTrue, reason: 'Reading a different story should count once');

    // Re-reading different story should also be blocked
    final differentStorySecond = await repo.recordUniqueStoryView('story-456');
    expect(differentStorySecond, isFalse);
  });
}
