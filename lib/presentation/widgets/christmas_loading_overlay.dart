import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../providers/theme_provider.dart';

/// Màn hình Loading mùa Giáng sinh (Overlay khởi động):
/// - Ông già Noel cưỡi xe trượt tuyết tuần lộc bay ngang bầu trời sao kèm dải bụi sao vàng lấp lánh.
/// - Hiển thị đúng App Icon thật (`assets/icon/app_icon.png`), thanh tiến trình mượt,
///   nút pill `Ho ho ho!` bật/tắt tiếng ở góc trên phải và `Chạm để bỏ qua` ở dưới.
/// - Tự động mờ dần và gỡ khỏi cây widget sau ~2.4 giây (không gây tốn tài nguyên sau khi đóng).
class ChristmasLoadingOverlay extends StatefulWidget {
  final Widget child;
  final bool enabled;

  const ChristmasLoadingOverlay({
    super.key,
    required this.child,
    required this.enabled,
  });

  @override
  State<ChristmasLoadingOverlay> createState() =>
      _ChristmasLoadingOverlayState();
}

class _ChristmasLoadingOverlayState extends State<ChristmasLoadingOverlay>
    with TickerProviderStateMixin {
  late bool _visible;
  bool _isDismissing = false;

  late final AnimationController _flightController;
  late final AnimationController _fadeController;
  AudioPlayer? _audioPlayer;

  late final List<_StarSpec> _stars;

  @override
  void initState() {
    super.initState();
    _visible = widget.enabled;
    _stars = _generateStars(36);

    _flightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2450),
    );
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: 1.0,
    );

    if (_visible) {
      _flightController.forward().whenComplete(() {
        if (mounted) _dismiss();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_visible) return;
        final soundOn = context.read<ThemeProvider>().christmasSoundEnabled;
        if (soundOn) {
          _playFestiveSound();
        }
      });
    }
  }

  List<_StarSpec> _generateStars(int count) {
    final rng = math.Random(20261224);
    return List.generate(count, (i) {
      return _StarSpec(
        rx: rng.nextDouble(),
        ry: rng.nextDouble() * 0.62,
        radius: 0.7 + rng.nextDouble() * 1.4,
        phase: rng.nextDouble() * math.pi * 2,
        isSnowflake: i % 7 == 0,
      );
    });
  }

  Future<void> _playFestiveSound() async {
    try {
      _audioPlayer ??= AudioPlayer();
      await _audioPlayer!.setVolume(0.75);
      await _audioPlayer!.play(AssetSource('audio/santa_ho_ho_ho.wav'));
    } catch (_) {
      // Bỏ qua an toàn trên môi trường không hỗ trợ audio (VD: widget test)
    }
  }

  Future<void> _stopFestiveSound() async {
    try {
      await _audioPlayer?.stop();
    } catch (_) {}
  }

  Future<void> _dismiss() async {
    if (_isDismissing || !_visible) return;
    _isDismissing = true;
    unawaited(_stopFestiveSound());
    if (!mounted) return;
    await _fadeController.reverse();
    if (mounted) {
      setState(() => _visible = false);
    }
  }

  @override
  void dispose() {
    _flightController.dispose();
    _fadeController.dispose();
    _audioPlayer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return widget.child;

    final soundEnabled = context.select<ThemeProvider, bool>(
      (p) => p.christmasSoundEnabled,
    );

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: FadeTransition(
            opacity: _fadeController,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _dismiss,
              child: Material(
                color: Colors.transparent,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF071426),
                        Color(0xFF050E1B),
                        Color(0xFF000000),
                      ],
                      stops: [0.0, 0.52, 1.0],
                    ),
                  ),
                  child: SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final h = constraints.maxHeight;
                        final sleighWidth = (w * 0.62).clamp(210.0, 320.0);

                        return Stack(
                          children: [
                            // 1. Nền sao, bông tuyết & dải bụi sao vàng chạy theo xe trượt tuyết
                            Positioned.fill(
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  willChange: true,
                                  painter: _ChristmasSplashSkyPainter(
                                    stars: _stars,
                                    flight: _flightController,
                                  ),
                                ),
                              ),
                            ),

                            // 2. Ông già Noel & xe tuần lộc bay ngang theo quỹ đạo cong nhẹ
                            AnimatedBuilder(
                              animation: _flightController,
                              builder: (context, sleighChild) {
                                final t = Curves.easeInOutSine
                                    .transform(_flightController.value);
                                // Bay từ ngoài mép trái sang ngoài mép phải
                                final startX = -sleighWidth * 0.92;
                                final endX = w + sleighWidth * 0.12;
                                final x = startX + (endX - startX) * t;
                                // Quỹ đạo hơi chếch lên trên + nhịp phi nhẹ của tuần lộc
                                final arcY = h * (0.28 - 0.085 * t) +
                                    math.sin(t * math.pi * 6) * 4.5;
                                final tilt =
                                    -0.06 + math.cos(t * math.pi * 6) * 0.025;

                                return Positioned(
                                  left: x,
                                  top: arcY,
                                  child: Transform.rotate(
                                    angle: tilt,
                                    child: sleighChild,
                                  ),
                                );
                              },
                              child: Image.asset(
                                'assets/images/santa_sleigh.png',
                                width: sleighWidth,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),

                            // 3. Nút pill bật/tắt âm thanh "Ho ho ho!" ở góc trên phải
                            Positioned(
                              top: 12,
                              right: 16,
                              child: GestureDetector(
                                onTap: () {
                                  final next = !soundEnabled;
                                  context
                                      .read<ThemeProvider>()
                                      .setChristmasSoundEnabled(next);
                                  if (next) {
                                    _playFestiveSound();
                                  } else {
                                    _stopFestiveSound();
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0x28FFFFFF),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: const Color(0x45BAE6FD),
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        soundEnabled ? 'Ho ho ho!' : 'Tắt tiếng',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        soundEnabled
                                            ? LucideIcons.volume2
                                            : LucideIcons.volumeX,
                                        size: 15,
                                        color: Colors.white,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // 4. App Icon thật + Tên app + Thanh tiến trình
                            Align(
                              alignment: const Alignment(0, 0.24),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 40,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 96,
                                      height: 96,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(24),
                                        border: Border.all(
                                          color: const Color(0x6634D399),
                                          width: 1.5,
                                        ),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x4010B981),
                                            blurRadius: 24,
                                            spreadRadius: 2,
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(22),
                                        child: Image.asset(
                                          'assets/icon/app_icon.png',
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    const Text(
                                      'Smart Todo',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Đang tải dữ liệu...',
                                      style: TextStyle(
                                        color: Color(0xB8E2E8F0),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    // Thanh tiến trình trắng tuyết -> xanh ngọc
                                    SizedBox(
                                      width: 220,
                                      height: 7,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(99),
                                        child: Stack(
                                          children: [
                                            Container(
                                              decoration: BoxDecoration(
                                                color: const Color(0x22FFFFFF),
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                                border: Border.all(
                                                  color:
                                                      const Color(0x33BAE6FD),
                                                  width: 0.7,
                                                ),
                                              ),
                                            ),
                                            AnimatedBuilder(
                                              animation: _flightController,
                                              builder: (context, _) {
                                                final pct = Curves.easeOutCubic
                                                    .transform(
                                                      _flightController.value,
                                                    )
                                                    .clamp(0.06, 1.0);
                                                return FractionallySizedBox(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  widthFactor: pct,
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            99,
                                                          ),
                                                      gradient:
                                                          const LinearGradient(
                                                        colors: [
                                                          Color(0xFFFFFFFF),
                                                          Color(0xFFD2E7FA),
                                                          Color(0xFF34D399),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // 5. Gợi ý chạm để bỏ qua
                            const Positioned(
                              bottom: 24,
                              left: 0,
                              right: 0,
                              child: Text(
                                'Chạm để bỏ qua',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0x8A94A3B8),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StarSpec {
  final double rx;
  final double ry;
  final double radius;
  final double phase;
  final bool isSnowflake;

  const _StarSpec({
    required this.rx,
    required this.ry,
    required this.radius,
    required this.phase,
    required this.isSnowflake,
  });
}

class _ChristmasSplashSkyPainter extends CustomPainter {
  final List<_StarSpec> stars;
  final Animation<double> flight;

  const _ChristmasSplashSkyPainter({
    required this.stars,
    required this.flight,
  }) : super(repaint: flight);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final w = size.width;
    final h = size.height;
    final progress = flight.value;
    final t = Curves.easeInOutSine.transform(progress);

    // 1. Vẽ bầu trời sao & bông tuyết nhấp nháy nhẹ
    final starPaint = Paint()..style = PaintingStyle.fill;
    final crystalPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round;

    for (final s in stars) {
      final twinkle = 0.45 + 0.55 * math.sin(progress * math.pi * 6 + s.phase);
      final cx = s.rx * w;
      final cy = s.ry * h;
      if (s.isSnowflake) {
        crystalPaint.color =
            Color.fromRGBO(226, 240, 255, 0.35 + twinkle * 0.45);
        final r = s.radius * 2.5;
        for (int a = 0; a < 3; a++) {
          final ang = progress * 1.4 + a * (math.pi / 3);
          final dx = math.cos(ang) * r;
          final dy = math.sin(ang) * r;
          canvas.drawLine(
            Offset(cx - dx, cy - dy),
            Offset(cx + dx, cy + dy),
            crystalPaint,
          );
        }
      } else {
        starPaint.color = Color.fromRGBO(240, 248, 255, 0.25 + twinkle * 0.65);
        canvas.drawCircle(Offset(cx, cy), s.radius, starPaint);
      }
    }

    // 2. Dải bụi sao vàng (stardust trail) lấp lánh chạy sau đuôi xe trượt tuyết
    final sleighWidth = (w * 0.62).clamp(210.0, 320.0);
    final startX = -sleighWidth * 0.92;
    final endX = w + sleighWidth * 0.12;

    const trailSamples = 34;
    final trailPaint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < trailSamples; i++) {
      final lag = i * 0.014;
      final sampleT = t - lag;
      if (sampleT < 0.0) continue;

      final fade = (1.0 - i / trailSamples).clamp(0.0, 1.0);
      final sx = startX + (endX - startX) * sampleT + sleighWidth * 0.22;
      final sy = h * (0.28 - 0.085 * sampleT) +
          sleighWidth * 0.34 +
          math.sin(sampleT * math.pi * 6) * 4.5;

      // Rải 2 hạt bụi sao quanh đường bay để tạo hiệu ứng dải ngân hà vàng
      final spreadY = math.sin(i * 2.3 + progress * 12) * (6.0 + i * 0.45);
      final spreadX = math.cos(i * 1.7) * 5.0;

      final glowAlpha = (fade * fade * 0.38).clamp(0.0, 1.0);
      trailPaint.color = Color.fromRGBO(253, 224, 71, glowAlpha);
      canvas.drawCircle(
        Offset(sx + spreadX, sy + spreadY),
        (2.4 + fade * 3.0),
        trailPaint,
      );

      final coreAlpha = (fade * 0.92).clamp(0.0, 1.0);
      trailPaint.color = i.isEven
          ? Color.fromRGBO(254, 249, 195, coreAlpha)
          : Color.fromRGBO(251, 191, 36, coreAlpha);
      canvas.drawCircle(
        Offset(sx + spreadX, sy + spreadY),
        (0.9 + fade * 1.5),
        trailPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChristmasSplashSkyPainter oldDelegate) {
    return oldDelegate.flight != flight;
  }
}
