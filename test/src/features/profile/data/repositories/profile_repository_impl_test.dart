import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/data/datasources/profile_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/data/repositories/profile_repository_impl.dart';
import 'package:mocktail/mocktail.dart';

class _MockProfileRemoteDataSource extends Mock
    implements ProfileRemoteDataSource {}

Map<String, dynamic> _profileRow({String? programmeShortName = 'BSE'}) => {
  'id': 'u1',
  'email': 'student@s.unikl.edu.my',
  'full_name': 'Aisyah Abdullah',
  'student_id': 'B032310001',
  'phone_number': '0123456789',
  'avatar_url': null,
  'programme_short_name': programmeShortName,
};

void main() {
  late _MockProfileRemoteDataSource dataSource;
  late ProfileRepositoryImpl repository;

  setUp(() {
    dataSource = _MockProfileRemoteDataSource();
    repository = ProfileRepositoryImpl(dataSource);
  });

  test('loadProfile maps the programme short name', () async {
    when(
      () => dataSource.loadProfile(),
    ).thenAnswer((_) async => _profileRow(programmeShortName: 'BSE'));

    final result = await repository.loadProfile();

    result.fold(
      (failure) => fail(failure.message),
      (profile) => expect(profile.programmeShortName, 'BSE'),
    );
  });

  test('updateProfile keeps the programme short name from the row', () async {
    when(
      () => dataSource.updateProfile(
        fullName: 'Aisyah Abdullah',
        phoneNumber: '0123456789',
      ),
    ).thenAnswer((_) async => _profileRow(programmeShortName: 'BNS'));

    final result = await repository.updateProfile(
      fullName: 'Aisyah Abdullah',
      phoneNumber: '0123456789',
    );

    result.fold(
      (failure) => fail(failure.message),
      (profile) => expect(profile.programmeShortName, 'BNS'),
    );
  });
}
