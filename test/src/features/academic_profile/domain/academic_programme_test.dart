import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/entities/academic_programme.dart';

void main() {
  group('AcademicProgramme', () {
    test('computes the 18-week end date from the start date', () {
      const programme = AcademicProgramme(
        id: 2,
        institute: 'MIIT',
        programmeCode: 'A28',
        programmeShortName: 'BSE2',
        levelOfStudy: 'BACHELOR',
        intraDurationWeeks: 18,
      );

      expect(
        programme.placementEnd(DateTime(2027, 3, 1)),
        DateTime(2027, 7, 5),
      );
    });

    test('computes the 24-week end date from the start date', () {
      const programme = AcademicProgramme(
        id: 9,
        institute: 'MIIT',
        programmeCode: 'A30',
        programmeShortName: 'BNS',
        levelOfStudy: 'BACHELOR',
        intraDurationWeeks: 24,
      );

      expect(
        programme.placementEnd(DateTime(2027, 3, 1)),
        DateTime(2027, 8, 16),
      );
    });
  });
}
