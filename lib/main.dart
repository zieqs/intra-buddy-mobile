import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'src/core/config/env_validation.dart';
import 'src/core/constants/app_constants.dart';
import 'src/core/network/timeout_client.dart';
import 'src/core/storage/secure_local_storage.dart';
import 'src/core/utils/app_logger.dart';
import 'src/app/intra_buddy_app.dart';
import 'src/features/journey/presentation/services/celebration_audio.dart';
import 'src/features/logbook/presentation/services/logbook_reminder_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The trail, logbook and forms are designed for a portrait phone; landscape
  // squeezes them to the point of being unusable.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await dotenv.load(fileName: '.env');

  final urlError = validateSupabaseConfig(
    url: dotenv.env[AppConstants.supabaseUrlKey],
    anonKey: dotenv.env[AppConstants.supabaseAnonKeyKey],
  );
  if (urlError != null) {
    throw StateError(urlError);
  }
  final supabaseUrl = dotenv.env[AppConstants.supabaseUrlKey]!.trim();
  final supabaseAnonKey = dotenv.env[AppConstants.supabaseAnonKeyKey]!.trim();

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabaseAnonKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: SecureLocalStorage(
        persistSessionKey:
            'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token',
      ),
    ),
    // Fail instead of hanging forever when the device has no usable network.
    httpClient: TimeoutClient(http.Client(), const Duration(seconds: 10)),
  );

  try {
    await LogbookReminderService.instance.init();
  } catch (error, stackTrace) {
    // Notifications are unavailable on this platform; the app still works.
    AppLogger.warning(
      'Local notifications are unavailable',
      error: error,
      stackTrace: stackTrace,
    );
  }

  unawaited(CelebrationAudio.instance.prepare());

  runApp(
    ProviderScope(
      // Every screen exposes an explicit "Try again"; Riverpod's automatic
      // retries would otherwise keep screens loading for minutes on a dead
      // network.
      retry: (retryCount, error) => null,
      child: const IntraBuddyApp(),
    ),
  );
}
