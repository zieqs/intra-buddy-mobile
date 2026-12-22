import '../../../../core/errors/failures.dart';
import '../entities/app_notification.dart';

abstract class NotificationRepository {
  Future<Result<List<AppNotification>>> loadNotifications();
  Future<Result<List<AppNotification>>> loadArchivedNotifications();
  Future<Result<void>> markAsRead(int id);
  Future<Result<void>> markAllAsRead();
  Future<Result<List<int>>> archiveReadNotifications();
  Future<Result<void>> archiveNotification(int id);
  Future<Result<void>> restoreNotification(int id);
}
