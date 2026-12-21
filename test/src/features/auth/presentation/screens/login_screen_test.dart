import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/screens/login_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_planner.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_sync.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _FakeScheduler implements LogbookReminderScheduler {
  @override
  Future<void> reschedule(List<ReminderWeek> weeks) async {}
}

Widget _scoped(_MockAuthService auth, _MockAuthRepository repo, Widget child) {
  return ProviderScope(
    overrides: [
      authServiceProvider.overrideWithValue(auth),
      authRepositoryProvider.overrideWithValue(repo),
      logbookReminderSchedulerProvider.overrideWithValue(_FakeScheduler()),
    ],
    child: child,
  );
}

void main() {
  late _MockAuthService auth;
  late _MockAuthRepository repo;

  setUp(() {
    auth = _MockAuthService();
    repo = _MockAuthRepository();
    when(() => auth.currentUser).thenReturn(null);
  });

  testWidgets('shows Forgot password link and pushes forgot screen', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/forgot-password',
          builder: (_, _) => const Scaffold(body: Text('FORGOT')),
        ),
      ],
    );
    await tester.pumpWidget(
      _scoped(auth, repo, MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Forgot password?'), findsOneWidget);
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(find.text('FORGOT'), findsOneWidget);
  });

  testWidgets('shows reset success SnackBar when resetSuccess is true', (
    tester,
  ) async {
    await tester.pumpWidget(
      _scoped(
        auth,
        repo,
        const MaterialApp(home: LoginScreen(resetSuccess: true)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Password updated. Sign in with your new password.'),
      findsOneWidget,
    );
  });

  testWidgets('does not show reset SnackBar by default', (tester) async {
    await tester.pumpWidget(
      _scoped(auth, repo, const MaterialApp(home: LoginScreen())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Password updated. Sign in with your new password.'),
      findsNothing,
    );
  });
}
