import '../../../../shared/data/models/login_result_dto.dart';

/// Authentication remote datasource interface
abstract class AuthRemoteDatasource {
  /// Login with email and password
  Future<LoginResultDto> login({
    required String email,
    required String password,
  });

  /// Refresh access token
  Future<TokenRefreshResultDto> refreshToken({
    required String refreshToken,
  });

  /// Change password
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  });

  /// Send verification code to email
  Future<VerificationCodeResultDto> sendVerificationCode({
    required String email,
  });

  /// Reset password
  Future<void> resetPassword({
    required String email,
    required String verificationCode,
    required String newPassword,
  });

  /// Logout
  Future<void> logout();

  /// Get IM login token
  Future<ImTokenResultDto> getImToken();

  /// Delete account
  Future<void> deleteAccount();
}
