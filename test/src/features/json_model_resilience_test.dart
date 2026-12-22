import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/data/models/user_model.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/data/models/chat_message_model.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/data/models/chat_session_model.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/data/models/checklist_item_model.dart';
import 'package:intra_buddy_mobile_v2/src/features/jobs/data/models/job_application_model.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/data/models/document_model.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/data/models/notification_model.dart';

void main() {
  test('notification model tolerates nullable database columns', () {
    final model = NotificationModel.fromJson({
      'id': 1,
      'title': 'Notice',
      'body': 'Body',
      'type': 'broadcast',
      'is_read': null,
      'created_at': null,
      'image_paths': null,
    });

    expect(model.isRead, isFalse);
    expect(model.createdAt, isA<DateTime>());
    expect(model.imagePaths, isEmpty);
  });

  test('checklist model tolerates nullable flags and ordering', () {
    final model = ChecklistItemModel.fromJson({
      'id': 1,
      'checklist_item_id': 2,
      'title': 'Submit forms',
      'description': null,
      'is_completed': null,
      'is_required': null,
      'completed_at': null,
      'phase': null,
      'due_date': null,
      'display_order': null,
    });

    expect(model.isCompleted, isFalse);
    expect(model.isRequired, isTrue);
    expect(model.displayOrder, 0);
  });

  test('job model tolerates nullable date and status', () {
    final model = JobApplicationModel.fromJson({
      'id': 1,
      'company_name': 'Acme',
      'position': null,
      'application_date': null,
      'status': null,
      'notes': null,
    });

    expect(model.applicationDate, isA<DateTime>());
    expect(model.status, 'Pending');
  });

  test('document model tolerates a nullable uploaded_at', () {
    final model = DocumentModel.fromJson({
      'id': 1,
      'item_name': 'Offer Letter',
      'file_path': 'student-1/1.pdf',
      'file_type': 'pdf',
      'uploaded_at': null,
      'notes': null,
    });

    expect(model.uploadedAt, isA<DateTime>());
  });

  test('chat models tolerate nullable timestamps', () {
    final message = ChatMessageModel.fromJson({
      'id': 1,
      'session_id': 'session-1',
      'role': 'user',
      'content': 'Hello',
      'matched_faq_id': null,
      'created_at': null,
    });
    final session = ChatSessionModel.fromJson({
      'id': 'session-1',
      'title': null,
      'created_at': null,
      'updated_at': null,
    });

    expect(message.createdAt, isA<DateTime>());
    expect(session.createdAt, isA<DateTime>());
    expect(session.updatedAt, isA<DateTime>());
  });

  test('user model tolerates nullable email and full name', () {
    final model = UserModel.fromJson({
      'id': 'student-1',
      'email': null,
      'full_name': null,
      'student_id': null,
      'phone_number': null,
      'role': null,
    });

    expect(model.email, '');
    expect(model.fullName, '');
    expect(model.role, 'student');
  });
}
