import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/data/enrollment_remote_datasource.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<SupabaseClient> _client({
  required List<Map<String, dynamic>> enrollments,
  required List<Map<String, dynamic>> semesters,
}) async {
  return SupabaseClient(
    'https://example.supabase.co',
    'anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'GET' && path.endsWith('/student_semesters')) {
        return http.Response(
          jsonEncode(enrollments),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'GET' && path.endsWith('/semesters')) {
        return http.Response(
          jsonEncode(semesters),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('[]', 200, request: request);
    }),
  );
}

Map<String, dynamic> _semesterRow() => {
  'id': 2,
  'name': 'INTRA Semester March 2027',
  'start_date': '2027-03-01',
  'end_date': '2027-08-16',
  'is_active': true,
};

void main() {
  test('maps the 24-week enrollment duration from student_semesters', () async {
    final supabase = await _client(
      enrollments: [
        {'semester_id': 2, 'duration_weeks': 24},
      ],
      semesters: [_semesterRow()],
    );
    addTearDown(supabase.dispose);
    final datasource = EnrollmentRemoteDataSource(supabase);

    final enrollment = await datasource.fetchCurrentEnrollment(
      'student-1',
      now: DateTime(2027, 3, 1),
    );

    expect(enrollment, isNotNull);
    expect(enrollment!.semesterId, 2);
    expect(enrollment.durationWeeks, 24);
    expect(enrollment.placementEnd, DateTime(2027, 8, 16));
  });

  test('derives the 18-week placement end from the same semester', () async {
    final supabase = await _client(
      enrollments: [
        {'semester_id': 2, 'duration_weeks': 18},
      ],
      semesters: [_semesterRow()],
    );
    addTearDown(supabase.dispose);
    final datasource = EnrollmentRemoteDataSource(supabase);

    final enrollment = await datasource.fetchCurrentEnrollment(
      'student-1',
      now: DateTime(2027, 3, 1),
    );

    expect(enrollment, isNotNull);
    expect(enrollment!.durationWeeks, 18);
    expect(enrollment.placementEnd, DateTime(2027, 7, 5));
  });

  test('keeps a null duration when the enrollment has none yet', () async {
    final supabase = await _client(
      enrollments: [
        {'semester_id': 2, 'duration_weeks': null},
      ],
      semesters: [_semesterRow()],
    );
    addTearDown(supabase.dispose);
    final datasource = EnrollmentRemoteDataSource(supabase);

    final enrollment = await datasource.fetchCurrentEnrollment(
      'student-1',
      now: DateTime(2027, 3, 1),
    );

    expect(enrollment, isNotNull);
    expect(enrollment!.durationWeeks, isNull);
    expect(enrollment.placementEnd, DateTime(2027, 8, 16));
  });
}
