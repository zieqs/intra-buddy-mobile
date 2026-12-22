import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/config/env_validation.dart';

String _jwtWithRole(String role) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final payload = base64Url.encode(utf8.encode('{"role":"$role"}'));
  return '$header.$payload.signature';
}

void main() {
  test('rejects a missing or non-https Supabase URL', () {
    expect(
      validateSupabaseConfig(url: null, anonKey: 'publishable'),
      'Missing SUPABASE_URL in .env',
    );
    expect(
      validateSupabaseConfig(
        url: 'http://example.supabase.co',
        anonKey: 'publishable',
      ),
      contains('https'),
    );
  });

  test('rejects a missing or secret Supabase key', () {
    expect(
      validateSupabaseConfig(url: 'https://example.supabase.co', anonKey: null),
      'Missing SUPABASE_ANON_KEY in .env',
    );
    expect(
      validateSupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: 'sb_secret_123',
      ),
      contains('publishable'),
    );
  });

  test('rejects a JWT carrying the service_role claim', () {
    expect(
      validateSupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: _jwtWithRole('service_role'),
      ),
      contains('publishable'),
    );
  });

  test('accepts a valid URL and anon/publishable key', () {
    expect(
      validateSupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: _jwtWithRole('anon'),
      ),
      isNull,
    );
    expect(
      validateSupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: 'sb_publishable_123',
      ),
      isNull,
    );
  });
}
