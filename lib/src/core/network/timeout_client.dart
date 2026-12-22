import 'dart:async';

import 'package:http/http.dart' as http;

/// Wraps the Supabase HTTP client with a hard deadline.
///
/// Without this, a request on a dead network (airplane mode, DNS that never
/// answers) can stay pending forever: repositories never throw, Riverpod stays
/// in `AsyncLoading`, and screens spin indefinitely. Failing after [timeout]
/// lets the existing error states surface instead.
class TimeoutClient extends http.BaseClient {
  TimeoutClient(this._inner, this._timeout);

  final http.Client _inner;
  final Duration _timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner
        .send(request)
        .timeout(
          _timeout,
          onTimeout: () {
            throw TimeoutException(
              'Supabase request exceeded ${_timeout.inSeconds}s',
              _timeout,
            );
          },
        );
    return http.StreamedResponse(
      response.stream.timeout(_timeout),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}
