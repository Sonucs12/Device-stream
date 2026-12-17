import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/formatters.dart';
import '../../models/remote_entry.dart';
import 'dialog_details.dart';
import 'edge_scroll_area.dart';
import 'file_icon.dart';
import 'file_name_text.dart';

enum IncomingFilesChoice { download, browse, watch }
typedef IncomingFilesDecision = ({IncomingFilesChoice choice, List<RemoteEntry> files});

class IncomingFilesDialog extends StatefulWidget {
  const IncomingFilesDialog({
    super.key,
    required this.sender,
    required this.files,
    required this.hasFolders,
    required this.downloadsAllowed,
    this.sharing = false,
  });

  final bool sharing;
  final String sender;
  final List<RemoteEntry> files;
  final bool hasFolders;
  final ValueNotifier<bool> downloadsAllowed;

  @override
  State<IncomingFilesDialog> createState() => _IncomingFilesDialogState();
}

class _IncomingFilesDialogState extends State<IncomingFilesDialog> {
  late final _selected = widget.files.map((file) => file.path).toSet();

  void _setSelected(RemoteEntry file, bool checked) => setState(() {
    if (checked) {
      _selected.add(file.path);
    } else {
      _selected.remove(file.path);
    }
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: widget.downloadsAllowed,
    builder: (context, allowDownloads, _) {
      final theme = Theme.of(context);
      final files = widget.files;
      final selectable = allowDownloads && !widget.sharing;
      final selected = files.where((file) => _selected.contains(file.path)).toList();
      final size = (selectable ? selected : files).fold<int>(0, (total, file) => total + file.size);
      return AlertDialog(
        title: const DialogHeading(icon: LucideIcons.download, title: 'Incoming files'),
        contentPadding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        content: SizedBox(
          width: 408,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(
                spacing: 12,
                children: [
                  Icon(LucideIcons.monitor, color: theme.colorScheme.primary, size: 30),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.sender, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(selectable
                            ? '${selected.length} of ${files.length} selected · ${formatBytes(size)}'
                            : '${files.length} ${widget.sharing ? 'items' : 'files'} · ${formatBytes(size)}'),
                      ],
                    ),
                  ),
                ],
              ),
              if (!allowDownloads && widget.sharing)
                const Text('Downloads are disabled by the sharing device. You can still view supported media in Watch.'),
                ]),
              ),
              ConstrainedBox(
                // Keep the dialog compact on phones; the list scrolls inside it.
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
                child: EdgeScrollArea(builder: (context, controller) => ListView(
                  controller: controller,
                  primary: false,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    if (selectable && files.isNotEmpty)
                      CheckboxListTile(
                        hoverColor: Colors.transparent,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        title: const Text('Select all'),
                        value: _selected.length == files.length,
                        onChanged: (all) => setState(() {
                          _selected.clear();
                          if (all == true) _selected.addAll(files.map((file) => file.path));
                        }),
                      ),
                    for (final file in files)
                      ListTile(
                        // The checkbox alone indicates selection; don't add
                        // a second visual highlight when the mouse moves over.
                        hoverColor: Colors.transparent,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        leading: Icon(file.isDirectory ? LucideIcons.folder : fileIcon(file.name), color: theme.colorScheme.primary),
                        title: FileNameText(file.name),
                        subtitle: Text(file.isDirectory ? 'Folder' : formatBytes(file.size)),
                        trailing: selectable ? Checkbox(
                          value: _selected.contains(file.path),
                          onChanged: (checked) => _setSelected(file, checked == true),
                        ) : null,
                        onTap: selectable ? () => _setSelected(file, !_selected.contains(file.path)) : null,
                      ),
                    if (!widget.sharing && widget.hasFolders && allowDownloads)
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Text('Open folders to select files for download.')),
                  ],
                )),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Decline'),
          ),
          if (!widget.sharing && !allowDownloads)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, (choice: IncomingFilesChoice.watch, files: <RemoteEntry>[])),
              child: const Text('Open in Watch'),
            ),
          if (!widget.sharing && widget.hasFolders && allowDownloads)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, (choice: IncomingFilesChoice.browse, files: <RemoteEntry>[])),
              child: const Text('Select from folders'),
            ),
          if (widget.sharing)
            FilledButton(
              onPressed: () => Navigator.pop(context, (choice: IncomingFilesChoice.watch, files: <RemoteEntry>[])),
              child: const Text('Accept'),
            ),
          if (selectable && files.isNotEmpty)
            FilledButton(
              onPressed: selected.isEmpty ? null : () => Navigator.pop(context, (choice: IncomingFilesChoice.download, files: selected)),
              child: Text('Accept (${selected.length})'),
            ),
        ],
      );
    },
  );
}
