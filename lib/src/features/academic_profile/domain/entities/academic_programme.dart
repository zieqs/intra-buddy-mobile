/// An academic programme offered by an institute, with its INTRA duration.
class AcademicProgramme {
  const AcademicProgramme({
    required this.id,
    required this.institute,
    required this.programmeCode,
    required this.programmeShortName,
    required this.levelOfStudy,
    required this.intraDurationWeeks,
  });

  final int id;
  final String institute;
  final String programmeCode;
  final String programmeShortName;
  final String levelOfStudy;
  final int intraDurationWeeks;

  /// The calendar date week [intraDurationWeeks] ends when INTRA starts on
  /// [startDate]. Each week ends 7 days after the previous one.
  DateTime placementEnd(DateTime startDate) =>
      startDate.add(Duration(days: 7 * intraDurationWeeks));
}
