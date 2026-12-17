import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/data/datasources/notification_realtime_datasource.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockUser extends Mock implements User {}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockRealtimeChannel extends Mock implements RealtimeChannel {}

class _FakeRealtimeChannel extends Fake implements RealtimeChannel {}

void _noopPayload(PostgresChangePayload _) {}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeRealtimeChannel());
    registerFallbackValue(_noopPayload);
    registerFallbackValue(
      const PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'recipient_id',
        value: 'student-1',
      ),
    );
  });

  test(
    'replaces the previous realtime channel instead of leaking it',
    () async {
      final auth = _MockAuthService();
      final user = _MockUser();
      when(() => user.id).thenReturn('student-1');
      when(() => auth.currentUser).thenReturn(user);

      final supabase = _MockSupabaseClient();
      final first = _MockRealtimeChannel();
      final second = _MockRealtimeChannel();

      void stubChannel(_MockRealtimeChannel channel) {
        when(
          () => channel.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            filter: any(named: 'filter'),
            callback: any(named: 'callback'),
          ),
        ).thenReturn(channel);
        when(() => channel.subscribe()).thenReturn(channel);
        when(() => channel.unsubscribe()).thenAnswer((_) async => 'ok');
      }

      stubChannel(first);
      stubChannel(second);

      var calls = 0;
      when(() => supabase.channel(any())).thenAnswer((_) {
        final channel = calls == 0 ? first : second;
        calls++;
        return channel;
      });
      when(() => supabase.removeChannel(any())).thenAnswer((_) async => 'ok');

      final source = SupabaseNotificationRealtimeSource(auth, supabase);

      await source.watch(onChange: () {});
      verify(() => first.subscribe()).called(1);

      await source.watch(onChange: () {});
      verify(() => supabase.removeChannel(first)).called(1);
      verify(() => second.subscribe()).called(1);

      await source.dispose();
      verify(() => supabase.removeChannel(second)).called(1);
    },
  );

  test('does not create a channel when disposed during a re-watch', () async {
    final auth = _MockAuthService();
    final user = _MockUser();
    when(() => user.id).thenReturn('student-1');
    when(() => auth.currentUser).thenReturn(user);

    final supabase = _MockSupabaseClient();
    final first = _MockRealtimeChannel();
    final second = _MockRealtimeChannel();
    final gate = Completer<void>();

    void stubChannel(_MockRealtimeChannel channel) {
      when(
        () => channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: any(named: 'filter'),
          callback: any(named: 'callback'),
        ),
      ).thenReturn(channel);
      when(() => channel.subscribe()).thenReturn(channel);
      when(() => channel.unsubscribe()).thenAnswer((_) async => 'ok');
    }

    stubChannel(first);
    stubChannel(second);
    var calls = 0;
    when(() => supabase.channel(any())).thenAnswer((_) {
      final channel = calls == 0 ? first : second;
      calls++;
      return channel;
    });
    when(() => supabase.removeChannel(any())).thenAnswer((_) async => 'ok');
    when(() => first.unsubscribe()).thenAnswer((_) async {
      await gate.future;
      return 'ok';
    });

    final source = SupabaseNotificationRealtimeSource(auth, supabase);
    await source.watch(onChange: () {});
    final pendingWatch = source.watch(onChange: () {});
    await source.dispose();
    gate.complete();
    await pendingWatch;

    verify(() => supabase.channel(any())).called(1);
    verifyNever(() => second.subscribe());
  });
}
