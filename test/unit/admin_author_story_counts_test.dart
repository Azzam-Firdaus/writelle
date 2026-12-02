import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/repositories/admin_repository.dart';

Map<String, dynamic> _profile(String id) => <String, dynamic>{
      'id': id,
      'pen_name': 'Pen_$id',
      'bio': 'Bio $id',
      'avatar_url': null,
      'role': 'user',
      'created_at': '2024-01-01T00:00:00.000Z',
    };

Map<String, dynamic> _story(String authorId, {String status = 'published'}) =>
    <String, dynamic>{
      'id': 'story-$authorId-$status',
      'user_id': authorId,
      'status': status,
    };

void main() {
  group('AdminRepository.getAllAuthorsAdmin story counts', () {
    test('aggregates multiple stories of the same author without misses',
        () async {
      final askedBatches = <List<String>>[];

      final counts = await AdminRepository.loadStoriesCounts(
        authorIds: const ['author-a', 'author-b'],
        fetchStories: (batchIds) async {
          askedBatches.add(List<String>.from(batchIds));
          return [
            _story('author-a'),
            _story('author-a'),
            _story('author-b'),
            // Rows without an author id must not create phantom counts.
            <String, dynamic>{'id': 'orphan', 'user_id': null},
            <String, dynamic>{'id': 'orphan-2'},
          ];
        },
      );

      expect(askedBatches, hasLength(1));
      expect(counts, <String, int>{'author-a': 2, 'author-b': 1});
    });

    test('author without stories resolves to 0', () async {
      final counts = await AdminRepository.loadStoriesCounts(
        authorIds: const ['author-a', 'author-idle'],
        fetchStories: (_) async => [_story('author-a')],
      );

      final authors = AdminRepository.buildAuthorModels(
        [_profile('author-a'), _profile('author-idle')],
        counts,
      );

      expect(authors.map((a) => a.storiesCount), [1, 0]);
    });

    test('empty author list does not run the stories query', () async {
      var queried = false;

      final counts = await AdminRepository.loadStoriesCounts(
        authorIds: const [],
        fetchStories: (_) async {
          queried = true;
          return [_story('author-a')];
        },
      );

      expect(queried, isFalse);
      expect(counts, isEmpty);
      expect(AdminRepository.buildAuthorModels(const [], counts), isEmpty);
    });

    test('failed count query degrades every author to 0', () async {
      final counts = await AdminRepository.loadStoriesCounts(
        authorIds: const ['author-a', 'author-b'],
        fetchStories: (_) async => throw Exception('stories query failed'),
      );

      expect(counts, isEmpty);
      final authors = AdminRepository.buildAuthorModels(
        [_profile('author-a'), _profile('author-b')],
        counts,
      );
      expect(authors.map((a) => a.storiesCount), [0, 0]);
    });

    test('draft and moderated stories are counted like published ones',
        () async {
      final counts = await AdminRepository.loadStoriesCounts(
        authorIds: const ['author-a'],
        fetchStories: (_) async => [
          _story('author-a', status: 'published'),
          _story('author-a', status: 'draft'),
          _story('author-a', status: 'moderated'),
        ],
      );

      expect(counts['author-a'], 3);
    });

    test('author order follows the profile rows', () async {
      final counts = await AdminRepository.loadStoriesCounts(
        authorIds: const ['z', 'a', 'm'],
        fetchStories: (_) async => [_story('a')],
      );

      final authors = AdminRepository.buildAuthorModels(
        [_profile('z'), _profile('a'), _profile('m')],
        counts,
      );

      expect(authors.map((a) => a.id), ['z', 'a', 'm']);
      expect(authors.map((a) => a.storiesCount), [0, 1, 0]);
    });
  });
}
