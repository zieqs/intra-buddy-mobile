import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/data/datasources/academic_profile_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/data/repositories/academic_profile_repository_impl.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/entities/academic_programme.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAcademicProfileRemoteDataSource extends Mock
    implements AcademicProfileRemoteDataSource {}

void main() {
  late _MockAcademicProfileRemoteDataSource dataSource;
  late AcademicProfileRepositoryImpl repository;

  setUp(() {
    dataSource = _MockAcademicProfileRemoteDataSource();
    repository = AcademicProfileRepositoryImpl(dataSource);
  });

  group('loadProgrammes', () {
    test('maps RPC rows to academic programmes', () async {
      when(() => dataSource.loadProgrammes()).thenAnswer(
        (_) async => [
          {
            'id': 11,
            'institute': 'MIIT',
            'programme_code': 'A28',
            'programme_short_name': 'BSE2',
            'level_of_study': 'BACHELOR',
            'intra_duration_weeks': 18,
          },
          {
            'id': 12,
            'institute': 'MIIT',
            'programme_code': 'A30',
            'programme_short_name': 'BNS',
            'level_of_study': 'BACHELOR',
            'intra_duration_weeks': 24,
          },
        ],
      );

      final result = await repository.loadProgrammes();

      result.fold(
        (failure) => fail(failure.message),
        (programmes) {
          expect(programmes, hasLength(2));
          expect(
            programmes.first,
            isA<AcademicProgramme>()
                .having((p) => p.id, 'id', 11)
                .having((p) => p.institute, 'institute', 'MIIT')
                .having((p) => p.programmeCode, 'programmeCode', 'A28')
                .having(
                  (p) => p.programmeShortName,
                  'programmeShortName',
                  'BSE2',
                )
                .having((p) => p.levelOfStudy, 'levelOfStudy', 'BACHELOR')
                .having(
                  (p) => p.intraDurationWeeks,
                  'intraDurationWeeks',
                  18,
                ),
          );
          expect(programmes.last.intraDurationWeeks, 24);
        },
      );
    });

    test('maps a datasource error to ServerFailure', () async {
      when(
        () => dataSource.loadProgrammes(),
      ).thenThrow(Exception('offline'));

      final result = await repository.loadProgrammes();

      final failure = result.fold((failure) => failure, (_) => null);
      expect(failure, isA<ServerFailure>());
      expect(failure?.message, contains('offline'));
    });
  });

  group('completeProfile', () {
    test('delegates the programme id to the datasource', () async {
      when(() => dataSource.completeProfile(11)).thenAnswer((_) async {});

      final result = await repository.completeProfile(11);

      expect(result.isRight(), isTrue);
      verify(() => dataSource.completeProfile(11)).called(1);
    });

    test('uses the PostgrestException message in ServerFailure', () async {
      when(() => dataSource.completeProfile(11)).thenThrow(
        PostgrestException(
          message:
              'Your programme is already set. Contact your coordinator to change it.',
          code: 'P0409',
        ),
      );

      final result = await repository.completeProfile(11);

      final failure = result.fold((failure) => failure, (_) => null);
      expect(failure, isA<ServerFailure>());
      expect(
        failure?.message,
        'Your programme is already set. Contact your coordinator to change it.',
      );
    });

    test('maps unexpected errors to ServerFailure', () async {
      when(() => dataSource.completeProfile(11)).thenThrow(Exception('boom'));

      final result = await repository.completeProfile(11);

      final failure = result.fold((failure) => failure, (_) => null);
      expect(failure, isA<ServerFailure>());
      expect(failure?.message, contains('boom'));
    });
  });
}
