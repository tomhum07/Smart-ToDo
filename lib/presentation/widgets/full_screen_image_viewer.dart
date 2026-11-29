import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Nguồn ảnh dùng cho trình xem ảnh toàn màn hình (hỗ trợ cả file cục bộ & URL mạng).
class GalleryImageItem {
  final String pathOrUrl;
  final bool isLocal;

  const GalleryImageItem({
    required this.pathOrUrl,
    required this.isLocal,
  });

  factory GalleryImageItem.local(String path) =>
      GalleryImageItem(pathOrUrl: path, isLocal: true);

  factory GalleryImageItem.network(String url) =>
      GalleryImageItem(pathOrUrl: url, isLocal: false);
}

/// Màn hình xem ảnh phóng to toàn màn hình:
/// - Hỗ trợ vuốt ngang chuyển giữa nhiều ảnh (PageView).
/// - Hỗ trợ chụm tay phóng to / thu nhỏ (InteractiveViewer) và nhấn đúp để phóng to.
class FullScreenImageViewer extends StatefulWidget {
  final List<GalleryImageItem> images;
  final int initialIndex;

  const FullScreenImageViewer({
    super.key,
    required this.images,
    this.initialIndex = 0,
  });

  static Future<void> show(
    BuildContext context, {
    required List<GalleryImageItem> images,
    int initialIndex = 0,
  }) {
    if (images.isEmpty) return Future.value();
    final safeIndex = initialIndex.clamp(0, images.length - 1);
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.94),
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (_, _, _) => FullScreenImageViewer(
          images: images,
          initialIndex: safeIndex,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.images.length;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: total,
              onPageChanged: (idx) => setState(() => _currentIndex = idx),
              itemBuilder: (context, index) {
                final item = widget.images[index];
                return _ZoomableImagePage(item: item);
              },
            ),
            // Thanh trên: chỉ số ảnh & nút đóng
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  if (total > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${_currentIndex + 1} / $total',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const Spacer(),
                  Material(
                    color: Colors.black.withValues(alpha: 0.6),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        LucideIcons.x,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomableImagePage extends StatefulWidget {
  final GalleryImageItem item;

  const _ZoomableImagePage({required this.item});

  @override
  State<_ZoomableImagePage> createState() => _ZoomableImagePageState();
}

class _ZoomableImagePageState extends State<_ZoomableImagePage> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    final isZoomed = !_transformController.value.isIdentity();
    setState(() {
      if (isZoomed) {
        _transformController.value = Matrix4.identity();
      } else {
        _transformController.value = Matrix4.diagonal3Values(2.2, 2.2, 1.0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final imageWidget = widget.item.isLocal
        ? Image.file(
            File(widget.item.pathOrUrl),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const _ImageErrorPlaceholder(),
          )
        : CachedNetworkImage(
            imageUrl: widget.item.pathOrUrl,
            fit: BoxFit.contain,
            placeholder: (_, _) => const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
            errorWidget: (_, _, _) => const _ImageErrorPlaceholder(),
          );

    return GestureDetector(
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _transformController,
        minScale: 1.0,
        maxScale: 4.5,
        child: Center(child: imageWidget),
      ),
    );
  }
}

class _ImageErrorPlaceholder extends StatelessWidget {
  const _ImageErrorPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(LucideIcons.imageOff, color: Colors.white54, size: 42),
        SizedBox(height: 8),
        Text(
          'Không thể tải ảnh',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    );
  }
}
