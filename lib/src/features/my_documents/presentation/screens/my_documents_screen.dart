import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/ui/saving_overlay.dart';
import '../../../../core/utils/app_logger.dart';
import '../../domain/entities/document_item.dart';
import '../providers/document_controller.dart';
import '../save_document.dart';
import 'document_preview_screen.dart';

class MyDocumentsScreen extends ConsumerWidget {
  const MyDocumentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsState = ref.watch(documentControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Documents')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Upload document',
        onPressed: () => _showUploadOptions(context, ref),
        backgroundColor: AppColors.secondary,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(documentControllerProvider);
          try {
            await ref.read(documentControllerProvider.future);
          } catch (error, stackTrace) {
            AppLogger.warning(
              'Documents refresh failed',
              error: error,
              stackTrace: stackTrace,
            );
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  "Couldn't refresh documents. Check your connection.",
                ),
              ),
            );
          }
        },
        child: docsState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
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
                  'Failed to load documents',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => ref.invalidate(documentControllerProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (items) {
            if (items.isEmpty) return _emptyDocuments(context);

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, index) =>
                  _DocumentCard(item: items[index]),
            );
          },
        ),
      ),
    );
  }

  Widget _emptyDocuments(BuildContext context) {
    // Scrollable so pull-to-refresh works when there is nothing to show yet.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.folder_outlined, size: 64, color: context.muted),
                const SizedBox(height: 16),
                Text(
                  'No documents yet',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap + to upload your first document',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: context.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showUploadOptions(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: context.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ref);
                },
              ),
              ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: const Text('Choose File'),
                onTap: () {
                  Navigator.pop(context);
                  _pickFile(ref);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickImage(WidgetRef ref) async {
    final picker = ImagePicker();
    // Resize and re-encode before upload: keeps photos well under the 5 MB
    // limit, avoids full-resolution decodes, and turns iOS HEIC into JPEG.
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 2000,
      maxHeight: 2000,
    );
    if (image != null) {
      final name = image.path.split('/').last;
      _showNameDialog(ref, image.path, name);
    }
  }

  void _pickFile(WidgetRef ref) async {
    final result = await FilePicker.pickFiles();
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      final name = result.files.single.name;
      _showNameDialog(ref, path, name);
    }
  }

  void _showNameDialog(WidgetRef ref, String filePath, String defaultName) {
    final nameCtrl = TextEditingController(text: defaultName);

    showDialog(
      context: (ref.context),
      builder: (context) => AlertDialog(
        title: const Text('Document Name'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Name',
            hintText: 'e.g. Offer Letter',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final itemName = nameCtrl.text.trim();
              if (itemName.isEmpty) return;

              final messenger = ScaffoldMessenger.of(ref.context);
              Navigator.pop(context);

              ref
                  .read(documentControllerProvider.notifier)
                  .uploadDocument(filePath: filePath, itemName: itemName)
                  .then((error) {
                    messenger.showSnackBar(
                      SnackBar(content: Text(error ?? 'Document uploaded')),
                    );
                  });
            },
            child: const Text('Upload'),
          ),
        ],
      ),
    );
  }
}

class _DocumentCard extends ConsumerWidget {
  final DocumentItem item;

  const _DocumentCard({required this.item});

  IconData _fileIcon(String? fileType) {
    switch (fileType?.toLowerCase()) {
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'doc':
      case 'docx':
        return Icons.description;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
        return Icons.image;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart;
      default:
        return Icons.insert_drive_file;
    }
  }

  Color _fileColor(String? fileType) {
    switch (fileType?.toLowerCase()) {
      case 'pdf':
        return Colors.red;
      case 'doc':
      case 'docx':
        return Colors.blue;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
        return Colors.green;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          _fileIcon(item.fileType),
          color: _fileColor(item.fileType),
          size: 32,
        ),
        title: Text(
          item.itemName,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Text(
          '${item.fileType?.toUpperCase() ?? 'FILE'}  •  ${_formatDate(item.uploadedAt)}',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.muted),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) async {
            if (value == 'preview') {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DocumentPreviewScreen(document: item),
                ),
              );
            } else if (value == 'rename') {
              final newName = await showDialog<String>(
                context: context,
                builder: (_) => _RenameDialog(initialName: item.itemName),
              );
              if (newName == null || !context.mounted) return;

              final messenger = ScaffoldMessenger.of(context);
              final renamed = await ref
                  .read(documentControllerProvider.notifier)
                  .renameDocument(item.id, newName);
              if (!context.mounted) return;
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    renamed
                        ? 'Document renamed'
                        : 'Could not rename the document.',
                  ),
                ),
              );
            } else if (value == 'download') {
              final messenger = ScaffoldMessenger.of(context);
              try {
                final bytes = await ref
                    .read(documentControllerProvider.notifier)
                    .downloadDocument(item.filePath);
                final outcome = await saveDocumentToDevice(
                  fileName: downloadFileName(item.itemName, item.fileType),
                  bytes: bytes,
                );
                if (!context.mounted) return;
                messenger.showSnackBar(
                  SnackBar(content: Text(saveOutcomeMessage(outcome))),
                );
              } catch (error, stackTrace) {
                AppLogger.warning(
                  'Document download failed',
                  error: error,
                  stackTrace: stackTrace,
                );
                if (!context.mounted) return;
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Could not download the document'),
                  ),
                );
              }
            } else if (value == 'delete') {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Delete Document'),
                  content: Text('Remove ${item.itemName}?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text(
                        'Delete',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                if (!context.mounted) return;
                final messenger = ScaffoldMessenger.of(context);
                final saving = showSavingOverlay(context, label: 'Deleting…');
                final deleted = await ref
                    .read(documentControllerProvider.notifier)
                    .deleteDocument(item.id, item.filePath);
                saving.remove();
                if (!context.mounted) return;
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      deleted
                          ? 'Document deleted'
                          : "Couldn't delete the document. Try again.",
                    ),
                  ),
                );
              }
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'preview',
              child: ListTile(
                leading: Icon(Icons.visibility),
                title: Text('Preview'),
                dense: true,
              ),
            ),
            const PopupMenuItem(
              value: 'rename',
              child: ListTile(
                leading: Icon(Icons.edit_outlined),
                title: Text('Rename'),
                dense: true,
              ),
            ),
            const PopupMenuItem(
              value: 'download',
              child: ListTile(
                leading: Icon(Icons.download_outlined),
                title: Text('Download'),
                dense: true,
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: ListTile(
                leading: Icon(Icons.delete, color: AppColors.error),
                title: Text('Delete'),
                dense: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = date.toLocal();
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }
}

class _RenameDialog extends StatefulWidget {
  final String initialName;

  const _RenameDialog({required this.initialName});

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Name cannot be empty');
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename Document'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: 'Name', errorText: _error),
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: const Text('Rename')),
      ],
    );
  }
}
