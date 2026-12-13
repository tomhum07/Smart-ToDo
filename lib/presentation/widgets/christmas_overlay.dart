import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/theme_provider.dart';

/// Bảng màu tuyết đồng bộ 100% với App Icon Giáng sinh:
/// trắng tuyết tinh khiết (#FFFFFF) chuyển nhẹ sang ánh xanh băng dịu (#F2F8FF -> #D2E7FA).
class ChristmasSnowColors {
  ChristmasSnowColors._();

  static const Color snowPure = Color(0xFFFFFFFF);
  static const Color snowMid = Color(0xFFF2F8FF);
  static const Color snowShade = Color(0xFFD2E7FA);
  static const Color snowEdge = Color(0xFFB3D4F4);
  static const Color snowEdgeLightMode = Color(0xFF9BC4EC);
  static const Color iconAccentDark = Color(0xFFE6F3FF);
  static const Color iconAccentLight = Color(0xFF4B9CE2);
}

/// Lớp phủ hiệu ứng tuyết rơi toàn ứng dụng đã tối ưu hiệu năng:
/// - Truyền trực tiếp `repaint: _controller` vào [CustomPainter] (không rebuild widget tree mỗi khung hình).
/// - Cách ly trong [RepaintBoundary] và tái sử dụng sẵn [Paint] (0 cấp phát màu/paint mỗi frame).
/// - Số lượng bông tuyết tinh gọn (30 bông) tạo cảm giác mượt mà và thoáng mắt.
class ChristmasOverlay extends StatefulWidget {
  final bool enabled;
  final Widget child;

  const ChristmasOverlay({
    super.key,
    required this.enabled,
    required this.child,
  });

  @override
  State<ChristmasOverlay> createState() => _ChristmasOverlayState();
}

class _ChristmasOverlayState extends State<ChristmasOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Snowflake> _flakes;

  @override
  void initState() {
    super.initState();
    _flakes = _generateFlakes(30);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 22),
    );
    if (widget.enabled) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ChristmasOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.enabled && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_Snowflake> _generateFlakes(int count) {
    final rng = math.Random(20261225);
    return List.generate(count, (i) {
      final isCrystal = i % 5 == 0;
      return _Snowflake(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: isCrystal
            ? 3.4 + rng.nextDouble() * 2.0
            : 1.5 + rng.nextDouble() * 2.2,
        speed: 0.40 + rng.nextDouble() * 0.75,
        swayAmplitude: 0.010 + rng.nextDouble() * 0.022,
        swayFrequency: 1.0 + rng.nextDouble() * 1.8,
        phase: rng.nextDouble() * math.pi * 2,
        // Chỉ dùng 3 mức độ sáng cao để tuyết luôn trắng sáng giống App Icon, không bị xám xịt
        tier: i % 3,
        isCrystal: isCrystal,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                willChange: true,
                painter: _SnowfallPainter(
                  flakes: _flakes,
                  repaintListenable: _controller,
                  isDark: isDark,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dải tuyết phủ kèm nhũ băng rủ xuống (dùng cho cạnh dưới AppBar)
/// hoặc dải tuyết đọng mềm (khi [inverted] = true, dùng phía trên NavigationBar).
/// Bọc trong [RepaintBoundary] để GPU cache 1 lần duy nhất, không vẽ lại khi cuộn.
class ChristmasSnowDriftBar extends StatelessWidget {
  final double height;
  final bool inverted;

  const ChristmasSnowDriftBar({
    super.key,
    this.height = 24,
    this.inverted = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            isComplex: true,
            willChange: false,
            painter: inverted
                ? _BottomSnowDriftPainter(isDark: isDark)
                : _IcicleSnowBarPainter(isDark: isDark),
          ),
        ),
      ),
    );
  }
}

/// Bọc nút [FloatingActionButton] để phủ lớp tuyết trắng bồng bềnh giống App Icon
/// lên mép trên nút khi bật Theme Noel. Bọc [RepaintBoundary] & không dùng blur nặng GPU.
class ChristmasSnowCapFab extends StatelessWidget {
  final Widget child;

  const ChristmasSnowCapFab({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isChristmas = context.select<ThemeProvider, bool>(
      (p) => p.christmasThemeEnabled,
    );
    if (!isChristmas) return child;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        const Positioned(
          top: -4,
          left: -2,
          right: -2,
          height: 26,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                willChange: false,
                painter: _FabSnowCapPainter(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Snowflake {
  final double x;
  final double y;
  final double radius;
  final double speed;
  final double swayAmplitude;
  final double swayFrequency;
  final double phase;
  final int tier;
  final bool isCrystal;

  const _Snowflake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.swayAmplitude,
    required this.swayFrequency,
    required this.phase,
    required this.tier,
    required this.isCrystal,
  });
}

class _SnowfallPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  final Animation<double> repaintListenable;
  final bool isDark;

  late final List<Paint> _dotPaints;
  late final List<Paint> _crystalPaints;
  late final Paint _lightHaloPaint;

  _SnowfallPainter({
    required this.flakes,
    required this.repaintListenable,
    required this.isDark,
  }) : super(repaint: repaintListenable) {
    if (isDark) {
      // Trắng tuyết sáng & trong giống bông tuyết trên App Icon (không bị xám)
      _dotPaints = [
        Paint()..color = const Color(0xF5FFFFFF),
        Paint()..color = const Color(0xE0F2F8FF),
        Paint()..color = const Color(0xC8D2E7FA),
      ];
      _crystalPaints = [
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.05
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xF0FFFFFF),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xDCF2F8FF),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.95
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xC8D2E7FA),
      ];
      _lightHaloPaint = Paint();
    } else {
      _dotPaints = [
        Paint()..color = ChristmasSnowColors.snowPure,
        Paint()..color = ChristmasSnowColors.snowMid,
        Paint()..color = ChristmasSnowColors.snowShade,
      ];
      _crystalPaints = [
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.05
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xCC6BA8E5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xB882B7EC),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.95
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xA89BC4EC),
      ];
      _lightHaloPaint = Paint()..color = const Color(0x3D6BA8E5);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final progress = repaintListenable.value;
    final twoPi = math.pi * 2;
    final w = size.width;
    final hSpan = size.height + 24.0;

    for (int i = 0; i < flakes.length; i++) {
      final flake = flakes[i];
      final fallCycle = (flake.y + progress * flake.speed * 3.0) % 1.0;
      final sway = math.sin(progress * twoPi * flake.swayFrequency + flake.phase) *
          flake.swayAmplitude;

      final dx = ((flake.x + sway) % 1.0) * w;
      final dy = fallCycle * hSpan - 12.0;
      final center = Offset(dx, dy);

      if (flake.isCrystal) {
        final paint = _crystalPaints[flake.tier];
        final baseAngle = progress * twoPi + flake.phase;
        final r = flake.radius;
        for (int arm = 0; arm < 3; arm++) {
          final a = baseAngle + arm * (math.pi / 3);
          final ox = math.cos(a) * r;
          final oy = math.sin(a) * r;
          canvas.drawLine(
            Offset(dx - ox, dy - oy),
            Offset(dx + ox, dy + oy),
            paint,
          );
        }
      } else {
        if (!isDark) {
          canvas.drawCircle(
            Offset(dx, dy + 0.6),
            flake.radius + 0.6,
            _lightHaloPaint,
          );
        }
        canvas.drawCircle(center, flake.radius, _dotPaints[flake.tier]);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowfallPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.repaintListenable != repaintListenable;
  }
}

/// Thanh ngang phủ tuyết tự nhiên (đỉnh gợn không đều, chỗ dày chỗ mỏng)
/// kèm các cụm nhũ băng (icicles) đồng bộ màu tuyết sáng giống App Icon.
/// Tối ưu GPU: dùng chung 1 shader gradient cho toàn bộ nhũ băng thay vì tạo hàng chục shader.
class _IcicleSnowBarPainter extends CustomPainter {
  final bool isDark;

  const _IcicleSnowBarPainter({required this.isDark});

  double _snowTopY(double x, double w) {
    final t = x / math.max(w, 1.0);
    final wave = 0.45 * math.sin(t * 11.3 + 0.4) +
        0.32 * math.sin(t * 23.7 + 1.9) +
        0.23 * math.cos(t * 41.1 + 0.8);
    return (3.2 + wave * 2.0).clamp(1.0, 5.6);
  }

  double _snowBottomY(double x, double w, double snowMaxH) {
    final t = x / math.max(w, 1.0);
    final wave = 0.48 * math.sin(t * 9.7 + 2.1) +
        0.30 * math.cos(t * 19.3 + 0.5) +
        0.22 * math.sin(t * 37.9 + 3.0);
    return (snowMaxH + wave * 2.2).clamp(6.4, snowMaxH + 2.6);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final w = size.width;
    final h = size.height;
    final snowBaseBottom = (h * 0.36).clamp(7.0, 9.8);
    final rng = math.Random(12252026);

    // 1 shader duy nhất cho toàn bộ nhũ băng -> rất nhẹ GPU và đồng bộ màu với App Icon
    final icicleFillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          ChristmasSnowColors.snowPure,
          ChristmasSnowColors.snowMid,
          ChristmasSnowColors.snowShade,
        ],
        stops: [0.0, 0.42, 1.0],
      ).createShader(Rect.fromLTWH(0, snowBaseBottom - 2, w, h - snowBaseBottom + 2));

    final icicleEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = isDark
          ? ChristmasSnowColors.snowEdge.withValues(alpha: 0.72)
          : ChristmasSnowColors.snowEdgeLightMode.withValues(alpha: 0.85);

    final highlightPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..strokeCap = StrokeCap.round
      ..color = ChristmasSnowColors.snowPure;

    // Gom tất cả nhũ băng vào 1 Path duy nhất để chỉ gọi drawPath đúng 1 lần!
    final combinedIcicles = Path();
    final highlights = <Offset>[];

    double x = 5.0 + rng.nextDouble() * 10.0;
    while (x < w - 6.0) {
      if (rng.nextDouble() < 0.26) {
        x += 14.0 + rng.nextDouble() * 24.0;
        continue;
      }

      final clusterCount = 1 + rng.nextInt(4);
      for (int c = 0; c < clusterCount && x < w - 6.0; c++) {
        final roll = rng.nextDouble();
        final double lenRatio;
        final double icicleW;
        if (roll > 0.80) {
          lenRatio = 0.76 + rng.nextDouble() * 0.22;
          icicleW = 3.8 + rng.nextDouble() * 2.1;
        } else if (roll > 0.38) {
          lenRatio = 0.38 + rng.nextDouble() * 0.34;
          icicleW = 2.6 + rng.nextDouble() * 1.5;
        } else {
          lenRatio = 0.16 + rng.nextDouble() * 0.20;
          icicleW = 1.9 + rng.nextDouble() * 1.2;
        }

        final rootY = _snowBottomY(x + icicleW * 0.5, w, snowBaseBottom) - 1.8;
        final availH = math.max(h - rootY - 0.8, 3.0);
        final length = (availH * lenRatio).clamp(2.8, availH);
        final tipY = rootY + length;

        final tipSkew = (rng.nextDouble() - 0.5) * 1.4;
        final tipX = x + icicleW * 0.5 + tipSkew;
        final leftPinch = 0.14 + rng.nextDouble() * 0.18;
        final rightPinch = 0.68 + rng.nextDouble() * 0.18;
        final midFactor = 0.42 + rng.nextDouble() * 0.22;

        combinedIcicles
          ..moveTo(x, rootY)
          ..quadraticBezierTo(
            x + icicleW * leftPinch,
            rootY + length * midFactor,
            tipX,
            tipY,
          )
          ..quadraticBezierTo(
            x + icicleW * rightPinch,
            rootY + length * (midFactor + 0.08),
            x + icicleW,
            rootY,
          )
          ..close();

        if (length >= 7.0) {
          highlights.add(Offset(x + icicleW * 0.34, rootY + 1.4));
          highlights.add(Offset(tipX - 0.3, rootY + length * 0.66));
        }

        x += icicleW + 1.2 + rng.nextDouble() * 4.2;
      }

      x += 5.0 + rng.nextDouble() * 14.0;
    }

    canvas.drawPath(combinedIcicles, icicleFillPaint);
    canvas.drawPath(combinedIcicles, icicleEdgePaint);
    for (int i = 0; i < highlights.length; i += 2) {
      canvas.drawLine(highlights[i], highlights[i + 1], highlightPaint);
    }

    // 2. Dải tuyết phủ tự nhiên phía trên (màu trắng đục đồng bộ hoàn toàn với App Icon)
    final snowPath = Path();
    const step = 6.0;
    final topPoints = <Offset>[];
    final bottomPoints = <Offset>[];

    for (double px = 0; px <= w; px += step) {
      topPoints.add(Offset(px, _snowTopY(px, w)));
      bottomPoints.add(Offset(px, _snowBottomY(px, w, snowBaseBottom)));
    }
    if (topPoints.last.dx < w) {
      topPoints.add(Offset(w, _snowTopY(w, w)));
      bottomPoints.add(Offset(w, _snowBottomY(w, w, snowBaseBottom)));
    }

    snowPath.moveTo(topPoints.first.dx, topPoints.first.dy);
    for (int i = 1; i < topPoints.length; i++) {
      final prev = topPoints[i - 1];
      final curr = topPoints[i];
      final mid = Offset((prev.dx + curr.dx) * 0.5, (prev.dy + curr.dy) * 0.5);
      snowPath.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    snowPath.lineTo(topPoints.last.dx, topPoints.last.dy);
    snowPath.lineTo(bottomPoints.last.dx, bottomPoints.last.dy);

    for (int i = bottomPoints.length - 2; i >= 0; i--) {
      final prev = bottomPoints[i + 1];
      final curr = bottomPoints[i];
      final mid = Offset((prev.dx + curr.dx) * 0.5, (prev.dy + curr.dy) * 0.5);
      snowPath.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    snowPath.lineTo(bottomPoints.first.dx, bottomPoints.first.dy);
    snowPath.close();

    final snowFill = Paint()
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          ChristmasSnowColors.snowPure,
          ChristmasSnowColors.snowMid,
          ChristmasSnowColors.snowShade,
        ],
        stops: [0.0, 0.58, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, snowBaseBottom + 3));

    canvas.drawPath(snowPath, snowFill);
    canvas.drawPath(snowPath, icicleEdgePaint);
  }

  @override
  bool shouldRepaint(covariant _IcicleSnowBarPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}

/// Dải tuyết đọng mềm mại phía trên thanh điều hướng dưới cùng — đồng bộ màu trắng tuyết App Icon.
class _BottomSnowDriftPainter extends CustomPainter {
  final bool isDark;

  const _BottomSnowDriftPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final w = size.width;
    final h = size.height;
    final path = Path()..moveTo(0, h);
    const step = 12.0;

    for (double px = 0; px <= w; px += step) {
      final t = px / math.max(w, 1.0);
      final wave = 0.50 * math.sin(t * 10.7 + 0.8) +
          0.32 * math.cos(t * 21.3 + 1.4) +
          0.18 * math.sin(t * 35.1 + 2.5);
      final py = (h * 0.36 + wave * (h * 0.24)).clamp(1.0, h * 0.68);
      if (px == 0) {
        path.lineTo(0, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path
      ..lineTo(w, h)
      ..close();

    // Màu tuyết trắng đục đồng bộ với App Icon & FAB (không bị xám khi đè lên nền AMOLED đen)
    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          ChristmasSnowColors.snowPure,
          ChristmasSnowColors.snowMid,
          ChristmasSnowColors.snowShade,
        ],
        stops: [0.0, 0.55, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = isDark
          ? ChristmasSnowColors.snowEdge.withValues(alpha: 0.78)
          : ChristmasSnowColors.snowEdgeLightMode;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _BottomSnowDriftPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}

/// Lớp tuyết trắng bồng bềnh phủ lên cạnh trên của nút FAB (không dùng blur nặng GPU).
class _FabSnowCapPainter extends CustomPainter {
  const _FabSnowCapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final w = size.width;
    final h = size.height;

    final snowPath = Path()
      ..moveTo(w * 0.03, h * 0.68)
      ..cubicTo(
        w * 0.02,
        h * 0.24,
        w * 0.16,
        h * 0.05,
        w * 0.34,
        h * 0.06,
      )
      ..cubicTo(
        w * 0.46,
        h * 0.01,
        w * 0.58,
        h * 0.09,
        w * 0.70,
        h * 0.05,
      )
      ..cubicTo(
        w * 0.86,
        h * 0.04,
        w * 0.98,
        h * 0.22,
        w * 0.97,
        h * 0.58,
      )
      ..cubicTo(
        w * 0.96,
        h * 0.78,
        w * 0.87,
        h * 0.76,
        w * 0.83,
        h * 0.56,
      )
      ..cubicTo(
        w * 0.77,
        h * 0.36,
        w * 0.69,
        h * 0.48,
        w * 0.61,
        h * 0.56,
      )
      ..cubicTo(
        w * 0.51,
        h * 0.66,
        w * 0.42,
        h * 0.40,
        w * 0.32,
        h * 0.50,
      )
      ..cubicTo(
        w * 0.22,
        h * 0.60,
        w * 0.17,
        h * 0.88,
        w * 0.09,
        h * 0.86,
      )
      ..cubicTo(
        w * 0.04,
        h * 0.84,
        w * 0.03,
        h * 0.76,
        w * 0.03,
        h * 0.68,
      )
      ..close();

    // Bóng đổ nhẹ không dùng MaskFilter.blur để đảm bảo 60-120fps trên mọi điện thoại
    canvas.save();
    canvas.translate(0, 1.5);
    canvas.drawPath(
      snowPath,
      Paint()..color = const Color(0x2E0F172A),
    );
    canvas.restore();

    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          ChristmasSnowColors.snowPure,
          ChristmasSnowColors.snowMid,
          ChristmasSnowColors.snowShade,
        ],
        stops: [0.0, 0.58, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(snowPath, fillPaint);

    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = ChristmasSnowColors.snowEdge;
    canvas.drawPath(snowPath, edgePaint);

    final glintPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = ChristmasSnowColors.snowPure;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.36, h * 0.20),
        width: w * 0.22,
        height: h * 0.13,
      ),
      glintPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FabSnowCapPainter oldDelegate) => false;
}

/// Nút cuộn lên đầu trang có Easter Egg mùa Giáng sinh:
/// - Khi bật Theme Noel + chọn bảng màu Xanh lá -> biến thành cây thông Noel
///   có dãy đèn LED lấp lánh quấn xoắn ốc quanh thân và dấu `^` trắng ở giữa.
/// - Các trường hợp khác giữ nguyên [FloatingActionButton.small] mặc định.
class ChristmasScrollToTopButton extends StatelessWidget {
  final Object heroTag;
  final VoidCallback onPressed;

  const ChristmasScrollToTopButton({
    super.key,
    required this.heroTag,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isTreeEasterEgg = context.select<ThemeProvider, bool>(
      (p) => p.christmasThemeEnabled && p.palette == AppColorPalette.green,
    );

    if (!isTreeEasterEgg) {
      return FloatingActionButton.small(
        heroTag: heroTag,
        tooltip: 'Lên đầu trang',
        onPressed: onPressed,
        child: const Icon(LucideIcons.arrowUp, size: 18),
      );
    }

    return _ChristmasTreeScrollButton(onPressed: onPressed);
  }
}

class _ChristmasTreeScrollButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _ChristmasTreeScrollButton({required this.onPressed});

  @override
  State<_ChristmasTreeScrollButton> createState() =>
      _ChristmasTreeScrollButtonState();
}

class _ChristmasTreeScrollButtonState extends State<_ChristmasTreeScrollButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Lên đầu trang',
      child: Material(
        color: Colors.transparent,
        child: InkResponse(
          onTap: widget.onPressed,
          radius: 30,
          splashColor: const Color(0x40FDE047),
          highlightColor: const Color(0x20FDE047),
          child: SizedBox(
            width: 52,
            height: 58,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Lớp tĩnh: thân cây, 3 tầng lá thông, dây đèn, quả châu, ngôi sao & mũi tên ^
                const RepaintBoundary(
                  child: CustomPaint(
                    isComplex: true,
                    willChange: false,
                    painter: _ChristmasTreeBasePainter(),
                  ),
                ),
                // Lớp động siêu nhẹ: chỉ vẽ các bóng đèn lấp lánh (không blur, không rebuild)
                RepaintBoundary(
                  child: CustomPaint(
                    willChange: true,
                    painter: _ChristmasTreeLightsPainter(
                      repaintListenable: _controller,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChristmasTreeBasePainter extends CustomPainter {
  const _ChristmasTreeBasePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    // 1. Thân gỗ nhỏ ở chân cây
    final trunkRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.89),
        width: w * 0.17,
        height: h * 0.14,
      ),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(
      trunkRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF6B3E20), Color(0xFF8B532C), Color(0xFF5A3117)],
        ).createShader(trunkRect.outerRect),
    );

    // 2. Ba tầng tán lá thông xếp lớp từ dưới lên trên (tạo chiều sâu 3D)
    void drawTier({
      required double topY,
      required double bottomY,
      required double halfWidth,
      required List<Color> colors,
    }) {
      final path = Path()
        ..moveTo(cx, topY)
        ..quadraticBezierTo(
          cx + halfWidth * 0.58,
          topY + (bottomY - topY) * 0.55,
          cx + halfWidth,
          bottomY - 2.0,
        )
        ..quadraticBezierTo(
          cx + halfWidth * 0.50,
          bottomY + 2.8,
          cx,
          bottomY + 1.0,
        )
        ..quadraticBezierTo(
          cx - halfWidth * 0.50,
          bottomY + 2.8,
          cx - halfWidth,
          bottomY - 2.0,
        )
        ..quadraticBezierTo(
          cx - halfWidth * 0.58,
          topY + (bottomY - topY) * 0.55,
          cx,
          topY,
        )
        ..close();

      // Bóng đổ nhẹ giữa các tầng tán
      canvas.save();
      canvas.translate(0, 1.4);
      canvas.drawPath(path, Paint()..color = const Color(0x45052E16));
      canvas.restore();

      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ).createShader(
            Rect.fromLTRB(cx - halfWidth, topY, cx + halfWidth, bottomY + 3),
          ),
      );
    }

    // Tầng dưới cùng
    drawTier(
      topY: h * 0.48,
      bottomY: h * 0.84,
      halfWidth: w * 0.45,
      colors: const [Color(0xFF16A34A), Color(0xFF15803D), Color(0xFF14532D)],
    );
    // Tầng giữa
    drawTier(
      topY: h * 0.31,
      bottomY: h * 0.64,
      halfWidth: w * 0.37,
      colors: const [Color(0xFF22C55E), Color(0xFF16A34A), Color(0xFF15803D)],
    );
    // Tầng đỉnh
    drawTier(
      topY: h * 0.16,
      bottomY: h * 0.44,
      halfWidth: w * 0.27,
      colors: const [Color(0xFF4ADE80), Color(0xFF22C55E), Color(0xFF16A34A)],
    );

    // 3. Dây đèn vàng mảnh quấn xoắn ốc 3 vòng quanh thân cây
    final wirePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xB8FDE68A);

    final garland1 = Path()
      ..moveTo(cx - w * 0.17, h * 0.34)
      ..quadraticBezierTo(cx, h * 0.41, cx + w * 0.20, h * 0.36);
    final garland2 = Path()
      ..moveTo(cx - w * 0.28, h * 0.53)
      ..quadraticBezierTo(cx, h * 0.62, cx + w * 0.30, h * 0.55);
    final garland3 = Path()
      ..moveTo(cx - w * 0.38, h * 0.72)
      ..quadraticBezierTo(cx, h * 0.83, cx + w * 0.38, h * 0.74);

    canvas.drawPath(garland1, wirePaint);
    canvas.drawPath(garland2, wirePaint);
    canvas.drawPath(garland3, wirePaint);

    // 4. Vài quả châu nhỏ (đỏ & vàng) có chấm bóng sáng
    void drawBauble(double x, double y, Color color) {
      canvas.drawCircle(Offset(x, y), 2.3, Paint()..color = color);
      canvas.drawCircle(
        Offset(x - 0.7, y - 0.7),
        0.75,
        Paint()..color = const Color(0xDDFFFFFF),
      );
    }

    drawBauble(cx + w * 0.14, h * 0.38, const Color(0xFFEF4444));
    drawBauble(cx - w * 0.21, h * 0.59, const Color(0xFFFACC15));
    drawBauble(cx + w * 0.23, h * 0.67, const Color(0xFFEF4444));
    drawBauble(cx - w * 0.24, h * 0.77, const Color(0xFFEF4444));
    drawBauble(cx + w * 0.26, h * 0.79, const Color(0xFFFACC15));

    // 5. Ngôi sao vàng 5 cánh trên đỉnh cây thông
    _drawStar(
      canvas,
      Offset(cx, h * 0.13),
      outerR: 6.0,
      innerR: 2.7,
      paint: Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFEF08A), Color(0xFFFACC15), Color(0xFFD97706)],
        ).createShader(Rect.fromCircle(center: Offset(cx, h * 0.13), radius: 6)),
    );

    // 6. Dấu mũi tên `^` trắng gọn nét ở giữa thân cây (nhận diện cuộn lên đầu trang)
    final chevronPath = Path()
      ..moveTo(cx - 5.5, h * 0.56)
      ..lineTo(cx, h * 0.48)
      ..lineTo(cx + 5.5, h * 0.56);

    // Bóng mảnh dưới mũi tên để luôn sắc nét
    canvas.save();
    canvas.translate(0, 1.0);
    canvas.drawPath(
      chevronPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0x55052E16),
    );
    canvas.restore();

    canvas.drawPath(
      chevronPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFF8FAFC),
    );
  }

  void _drawStar(
    Canvas canvas,
    Offset center, {
    required double outerR,
    required double innerR,
    required Paint paint,
  }) {
    final path = Path();
    for (int i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * (math.pi / 5);
      final r = i.isEven ? outerR : innerR;
      final px = center.dx + math.cos(angle) * r;
      final py = center.dy + math.sin(angle) * r;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ChristmasTreeBasePainter oldDelegate) => false;
}

/// Lớp đèn LED lấp lánh chạy dọc dây quấn quanh cây thông + ánh sao nhẹ trên đỉnh.
/// Không dùng MaskFilter.blur — dùng 2 vòng tròn đồng tâm để đạt 60-120fps trên mọi thiết bị.
class _ChristmasTreeLightsPainter extends CustomPainter {
  final Animation<double> repaintListenable;

  const _ChristmasTreeLightsPainter({required this.repaintListenable})
      : super(repaint: repaintListenable);

  static const _bulbs = <({double rx, double ry, Color color, double phase})>[
    // Vòng trên
    (rx: 0.36, ry: 0.35, color: Color(0xFFFEF08A), phase: 0.0),
    (rx: 0.50, ry: 0.38, color: Color(0xFFFB7185), phase: 1.4),
    (rx: 0.65, ry: 0.36, color: Color(0xFFFFFBEB), phase: 2.8),
    // Vòng giữa
    (rx: 0.27, ry: 0.54, color: Color(0xFFFBBF24), phase: 0.9),
    (rx: 0.42, ry: 0.58, color: Color(0xFFFEF08A), phase: 2.3),
    (rx: 0.59, ry: 0.58, color: Color(0xFFFB7185), phase: 3.7),
    (rx: 0.74, ry: 0.55, color: Color(0xFFFFFBEB), phase: 5.0),
    // Vòng dưới
    (rx: 0.19, ry: 0.73, color: Color(0xFFFEF08A), phase: 1.8),
    (rx: 0.37, ry: 0.77, color: Color(0xFFFB7185), phase: 3.1),
    (rx: 0.54, ry: 0.78, color: Color(0xFFFBBF24), phase: 4.5),
    (rx: 0.72, ry: 0.76, color: Color(0xFFFFFBEB), phase: 0.5),
    (rx: 0.83, ry: 0.74, color: Color(0xFFFEF08A), phase: 2.1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = repaintListenable.value * math.pi * 2;

    // 1. Vầng sáng thở dịu trên ngôi sao đỉnh cây
    final starPulse = 0.5 + 0.5 * math.sin(t);
    final starCenter = Offset(w * 0.5, h * 0.13);
    canvas.drawCircle(
      starCenter,
      8.5 + starPulse * 2.5,
      Paint()
        ..color = Color.fromRGBO(253, 224, 71, 0.14 + starPulse * 0.14),
    );

    // 2. Các bóng đèn lấp lánh luân phiên quanh dây xoắn ốc
    final haloPaint = Paint()..style = PaintingStyle.fill;
    final corePaint = Paint()..style = PaintingStyle.fill;

    for (final b in _bulbs) {
      // Nhấp nháy mượt theo sóng sin riêng từng bóng
      final twinkle = 0.5 + 0.5 * math.sin(t * 2.0 + b.phase);
      final pos = Offset(w * b.rx, h * b.ry);

      haloPaint.color = b.color.withValues(alpha: 0.18 + twinkle * 0.34);
      canvas.drawCircle(pos, 2.8 + twinkle * 2.0, haloPaint);

      corePaint.color = b.color.withValues(alpha: 0.58 + twinkle * 0.42);
      canvas.drawCircle(pos, 1.35 + twinkle * 0.55, corePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ChristmasTreeLightsPainter oldDelegate) {
    return oldDelegate.repaintListenable != repaintListenable;
  }
}
