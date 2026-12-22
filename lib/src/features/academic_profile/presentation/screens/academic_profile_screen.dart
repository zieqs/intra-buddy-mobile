import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/ui/primary_button.dart';
import '../../../../core/providers/dashboard_refresh_provider.dart';
import '../../../../core/utils/coordinator_contact.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../enrollment/domain/entities/enrollment.dart';
import '../../../enrollment/presentation/providers/enrollment_provider.dart';
import '../../../journey/presentation/providers/journey_provider.dart';
import '../../../logbook/presentation/providers/logbook_controller.dart';
import '../../../profile/presentation/providers/profile_controller.dart';
import '../../domain/entities/academic_programme.dart';
import '../providers/academic_profile_provider.dart';
import '../widgets/programme_picker.dart';

class AcademicProfileScreen extends ConsumerStatefulWidget {
  const AcademicProfileScreen({super.key, required this.enrollment});

  final Enrollment enrollment;

  @override
  ConsumerState<AcademicProfileScreen> createState() =>
      _AcademicProfileScreenState();
}

class _AcademicProfileScreenState extends ConsumerState<AcademicProfileScreen> {
  AcademicProgramme? _selected;
  String? _selectionError;
  String? _error;
  bool _saving = false;

  Future<void> _submit() async {
    final options =
        ref.read(academicProgrammesProvider).value ??
        const <AcademicProgramme>[];
    final programme = _selected;
    if (programme == null ||
        !options.any((option) => option.id == programme.id)) {
      setState(() => _selectionError = 'Please select your programme');
      return;
    }

    setState(() {
      _saving = true;
      _selectionError = null;
      _error = null;
    });

    final result = await ref
        .read(academicProfileRepositoryProvider)
        .completeProfile(
          programme.id,
          semesterId: widget.enrollment.semesterId,
        );
    if (!mounted) return;

    result.fold(
      (failure) {
        final programmeSet = failure.message.toLowerCase().contains(
          'programme is already set',
        );
        setState(() {
          _saving = false;
          _error = programmeSet
              ? 'Your current programme is not in the catalogue. Contact your '
                    'coordinator to change it.'
              : "We couldn't save your programme. Check your connection and "
                    'try again, or contact your coordinator.';
        });
      },
      (_) {
        setState(() => _saving = false);
        ref.read(dashboardRefreshProvider.notifier).trigger();
        ref.invalidate(logbookControllerProvider);
        ref.invalidate(journeyProvider);
        ref.invalidate(profileControllerProvider);
        ref.invalidate(currentEnrollmentProvider);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final programmes = ref.watch(academicProgrammesProvider);
    final contact = configuredCoordinatorContact();

    return Scaffold(
      backgroundColor: context.page,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose your programme',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Select the programme you are enrolled in. This sets your '
                'INTRA duration for ${widget.enrollment.name}.',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: context.muted),
              ),
              const SizedBox(height: 24),
              programmes.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => Column(
                  children: [
                    const Text("Couldn't load programmes"),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(academicProgrammesProvider),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
                data: (options) {
                  if (options.isEmpty) {
                    return Column(
                      children: [
                        const Text('No programmes available'),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(academicProgrammesProvider),
                          child: const Text('Try again'),
                        ),
                      ],
                    );
                  }
                  final selected =
                      _selected != null &&
                          options.any((p) => p.id == _selected!.id)
                      ? _selected
                      : null;
                  return ProgrammePicker(
                    programmes: options,
                    selected: selected,
                    semesterStart: widget.enrollment.startDate,
                    onChanged: (programme) {
                      setState(() {
                        _selected = programme;
                        _selectionError = null;
                      });
                    },
                  );
                },
              ),
              if (_selectionError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _selectionError!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: context.alert),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: context.alert),
                ),
              ],
              const SizedBox(height: 24),
              PrimaryButton(
                label: 'Continue',
                loading: _saving,
                loadingLabel: 'Saving…',
                onPressed:
                    programmes.hasValue &&
                        (programmes.value?.isNotEmpty ?? false) &&
                        !_saving
                    ? _submit
                    : null,
              ),
              if (contact != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () =>
                      launchUrl(contact, mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.support_agent_outlined),
                  label: const Text('Contact coordinator'),
                ),
              ],
              const SizedBox(height: 8),
              TextButton(
                onPressed: _saving
                    ? null
                    : () => ref.read(authControllerProvider.notifier).signOut(),
                child: Text('Sign out', style: TextStyle(color: context.muted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
