import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/supabase_client_provider.dart';
import '../../data/datasources/academic_profile_remote_datasource.dart';
import '../../data/repositories/academic_profile_repository_impl.dart';
import '../../domain/entities/academic_programme.dart';
import '../../domain/repositories/academic_profile_repository.dart';

final academicProfileRepositoryProvider = Provider<AcademicProfileRepository>(
  (ref) => AcademicProfileRepositoryImpl(
    AcademicProfileRemoteDataSource(ref.watch(supabaseClientProvider)),
  ),
);

final academicProgrammesProvider = FutureProvider<List<AcademicProgramme>>((
  ref,
) async {
  final result = await ref
      .watch(academicProfileRepositoryProvider)
      .loadProgrammes();
  return result.fold((failure) => throw failure, (programmes) => programmes);
});
