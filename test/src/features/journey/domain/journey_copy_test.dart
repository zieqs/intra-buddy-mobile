import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/domain/journey_copy.dart';

void main() {
  group('dueDateLabel', () {
    final now = DateTime(2026, 11, 10);

    test('calls an outstanding past date overdue', () {
      expect(dueDateLabel(DateTime(2026, 11, 4), now), 'Overdue');
    });

    test('a completed milestone reads as a past due date, not overdue', () {
      expect(
        dueDateLabel(DateTime(2026, 11, 4), now, completed: true),
        'Was due 4 Nov',
      );
    });

    test('keeps the relative wording for open milestones', () {
      expect(dueDateLabel(DateTime(2026, 11, 10), now), 'Due today');
      expect(dueDateLabel(DateTime(2026, 11, 11), now), 'Due tomorrow');
      expect(
        dueDateLabel(DateTime(2026, 11, 20), now),
        'Due Fri 20 Nov',
      );
    });
  });
}
