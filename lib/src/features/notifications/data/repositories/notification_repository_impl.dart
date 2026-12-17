import 'package:dartz/dartz.dart';
import '../../../../core/errors/failures.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';
import '../datasources/notification_remote_datasource.dart';
import '../models/notification_model.dart';

class NotificationRepositoryImpl implements NotificationRepository {
  final NotificationRemoteDataSource dataSource;

  NotificationRepositoryImpl(this.dataSource);

  @override
  Future<Result<List<AppNotification>>> loadNotifications() async {
    try {
      final data = await dataSource.loadNotifications();
      final items = data
          .map((json) => NotificationModel.fromJson(json))
          .toList();
      return Right(items.map((e) => e.toEntity()).toList());
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Result<List<AppNotification>>> loadArchivedNotifications() async {
    try {
      final data = await dataSource.loadArchivedNotifications();
      final items = data
          .map((json) => NotificationModel.fromJson(json))
          .toList();
      return Right(items.map((e) => e.toEntity()).toList());
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Result<void>> markAsRead(int id) async {
    try {
      await dataSource.markAsRead(id);
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Result<void>> markAllAsRead() async {
    try {
      await dataSource.markAllAsRead();
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Result<List<int>>> archiveReadNotifications() async {
    try {
      final archived = await dataSource.archiveReadNotifications();
      return Right(
        archived.map((row) => row['id'] as int).toList(growable: false),
      );
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Result<void>> archiveNotification(int id) async {
    try {
      final archived = await dataSource.archiveNotification(id);
      if (archived.isEmpty) {
        return const Left(
          ServerFailure('Notification was not archived (RLS or missing row)'),
        );
      }
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Result<void>> restoreNotification(int id) async {
    try {
      final restored = await dataSource.restoreNotification(id);
      if (restored.isEmpty) {
        return const Left(
          ServerFailure('Notification was not restored (RLS or missing row)'),
        );
      }
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
