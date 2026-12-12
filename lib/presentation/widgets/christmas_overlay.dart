import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
