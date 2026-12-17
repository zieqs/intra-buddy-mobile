import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/data/datasources/chat_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/data/datasources/checklist_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/repositories/enrollment_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/jobs/data/datasources/job_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/data/datasources/logbook_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/data/datasources/document_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/data/datasources/notification_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/data/datasources/profile_remote_datasource.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockEnrollmentRepository extends Mock implements EnrollmentRepository {}

const _userId = 'student-1';

void main() {
  late _MockAuthService auth;
  late List<http.Request> requests;
  late SupabaseClient supabase;
  var emptyWrites = false;

  setUp(() {
    auth = _MockAuthService();
    when(() => auth.requireUserId()).thenReturn(_userId);
    requests = [];
    emptyWrites = false;

    supabase = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        final isObject = request.headers['accept']?.contains(
          'vnd.pgrst.object',
        );
        final hasSelect = request.url.queryParameters.containsKey('select');

        if (path.endsWith('/chat_sessions') &&
            request.method == 'GET' &&
            hasSelect) {
          return http.Response(
            jsonEncode({'id': 'session-1'}),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (isObject == true) {
          return http.Response(
            jsonEncode({'id': 5}),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (hasSelect) {
          return http.Response(
            jsonEncode(
              emptyWrites
                  ? []
                  : [
                      {'id': 5},
                    ],
            ),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('', 204, request: request);
      }),
    );
  });

  tearDown(() async {
    await supabase.dispose();
  });

  bool hasQuery(http.Request request, String key, String value) {
    return request.url.queryParameters[key] == value;
  }

  test('notification mutations scope to the signed-in recipient', () async {
    final ds = NotificationRemoteDataSource(auth, supabase);

    await ds.markAsRead(5);
    await ds.restoreNotification(5);
    await ds.archiveNotification(5);
    await ds.archiveReadNotifications();

    expect(requests, hasLength(4));
    for (final request in requests) {
      expect(hasQuery(request, 'recipient_id', 'eq.$_userId'), isTrue);
    }
    expect(requests[0].url.queryParameters['id'], 'eq.5');
    expect(requests[1].url.queryParameters['id'], 'eq.5');
    expect(requests[2].url.queryParameters['id'], 'eq.5');
    expect(requests[3].url.queryParameters['is_read'], 'eq.true');
    for (final request in requests.skip(2)) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect((body['archived_at'] as String).endsWith('Z'), isTrue);
    }
  });

  test('job mutations scope to the signed-in student', () async {
    final ds = JobRemoteDataSource(auth, supabase);

    await ds.updateApplication(id: 7, companyName: 'Acme', status: 'Pending');
    await ds.deleteApplication(7);

    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(hasQuery(request, 'student_id', 'eq.$_userId'), isTrue);
      expect(request.url.queryParameters['id'], 'eq.7');
    }
    final updateBody = jsonDecode(requests.first.body) as Map<String, dynamic>;
    expect((updateBody['updated_at'] as String).endsWith('Z'), isTrue);
  });

  test('job creation uses a local calendar date string', () async {
    final ds = JobRemoteDataSource(auth, supabase);

    await ds.addApplication(companyName: 'Acme', status: 'Pending');

    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(body['application_date'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
  });

  test('checklist toggle scopes to the signed-in student', () async {
    final ds = ChecklistRemoteDataSource(
      auth,
      supabase,
      _MockEnrollmentRepository(),
    );

    await ds.toggleItem(11, true);

    final request = requests.single;
    expect(hasQuery(request, 'student_id', 'eq.$_userId'), isTrue);
    expect(request.url.queryParameters['id'], 'eq.11');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect((body['completed_at'] as String).endsWith('Z'), isTrue);
  });

  test('logbook toggle scopes to the signed-in student', () async {
    final ds = LogbookRemoteDataSource(
      auth,
      supabase,
      _MockEnrollmentRepository(),
    );

    await ds.toggleSubmitted(3, true);

    final request = requests.single;
    expect(hasQuery(request, 'student_id', 'eq.$_userId'), isTrue);
    expect(request.url.queryParameters['id'], 'eq.3');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect((body['submitted_at'] as String).endsWith('Z'), isTrue);
  });

  test('document rename scopes to the signed-in student', () async {
    final ds = DocumentRemoteDataSource(auth, supabase);

    await ds.renameDocument(9, 'Offer Letter');

    final request = requests.single;
    expect(hasQuery(request, 'student_id', 'eq.$_userId'), isTrue);
    expect(request.url.queryParameters['id'], 'eq.9');
  });

  test('document storage access rejects another user path', () async {
    final ds = DocumentRemoteDataSource(auth, supabase);

    await expectLater(
      ds.downloadDocument('other-student/secret.pdf'),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      ds.deleteDocument(1, 'other-student/secret.pdf'),
      throwsA(isA<Exception>()),
    );
    expect(requests, isEmpty);
  });

  test('chat operations verify session ownership', () async {
    final ds = ChatRemoteDataSource(auth, supabase);

    await ds.loadMessages('session-1');
    expect(
      requests.any(
        (request) =>
            request.url.path.endsWith('/chat_sessions') &&
            hasQuery(request, 'student_id', 'eq.$_userId'),
      ),
      isTrue,
    );
  });

  test('chat message timestamp uses UTC', () async {
    final ds = ChatRemoteDataSource(auth, supabase);

    await ds.addMessage(sessionId: 'session-1', role: 'user', content: 'hi');

    final bodies = requests
        .where(
          (request) => request.method == 'PATCH' || request.method == 'POST',
        )
        .map((request) => jsonDecode(request.body) as Map<String, dynamic>);
    expect(
      bodies.any(
        (body) => (body['updated_at'] as String?)?.endsWith('Z') ?? false,
      ),
      isTrue,
    );
  });

  test('mutations fail when no row matches the owner scope', () async {
    emptyWrites = true;

    await expectLater(
      JobRemoteDataSource(auth, supabase).deleteApplication(7),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      DocumentRemoteDataSource(auth, supabase).renameDocument(9, 'Offer'),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      NotificationRemoteDataSource(auth, supabase).markAsRead(5),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      ChecklistRemoteDataSource(
        auth,
        supabase,
        _MockEnrollmentRepository(),
      ).toggleItem(11, true),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      LogbookRemoteDataSource(
        auth,
        supabase,
        _MockEnrollmentRepository(),
      ).toggleSubmitted(3, true),
      throwsA(isA<Exception>()),
    );
  });

  test('profile update can clear the phone number', () async {
    final ds = ProfileRemoteDataSource(auth, supabase);

    await ds.updateProfile(fullName: 'New Name');

    final request = requests.single;
    expect(request.url.path.endsWith('/users'), isTrue);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body.containsKey('phone_number'), isTrue);
    expect(body['phone_number'], isNull);
  });
}
