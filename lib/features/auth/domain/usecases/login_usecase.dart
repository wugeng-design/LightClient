import '../entities/auth_session.dart';
import '../repositories/auth_repository.dart';
import '../../../../core/core.dart';

class LoginUseCase {
  LoginUseCase({required AuthRepository authRepository})
      : _authRepository = authRepository;

  final AuthRepository _authRepository;

  /// Execute user login
  ///
  /// [email] User email
  /// [password] User password
  ///
  /// Returns authentication session
  Future<AuthSession> execute(String email, String password) async {
    _validateInput(email, password);

    final session = await _authRepository.login(email, password);

    if (!session.isValid) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Login session is invalid',
      );
    }

    return session;
  }

  void _validateInput(String email, String password) {
    if (email.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Email cannot be empty',
      );
    }

    if (password.isEmpty) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Password cannot be empty',
      );
    }

    if (!_isValidEmail(email)) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Invalid email format',
      );
    }

    if (password.length < 6) {
      throw AppError.fromCode(
        BusinessErrorCodes.authInvalidCredentials,
        customMessage: 'Password must be at least 6 characters',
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
