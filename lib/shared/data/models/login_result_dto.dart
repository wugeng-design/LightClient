import 'package:json_annotation/json_annotation.dart';

import '../../domain/entities/auth_result.dart';
import 'user_dto.dart';

part 'login_result_dto.g.dart';

@JsonSerializable()
class LoginResultDto {
  const LoginResultDto({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    this.bareJid,
    required this.user,
    required this.isFirstLogin,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final String? bareJid; // 当前登录用户的 XMPP bareJid
  final UserDto user;
  final bool isFirstLogin;

  factory LoginResultDto.fromJson(Map<String, dynamic> json) =>
      _$LoginResultDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LoginResultDtoToJson(this);

  LoginResult toEntity() {
    // TODO: 后端应下发 bareJid，待后端实现后移除此检查
    assert(() {
      if (bareJid == null || bareJid!.isEmpty) {
        print('[LoginResultDto] ⚠️ bareJid is null/empty for user.id=${user.id}');
      }
      return true;
    }());
    return LoginResult(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresIn: expiresIn,
      bareJid: bareJid,
      user: user.toEntity(),
      isFirstLogin: isFirstLogin,
    );
  }
}

@JsonSerializable()
class TokenRefreshResultDto {
  const TokenRefreshResultDto({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn;

  factory TokenRefreshResultDto.fromJson(Map<String, dynamic> json) =>
      _$TokenRefreshResultDtoFromJson(json);

  Map<String, dynamic> toJson() => _$TokenRefreshResultDtoToJson(this);

  TokenRefreshResult toEntity() => TokenRefreshResult(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresIn: expiresIn,
      );
}

@JsonSerializable()
class VerificationCodeResultDto {
  const VerificationCodeResultDto({
    required this.email,
    required this.expiresIn,
  });

  final String email;
  final int expiresIn;

  factory VerificationCodeResultDto.fromJson(Map<String, dynamic> json) =>
      _$VerificationCodeResultDtoFromJson(json);

  Map<String, dynamic> toJson() => _$VerificationCodeResultDtoToJson(this);

  VerificationCodeResult toEntity() => VerificationCodeResult(
        email: email,
        expiresIn: expiresIn,
      );
}

@JsonSerializable()
class ImTokenResultDto {
  const ImTokenResultDto({
    required this.token,
  });

  final String token;

  factory ImTokenResultDto.fromJson(Map<String, dynamic> json) =>
      _$ImTokenResultDtoFromJson(json);

  Map<String, dynamic> toJson() => _$ImTokenResultDtoToJson(this);

  ImTokenResult toEntity() => ImTokenResult(token: token);
}
