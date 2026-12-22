import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/data/enrollment_remote_datasource.dart';

void main() {
  group('enrollmentFromRow', () {
    test('maps a semester row', () {
      final enrollment = enrollmentFromRow({
        'id': 7,
        'name': 'INTRA Session 1 2026/2027',
        'start_date': '2026-09-27',
        'end_date': '2027-01-31',
        'is_active': true,
      });

      expect(enrollment.semesterId, 7);
      expect(enrollment.name, 'INTRA Session 1 2026/2027');
      expect(enrollment.startDate, DateTime(2026, 9, 27));
      expect(enrollment.endDate, DateTime(2027, 1, 31));
      expect(enrollment.isActive, isTrue);
      expect(enrollment.durationWeeks, isNull);
      expect(enrollment.placementEnd, DateTime(2027, 1, 31));
    });

    test('treats a missing is_active as not active', () {
      final enrollment = enrollmentFromRow({
        'id': 8,
        'name': 'INTRA Session 2 2026/2027',
        'start_date': '2027-02-08',
        'end_date': '2027-06-14',
      });

      expect(enrollment.isActive, isFalse);
    });

    test('maps duration and derives the 24-week placement end', () {
      final enrollment = enrollmentFromRow({
        'id': 7,
        'name': 'INTRA Semester March 2027',
        'start_date': '2027-03-01',
        'end_date': '2027-08-16',
        'is_active': true,
      }, durationWeeks: 24);

      expect(enrollment.durationWeeks, 24);
      expect(enrollment.placementEnd, DateTime(2027, 8, 16));
    });

    test('derives the 18-week placement end before the semester end', () {
      final enrollment = enrollmentFromRow({
        'id': 7,
        'name': 'INTRA Semester March 2027',
        'start_date': '2027-03-01',
        'end_date': '2027-08-16',
        'is_active': true,
      }, durationWeeks: 18);

      expect(enrollment.durationWeeks, 18);
      expect(enrollment.placementEnd, DateTime(2027, 7, 5));
    });
  });
}
