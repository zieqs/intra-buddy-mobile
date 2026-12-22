import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/coordinator_contact.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../enrollment/presentation/providers/enrollment_provider.dart';
import '../../../enrollment/presentation/widgets/semester_card.dart';
import '../providers/profile_controller.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _isEditing = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _toggleEdit() {
    final profile = ref.read(profileControllerProvider).value;
    if (profile == null) return;
    if (!_isEditing) {
      _nameCtrl.text = profile.fullName;
      _phoneCtrl.text = profile.phoneNumber ?? '';
    }
    setState(() => _isEditing = !_isEditing);
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    final fullName = _nameCtrl.text.trim();
    final phoneNumber = _phoneCtrl.text.trim().isEmpty
        ? null
        : _phoneCtrl.text.trim();
    setState(() => _isSaving = true);
    final saved = await ref
        .read(profileControllerProvider.notifier)
        .updateProfile(fullName: fullName, phoneNumber: phoneNumber);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (saved) {
      ref.read(authControllerProvider.notifier).setDisplayName(fullName);
      setState(() => _isEditing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile updated')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your profile. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileControllerProvider);
    final enrollment = ref.watch(currentEnrollmentProvider);
    final contact = configuredCoordinatorContact();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: _isEditing ? 'Cancel editing' : 'Edit profile',
            icon: Icon(_isEditing ? Icons.close : Icons.edit),
            onPressed: _isSaving
                ? null
                : _isEditing
                ? () => setState(() => _isEditing = false)
                : (profileState.hasValue ? _toggleEdit : null),
          ),
          if (_isEditing)
            IconButton(
              tooltip: 'Save profile',
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              onPressed: _isSaving ? null : _save,
            ),
        ],
      ),
      body: profileState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 48,
                  color: AppColors.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Failed to load profile',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => ref.invalidate(profileControllerProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
        data: (profile) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor: context.primaryContainer,
                    child: Text(
                      _initials(profile.fullName),
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(color: AppColors.primary),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (_isEditing)
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Full Name',
                            prefixIcon: Icon(Icons.person_outlined),
                          ),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Enter your full name'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone Number',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                          validator: (value) {
                            final phone = value?.trim() ?? '';
                            if (phone.isEmpty) return null;
                            final digits = phone.replaceAll(
                              RegExp(r'[\s\-\(\)]'),
                              '',
                            );
                            return RegExp(r'^\d{9,12}$').hasMatch(digits)
                                ? null
                                : 'Enter 9–12 digits';
                          },
                        ),
                      ],
                    ),
                  )
                else
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      children: [
                        _profileField(
                          context: context,
                          label: 'Full Name',
                          value: profile.fullName,
                          icon: Icons.person_outlined,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        _profileField(
                          context: context,
                          label: 'Email',
                          value: profile.email,
                          icon: Icons.email_outlined,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        _profileField(
                          context: context,
                          label: 'Student ID',
                          value: profile.studentId ?? 'Not set',
                          icon: Icons.badge_outlined,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        _profileField(
                          context: context,
                          label: 'Programme',
                          value: profile.programmeShortName ?? 'Not set',
                          icon: Icons.school_outlined,
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        _profileField(
                          context: context,
                          label: 'Phone Number',
                          value: profile.phoneNumber ?? 'Not set',
                          icon: Icons.phone_outlined,
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                enrollment.when(
                  loading: () => const SemesterCard(loading: true),
                  error: (error, _) => SemesterCard(
                    error: true,
                    caption: 'Check your connection and try again.',
                    onRetry: () => ref.invalidate(currentEnrollmentProvider),
                    onContact: contact == null
                        ? null
                        : () => launchUrl(
                            contact,
                            mode: LaunchMode.externalApplication,
                          ),
                  ),
                  data: (value) => SemesterCard(
                    enrollment: value,
                    caption: value == null
                        ? 'Ask your coordinator to enroll you in your INTRA session.'
                        : 'Not your session? Contact your coordinator.',
                    onContact: contact == null
                        ? null
                        : () => launchUrl(
                            contact,
                            mode: LaunchMode.externalApplication,
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.folder_outlined,
                          color: AppColors.primary,
                        ),
                        title: const Text('My documents'),
                        subtitle: const Text('Offers, forms and files'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/my-documents'),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: const Icon(
                          Icons.settings_outlined,
                          color: AppColors.primary,
                        ),
                        title: const Text('Settings'),
                        subtitle: const Text(
                          'Notifications, sign out and app info',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/settings'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _refresh() async {
    final messenger = ScaffoldMessenger.of(context);
    ref.invalidate(currentEnrollmentProvider);
    final refreshed = await ref
        .read(profileControllerProvider.notifier)
        .refresh();
    if (!mounted) return;
    if (!refreshed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't refresh your profile. Check your connection.",
          ),
        ),
      );
    }
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';

    String firstCharacter(String value) =>
        String.fromCharCode(value.runes.first);

    if (parts.length >= 2) {
      return '${firstCharacter(parts.first)}${firstCharacter(parts.last)}'
          .toUpperCase();
    }
    return firstCharacter(parts.first).toUpperCase();
  }
}

Widget _profileField({
  required BuildContext context,
  required String label,
  required String value,
  required IconData icon,
}) {
  return ListTile(
    leading: Icon(icon, color: AppColors.primary),
    title: Text(value, style: Theme.of(context).textTheme.titleMedium),
    subtitle: Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: context.muted),
    ),
  );
}
