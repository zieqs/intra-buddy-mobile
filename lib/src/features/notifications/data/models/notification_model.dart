import 'package:json_annotation/json_annotation.dart';
import '../../../../core/utils/json_parse.dart';
import '../../domain/entities/app_notification.dart';

part 'notification_model.g.dart';

@JsonSerializable()
class NotificationModel {
  final int id;
  final String? title;
  final String? body;
  final String? type;

  @JsonKey(name: 'is_read', defaultValue: false)
  final bool isRead;

  @JsonKey(name: 'created_at', fromJson: parseJsonDateTime)
  final DateTime createdAt;

  @JsonKey(name: 'image_paths', defaultValue: <String>[])
  final List<String> imagePaths;

  const NotificationModel({
    required this.id,
    this.title,
    this.body,
    this.type,
    required this.isRead,
    required this.createdAt,
    this.imagePaths = const [],
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) =>
      _$NotificationModelFromJson(json);
  Map<String, dynamic> toJson() => _$NotificationModelToJson(this);

  AppNotification toEntity() => AppNotification(
    id: id,
    title: title,
    body: body,
    type: type,
    isRead: isRead,
    createdAt: createdAt,
    imagePaths: imagePaths,
  );
}
