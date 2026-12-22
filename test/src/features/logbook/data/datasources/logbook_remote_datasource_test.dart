import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/entities/enrollment.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/repositories/enrollment_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/data/datasources/logbook_remote_datasource.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockEnrollmentRepository extends Mock implements EnrollmentRepository {}

Enrollment _enrollment() => Enrollment(
  semesterId: 2,
  name: 'INTRA Semester March 2027',
  startDate: DateTime(2027, 3, 1),
  endDate: DateTime(2027, 8, 16),
  durationWeeks: 18,
);

void main() {
  late _MockAuthService auth;
  late _MockEnrollmentRepository enrollment;

  setUp(() {
    auth = _MockAuthService();
    when(() => auth.requireUserId()).thenReturn('student-1');
    enrollment = _MockEnrollmentRepository();
    when(
      () => enrollment.currentFor('student-1', now: any(named: 'now')),
    ).thenAnswer((_) async => Right(_enrollment()));
  });

  SupabaseClient clientWithWeeks(
    List<Map<String, dynamic>> rows,
    List<http.Request> requests,
  ) {
    return SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET' &&
            request.url.path.endsWith('/weekly_logbook_tracking')) {
          return http.Response(
            jsonEncode(rows),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('[]', 200, request: request);
      }),
    );
  }

  test('does not seed weeks when the server has none yet', () async {
    final requests = <http.Request>[];
    final supabase = clientWithWeeks(const [], requests);
    addTearDown(supabase.dispose);
    final datasource = LogbookRemoteDataSource(auth, supabase, enrollment);

    final weeks = await datasource.loadWeeks();

    expect(weeks, isEmpty);
    expect(requests.where((r) => r.method != 'GET'), isEmpty);
  });

  test('returns existing server rows without writing', () async {
    final requests = <http.Request>[];
    final supabase = clientWithWeeks([
      {
        'id': 1,
        'week_number': 18,
        'week_end_date': '2027-07-05',
        'is_submitted': false,
      },
    ], requests);
    addTearDown(supabase.dispose);
    final datasource = LogbookRemoteDataSource(auth, supabase, enrollment);

    final weeks = await datasource.loadWeeks();

    expect(weeks, hasLength(1));
    expect(weeks.single['week_number'], 18);
    expect(requests.where((r) => r.method != 'GET'), isEmpty);
  });
}
