import 'package:supabase_flutter/supabase_flutter.dart';

class AcademicProfileRemoteDataSource {
  AcademicProfileRemoteDataSource(this._supabase);

  final SupabaseClient _supabase;

  Future<List<Map<String, dynamic>>> loadProgrammes() async {
    final response = await _supabase.rpc('get_academic_options');
    if (response is! List) return const [];
    return response
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<void> completeProfile(int programmeId, {int? semesterId}) async {
    await _supabase.rpc(
      'complete_academic_profile',
      params: {
        'p_programme_id': programmeId,
        'p_semester_id': ?semesterId,
      },
    );
  }
}
