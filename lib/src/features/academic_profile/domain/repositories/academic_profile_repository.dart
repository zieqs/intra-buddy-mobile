import '../../../../core/errors/failures.dart';
import '../entities/academic_programme.dart';

abstract class AcademicProfileRepository {
  /// Active programmes that a student can choose during signup/onboarding.
  Future<Result<List<AcademicProgramme>>> loadProgrammes();

  /// Applies [programmeId] to the signed-in student's profile and enrollment.
  ///
  /// [semesterId] selects the enrollment to repair when the student has more
  /// than one semester row.
  Future<Result<void>> completeProfile(int programmeId, {int? semesterId});
}
