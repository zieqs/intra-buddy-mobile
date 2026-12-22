import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/entities/academic_programme.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/providers/academic_profile_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/screens/signup_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/entities/enrollment.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/presentation/providers/enrollment_provider.dart';

const _bse = AcademicProgramme(
  id: 11,
  institute: 'MIIT',
  programmeCode: 'A28',
  programmeShortName: 'BSE2',
  levelOfStudy: 'BACHELOR',
  intraDurationWeeks: 18,
);

const _bns = AcademicProgramme(
  id: 12,
  institute: 'MIIT',
  programmeCode: 'A30',
  programmeShortName: 'BNS',
  levelOfStudy: 'BACHELOR',
  intraDurationWeeks: 24,
);

class _SignUpCapture {
  bool called = false;
  int? programmeId;
}

class _RecordingAuthController extends AuthController {
  _RecordingAuthController(this._capture);

  final _SignUpCapture _capture;

  @override
  Future<void> signUp({
    required String email,
    required String password,
    required String fullName,
    required String studentId,
    required String phone,
    required int programmeId,
  }) async {
    _capture.called = true;
    _capture.programmeId = programmeId;
  }
}

Enrollment _openSemester({DateTime? startDate, DateTime? endDate}) {
  return Enrollment(
    semesterId: 2,
    name: 'INTRA Session 2 2026/2027',
    startDate: startDate ?? DateTime(2027, 2, 8),
    endDate: endDate ?? DateTime(2027, 6, 14),
  );
}

Future<void> _pumpSignup(
  WidgetTester tester, {
  Future<Enrollment?> Function()? openSemester,
  Future<List<AcademicProgramme>> Function()? programmes,
  _SignUpCapture? signUpCapture,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        openSemesterProvider.overrideWith(
          (ref) => openSemester?.call() ?? Future.value(_openSemester()),
        ),
        academicProgrammesProvider.overrideWith(
          (ref) => programmes?.call() ?? Future.value(const [_bse, _bns]),
        ),
        if (signUpCapture != null)
          authControllerProvider.overrideWith(
            () => _RecordingAuthController(signUpCapture),
          ),
      ],
      child: const MaterialApp(home: SignupScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillStep1(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).at(0), 'John Doe');
  await tester.enterText(find.byType(TextFormField).at(1), '01234567890');
  await tester.enterText(
    find.byType(TextFormField).at(2),
    'john@s.unikl.edu.my',
  );
  await tester.enterText(find.byType(TextFormField).at(3), '0123456789');
}

Future<void> _tapNext(WidgetTester tester) async {
  await tester.ensureVisible(find.text('NEXT'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('NEXT'));
  await tester.pumpAndSettle();
}

Future<void> _selectProgramme(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _advanceToSecurity(WidgetTester tester) async {
  await _fillStep1(tester);
  await _tapNext(tester);
  await _selectProgramme(tester, 'BSE2 — 18 weeks');
  await _tapNext(tester);
}

void main() {
  group('SignupScreen', () {
    testWidgets('shows the session the student is registering for', (
      tester,
    ) async {
      await _pumpSignup(tester);

      expect(find.text('Registering for'), findsOneWidget);
      expect(find.text('INTRA Session 2 2026/2027'), findsOneWidget);
      expect(find.text('8 Feb 2027 – 14 Jun 2027'), findsOneWidget);
      expect(find.textContaining('Not your INTRA session?'), findsOneWidget);
    });

    testWidgets('blocks signup when no session is open for registration', (
      tester,
    ) async {
      await _pumpSignup(tester, openSemester: () async => null);

      expect(find.text('No session open for registration'), findsOneWidget);
      final next = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'NEXT'),
      );
      expect(next.onPressed, isNull);

      await _fillStep1(tester);
      await _tapNext(tester);

      expect(find.text('Your Programme'), findsNothing);
    });

    testWidgets('does not block signup when the lookup fails', (tester) async {
      await _pumpSignup(
        tester,
        openSemester: () async => throw Exception('offline'),
      );

      expect(find.text("Couldn't load your session"), findsOneWidget);
      final next = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'NEXT'),
      );
      expect(next.onPressed, isNotNull);
    });

    testWidgets('shows step 1 initially', (tester) async {
      await _pumpSignup(tester);

      expect(find.text('About You'), findsOneWidget);
      expect(find.text('NEXT'), findsOneWidget);
    });

    testWidgets('navigates to the programme step after valid step 1', (
      tester,
    ) async {
      await _pumpSignup(tester);

      await _fillStep1(tester);
      await _tapNext(tester);

      expect(find.text('Your Programme'), findsOneWidget);
      expect(find.text('BSE2 — 18 weeks'), findsOneWidget);
    });

    testWidgets('shows programme duration and end date from session start', (
      tester,
    ) async {
      await _pumpSignup(
        tester,
        openSemester: () async => _openSemester(
          startDate: DateTime(2027, 3, 1),
          endDate: DateTime(2027, 8, 16),
        ),
      );

      await _fillStep1(tester);
      await _tapNext(tester);

      await _selectProgramme(tester, 'BSE2 — 18 weeks');
      expect(find.text('Ends 5 Jul 2027'), findsOneWidget);

      await _selectProgramme(tester, 'BNS — 24 weeks');
      expect(find.text('Ends 16 Aug 2027'), findsOneWidget);
    });

    testWidgets('requires a programme selection before continuing', (
      tester,
    ) async {
      await _pumpSignup(tester);

      await _fillStep1(tester);
      await _tapNext(tester);
      await _tapNext(tester);

      expect(find.text('Please select your programme'), findsOneWidget);
      expect(find.text('Secure Your Account'), findsNothing);
    });

    testWidgets('shows validation errors on empty step 1', (tester) async {
      await _pumpSignup(tester);

      await _tapNext(tester);

      expect(find.text('Please enter your full name'), findsOneWidget);
    });

    testWidgets('handles empty programme options with retry', (tester) async {
      var calls = 0;
      await _pumpSignup(
        tester,
        programmes: () async {
          calls++;
          return calls == 1 ? const <AcademicProgramme>[] : const [_bse, _bns];
        },
      );

      await _fillStep1(tester);
      await _tapNext(tester);

      expect(find.text('No programmes available'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      final next = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'NEXT'),
      );
      expect(next.onPressed, isNull);

      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('BSE2 — 18 weeks'), findsOneWidget);
    });

    testWidgets('shows a retry when programmes fail to load', (tester) async {
      await _pumpSignup(
        tester,
        programmes: () async => throw Exception('offline'),
      );

      await _fillStep1(tester);
      await _tapNext(tester);

      expect(find.text("Couldn't load programmes"), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('shows Back button on security step', (tester) async {
      await _pumpSignup(tester);

      await _advanceToSecurity(tester);

      expect(find.text('BACK'), findsOneWidget);
      expect(find.text('Secure Your Account'), findsOneWidget);
    });

    testWidgets('back from programme returns to About You', (tester) async {
      await _pumpSignup(tester);

      await _fillStep1(tester);
      await _tapNext(tester);
      await tester.ensureVisible(find.text('BACK'));
      await tester.tap(find.text('BACK'));
      await tester.pumpAndSettle();

      expect(find.text('About You'), findsOneWidget);
    });

    testWidgets('back from security returns to programme step', (tester) async {
      await _pumpSignup(tester);

      await _advanceToSecurity(tester);
      await tester.ensureVisible(find.text('BACK'));
      await tester.tap(find.text('BACK'));
      await tester.pumpAndSettle();

      expect(find.text('Your Programme'), findsOneWidget);
    });

    testWidgets('submits the selected programme id', (tester) async {
      final capture = _SignUpCapture();
      await _pumpSignup(tester, signUpCapture: capture);

      await _advanceToSecurity(tester);
      await tester.enterText(find.byType(TextFormField).at(0), 'password123');
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tester.ensureVisible(find.text('Continue to Sign Up'));
      await tester.tap(find.text('Continue to Sign Up'));
      await tester.pump();

      expect(capture.called, isTrue);
      expect(capture.programmeId, _bse.id);
    });
  });
}
