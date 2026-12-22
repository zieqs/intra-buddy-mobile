import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/academic_programme.dart';
import '../../domain/repositories/academic_profile_repository.dart';
import '../datasources/academic_profile_remote_datasource.dart';

class AcademicProfileRepositoryImpl implements AcademicProfileRepository {
  AcademicProfileRepositoryImpl(this._dataSource);

  final AcademicProfileRemoteDataSource _dataSource;

  @override
  Future<Result<List<AcademicProgramme>>> loadProgrammes() async {
    try {
      final rows = await _dataSource.loadProgrammes();
      return Right(
        rows.map((row) {
          return AcademicProgramme(
            id: row['id'] as int,
            institute: row['institute'] as String,
            programmeCode: row['programme_code'] as String,
            programmeShortName: row['programme_short_name'] as String,
            levelOfStudy: row['level_of_study'] as String,
            intraDurationWeeks: row['intra_duration_weeks'] as int,
          );
        }).toList(),
      );
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Result<void>> completeProfile(
    int programmeId, {
    int? semesterId,
  }) async {
    try {
      await _dataSource.completeProfile(programmeId, semesterId: semesterId);
      return const Right(null);
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
