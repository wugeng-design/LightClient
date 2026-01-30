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
      throw AppError.fromCode(BusinessErrorCodes.authOldPasswordEmpty);
    }

    if (newPassword.isEmpty) {
      throw AppError.fromCode(BusinessErrorCodes.authNewPasswordEmpty);
    }

    if (oldPassword == newPassword) {
      throw AppError.fromCode(BusinessErrorCodes.authPasswordSameAsOld);
    }
  }

  void _validatePasswordStrength(String password) {
    if (password.length < 8) {
      throw AppError.fromCode(BusinessErrorCodes.authPasswordTooShort);
    }

    if (password.length > 128) {
      throw AppError.fromCode(BusinessErrorCodes.authPasswordTooLong);
    }

    if (!RegExp(r'[0-9]').hasMatch(password)) {
      throw AppError.fromCode(BusinessErrorCodes.authPasswordNeedNumber);
    }

    if (!RegExp(r'[a-zA-Z]').hasMatch(password)) {
      throw AppError.fromCode(BusinessErrorCodes.authPasswordNeedLetter);
    }

    if (!RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(password)) {
      throw AppError.fromCode(BusinessErrorCodes.authPasswordNeedSpecial);
    }
  }
}
