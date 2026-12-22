import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/auth_service.dart';

class NotificationRemoteDataSource {
  final AuthService authService;
  final SupabaseClient supabase;

  NotificationRemoteDataSource(this.authService, this.supabase);

  String get _userId => authService.requireUserId();

  Future<List<Map<String, dynamic>>> loadNotifications() async {
    return supabase
        .from('notifications')
        .select()
        .eq('recipient_id', _userId)
        .isFilter('archived_at', null)
        .order('created_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> loadArchivedNotifications() async {
    return supabase
        .from('notifications')
        .select()
        .eq('recipient_id', _userId)
        .not('archived_at', 'is', null)
        .order('created_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> restoreNotification(int id) {
    return supabase
        .from('notifications')
        .update({'archived_at': null})
        .eq('id', id)
        .eq('recipient_id', _userId)
        .select('id');
  }

  Future<void> markAllAsRead() async {
    await supabase
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_id', _userId)
        .eq('is_read', false);
  }

  Future<void> markAsRead(int id) async {
    final updated = await supabase
        .from('notifications')
        .update({'is_read': true})
        .eq('id', id)
        .eq('recipient_id', _userId)
        .select('id');
    if (updated.isEmpty) {
      throw Exception('Notification not found for the signed-in recipient');
    }
  }

  Future<List<Map<String, dynamic>>> archiveReadNotifications() {
    return supabase
        .from('notifications')
        .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_id', _userId)
        .eq('is_read', true)
        .isFilter('archived_at', null)
        .select('id');
  }

  Future<List<Map<String, dynamic>>> archiveNotification(int id) {
    return supabase
        .from('notifications')
        .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .eq('recipient_id', _userId)
        .isFilter('archived_at', null)
        .select('id');
  }
}
