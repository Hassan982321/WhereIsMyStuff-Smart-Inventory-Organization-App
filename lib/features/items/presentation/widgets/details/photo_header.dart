import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/database/app_database.dart';
import '../../../domain/catalog.dart';
import '../item_widgets.dart';

/// Swipeable photo header with page dots; tap opens the full-screen viewer.
class PhotoHeader extends StatefulWidget {
  const PhotoHeader({super.key, required this.view});
  final ItemView view;

  @override
  State<PhotoHeader> createState() => _PhotoHeaderState();
}

class _PhotoHeaderState extends State<PhotoHeader> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final photos = widget.view.photos;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final width = MediaQuery.sizeOf(context).width;
    if (photos.isEmpty) {
      return CategoryPlaceholder(category: widget.view.category, iconSize: 72);
    }
    return Stack(fit: StackFit.expand, children: [
      PageView.builder(
        itemCount: photos.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (context, i) => GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => PhotoViewer(images: photos, initial: i, title: widget.view.name),
          )),
          child: Hero(
            tag: 'photo-${photos[i].id}',
            child: StoredImage(
              localPath: photos[i].localPath,
              storagePath: photos[i].storagePath,
              cacheWidth: (width * dpr).round(),
              placeholder: CategoryPlaceholder(category: widget.view.category, iconSize: 64),
            ),
          ),
        ),
      ),
      const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.center, colors: [Color(0x66000000), Color(0x00000000)]),
          ),
        ),
      ),
      if (photos.length > 1)
        Positioned(
          bottom: 40,
          left: 0,
          right: 0,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < photos.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: i == _page ? 1 : 0.6),
                  borderRadius: AppRadius.pillAll,
                ),
              ),
          ]),
        ),
    ]);
  }
}

/// Full-screen zoomable photo viewer.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.images, required this.initial, required this.title});
  final List<ItemImage> images;
  final int initial;
  final String title;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late int _i = widget.initial;
  late final _ctrl = PageController(initialPage: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${widget.title}  ·  ${_i + 1}/${widget.images.length}', style: context.text.titleMedium?.copyWith(color: Colors.white)),
      ),
      body: PageView.builder(
        controller: _ctrl,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _i = i),
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Hero(
              tag: 'photo-${widget.images[i].id}',
              child: StoredImage(
                localPath: widget.images[i].localPath,
                storagePath: widget.images[i].storagePath,
                fit: BoxFit.contain,
                placeholder: const Center(child: CircularProgressIndicator()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
