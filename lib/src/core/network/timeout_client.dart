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
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner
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
  }

  @override
  void close() => _inner.close();
}
