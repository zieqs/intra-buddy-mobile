import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/domain/entities/document_item.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/domain/repositories/document_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/presentation/providers/document_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/presentation/screens/my_documents_screen.dart';

class _FakeDocumentRepository implements DocumentRepository {
  _FakeDocumentRepository(this.items);

  List<DocumentItem> items;
  int loadCalls = 0;
  int deleteCalls = 0;
  bool failDeletes = false;

  @override
  Future<Result<List<DocumentItem>>> loadDocuments() async {
    loadCalls++;
    return Right(items);
  }

  @override
  Future<Result<Uint8List>> downloadDocument(String storagePath) async =>
      const Left(ServerFailure('not used'));

  @override
  Future<Result<DocumentItem>> uploadDocument({
    required String filePath,
    required String itemName,
    String? notes,
  }) async => const Left(ServerFailure('not used'));

  @override
  Future<Result<void>> renameDocument(int id, String itemName) async =>
      const Left(ServerFailure('not used'));

  @override
  Future<Result<void>> deleteDocument(int id, String storagePath) async {
    deleteCalls++;
    if (failDeletes) return const Left(ServerFailure('offline'));
    items.removeWhere((item) => item.id == id);
    return const Right(null);
  }
}

DocumentItem _document(int id, String name) => DocumentItem(
  id: id,
  itemName: name,
  filePath: 'student/$name.pdf',
  fileType: 'pdf',
  uploadedAt: DateTime(2026, 11, 20),
);

void main() {
  Future<_FakeDocumentRepository> pumpScreen(
    WidgetTester tester, {
    bool empty = false,
    List<DocumentItem>? items,
  }) async {
    final repo = _FakeDocumentRepository(
      items ?? (empty ? [] : [_document(1, 'Offer Letter')]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          documentRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const MyDocumentsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('shows the upload date in local time', (tester) async {
    final localEarly = DateTime(2026, 11, 20, 0, 30);
    await pumpScreen(
      tester,
      items: [
        DocumentItem(
          id: 1,
          itemName: 'Offer Letter',
          filePath: 'student/offer.pdf',
          fileType: 'pdf',
          uploadedAt: localEarly.toUtc(),
        ),
      ],
    );

    expect(find.textContaining('20 Nov 2026'), findsOneWidget);
  });

  testWidgets('pull-to-refresh reloads the list', (tester) async {
    final repo = await pumpScreen(tester);
    expect(repo.loadCalls, 1);

    await tester.fling(find.byType(ListView), const Offset(0, 320), 1200);
    await tester.pumpAndSettle();

    expect(repo.loadCalls, 2);
    expect(find.text('Offer Letter'), findsOneWidget);
  });

  testWidgets('pull-to-refresh works from the empty state', (tester) async {
    final repo = await pumpScreen(tester, empty: true);
    expect(repo.loadCalls, 1);
    expect(find.text('No documents yet'), findsOneWidget);

    await tester.fling(
      find.byType(SingleChildScrollView),
      const Offset(0, 320),
      1200,
    );
    await tester.pumpAndSettle();

    expect(repo.loadCalls, 2);
  });

  testWidgets('keeps the document and reports a failed delete', (tester) async {
    final repo = await pumpScreen(tester);
    repo.failDeletes = true;

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('Delete Document'), findsOneWidget);

    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(repo.deleteCalls, 1);
    expect(find.text('Offer Letter'), findsOneWidget);
    expect(
      find.text("Couldn't delete the document. Try again."),
      findsOneWidget,
    );
  });
}
