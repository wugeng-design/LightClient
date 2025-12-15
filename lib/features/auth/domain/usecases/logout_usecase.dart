import '../repositories/auth_repository.dart';

class LogoutUseCase {
  LogoutUseCase({required AuthRepository authRepository})
      : _authRepository = authRepository;

  final AuthRepository _authRepository;

  /// Execute user logout
  Future<void> execute() async {
    await _authRepository.logout();
  }

  /// Execute silent logout (only clear local data)
  Future<void> executeSilent() async {
    await _authRepository.clearAuthData();
  }
}
