/// 认证会话实体
///
/// 功能职责：
/// - 管理用户认证状态
/// - 处理令牌生命周期
/// - 提供会话验证逻辑
/// - 支持会话刷新和过期处理

import '../../../../shared/domain/entities/user.dart';

class AuthSession {
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final User user;
  final DateTime createdAt;
  final bool isFirstLogin;

  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.user,
    required this.createdAt,
    this.isFirstLogin = false,
  });

  /// 会话是否有效
  bool get isValid {
    return DateTime.now().isBefore(expiresAt) && user.active;
  }

  /// 会话是否即将过期（30分钟内）
  bool get isExpiringSoon {
    final now = DateTime.now();
    final thirtyMinutesFromNow = now.add(const Duration(minutes: 30));
    return expiresAt.isBefore(thirtyMinutesFromNow);
  }

  /// 会话剩余时间（秒）
  int get remainingSeconds {
    final now = DateTime.now();
    if (expiresAt.isBefore(now)) return 0;
    return expiresAt.difference(now).inSeconds;
  }

  /// 会话剩余时间（分钟）
  int get remainingMinutes {
    return (remainingSeconds / 60).ceil();
  }

  /// 是否需要刷新令牌
  bool get needsRefresh {
    return isExpiringSoon;
  }

  /// 复制会话信息
  AuthSession copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    User? user,
    DateTime? createdAt,
    bool? isFirstLogin,
  }) {
    return AuthSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      user: user ?? this.user,
      createdAt: createdAt ?? this.createdAt,
      isFirstLogin: isFirstLogin ?? this.isFirstLogin,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthSession && other.accessToken == accessToken;
  }

  @override
  int get hashCode => accessToken.hashCode;

  @override
  String toString() {
    return 'AuthSession(accessToken: ${accessToken.substring(0, 10)}..., expiresAt: $expiresAt, user: ${user.email})';
  }
}
