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
        customMessage: 'Old password cannot be empty',
      );
    }

    if (newPassword.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'New password cannot be empty',
      );
    }

    if (oldPassword == newPassword) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'New password cannot be the same as old password',
      );
    }
  }

  void _validatePasswordStrength(String password) {
    if (password.length < 8) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Password must be at least 8 characters',
      );
    }

    if (password.length > 128) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Password cannot exceed 128 characters',
      );
    }

    if (!RegExp(r'[0-9]').hasMatch(password)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Password must contain at least one number',
      );
    }

    if (!RegExp(r'[a-zA-Z]').hasMatch(password)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Password must contain at least one letter',
      );
    }

    if (!RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(password)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Password must contain at least one special character',
      );
    }
  }
}
