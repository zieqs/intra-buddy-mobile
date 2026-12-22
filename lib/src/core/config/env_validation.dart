import 'dart:convert';

/// Validates the bundled Supabase client configuration.
///
/// Returns a user/developer-facing error message, or null when valid. The
/// anon/publishable key is intentionally shipped in the app; a service-role
/// secret must never be bundled.
String? validateSupabaseConfig({
  required String? url,
  required String? anonKey,
}) {
  final trimmedUrl = url?.trim() ?? '';
  if (trimmedUrl.isEmpty) return 'Missing SUPABASE_URL in .env';

  final parsed = Uri.tryParse(trimmedUrl);
  if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
    return 'SUPABASE_URL in .env must be a valid https URL';
  }

  final key = anonKey?.trim() ?? '';
  if (key.isEmpty) return 'Missing SUPABASE_ANON_KEY in .env';

  if (key.startsWith('sb_secret_')) {
    return 'SUPABASE_ANON_KEY must be a publishable/anon key, not a secret key';
  }

  final parts = key.split('.');
  if (parts.length == 3) {
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = utf8.decode(base64Url.decode(normalized));
      if (payload.contains('"role":"service_role"') ||
          payload.contains('"role": "service_role"')) {
        return 'SUPABASE_ANON_KEY must be a publishable/anon key, not a service_role key';
      }
    } on FormatException {
      // Not a JWT (e.g. an opaque publishable key); already checked above.
    }
  }

  return null;
}
