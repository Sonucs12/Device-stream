import 'package:flutter/material.dart';

import '../../client/remote_client.dart';
import '../../controllers/transfer_controller.dart';
import '../../models/remote_entry.dart';
import '../remote_image.dart';
import '../widgets/download_button.dart';

/// Shows the images of one folder. Swipe or use the arrows to move between them.
class ImageScreen extends StatefulWidget {
  const ImageScreen({
    super.key,
    required this.client,
    required this.images,
    required this.initialIndex,
    required this.transfers,
    this.onViewing,
  });

  final RemoteClient client;
  final List<RemoteEntry> images;
  final int initialIndex;
  final TransferController transfers;
  final ValueChanged<String?>? onViewing;

  @override
  State<ImageScreen> createState() => _ImageScreenState();
}

class _ImageScreenState extends State<ImageScreen> {
  late final _pages = PageController(initialPage: widget.initialIndex);
  // Only the title and arrows listen to this, so images are not rebuilt.
  late final _index = ValueNotifier(widget.initialIndex);

  @override
  void initState() {
    super.initState();
    widget.onViewing?.call(widget.images[widget.initialIndex].name);
  }

  @override
  void dispose() {
    widget.onViewing?.call(null);
    _pages.dispose();
    _index.dispose();
    super.dispose();
  }

  void _go(int index) => _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: ValueListenableBuilder(
          valueListenable: _index,
          builder: (_, i, _) => Text(widget.images[i].name),
        ),
        actions: [
          ValueListenableBuilder(
            valueListenable: _index,
            builder: (_, i, _) => DownloadButton(
              key: ValueKey(widget.images[i].path),
              transfers: widget.transfers,
              client: widget.client,
              entry: widget.images[i],
            ),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: widget.images.length,
        onPageChanged: (i) {
          _index.value = i;
          widget.onViewing?.call(widget.images[i].name);
        },
        itemBuilder: (_, i) => InteractiveViewer(
          child: Center(
            child: Image(
              image: remoteImage(widget.client, widget.images[i]),
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : const CircularProgressIndicator(),
              errorBuilder: (_, _, _) =>
                  const Text('Could not load this image.'),
            ),
          ),
        ),
      ),
      bottomNavigationBar: ValueListenableBuilder(
        valueListenable: _index,
        builder: (_, i, _) => SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 24,
            children: [
              IconButton(
                onPressed: i > 0 ? () => _go(i - 1) : null,
                icon: const Icon(Icons.chevron_left),
                tooltip: 'Previous',
              ),
              Text('${i + 1} of ${widget.images.length}'),
              IconButton(
                onPressed:
                    i < widget.images.length - 1 ? () => _go(i + 1) : null,
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Next',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
