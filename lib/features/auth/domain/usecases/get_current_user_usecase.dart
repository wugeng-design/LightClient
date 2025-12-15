import '../entities/auth_session.dart';
import '../repositories/auth_repository.dart';

class GetCurrentUserUseCase {
  GetCurrentUserUseCase({required AuthRepository authRepository})
      : _authRepository = authRepository;

  final AuthRepository _authRepository;

  /// Check if user is logged in
  Future<bool> isLoggedIn() async {
    return await _authRepository.isLoggedIn();
  }

  /// Get current authentication session
  ///
  /// Returns current session, or null if not logged in
  Future<AuthSession?> getCurrentSession() async {
    return await _authRepository.getCurrentSession();
  }
}
