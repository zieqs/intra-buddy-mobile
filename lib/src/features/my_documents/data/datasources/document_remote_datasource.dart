import 'dart:io';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/constants/app_constants.dart';
import 'document_storage_path.dart';

class DocumentRemoteDataSource {
  final AuthService authService;
  final SupabaseClient supabase;

  DocumentRemoteDataSource(this.authService, this.supabase);

  String get _userId => authService.requireUserId();

  Future<List<Map<String, dynamic>>> loadDocuments() async {
    return supabase
        .from('digital_wallet_items')
        .select()
        .eq('student_id', _userId)
        .order('uploaded_at', ascending: false);
  }

  Future<Map<String, dynamic>> uploadDocument({
    required String filePath,
    required String itemName,
    String? notes,
  }) async {
    final file = File(filePath);
    final fileSize = await file.length();
    if (fileSize > AppConstants.uploadMaxBytes) {
      throw Exception('File exceeds 5 MB limit');
    }

    final ext = documentFileExtension(filePath);
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final storagePath = documentStoragePath(
      userId: _userId,
      filePath: filePath,
      timestamp: timestamp,
    );

    await supabase.storage
        .from('student-documents')
        .upload(
          storagePath,
          file,
          fileOptions: const FileOptions(upsert: false),
        );

    try {
      return await supabase
          .from('digital_wallet_items')
          .insert({
            'student_id': _userId,
            'item_name': itemName,
            'file_path': storagePath,
            'file_type': ext,
            'notes': notes,
          })
          .select()
          .single();
    } catch (_) {
      // Do not leave an orphaned object if the database row fails to insert.
      try {
        await supabase.storage.from('student-documents').remove([storagePath]);
      } catch (_) {
        // Best effort cleanup; preserve the original insert failure.
      }
      rethrow;
    }
  }

  Future<Uint8List> downloadDocument(String storagePath) async {
    _requireOwnedStoragePath(storagePath);
    return supabase.storage.from('student-documents').download(storagePath);
  }

  Future<void> renameDocument(int id, String itemName) async {
    final renamed = await supabase
        .from('digital_wallet_items')
        .update({'item_name': itemName})
        .eq('id', id)
        .eq('student_id', _userId)
        .select('id');
    if (renamed.isEmpty) {
      throw Exception('Document not found for the signed-in student');
    }
  }

  Future<void> deleteDocument(int id, String storagePath) async {
    _requireOwnedStoragePath(storagePath);
    final deleted = await supabase
        .from('digital_wallet_items')
        .delete()
        .eq('id', id)
        .eq('student_id', _userId)
        .select('id');
    if (deleted.isEmpty) {
      throw Exception('Document not found for the signed-in student');
    }

    try {
      await supabase.storage.from('student-documents').remove([storagePath]);
    } catch (_) {
      // The row is already gone; a leftover storage object is less harmful
      // than reporting a failed delete for a document the user cannot see.
    }
  }

  void _requireOwnedStoragePath(String storagePath) {
    if (!storagePath.startsWith('$_userId/')) {
      throw Exception('Document is not owned by the signed-in student');
    }
  }
}
