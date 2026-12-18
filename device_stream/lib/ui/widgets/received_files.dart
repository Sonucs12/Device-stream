import 'dart:io';

import 'package:flutter/material.dart';

import 'dialog_details.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../controllers/transfer_controller.dart';
import '../../core/media_types.dart';
import '../../services/image_clipboard.dart';
import '../../services/download_library.dart';
import 'dialogs.dart';
import 'muted_text.dart';
import 'messages.dart';
import 'saved_tile.dart';
import 'section_card.dart';

/// The downloads kept on this device.
class ReceivedFiles extends StatefulWidget {
  const ReceivedFiles({super.key, required this.transfers});

  final TransferController transfers;

  @override
  State<ReceivedFiles> createState() => _ReceivedFilesState();
}

class _ReceivedFilesState extends State<ReceivedFiles> {
  /// A long list is not built until it is asked for.
  static const _preview = 30;

  bool _showAll = false;

  Future<void> _copyImage(SavedFile file) async {
    try {
      await copyImageToWindowsClipboard(file.file);
      if (mounted) showMessage(context, 'Image copied to clipboard.');
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Could not copy image. Try again with the app open.',
            error: true);
      }
    }
  }

  Future<void> _delete(SavedFile file) async {
    final transfers = widget.transfers;
    final yes = await confirmDialog(
      context,
      title: 'Delete file?',
      detail: file.name,
      message: 'This file will be removed from this device.',
      action: 'Delete',
    );
    if (yes) await transfers.delete(file);
  }

  Future<void> _locate(SavedFile file) async {
    final problem = await showDownloadInFolder(file.file.path);
    if (problem == null || !mounted) return;
    // Some Android file managers do not support opening a document folder
    // directly. Give the user the real path instead of guessing a location.
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const DialogHeading(title: 'File location'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(problem),
            SelectableText(file.file.parent.path),
            SelectableText(file.name),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: file.file.path));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Copy path'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.transfers,
        builder: (context, _) {
          final transfers = widget.transfers;
          final saved = transfers.saved;
          return SectionCard(
            icon: LucideIcons.folderOpen,
            title: 'Received files (${saved.length})',
            children: [
              // Keep SectionCard's standard title gap; only file rows are compact.
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  if (saved.isEmpty) const _NoFiles(),
                  for (final file in _showAll ? saved : saved.take(_preview))
                    SavedTile(
                      key: ValueKey(file.file.path),
                      saved: file,
                      onOpen: () => transfers.open(file.file.path),
                      onDelete: () => _delete(file),
                      onShare: Platform.isAndroid
                          ? () => transfers.share(file.file.path)
                          : null,
                      onShowInFolder: () => _locate(file),
                      onCopyImage: Platform.isWindows &&
                              mediaKindFor(file.name) == MediaKind.image
                          ? () => _copyImage(file)
                          : null,
                    ),
                  if (!_showAll && saved.length > _preview)
                    TextButton(
                      onPressed: () => setState(() => _showAll = true),
                      child: Text('Show all ${saved.length} files'),
                    ),
                ],
              ),
            ],
          );
        },
      );
}

class _NoFiles extends StatelessWidget {
  const _NoFiles();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          spacing: 8,
          children: [
            Icon(
              LucideIcons.folderOpen,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 28,
            ),
            const MutedText(
              'No received files yet.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
}
