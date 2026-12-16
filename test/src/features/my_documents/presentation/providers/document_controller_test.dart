import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/domain/entities/document_item.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/domain/repositories/document_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/presentation/providers/document_controller.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';

class _FakeDocumentRepository implements DocumentRepository {
  final List<DocumentItem> items = [];
  bool failUploads = false;
  bool failDownloads = false;
  bool failRenames = false;
  bool failDeletes = false;
  String failureMessage = 'new row violates row-level security policy';
  int uploadCalls = 0;
  int loadCalls = 0;
  int downloadCalls = 0;
  int renameCalls = 0;
  int deleteCalls = 0;
  String? lastRenamedTo;

  @override
  Future<Result<List<DocumentItem>>> loadDocuments() async {
    loadCalls++;
    return Right(items);
  }

  @override
  Future<Result<Uint8List>> downloadDocument(String storagePath) async {
    downloadCalls++;
    if (failDownloads) return Left(ServerFailure(failureMessage));
    return Right(Uint8List.fromList([37, 80, 68, 70]));
  }

  @override
  Future<Result<DocumentItem>> uploadDocument({
    required String filePath,
    required String itemName,
    String? notes,
  }) async {
    uploadCalls++;
    if (failUploads) return Left(ServerFailure(failureMessage));
    final item = DocumentItem(
      id: 1,
      itemName: itemName,
      filePath: filePath,
      fileType: 'pdf',
      uploadedAt: DateTime(2026, 10, 27),
    );
    items.add(item);
    return Right(item);
  }

  @override
  Future<Result<void>> renameDocument(int id, String itemName) async {
    renameCalls++;
    if (failRenames) return Left(ServerFailure(failureMessage));
    lastRenamedTo = itemName;
    return const Right(null);
  }

  @override
  Future<Result<void>> deleteDocument(int id, String storagePath) async {
    deleteCalls++;
    if (failDeletes) return const Left(ServerFailure('offline'));
    items.removeWhere((item) => item.id == id);
    return const Right(null);
  }
}

void main() {
  late _FakeDocumentRepository repo;
  late ProviderContainer container;

  setUp(() async {
    repo = _FakeDocumentRepository();
    repo.items.add(
      DocumentItem(
        id: 1,
        itemName: 'Offer Letter',
        filePath: 'student-1/offer.pdf',
        fileType: 'pdf',
        uploadedAt: DateTime(2026, 10, 27),
      ),
    );
    container = ProviderContainer(
      overrides: [
        documentRepositoryProvider.overrideWithValue(repo),
        authUserIdProvider.overrideWithValue('student-1'),
      ],
    );
    addTearDown(container.dispose);
    await container.read(documentControllerProvider.future);
  });

  group('uploadDocument', () {
    test('returns null on success', () async {
      final message = await container
          .read(documentControllerProvider.notifier)
          .uploadDocument(filePath: '/cache/CV.pdf', itemName: 'CV');

      expect(message, isNull);
      expect(repo.uploadCalls, 1);
    });

    test('returns a message and keeps the list when storage rejects', () async {
      repo.failUploads = true;

      final message = await container
          .read(documentControllerProvider.notifier)
          .uploadDocument(filePath: '/cache/CV.pdf', itemName: 'CV');

      expect(message, 'Could not upload. Please try again.');
      expect(container.read(documentControllerProvider).hasError, isFalse);
      expect(container.read(documentControllerProvider).value, isNotNull);
    });

    test('surfaces the size limit as a specific message', () async {
      repo.failUploads = true;
      repo.failureMessage = 'Exception: File exceeds 5 MB limit';

      final message = await container
          .read(documentControllerProvider.notifier)
          .uploadDocument(filePath: '/cache/big.pdf', itemName: 'Big');

      expect(message, 'File exceeds the 5 MB limit.');
    });
  });

  group('downloadDocument', () {
    test('returns the file bytes', () async {
      final bytes = await container
          .read(documentControllerProvider.notifier)
          .downloadDocument('uid/CV.pdf');

      expect(bytes, [37, 80, 68, 70]);
      expect(repo.downloadCalls, 1);
    });

    test('throws a failure the preview screen can show', () async {
      repo.failDownloads = true;

      await expectLater(
        container
            .read(documentControllerProvider.notifier)
            .downloadDocument('uid/CV.pdf'),
        throwsA(isA<Failure>()),
      );
    });
  });

  group('renameDocument', () {
    test('reports success and trims the new name', () async {
      final renamed = await container
          .read(documentControllerProvider.notifier)
          .renameDocument(1, '  Offer Letter  ');

      expect(renamed, isTrue);
      expect(repo.renameCalls, 1);
      expect(repo.lastRenamedTo, 'Offer Letter');
    });

    test('rejects a blank name without touching the repository', () async {
      final renamed = await container
          .read(documentControllerProvider.notifier)
          .renameDocument(1, '   ');

      expect(renamed, isFalse);
      expect(repo.renameCalls, 0);
    });

    test('reports failure and keeps the list', () async {
      repo.failRenames = true;

      final renamed = await container
          .read(documentControllerProvider.notifier)
          .renameDocument(1, 'Offer Letter');

      expect(renamed, isFalse);
      expect(container.read(documentControllerProvider).hasError, isFalse);
      expect(container.read(documentControllerProvider).value, isNotNull);
    });
  });

  group('deleteDocument', () {
    test('reports success and removes the item', () async {
      final deleted = await container
          .read(documentControllerProvider.notifier)
          .deleteDocument(1, 'student-1/offer.pdf');

      expect(deleted, isTrue);
      expect(repo.deleteCalls, 1);
      expect(container.read(documentControllerProvider).value, isEmpty);
    });

    test('keeps the loaded list and reports false on failure', () async {
      repo.failDeletes = true;

      final deleted = await container
          .read(documentControllerProvider.notifier)
          .deleteDocument(1, 'student-1/offer.pdf');

      expect(deleted, isFalse);
      expect(container.read(documentControllerProvider).hasError, isFalse);
      expect(container.read(documentControllerProvider).value, hasLength(1));
    });
  });
}
