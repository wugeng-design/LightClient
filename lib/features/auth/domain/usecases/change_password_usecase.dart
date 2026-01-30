import '../repositories/auth_repository.dart';
import '../../../../core/core.dart';

class ChangePasswordUseCase {
  ChangePasswordUseCase({required AuthRepository authRepository})
      : _authRepository = authRepository;

  final AuthRepository _authRepository;

  /// Execute password change
  ///
  /// [oldPassword] Old password
  /// [newPassword] New password
  Future<void> execute(String oldPassword, String newPassword) async {
    _validateInput(oldPassword, newPassword);
    _validatePasswordStrength(newPassword);

    await _authRepository.changePassword(oldPassword, newPassword);
  }

  void _validateInput(String oldPassword, String newPassword) {
    if (oldPassword.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '请输入旧密码',
      );
    }

    if (newPassword.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '请输入新密码',
      );
    }

    if (oldPassword == newPassword) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '新密码不能与旧密码相同',
      );
    }
  }

  void _validatePasswordStrength(String password) {
    if (password.length < 8) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '密码长度至少8位',
      );
    }

    if (password.length > 128) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '密码长度不能超过128位',
      );
    }

    if (!RegExp(r'[0-9]').hasMatch(password)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '密码必须包含数字',
      );
    }

    if (!RegExp(r'[a-zA-Z]').hasMatch(password)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '密码必须包含字母',
      );
    }

    if (!RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(password)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: '密码必须包含特殊字符',
      );
    }
  }
}
