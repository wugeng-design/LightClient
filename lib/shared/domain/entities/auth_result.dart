import 'package:equatable/equatable.dart';

import 'user.dart';

/// Login result entity
class LoginResult extends Equatable {
  const LoginResult({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    this.bareJid,
    required this.user,
    required this.isFirstLogin,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn; // in seconds
  final String? bareJid; // 当前登录用户的 XMPP bareJid
  final User user;
  final bool isFirstLogin;

  @override
  List<Object?> get props => [
        accessToken,
        refreshToken,
        expiresIn,
        bareJid,
        user,
        isFirstLogin,
      ];
}

/// Token refresh result entity
class TokenRefreshResult extends Equatable {
  const TokenRefreshResult({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn; // in seconds

  @override
  List<Object?> get props => [accessToken, refreshToken, expiresIn];
}

/// Email verification code send result
class VerificationCodeResult extends Equatable {
  const VerificationCodeResult({
    required this.email,
    required this.expiresIn,
  });

  final String email; // masked email
  final int expiresIn; // in seconds

  @override
  List<Object?> get props => [email, expiresIn];
}

/// IM token result
class ImTokenResult extends Equatable {
  const ImTokenResult({
    required this.token,
  });

  final String token;

  @override
  List<Object?> get props => [token];
}
