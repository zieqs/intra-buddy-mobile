import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/auth_service.dart';
import '../../../enrollment/domain/entities/enrollment.dart';
import '../../../enrollment/domain/repositories/enrollment_repository.dart';

class LogbookRemoteDataSource {
  final AuthService authService;
  final SupabaseClient supabase;
  final EnrollmentRepository enrollmentRepository;

  LogbookRemoteDataSource(
    this.authService,
    this.supabase,
    this.enrollmentRepository,
  );

  String get _userId => authService.requireUserId();

  Future<List<Map<String, dynamic>>> loadWeeks() => loadExistingWeeks();

  /// Read-only. Weeks are created by the server when a programme is applied.
  Future<List<Map<String, dynamic>>> loadExistingWeeks() async {
    final semester = await _currentSemester();
    if (semester == null) return [];
    return _weeksFor(semester.semesterId);
  }

  Future<List<Map<String, dynamic>>> _weeksFor(int semesterId) {
    return supabase
        .from('weekly_logbook_tracking')
        .select()
        .eq('student_id', _userId)
        .eq('semester_id', semesterId)
        .order('week_number', ascending: true);
  }

  Future<Enrollment?> _currentSemester() async {
    final result = await enrollmentRepository.currentFor(_userId);
    return result.fold((failure) => throw failure, (enrollment) => enrollment);
  }

  Future<void> toggleSubmitted(int id, bool submitted) async {
    final updated = await supabase
        .from('weekly_logbook_tracking')
        .update({
          'is_submitted': submitted,
          if (submitted)
            'submitted_at': DateTime.now().toUtc().toIso8601String(),
          if (!submitted) 'submitted_at': null,
        })
        .eq('id', id)
        .eq('student_id', _userId)
        .select('id');
    if (updated.isEmpty) {
      throw Exception('Logbook week not found for the signed-in student');
    }
  }
}
