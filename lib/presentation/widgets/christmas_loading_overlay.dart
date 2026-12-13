import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../providers/theme_provider.dart';

/// Màn hình Loading mùa Giáng sinh (Overlay khởi động) đã tối ưu UX/UI & 60-120fps:
/// - Ông già Noel cưỡi xe trượt tuyết tuần lộc bay ngang bầu trời sao bằng GPU Transform
///   (không kích hoạt relayout mỗi frame), kèm dải bụi sao vàng có tia sáng 4 cánh.
/// - App Icon thật (`assets/icon/app_icon.png`) vào khung mượt (scale + glow nhẹ),
///   thanh tiến trình có điểm sáng chạy đầu thanh, nút `Ho ho ho!` có phản hồi xúc giác.
/// - Tự động mờ dần kết hợp zoom nhẹ khi vào màn hình chính, không cắt ngang đuôi âm thanh.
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
  late final Animation<double> _exitScale;
  AudioPlayer? _audioPlayer;

  late final List<_StarSpec> _stars;

  @override
  void initState() {
    super.initState();
    _visible = widget.enabled;
    _stars = _generateStars(40);

    _flightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2850),
    );
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: 1.0,
    );
    _exitScale = Tween<double>(begin: 1.035, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeOutCubic),
    );

    if (_visible) {
      _flightController.forward().whenComplete(() {
        if (mounted) _dismiss(stopAudio: false);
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
        ry: rng.nextDouble() * 0.64,
        radius: 0.7 + rng.nextDouble() * 1.4,
        phase: rng.nextDouble() * math.pi * 2,
        isSnowflake: i % 7 == 0,
      );
    });
  }

  Future<void> _playFestiveSound() async {
    try {
      final player = _audioPlayer ??= AudioPlayer();
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(1.0);
      await player.play(AssetSource('audio/santa_ho_ho_ho.wav'));
    } catch (_) {
      // Bỏ qua an toàn trên môi trường không hỗ trợ audio (VD: widget test)
    }
  }

  Future<void> _stopFestiveSound() async {
    try {
      await _audioPlayer?.stop();
    } catch (_) {}
  }

  Future<void> _dismiss({bool stopAudio = true}) async {
    if (_isDismissing || !_visible) return;
    _isDismissing = true;
    if (stopAudio) {
      unawaited(_stopFestiveSound());
    }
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
            child: ScaleTransition(
              scale: _exitScale,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _dismiss(stopAudio: true);
                },
                child: Material(
                  color: Colors.transparent,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFF0A1B33),
                          Color(0xFF061121),
                          Color(0xFF000000),
                        ],
                        stops: [0.0, 0.54, 1.0],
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
                              // 1. Nền bầu trời sao, bông tuyết & dải bụi sao vàng lấp lánh
                              Positioned.fill(
                                child: RepaintBoundary(
                                  child: CustomPaint(
                                    isComplex: true,
                                    willChange: true,
                                    painter: _ChristmasSplashSkyPainter(
                                      stars: _stars,
                                      flight: _flightController,
                                    ),
                                  ),
                                ),
                              ),

                              // 2. Ông già Noel & xe tuần lộc bay bằng GPU Transform (0 relayout/frame)
                              Positioned(
                                left: 0,
                                top: 0,
                                child: RepaintBoundary(
                                  child: AnimatedBuilder(
                                    animation: _flightController,
                                    builder: (context, sleighChild) {
                                      final t = Curves.easeInOutSine
                                          .transform(_flightController.value);
                                      final startX = -sleighWidth * 0.92;
                                      final endX = w + sleighWidth * 0.12;
                                      final x = startX + (endX - startX) * t;
                                      final arcY = h * (0.27 - 0.085 * t) +
                                          math.sin(t * math.pi * 6) * 4.5;
                                      final tilt = -0.06 +
                                          math.cos(t * math.pi * 6) * 0.024;

                                      return Transform.translate(
                                        offset: Offset(x, arcY),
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
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ),

                              // 3. Nút pill bật/tắt âm thanh "Ho ho ho!" ở góc trên phải
                              Positioned(
                                top: 12,
                                right: 16,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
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
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: soundEnabled
                                          ? const Color(0x2EFFFFFF)
                                          : const Color(0x18FFFFFF),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: soundEnabled
                                            ? const Color(0x55BAE6FD)
                                            : const Color(0x2E94A3B8),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          soundEnabled
                                              ? 'Ho ho ho!'
                                              : 'Tắt tiếng',
                                          style: TextStyle(
                                            color: soundEnabled
                                                ? Colors.white
                                                : const Color(0xB8CBD5E1),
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
                                          color: soundEnabled
                                              ? const Color(0xFFFDE047)
                                              : const Color(0xB8CBD5E1),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 4. App Icon thật (hiệu ứng thở ánh ngọc nhẹ) + Tên app + Thanh tiến trình
                              Align(
                                alignment: const Alignment(0, 0.25),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 36,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AnimatedBuilder(
                                        animation: _flightController,
                                        builder: (context, iconChild) {
                                          final p = _flightController.value;
                                          final entrance = Curves.easeOutBack
                                              .transform(
                                                (p / 0.22).clamp(0.0, 1.0),
                                              );
                                          final scale = 0.90 + 0.10 * entrance;
                                          final pulse = 0.5 +
                                              0.5 * math.sin(p * math.pi * 4);
                                          return Transform.scale(
                                            scale: scale,
                                            child: Container(
                                              width: 98,
                                              height: 98,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(25),
                                                border: Border.all(
                                                  color: Color.fromRGBO(
                                                    52,
                                                    211,
                                                    153,
                                                    0.35 + pulse * 0.25,
                                                  ),
                                                  width: 1.5,
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Color.fromRGBO(
                                                      16,
                                                      185,
                                                      129,
                                                      0.20 + pulse * 0.16,
                                                    ),
                                                    blurRadius: 26,
                                                    spreadRadius: 2,
                                                  ),
                                                ],
                                              ),
                                              child: iconChild,
                                            ),
                                          );
                                        },
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(23),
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
                                          color: Color(0xC2E2E8F0),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 22),
                                      // Thanh tiến trình trắng tuyết -> xanh ngọc có điểm sáng đầu thanh
                                      SizedBox(
                                        width: 224,
                                        height: 7,
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(99),
                                          child: Stack(
                                            children: [
                                              Container(
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0x22FFFFFF),
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                  border: Border.all(
                                                    color:
                                                        const Color(0x36BAE6FD),
                                                    width: 0.7,
                                                  ),
                                                ),
                                              ),
                                              AnimatedBuilder(
                                                animation: _flightController,
                                                builder: (context, _) {
                                                  final pct = Curves
                                                      .easeOutCubic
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
                                                            BorderRadius
                                                                .circular(99),
                                                        gradient:
                                                            const LinearGradient(
                                                          colors: [
                                                            Color(0xFFFFFFFF),
                                                            Color(0xFFD2E7FA),
                                                            Color(0xFF34D399),
                                                            Color(0xFFA7F3D0),
                                                          ],
                                                          stops: [
                                                            0.0,
                                                            0.35,
                                                            0.85,
                                                            1.0,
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

                              // 5. Gợi ý chạm để bỏ qua (nhấp nháy dịu thu hút nhẹ)
                              Positioned(
                                bottom: 24,
                                left: 0,
                                right: 0,
                                child: AnimatedBuilder(
                                  animation: _flightController,
                                  builder: (context, hintChild) {
                                    final pulse = 0.62 +
                                        0.38 *
                                            math.sin(
                                              _flightController.value *
                                                  math.pi *
                                                  3,
                                            );
                                    return Opacity(
                                      opacity: pulse.clamp(0.45, 1.0),
                                      child: hintChild,
                                    );
                                  },
                                  child: const Text(
                                    'Chạm để bỏ qua',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xA694A3B8),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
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

  final Paint _starPaint = Paint()..style = PaintingStyle.fill;
  final Paint _crystalPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9
    ..strokeCap = StrokeCap.round;
  final Paint _trailPaint = Paint()..style = PaintingStyle.fill;
  final Paint _glintPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0
    ..strokeCap = StrokeCap.round;

  _ChristmasSplashSkyPainter({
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

    // 1. Vầng sáng cực quang đêm mùa đông dịu ở vùng trên
    final auroraRect = Rect.fromCircle(
      center: Offset(w * 0.5, h * 0.22),
      radius: w * 0.72,
    );
    _starPaint.shader = const RadialGradient(
      colors: [
        Color(0x2238BDF8),
        Color(0x1010B981),
        Color(0x00071426),
      ],
      stops: [0.0, 0.52, 1.0],
    ).createShader(auroraRect);
    canvas.drawCircle(Offset(w * 0.5, h * 0.22), w * 0.72, _starPaint);
    _starPaint.shader = null;

    // 2. Bầu trời sao & bông tuyết xoay nhẹ
    for (final s in stars) {
      final twinkle = 0.45 + 0.55 * math.sin(progress * math.pi * 6 + s.phase);
      final cx = s.rx * w;
      final cy = s.ry * h;
      if (s.isSnowflake) {
        _crystalPaint.color =
            Color.fromRGBO(226, 240, 255, 0.35 + twinkle * 0.48);
        final r = s.radius * 2.5;
        for (int a = 0; a < 3; a++) {
          final ang = progress * 1.4 + a * (math.pi / 3);
          final dx = math.cos(ang) * r;
          final dy = math.sin(ang) * r;
          canvas.drawLine(
            Offset(cx - dx, cy - dy),
            Offset(cx + dx, cy + dy),
            _crystalPaint,
          );
        }
      } else {
        _starPaint.color = Color.fromRGBO(240, 248, 255, 0.25 + twinkle * 0.68);
        canvas.drawCircle(Offset(cx, cy), s.radius, _starPaint);
      }
    }

    // 3. Dải bụi sao vàng (stardust trail) + tia sáng 4 cánh lấp lánh sau đuôi xe
    final sleighWidth = (w * 0.62).clamp(210.0, 320.0);
    final startX = -sleighWidth * 0.92;
    final endX = w + sleighWidth * 0.12;

    const trailSamples = 36;

    for (int i = 0; i < trailSamples; i++) {
      final lag = i * 0.0135;
      final sampleT = t - lag;
      if (sampleT < 0.0) continue;

      final fade = (1.0 - i / trailSamples).clamp(0.0, 1.0);
      final sx = startX + (endX - startX) * sampleT + sleighWidth * 0.22;
      final sy = h * (0.27 - 0.085 * sampleT) +
          sleighWidth * 0.34 +
          math.sin(sampleT * math.pi * 6) * 4.5;

      final spreadY = math.sin(i * 2.3 + progress * 12) * (5.5 + i * 0.42);
      final spreadX = math.cos(i * 1.7) * 4.5;
      final px = sx + spreadX;
      final py = sy + spreadY;

      final glowAlpha = (fade * fade * 0.36).clamp(0.0, 1.0);
      _trailPaint.color = Color.fromRGBO(253, 224, 71, glowAlpha);
      canvas.drawCircle(Offset(px, py), 2.4 + fade * 3.0, _trailPaint);

      final coreAlpha = (fade * 0.94).clamp(0.0, 1.0);
      _trailPaint.color = i.isEven
          ? Color.fromRGBO(254, 249, 195, coreAlpha)
          : Color.fromRGBO(251, 191, 36, coreAlpha);
      canvas.drawCircle(Offset(px, py), 0.9 + fade * 1.5, _trailPaint);

      // Vẽ tia sao 4 cánh lấp lánh trên một vài hạt nổi bật dọc đuôi xe
      if (i % 6 == 2 && fade > 0.35) {
        final glintR = 3.2 + fade * 3.2;
        _glintPaint.color = Color.fromRGBO(255, 251, 235, fade * 0.85);
        canvas.drawLine(
          Offset(px - glintR, py),
          Offset(px + glintR, py),
          _glintPaint,
        );
        canvas.drawLine(
          Offset(px, py - glintR),
          Offset(px, py + glintR),
          _glintPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChristmasSplashSkyPainter oldDelegate) {
    return oldDelegate.flight != flight;
  }
}
