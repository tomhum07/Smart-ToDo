import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Widget quẹt trái để mở nút "Xóa" màu đỏ giống giỏ hàng Shopee,
/// và tùy chọn quẹt phải để mở nút "Sửa" màu xanh (khi truyền [onEdit]).
/// - Chỉ hiển thị nền hành động khi người dùng thực sự kéo (tránh xuyên thấu qua thẻ đã hoàn thành).
/// - Kéo ngược lại hoặc chạm vào nội dung đang mở sẽ đóng lại.
/// - Chạm nút "Xóa" sẽ đóng và gọi [onDelete]; chạm nút "Sửa" sẽ đóng và gọi [onEdit] ngay lập tức.
class SwipeToDeleteTile extends StatefulWidget {
  final Widget child;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;
  final bool allowDelete;
  final double actionWidth;
  final BorderRadius borderRadius;
  final String deleteLabel;
  final String editLabel;
  final Color editColor;
  final bool showIcon;

  const SwipeToDeleteTile({
    super.key,
    required this.child,
    required this.onDelete,
    this.onEdit,
    this.allowDelete = true,
    this.actionWidth = 84,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.deleteLabel = 'Xóa',
    this.editLabel = 'Sửa',
    this.editColor = const Color(0xFF2563EB),
    this.showIcon = true,
  });

  @override
  State<SwipeToDeleteTile> createState() => _SwipeToDeleteTileState();
}

class _SwipeToDeleteTileState extends State<SwipeToDeleteTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    // 0.0 = đóng, 1.0 = mở nút Xóa (quẹt trái), -1.0 = mở nút Sửa (quẹt phải)
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      lowerBound: -1.0,
      upperBound: 1.0,
      value: 0.0,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    final minBound = widget.onEdit != null ? -1.0 : 0.0;
    final maxBound = widget.allowDelete ? 1.0 : 0.0;
    if (minBound == 0.0 && maxBound == 0.0) return;
    final nextValue = (_controller.value - delta / widget.actionWidth)
        .clamp(minBound, maxBound);
    _controller.value = nextValue;
  }

  void _handleDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final v = _controller.value;

    if (widget.allowDelete && (v > 0 || (v == 0 && velocity < -200))) {
      final shouldOpenDelete =
          velocity < -200 || (velocity <= 200 && v >= 0.35);
      if (shouldOpenDelete) {
        if (v < 0.99) {
          HapticFeedback.selectionClick();
        }
        _controller.animateTo(1.0, curve: Curves.easeOutCubic);
      } else {
        _controller.animateTo(0.0, curve: Curves.easeOutCubic);
      }
    } else if (widget.onEdit != null && (v < 0 || (v == 0 && velocity > 200))) {
      final shouldOpenEdit =
          velocity > 200 || (velocity >= -200 && v <= -0.35);
      if (shouldOpenEdit) {
        if (v > -0.99) {
          HapticFeedback.selectionClick();
        }
        _controller.animateTo(-1.0, curve: Curves.easeOutCubic);
      } else {
        _controller.animateTo(0.0, curve: Curves.easeOutCubic);
      }
    } else {
      _controller.animateTo(0.0, curve: Curves.easeOutCubic);
    }
  }

  void _close() {
    if (_controller.value.abs() > 0.001) {
      _controller.animateTo(0.0, curve: Curves.easeOutCubic);
    }
  }

  void _handleDeleteTap() {
    _close();
    widget.onDelete();
  }

  void _handleEditTap() {
    // Đặt lại vị trí ngay lập tức để không xung đột animation với bottom sheet / trang sửa mở lên
    _controller.value = 0.0;
    widget.onEdit?.call();
  }

  @override
  Widget build(BuildContext context) {
    final opaqueBg = Theme.of(context).scaffoldBackgroundColor;

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final value = _controller.value;
            final isRevealingDelete = widget.allowDelete && value > 0.001;
            final isRevealingEdit = widget.onEdit != null && value < -0.001;
            final isRevealing = isRevealingDelete || isRevealingEdit;
            final isOpen = value.abs() > 0.05;
            final dx = -value * widget.actionWidth;

            return Stack(
              children: [
                // Nút xanh "Sửa" bên trái khi người dùng quẹt sang phải
                if (isRevealingEdit)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _handleEditTap,
                        child: Container(
                          width: widget.actionWidth + 12,
                          color: widget.editColor,
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: widget.actionWidth,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (widget.showIcon) ...[
                                  const Icon(
                                    LucideIcons.pencil,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(height: 3),
                                ],
                                Text(
                                  widget.editLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Nút đỏ "Xóa" bên phải khi người dùng quẹt sang trái
                if (isRevealingDelete)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _handleDeleteTap,
                        child: Container(
                          width: widget.actionWidth + 12,
                          color: const Color(0xFFEE4D2D),
                          alignment: Alignment.centerRight,
                          child: SizedBox(
                            width: widget.actionWidth,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (widget.showIcon) ...[
                                  const Icon(
                                    LucideIcons.trash2,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(height: 3),
                                ],
                                Text(
                                  widget.deleteLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Nội dung thẻ phía trước trượt sang trái/phải (có nền đục chống xuyên thấu khi kéo thẻ mờ)
                Transform.translate(
                  offset: Offset(dx, 0),
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragUpdate: _handleDragUpdate,
                    onHorizontalDragEnd: _handleDragEnd,
                    onTap: isOpen ? _close : null,
                    child: AbsorbPointer(
                      absorbing: isOpen,
                      child: ColoredBox(
                        color: isRevealing ? opaqueBg : Colors.transparent,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}
