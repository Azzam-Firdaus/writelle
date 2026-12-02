import 'package:flutter_test/flutter_test.dart';
import 'package:writtle/repositories/follow_repository.dart';

Map<String, dynamic> _profileRow(String id) => <String, dynamic>{
      'id': id,
      'pen_name': 'Pen_$id',
      'bio': 'Bio $id',
      'avatar_url': 'https://example.com/$id.png',
      'role': 'user',
      'created_at': '2024-01-01T00:00:00.000Z',
      'updated_at': '2024-01-02T00:00:00.000Z',
    };

List<String> _ids(List<dynamic> profiles) =>
    profiles.map((p) => (p as dynamic).id as String).toList();

void main() {
  group('FollowRepository.fetchProfilesByIdsWithBatches', () {
    test('primary batch resolves every profile with a single query', () async {
      final calls = <List<String>>[];

      final result = await FollowRepository.fetchProfilesByIdsWithBatches(
        ids: const ['a', 'b', 'c'],
        fetchBatch: (batchIds) async {
          calls.add(List<String>.from(batchIds));
          // Deliberately shuffled to prove ordering comes from the input ids.
          return [_profileRow('c'), _profileRow('a'), _profileRow('b')];
        },
      );

      expect(calls, hasLength(1));
      expect(calls.single, ['a', 'b', 'c']);
      expect(_ids(result), ['a', 'b', 'c']);
    });

    test('fallback retries only the missing ids in one batch', () async {
      final calls = <List<String>>[];

      final result = await FollowRepository.fetchProfilesByIdsWithBatches(
        ids: const ['a', 'b', 'c', 'd'],
        fetchBatch: (batchIds) async {
          calls.add(List<String>.from(batchIds));
          if (calls.length == 1) {
            return [_profileRow('a'), _profileRow('c')];
          }
          return [_profileRow('b'), _profileRow('d')];
        },
      );

      expect(calls, hasLength(2));
      expect(calls[0], ['a', 'b', 'c', 'd']);
      expect(calls[1], ['b', 'd']);
      expect(result.map((p) => p.penName), ['Pen_a', 'Pen_b', 'Pen_c', 'Pen_d']);
    });

    test('unresolved ids fall back to placeholder profiles', () async {
      final calls = <List<String>>[];
      const missing = 'ghost-123456789';

      final result = await FollowRepository.fetchProfilesByIdsWithBatches(
        ids: const ['a', missing],
        fetchBatch: (batchIds) async {
          calls.add(List<String>.from(batchIds));
          return calls.length == 1 ? [_profileRow('a')] : <dynamic>[];
        },
      );

      expect(calls, hasLength(2));
      expect(_ids(result), ['a', missing]);

      final placeholder = result[1];
      expect(placeholder.penName, 'Author_ghost-');
      expect(placeholder.bio, 'A fellow writer wandering the sanctuary.');
    });

    test('result order always follows the input order', () async {
      final calls = <List<String>>[];

      final result = await FollowRepository.fetchProfilesByIdsWithBatches(
        ids: const ['z', 'a', 'm'],
        fetchBatch: (batchIds) async {
          calls.add(List<String>.from(batchIds));
          if (calls.length == 1) {
            return [_profileRow('m'), _profileRow('z')];
          }
          return [_profileRow('a')];
        },
      );

      expect(_ids(result), ['z', 'a', 'm']);
    });

    test('no individual per-id queries are issued on fallback', () async {
      final calls = <List<String>>[];

      await FollowRepository.fetchProfilesByIdsWithBatches(
        ids: const ['x', 'y', 'z'],
        fetchBatch: (batchIds) async {
          calls.add(List<String>.from(batchIds));
          return <dynamic>[];
        },
      );

      // Exactly the primary batch plus one retry, both containing every id.
      expect(calls, hasLength(2));
      expect(calls.every((batch) => batch.length == 3), isTrue);
      expect(calls[0], ['x', 'y', 'z']);
      expect(calls[1], ['x', 'y', 'z']);
    });
  });
}
