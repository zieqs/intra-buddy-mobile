import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/auth_service.dart';

class JobRemoteDataSource {
  final AuthService authService;
  final SupabaseClient supabase;

  JobRemoteDataSource(this.authService, this.supabase);

  String get _userId => authService.requireUserId();

  String _localDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<List<Map<String, dynamic>>> loadApplications() async {
    final response = await supabase
        .from('job_applications')
        .select()
        .eq('student_id', _userId)
        .order('created_at', ascending: false);
    return response;
  }

  Future<Map<String, dynamic>> addApplication({
    required String companyName,
    String? position,
    required String status,
    String? notes,
  }) async {
    final response = await supabase
        .from('job_applications')
        .insert({
          'student_id': _userId,
          'company_name': companyName,
          'position': position,
          'application_date': _localDate(DateTime.now()),
          'status': status,
          'notes': notes,
        })
        .select()
        .single();
    return response;
  }

  Future<Map<String, dynamic>> updateApplication({
    required int id,
    required String companyName,
    String? position,
    required String status,
    String? notes,
  }) async {
    final response = await supabase
        .from('job_applications')
        .update({
          'company_name': companyName,
          'position': position,
          'status': status,
          'notes': notes,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .eq('student_id', _userId)
        .select()
        .single();
    return response;
  }

  Future<void> deleteApplication(int id) async {
    final deleted = await supabase
        .from('job_applications')
        .delete()
        .eq('id', id)
        .eq('student_id', _userId)
        .select('id');
    if (deleted.isEmpty) {
      throw Exception('Application not found for the signed-in student');
    }
  }
}
