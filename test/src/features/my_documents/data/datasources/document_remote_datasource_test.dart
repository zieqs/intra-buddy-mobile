import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/data/datasources/document_remote_datasource.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthService extends Mock implements AuthService {}

void main() {
  test(
    'removes the uploaded object when saving the database row fails',
    () async {
      final auth = _MockAuthService();
      when(() => auth.requireUserId()).thenReturn('student-1');
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST' &&
            request.url.path.contains('/storage/v1/object/')) {
          return http.Response(
            jsonEncode({'Key': 'student-documents/student-1/doc.pdf'}),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/digital_wallet_items')) {
          return http.Response(
            jsonEncode({'message': 'insert failed'}),
            500,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'DELETE' &&
            request.url.path.contains('/storage/v1/object/')) {
          return http.Response('[]', 200, request: request);
        }
        return http.Response('[]', 200, request: request);
      });
      final supabase = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: client,
      );
      addTearDown(supabase.dispose);

      final tempDir = await Directory.systemTemp.createTemp('intra_doc_test');
      addTearDown(() => tempDir.delete(recursive: true));
      final file = File('${tempDir.path}/cv.pdf');
      await file.writeAsBytes([1, 2, 3]);

      final ds = DocumentRemoteDataSource(auth, supabase);
      await expectLater(
        ds.uploadDocument(filePath: file.path, itemName: 'CV'),
        throwsA(anything),
      );

      expect(
        requests.any(
          (request) =>
              request.method == 'DELETE' &&
              request.url.path.contains('/storage/v1/object/student-documents'),
        ),
        isTrue,
      );
    },
  );

  test('deletes the database row before removing the storage object', () async {
    final auth = _MockAuthService();
    when(() => auth.requireUserId()).thenReturn('student-1');
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'DELETE' &&
          request.url.path.endsWith('/digital_wallet_items')) {
        return http.Response(
          jsonEncode([
            {'id': 1},
          ]),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'DELETE' &&
          request.url.path.contains('/storage/v1/object/')) {
        return http.Response('[]', 200, request: request);
      }
      return http.Response('[]', 200, request: request);
    });
    final supabase = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: client,
    );
    addTearDown(supabase.dispose);

    final ds = DocumentRemoteDataSource(auth, supabase);
    await ds.deleteDocument(1, 'student-1/123.pdf');

    expect(requests, hasLength(2));
    expect(requests.first.url.path, endsWith('/digital_wallet_items'));
    expect(requests.last.url.path, contains('/storage/v1/object/'));
  });
}
