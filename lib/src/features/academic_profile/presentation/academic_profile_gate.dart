import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../enrollment/presentation/providers/enrollment_provider.dart';
import 'screens/academic_profile_screen.dart';

/// Requires a student's enrollment to have a known INTRA duration before the
/// rest of the app is available.
///
/// New accounts get this from the signup trigger. Legacy accounts or accounts
/// created without a programme complete it here.
class AcademicProfileGate extends ConsumerWidget {
  const AcademicProfileGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enrollment = ref.watch(currentEnrollmentProvider);

    return enrollment.when(
      loading: () => child,
      error: (error, _) => child,
      data: (value) {
        if (value == null || value.durationWeeks != null) return child;
        return AcademicProfileScreen(enrollment: value);
      },
    );
  }
}
