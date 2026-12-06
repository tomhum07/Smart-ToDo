import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/remote/firebase_auth_service.dart';
import '../data/remote/firebase_sync_service.dart';
import '../data/services/fcm_service.dart';

/// Quản lý trạng thái xác thực người dùng (Đăng nhập, Đăng ký, Quên/Đổi mật khẩu).
class AuthProvider extends ChangeNotifier {
  final FirebaseAuthService _authService;
  final FirebaseSyncService _syncService;

  bool _isLoading = false;
  String? _errorMessage;
  bool _isLocalGuestMode = false;

  String? _lastGoogleName;
  String? _lastGoogleEmail;
  String? _lastGooglePhotoUrl;

  static const _kLastGoogleName = 'last_google_name_v1';
  static const _kLastGoogleEmail = 'last_google_email_v1';
  static const _kLastGooglePhoto = 'last_google_photo_v1';

  AuthProvider({
    FirebaseAuthService? authService,
    FirebaseSyncService? syncService,
  })  : _authService = authService ?? FirebaseAuthService(),
        _syncService = syncService ?? FirebaseSyncService.instance {
    unawaited(_loadLastGoogleAccount());
  }

  String? get lastGoogleName => _lastGoogleName;
  String? get lastGoogleEmail => _lastGoogleEmail;
  String? get lastGooglePhotoUrl => _lastGooglePhotoUrl;
  bool get hasLastGoogleAccount =>
      _lastGoogleEmail != null && _lastGoogleEmail!.isNotEmpty;

  Future<void> _loadLastGoogleAccount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString(_kLastGoogleEmail);
      if (email != null && email.isNotEmpty) {
        _lastGoogleEmail = email;
        _lastGoogleName = prefs.getString(_kLastGoogleName);
        _lastGooglePhotoUrl = prefs.getString(_kLastGooglePhoto);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveLastGoogleAccount({
    required String name,
    required String email,
    String? photoUrl,
  }) async {
    _lastGoogleName = name;
    _lastGoogleEmail = email;
    _lastGooglePhotoUrl = photoUrl;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLastGoogleName, name);
      await prefs.setString(_kLastGoogleEmail, email);
      if (photoUrl != null && photoUrl.isNotEmpty) {
        await prefs.setString(_kLastGooglePhoto, photoUrl);
      } else {
        await prefs.remove(_kLastGooglePhoto);
      }
    } catch (_) {}
  }

  bool get isFirebaseReady => _authService.isFirebaseReady;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isLocalGuestMode => _isLocalGuestMode;

  User? get currentUser => _authService.currentUser;
  Stream<User?> get authStateChanges => _authService.authStateChanges;

  /// ID người dùng hiện tại dùng để truy vấn SQLite & Firebase Realtime DB.
  String get effectiveUserId => currentUser?.uid ?? 'local_guest_user';

  String get displayName {
    final name = currentUser?.displayName;
    if (name != null && name.trim().isNotEmpty) return name;
    if (currentUser?.email != null) return currentUser!.email!.split('@').first;
    return 'Khách (Offline Preview)';
  }

  String get email => currentUser?.email ?? 'Chưa kết nối Firebase Auth';

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// Cho phép vào giao diện chính ở chế độ cục bộ khi chưa setup Firebase.
  void enterLocalGuestMode() {
    _isLocalGuestMode = true;
    notifyListeners();
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _setLoading(true);
    try {
      final credential = await _authService.signInWithEmail(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user != null) {
        try {
          await _syncService
              .saveUserProfile(
                uid: user.uid,
                email: user.email ?? email,
                displayName: user.displayName ?? email.split('@').first,
              )
              .timeout(const Duration(seconds: 5));
        } catch (e) {
          debugPrint('Bỏ qua lỗi lưu profile cloud khi đăng nhập: $e');
        }
      }
      _isLocalGuestMode = false;
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Đăng nhập nhanh bằng tài khoản Google (Firebase Auth + lưu profile cloud).
  Future<bool> signInWithGoogle() async {
    _setLoading(true);
    try {
      final credential = await _authService.signInWithGoogle();
      final user = credential.user;
      if (user != null) {
        final resolvedName = (user.displayName != null &&
                user.displayName!.trim().isNotEmpty)
            ? user.displayName!.trim()
            : (user.email?.split('@').first ?? 'Người dùng Google');
        if (user.email != null && user.email!.isNotEmpty) {
          unawaited(
            _saveLastGoogleAccount(
              name: resolvedName,
              email: user.email!,
              photoUrl: user.photoURL,
            ),
          );
        }
        try {
          await _syncService
              .saveUserProfile(
                uid: user.uid,
                email: user.email ?? '',
                displayName: resolvedName,
              )
              .timeout(const Duration(seconds: 5));
        } catch (e) {
          debugPrint('Bỏ qua lỗi lưu profile cloud khi đăng nhập Google: $e');
        }
      }
      _isLocalGuestMode = false;
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    _setLoading(true);
    try {
      final credential = await _authService.signUpWithEmail(
        email: email,
        password: password,
        displayName: displayName,
      );
      final user = credential.user;
      if (user != null) {
        try {
          await _syncService
              .saveUserProfile(
                uid: user.uid,
                email: user.email ?? email,
                displayName: displayName,
              )
              .timeout(const Duration(seconds: 5));
        } catch (e) {
          debugPrint('Bỏ qua lỗi lưu profile cloud khi đăng ký: $e');
        }
      }
      _isLocalGuestMode = false;
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Gửi email đặt lại mật khẩu. Trả về null nếu thành công, hoặc thông báo lỗi.
  Future<String?> sendPasswordResetEmail(String email) async {
    try {
      await _authService.sendPasswordResetEmail(email);
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  /// Đổi mật khẩu tài khoản hiện tại. Trả về null nếu thành công, hoặc thông báo lỗi.
  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _authService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> signOut() async {
    final uid = effectiveUserId;
    _isLocalGuestMode = false;
    _errorMessage = null;

    // Gỡ FCM token của thiết bị khỏi Backend để không nhận nhầm thông báo của tài khoản cũ
    unawaited(FcmService.instance.unregisterCurrentToken());

    // Đồng bộ nhanh dữ liệu chưa đẩy (tối đa 2 giây) và không bao giờ chặn đăng xuất nếu lỗi/offline.
    if (isFirebaseReady && uid != 'local_guest_user') {
      try {
        await _syncService
            .pushUnsyncedData(uid)
            .timeout(const Duration(seconds: 2));
      } catch (e) {
        debugPrint('Bỏ qua đồng bộ cloud trước khi đăng xuất: $e');
      }
    }

    try {
      await _authService.signOut().timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Lỗi khi gọi Firebase signOut: $e');
    }
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    if (value) _errorMessage = null;
    notifyListeners();
  }
}
