import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/data/datasources/checklist_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/entities/enrollment.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/repositories/enrollment_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockEnrollmentRepository extends Mock implements EnrollmentRepository {}

void main() {
  test('seeding checklist rows uses an idempotent upsert', () async {
    final auth = _MockAuthService();
    when(() => auth.requireUserId()).thenReturn('student-1');
    final enrollment = _MockEnrollmentRepository();
    when(
      () => enrollment.currentFor('student-1', now: any(named: 'now')),
    ).thenAnswer(
      (_) async => Right(
        Enrollment(
          semesterId: 1,
          name: 'INTRA Session 1',
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2027, 2, 7),
        ),
      ),
    );

    final requests = <http.Request>[];
    final supabase = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (request.method == 'GET' && path.endsWith('/checklist_templates')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'title': 'Submit forms',
                'description': 'desc',
                'required': true,
                'display_order': 0,
                'semester_id': 1,
                'phase': 'before',
                'due_date': null,
              },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'GET' && path.endsWith('/student_checklists')) {
          return http.Response(
            '[]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' && path.endsWith('/student_checklists')) {
          return http.Response(
            jsonEncode([
              {
                'id': 10,
                'checklist_item_id': 1,
                'is_completed': false,
                'due_date': null,
              },
            ]),
            201,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('[]', 200, request: request);
      }),
    );
    addTearDown(supabase.dispose);

    final datasource = ChecklistRemoteDataSource(auth, supabase, enrollment);
    final rows = await datasource.loadChecklist();

    expect(rows.single['id'], 10);
    final insert = requests.singleWhere((r) => r.method == 'POST');
    expect(insert.url.queryParameters['on_conflict'], contains('student_id'));
    expect(
      insert.url.queryParameters['on_conflict'],
      contains('checklist_item_id'),
    );
    expect(
      insert.headers['prefer']?.toLowerCase(),
      contains('resolution=ignore-duplicates'),
    );
  });
}
