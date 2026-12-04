import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../core/routes/app_routes.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/theme_provider.dart';

/// Màn hình Đăng nhập thiết kế theo bộ giao diện shadcn_ui.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  String? _localValidationError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _localValidationError = 'Vui lòng nhập email hợp lệ.');
      return;
    }
    if (password.length < 6) {
      setState(
        () => _localValidationError = 'Mật khẩu phải có ít nhất 6 ký tự.',
      );
      return;
    }

    setState(() => _localValidationError = null);
    final auth = context.read<AuthProvider>();
    final success = await auth.signIn(email: email, password: password);

    if (!mounted) return;
    if (success) {
      final routeName = ModalRoute.of(context)?.settings.name;
      if (routeName != AppRoutes.root) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.root,
          (route) => false,
        );
      }
    }
  }

  Future<void> _handleGoogleLogin() async {
    setState(() => _localValidationError = null);
    final auth = context.read<AuthProvider>();
    final success = await auth.signInWithGoogle();

    if (!mounted) return;
    if (success) {
      final routeName = ModalRoute.of(context)?.settings.name;
      if (routeName != AppRoutes.root) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.root,
          (route) => false,
        );
      }
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final resetController = TextEditingController(
      text: _emailController.text.trim(),
    );
    String? dialogError;
    var isSending = false;

    await showShadDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return ShadDialog(
              title: const Text('Quên mật khẩu'),
              description: const Text(
                'Nhập email đã đăng ký, Firebase sẽ gửi đường dẫn đặt lại mật khẩu vào hộp thư của bạn.',
              ),
              actions: [
                ShadButton.outline(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Hủy'),
                ),
                ShadButton(
                  onPressed: isSending
                      ? null
                      : () async {
                          final email = resetController.text.trim();
                          if (email.isEmpty || !email.contains('@')) {
                            setDialogState(
                              () => dialogError = 'Vui lòng nhập email hợp lệ.',
                            );
                            return;
                          }
                          setDialogState(() {
                            isSending = true;
                            dialogError = null;
                          });
                          final error = await context
                              .read<AuthProvider>()
                              .sendPasswordResetEmail(email);
                          if (!ctx.mounted) return;
                          if (error != null) {
                            setDialogState(() {
                              isSending = false;
                              dialogError = error;
                            });
                            return;
                          }
                          Navigator.pop(ctx);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Đã gửi email đặt lại mật khẩu tới $email.',
                              ),
                            ),
                          );
                        },
                  child: isSending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Gửi link đặt lại'),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ShadInput(
                      controller: resetController,
                      placeholder: const Text('ten@example.com'),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 10),
                      ShadAlert.destructive(
                        icon: const Icon(LucideIcons.circleAlert),
                        title: const Text('Không thể gửi email'),
                        description: Text(dialogError!),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    resetController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final shadTheme = ShadTheme.of(context);
    final errorToShow = _localValidationError ?? auth.errorMessage;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.checkCheck,
                            size: 26,
                            color: shadTheme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Smart Todo',
                            style: shadTheme.textTheme.h4,
                          ),
                        ],
                      ),
                      ShadButton.ghost(
                        onPressed: () => themeProvider.toggleTheme(),
                        child: Icon(
                          themeProvider.isDarkMode
                              ? LucideIcons.sun
                              : LucideIcons.moon,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (!auth.isFirebaseReady) ...[
                    const ShadAlert(
                      icon: Icon(LucideIcons.info),
                      title: Text('Chưa kết nối Firebase'),
                      description: Text(
                        'Bạn có thể vào Chế độ xem trước Offline để kiểm tra giao diện & SQLite trước khi gắn google-services.json.',
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  ShadCard(
                    title: const Text('Đăng nhập'),
                    description: const Text(
                      'Quản lý ghi chú, công việc và lịch trình cá nhân của bạn.',
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Email', style: shadTheme.textTheme.small),
                          const SizedBox(height: 6),
                          ShadInput(
                            controller: _emailController,
                            placeholder: const Text('ten@example.com'),
                            keyboardType: TextInputType.emailAddress,
                          ),
                          const SizedBox(height: 14),
                          Text('Mật khẩu', style: shadTheme.textTheme.small),
                          const SizedBox(height: 6),
                          ShadInput(
                            controller: _passwordController,
                            placeholder: const Text('••••••••'),
                            obscureText: _obscurePassword,
                            trailing: GestureDetector(
                              onTap: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              child: Icon(
                                _obscurePassword
                                    ? LucideIcons.eyeOff
                                    : LucideIcons.eye,
                                size: 16,
                              ),
                            ),
                          ),
                          if (errorToShow != null) ...[
                            const SizedBox(height: 12),
                            ShadAlert.destructive(
                              icon: const Icon(LucideIcons.circleAlert),
                              title: const Text('Không thể đăng nhập'),
                              description: Text(errorToShow),
                            ),
                          ],
                          Align(
                            alignment: Alignment.centerRight,
                            child: ShadButton.link(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              onPressed: _showForgotPasswordDialog,
                              child: const Text('Quên mật khẩu?'),
                            ),
                          ),
                          const SizedBox(height: 8),
                          ShadButton(
                            onPressed: auth.isLoading ? null : _handleLogin,
                            child: auth.isLoading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Đăng nhập'),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                child: Text(
                                  'hoặc',
                                  style: shadTheme.textTheme.muted
                                      .copyWith(fontSize: 12),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _GoogleSignInPillButton(
                            isLoading: auth.isLoading,
                            accountName: auth.lastGoogleName,
                            accountEmail: auth.lastGoogleEmail,
                            photoUrl: auth.lastGooglePhotoUrl,
                            onTap: _handleGoogleLogin,
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            runSpacing: 2,
                            children: [
                              Text(
                                'Chưa có tài khoản?',
                                style: shadTheme.textTheme.muted.copyWith(
                                  fontSize: 13,
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  auth.clearError();
                                  Navigator.pushNamed(
                                    context,
                                    AppRoutes.register,
                                  );
                                },
                                child: Text(
                                  'Đăng ký tài khoản mới',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: shadTheme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (!auth.isFirebaseReady) ...[
                            const SizedBox(height: 10),
                            ShadButton.secondary(
                              onPressed: () => auth.enterLocalGuestMode(),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('Xem trước Offline'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nút đăng nhập Google dạng viên thuốc (pill) chuẩn Google Identity:
/// - Nếu đã có tài khoản Google trước đó: hiện Avatar + "Đăng nhập với tên ..." + email ⌄ + Logo G 4 màu.
/// - Nếu lần đầu: hiện "Tiếp tục với Google" + Logo G 4 màu cân đối.
class _GoogleSignInPillButton extends StatelessWidget {
  final bool isLoading;
  final String? accountName;
  final String? accountEmail;
  final String? photoUrl;
  final VoidCallback onTap;

  const _GoogleSignInPillButton({
    required this.isLoading,
    required this.accountName,
    required this.accountEmail,
    required this.photoUrl,
    required this.onTap,
  });

  String get _shortName {
    final raw = (accountName ?? '').trim();
    if (raw.isEmpty) return '';
    return raw.split(RegExp(r'\s+')).first;
  }

  @override
  Widget build(BuildContext context) {
    final shadTheme = ShadTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasAccount = accountEmail != null && accountEmail!.isNotEmpty;

    final bgColor = isDark ? const Color(0xFF131316) : Colors.white;
    final borderColor =
        isDark ? shadTheme.colorScheme.border : const Color(0xFFDADCE0);

    return Material(
      color: bgColor,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: isLoading ? null : onTap,
        customBorder: const StadiumBorder(),
        child: Container(
          height: hasAccount ? 50 : 44,
          padding: EdgeInsets.symmetric(horizontal: hasAccount ? 12 : 16),
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(color: borderColor, width: 1),
            ),
          ),
          child: hasAccount
              ? Row(
                  children: [
                    _buildAvatar(shadTheme),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _shortName.isNotEmpty
                                ? 'Đăng nhập với tên $_shortName'
                                : 'Đăng nhập bằng Google',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: shadTheme.textTheme.small.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  accountEmail!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: shadTheme.textTheme.muted.copyWith(
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                LucideIcons.chevronDown,
                                size: 12,
                                color: shadTheme.colorScheme.mutedForeground,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const _GoogleGLogo(size: 20),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const _GoogleGLogo(size: 19),
                    const SizedBox(width: 10),
                    Text(
                      'Tiếp tục với Google',
                      style: shadTheme.textTheme.small.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildAvatar(ShadThemeData shadTheme) {
    final initial = (_shortName.isNotEmpty
            ? _shortName[0]
            : (accountEmail?.isNotEmpty == true ? accountEmail![0] : 'G'))
        .toUpperCase();

    if (photoUrl != null && photoUrl!.isNotEmpty) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: photoUrl!,
          width: 30,
          height: 30,
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => _fallbackAvatar(initial, shadTheme),
        ),
      );
    }
    return _fallbackAvatar(initial, shadTheme);
  }

  Widget _fallbackAvatar(String initial, ShadThemeData shadTheme) {
    return CircleAvatar(
      radius: 15,
      backgroundColor: shadTheme.colorScheme.primary.withValues(alpha: 0.18),
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: shadTheme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// Logo chữ "G" 4 màu chuẩn Google vẽ vector sắc nét (không cần asset ảnh ngoài).
class _GoogleGLogo extends StatelessWidget {
  final double size;

  const _GoogleGLogo({this.size = 20});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GoogleGPainter(),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.21;
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    // Đỏ (trên)
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -math.pi * 0.78, math.pi * 0.56, false, paint);

    // Vàng (trái)
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, math.pi * 0.78, math.pi * 0.44, false, paint);

    // Xanh lá (dưới)
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, math.pi * 0.16, math.pi * 0.62, false, paint);

    // Xanh dương (phải + thanh ngang giữa chữ G)
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -math.pi * 0.05, math.pi * 0.28, false, paint);

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    final barY = size.height / 2 - strokeWidth * 0.48;
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.50,
        barY,
        size.width * 0.48,
        strokeWidth * 0.96,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
