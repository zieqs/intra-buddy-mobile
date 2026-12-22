import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/ui/saving_overlay.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../journey/presentation/celebration_sound_settings.dart';
import '../../../logbook/presentation/services/logbook_reminder_service.dart';
import '../providers/app_version_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final soundState = ref.watch(celebrationSoundEnabledProvider);
    final appVersion = ref.watch(appVersionProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.info_outline,
                    color: AppColors.primary,
                  ),
                  title: const Text('App Version'),
                  trailing: Text(
                    appVersion.value ?? '',
                    style: TextStyle(color: context.muted),
                  ),
                ),
                if (kDebugMode) ...[
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(
                      Icons.notifications_active_outlined,
                      color: AppColors.primary,
                    ),
                    title: const Text('Send test notification'),
                    subtitle: const Text('Debug builds only'),
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final shown = await LogbookReminderService.instance
                          .showTestNotification();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            shown
                                ? 'Test notification sent'
                                : 'Notifications are not available',
                          ),
                        ),
                      );
                    },
                  ),
                ],
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(
                    Icons.celebration_outlined,
                    color: AppColors.primary,
                  ),
                  title: const Text('Celebration sounds'),
                  subtitle: const Text(
                    'A short chime when you complete a step',
                  ),
                  value: soundState.value ?? false,
                  onChanged: soundState.hasValue
                      ? (value) async {
                          final messenger = ScaffoldMessenger.of(context);
                          final saved = await ref
                              .read(celebrationSoundEnabledProvider.notifier)
                              .setEnabled(value);
                          if (!saved) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text(
                                  "Couldn't save the sound setting. Try again.",
                                ),
                              ),
                            );
                          }
                        }
                      : null,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.logout, color: AppColors.error),
                  title: const Text(
                    'Sign Out',
                    style: TextStyle(color: AppColors.error),
                  ),
                  onTap: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Sign Out'),
                        content: const Text(
                          'Are you sure you want to sign out?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text(
                              'Sign Out',
                              style: TextStyle(color: AppColors.error),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      if (!context.mounted) return;
                      final messenger = ScaffoldMessenger.of(context);
                      final saving = showSavingOverlay(
                        context,
                        label: 'Signing out…',
                      );
                      final signedOut = await ref
                          .read(authControllerProvider.notifier)
                          .signOut();
                      saving.remove();
                      if (!context.mounted) return;
                      if (!signedOut) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Could not sign out. Please try again.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
