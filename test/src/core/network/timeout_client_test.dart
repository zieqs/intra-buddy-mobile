import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intra_buddy_mobile_v2/src/core/network/timeout_client.dart';

class _HangingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return Completer<http.StreamedResponse>().future;
  }
}

class _RespondingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(const Stream<List<int>>.empty(), 200);
  }
}

class _StalledBodyClient extends http.BaseClient {
  _StalledBodyClient(this.body);

  final Stream<List<int>> body;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(body, 200);
  }
}

http.BaseRequest _request() =>
    http.Request('GET', Uri.parse('https://example.test/rest/v1'));

void main() {
  group('TimeoutClient', () {
    test('fails a request that never answers', () async {
      final client = TimeoutClient(
        _HangingClient(),
        const Duration(milliseconds: 20),
      );

      await expectLater(
        client.send(_request()),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('passes a normal response straight through', () async {
      final client = TimeoutClient(
        _RespondingClient(),
        const Duration(seconds: 1),
      );

      final response = await client.send(_request());

      expect(response.statusCode, 200);
    });

    test('fails when the response body stalls', () async {
      final controller = StreamController<List<int>>();
      addTearDown(controller.close);
      final client = TimeoutClient(
        _StalledBodyClient(controller.stream),
        const Duration(milliseconds: 20),
      );

      final response = await client.send(_request());
      controller.add(const [65]);

      await expectLater(
        response.stream.toBytes(),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}
