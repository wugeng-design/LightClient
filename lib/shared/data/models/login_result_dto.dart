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
    required this.user,
    required this.isFirstLogin,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final UserDto user;
  final bool isFirstLogin;

  factory LoginResultDto.fromJson(Map<String, dynamic> json) =>
      _$LoginResultDtoFromJson(json);

  Map<String, dynamic> toJson() => _$LoginResultDtoToJson(this);

  LoginResult toEntity() {
    return LoginResult(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresIn: expiresIn,
      bareJid: user.bareJid,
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
