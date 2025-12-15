import '../../../../shared/domain/entities/user.dart';

/// Auth status enum
enum AuthStatus { unauthenticated, authenticated, loading }

/// Auth state data class
///
/// 认证状态，包含用户信息、令牌、过期时间等。
///
/// 使用方式：
/// ```dart
/// final authState = ref.watch(authProvider);
/// if (authState.isAuthenticated) {
///   print('User: ${authState.user?.email}');
/// }
/// ```
class AuthState {
  const AuthState({
    required this.status,
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.user,
    this.error,
    this.isOperationLoading = false,
    this.isFirstLogin = false,
  });

  final AuthStatus status;
  final String? accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final User? user;
  final String? error;

  /// 操作级别 loading（修改密码等操作）
  /// 不会触发全局路由切换，仅供 UI 显示局部 loading
  final bool isOperationLoading;

  /// 是否为首次登录（需要强制修改密码）
  final bool isFirstLogin;

  // ===========================================================================
  // 状态查询
  // ===========================================================================

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isLoading => status == AuthStatus.loading;
  bool get isUnauthenticated => status == AuthStatus.unauthenticated;

  // ===========================================================================
  // Token 状态
  // ===========================================================================

  /// Token 是否即将过期（动态阈值：剩余时间的 10%，clamp 到 3-12 分钟）
  bool get isTokenExpiringSoon {
    if (expiresAt == null) return false;
    final now = DateTime.now();
    if (now.isAfter(expiresAt!)) return true;

    final remainingMinutes = expiresAt!.difference(now).inMinutes;
    final threshold = (remainingMinutes * 0.1).ceil().clamp(3, 12);
    return remainingMinutes <= threshold;
  }

  /// Token 是否已过期
  bool get isTokenExpired {
    if (expiresAt == null) return true;
    return DateTime.now().isAfter(expiresAt!);
  }

  // ===========================================================================
  // 复制方法
  // ===========================================================================

  AuthState copyWith({
    AuthStatus? status,
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    User? user,
    String? error,
    bool? isOperationLoading,
    bool? isFirstLogin,
  }) {
    return AuthState(
      status: status ?? this.status,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      user: user ?? this.user,
      error: error ?? this.error,
      isOperationLoading: isOperationLoading ?? this.isOperationLoading,
      isFirstLogin: isFirstLogin ?? this.isFirstLogin,
    );
  }

  @override
  String toString() {
    return 'AuthState(status: $status, user: ${user?.email}, '
        'isOperationLoading: $isOperationLoading, isFirstLogin: $isFirstLogin, error: $error)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthState &&
        other.status == status &&
        other.accessToken == accessToken &&
        other.refreshToken == refreshToken &&
        other.expiresAt == expiresAt &&
        other.user == user &&
        other.error == error &&
        other.isOperationLoading == isOperationLoading &&
        other.isFirstLogin == isFirstLogin;
  }

  @override
  int get hashCode {
    return Object.hash(
      status,
      accessToken,
      refreshToken,
      expiresAt,
      user,
      error,
      isOperationLoading,
      isFirstLogin,
    );
  }
}
