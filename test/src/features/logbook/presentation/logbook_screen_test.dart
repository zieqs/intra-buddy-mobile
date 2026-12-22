import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/app/ui/streak_badge.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/domain/journey.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/presentation/providers/journey_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/domain/entities/logbook_week.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/domain/repositories/logbook_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/providers/logbook_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/screens/logbook_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/presentation/providers/notification_controller.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAuthService extends Mock implements AuthService {}

final _testUserProvider = NotifierProvider<_TestUserNotifier, String?>(
  _TestUserNotifier.new,
);

class _TestUserNotifier extends Notifier<String?> {
  @override
  String? build() => 'student-1';

  void setUser(String? id) => state = id;
}

class _FakeLogbookRepository implements LogbookRepository {
  _FakeLogbookRepository(this.weeks);

  final List<LogbookWeek> weeks;
  int? toggledId;
  bool? toggledValue;
  Completer<void>? gate;
  bool failLoads = false;
  int loadCalls = 0;

  @override
  Future<Result<List<LogbookWeek>>> loadWeeks() async {
    loadCalls++;
    if (failLoads) return const Left(ServerFailure('offline'));
    return Right(weeks);
  }

  @override
  Future<Result<List<LogbookWeek>>> loadExistingWeeks() async => Right(weeks);

  @override
  Future<Result<LogbookWeek>> toggleSubmitted(int id, bool submitted) async {
    if (gate != null) await gate!.future;
    toggledId = id;
    toggledValue = submitted;
    return Right(
      LogbookWeek(
        id: id,
        weekNumber: 1,
        weekEndDate: weeks.first.weekEndDate,
        isSubmitted: submitted,
      ),
    );
  }
}

Future<_FakeLogbookRepository> _pumpLogbook(
  WidgetTester tester, {
  Future<Journey> Function()? loadJourney,
  LogbookWeek? week,
}) async {
  SharedPreferences.setMockInitialValues({});

  final currentWeek =
      week ??
      LogbookWeek(
        id: 1,
        weekNumber: 1,
        weekEndDate: DateTime(2099, 1, 11),
        isSubmitted: true,
        submittedAt: DateTime(2099, 1, 4),
      );
  final repository = _FakeLogbookRepository([currentWeek]);

  final auth = _MockAuthService();
  when(() => auth.currentUser).thenReturn(null);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        authUserIdProvider.overrideWith((ref) => ref.watch(_testUserProvider)),
        logbookRepositoryProvider.overrideWithValue(repository),
        unreadNotificationCountProvider.overrideWithValue(0),
        journeyProvider.overrideWith((ref) async {
          ref.watch(_testUserProvider);
          return loadJourney != null
              ? await loadJourney()
              : Journey(semesterStart: DateTime(2000, 1, 1), totalNodes: 1);
        }),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const LogbookScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _openUndoSheet(WidgetTester tester) async {
  await tester.tap(find.text('Undo submission'));
  await tester.pumpAndSettle();
  expect(find.text('Undo Week 1 submission?'), findsOneWidget);
}

void main() {
  testWidgets('undoes a submitted week from the current-week card', (
    tester,
  ) async {
    final repository = await _pumpLogbook(tester);

    await _openUndoSheet(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Undo submission'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.toggledId, 1);
    expect(repository.toggledValue, isFalse);
  });

  testWidgets('shows a wheel while the update is in flight', (tester) async {
    final repository = await _pumpLogbook(tester);
    final gate = Completer<void>();
    repository.gate = gate;
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });

    await _openUndoSheet(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Undo submission'),
      ),
    );
    await tester.pump();

    expect(find.text('Updating…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Updating…'), findsNothing);
    expect(repository.toggledValue, isFalse);
  });

  testWidgets('a failed refresh keeps the weeks and reports it', (
    tester,
  ) async {
    final repository = await _pumpLogbook(tester);
    final loadsBefore = repository.loadCalls;
    repository.failLoads = true;

    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(repository.loadCalls, greaterThan(loadsBefore));
    expect(find.text('Undo submission'), findsOneWidget);
    expect(
      find.text("Couldn't refresh your logbook. Check your connection."),
      findsOneWidget,
    );
  });

  testWidgets(
    'a failed journey reload after submit reports it without throwing',
    (tester) async {
      var failJourney = false;
      var journeyCalls = 0;
      final week = LogbookWeek(
        id: 1,
        weekNumber: 1,
        weekEndDate: DateTime.now().add(const Duration(days: 1)),
        isSubmitted: false,
      );
      final repository = await _pumpLogbook(
        tester,
        week: week,
        loadJourney: () async {
          journeyCalls++;
          if (failJourney) throw Exception('offline');
          return Journey(semesterStart: DateTime(2000, 1, 1), totalNodes: 1);
        },
      );
      expect(repository.gate, isNull);

      await tester.tap(find.text('Mark submitted'));
      await tester.pumpAndSettle();
      failJourney = true;
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Mark submitted'),
        ),
      );
      await tester.pumpAndSettle();

      expect(journeyCalls, greaterThanOrEqualTo(2));
      expect(
        find.text("Logbook updated, but the journey couldn't refresh."),
        findsOneWidget,
      );
      expect(find.text('Undo submission'), findsOneWidget);
    },
  );

  testWidgets('still allows marking a week when the journey fails to load', (
    tester,
  ) async {
    final week = LogbookWeek(
      id: 1,
      weekNumber: 1,
      weekEndDate: DateTime.now().add(const Duration(days: 1)),
      isSubmitted: false,
    );
    await _pumpLogbook(
      tester,
      week: week,
      loadJourney: () async => throw Exception('offline'),
    );

    expect(find.text('Mark submitted'), findsOneWidget);
    await tester.tap(find.text('Mark submitted'));
    await tester.pumpAndSettle();

    expect(find.text('Mark Week 1 as submitted?'), findsOneWidget);
  });

  testWidgets(
    'does not keep the previous account journey when the new account fails',
    (tester) async {
      var failJourney = false;
      await _pumpLogbook(
        tester,
        loadJourney: () async {
          if (failJourney) throw Exception('offline');
          return Journey(streak: 7, semesterStart: DateTime(2000, 1, 1));
        },
      );
      expect(tester.widget<StreakBadge>(find.byType(StreakBadge)).streak, 7);

      failJourney = true;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LogbookScreen)),
      );
      container.read(_testUserProvider.notifier).setUser('student-2');
      await tester.pumpAndSettle();

      expect(find.byType(StreakBadge), findsOneWidget);
      expect(tester.widget<StreakBadge>(find.byType(StreakBadge)).streak, 0);
    },
  );
}
