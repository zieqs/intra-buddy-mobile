import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/presentation/celebration_sound_settings.dart';
import 'package:intra_buddy_mobile_v2/src/features/settings/presentation/providers/app_version_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/settings/presentation/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Override _appVersion() =>
    appVersionProvider.overrideWith((ref) async => '1.2.3+4');

class _LoadingSoundSetting extends CelebrationSoundSetting {
  @override
  Future<bool> build() => Completer<bool>().future;
}

class _FailingSoundSetting extends CelebrationSoundSetting {
  @override
  Future<bool> build() async => true;

  @override
  Future<bool> setEnabled(bool enabled) async => false;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('does not show sounds as enabled while loading', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          _appVersion(),
          celebrationSoundEnabledProvider.overrideWith(
            _LoadingSoundSetting.new,
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen()),
      ),
    );
    await tester.pump();

    final toggle = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(toggle.value, isFalse);
    expect(toggle.onChanged, isNull);
  });

  testWidgets('reports a failed sound preference save', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          _appVersion(),
          celebrationSoundEnabledProvider.overrideWith(
            _FailingSoundSetting.new,
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't save the sound setting. Try again."),
      findsOneWidget,
    );
  });

  testWidgets('toggles celebration sounds from settings', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [_appVersion()],
        child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('App Version'), findsOneWidget);
    expect(find.text('1.2.3+4'), findsOneWidget);
    expect(find.text('1.0.0+1'), findsNothing);
    expect(find.text('Celebration sounds'), findsOneWidget);
    expect(find.text('INTRA Session'), findsNothing);
    final toggle = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(celebrationSoundKey), isFalse);
  });
}
