import '../repositories/auth_repository.dart';
import '../../../../core/core.dart';

class SendVerificationCodeUseCase {
  SendVerificationCodeUseCase({required AuthRepository authRepository})
      : _authRepository = authRepository;

  final AuthRepository _authRepository;

  /// Execute send verification code
  ///
  /// [email] User email
  ///
  /// Returns verification code result
  Future<VerificationCodeResult> execute(String email) async {
    try {
      Logger.info('SendVerificationCodeUseCase: Sending verification code');

      _validateInput(email);

      final result = await _authRepository.sendVerificationCode(email);
      Logger.info('SendVerificationCodeUseCase: Verification code sent successfully');
      return result;
    } catch (e) {
      Logger.error('SendVerificationCodeUseCase: Failed to send verification code', error: e);
      rethrow;
    }
  }

  void _validateInput(String email) {
    if (email.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Email cannot be empty',
      );
    }

    if (!_isValidEmail(email)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Invalid email format',
      );
    }
  }

  bool _isValidEmail(String email) {
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return emailRegex.hasMatch(email);
  }
}
