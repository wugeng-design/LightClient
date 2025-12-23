import 'package:flutter_riverpod/flutter_riverpod.dart';

// Core infrastructure
import '../../../../core/core.dart';

// Data layer
import '../data/datasources/auth_remote_datasource.dart';
import '../data/datasources/auth_remote_datasource_impl.dart';

// Domain layer
import '../domain/repositories/auth_repository.dart';
import '../domain/usecases/login_usecase.dart';
import '../domain/usecases/logout_usecase.dart';
import '../domain/usecases/change_password_usecase.dart';
import '../domain/usecases/get_current_user_usecase.dart';
import '../domain/usecases/refresh_token_usecase.dart';
import '../domain/usecases/initialize_auth_usecase.dart';
import '../domain/usecases/send_verification_code_usecase.dart';
import '../domain/usecases/reset_password_usecase.dart';
import '../domain/usecases/delete_account_usecase.dart';

// Data layer
import '../data/repositories/auth_repository_impl.dart';

/// Auth remote datasource provider
final authRemoteDatasourceProvider = Provider<AuthRemoteDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return AuthRemoteDatasourceImpl(dio);
});

/// Auth repository provider
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final remoteDatasource = ref.watch(authRemoteDatasourceProvider);
  final secureStorage = ref.watch(secureStorageServiceProvider);
  return AuthRepositoryImpl(
    remoteDatasource: remoteDatasource,
    secureStorage: secureStorage,
  );
});

/// Auth use cases provider
final authUseCasesProvider = Provider<AuthUseCases>((ref) {
  final authRepository = ref.watch(authRepositoryProvider);
  return AuthUseCases(authRepository: authRepository);
});

/// Auth use cases container with lazy loading
class AuthUseCases {
  AuthUseCases({required AuthRepository authRepository})
      : _authRepository = authRepository;

  final AuthRepository _authRepository;

  LoginUseCase? _loginUseCase;
  LogoutUseCase? _logoutUseCase;
  ChangePasswordUseCase? _changePasswordUseCase;
  GetCurrentUserUseCase? _getCurrentUserUseCase;
  RefreshTokenUseCase? _refreshTokenUseCase;
  InitializeAuthUseCase? _initializeAuthUseCase;
  SendVerificationCodeUseCase? _sendVerificationCodeUseCase;
  ResetPasswordUseCase? _resetPasswordUseCase;
  DeleteAccountUseCase? _deleteAccountUseCase;

  InitializeAuthUseCase get initializeAuthUseCase {
    _initializeAuthUseCase ??= InitializeAuthUseCase(authRepository: _authRepository);
    return _initializeAuthUseCase!;
  }

  LoginUseCase get loginUseCase {
    _loginUseCase ??= LoginUseCase(authRepository: _authRepository);
    return _loginUseCase!;
  }

  LogoutUseCase get logoutUseCase {
    _logoutUseCase ??= LogoutUseCase(authRepository: _authRepository);
    return _logoutUseCase!;
  }

  ChangePasswordUseCase get changePasswordUseCase {
    _changePasswordUseCase ??= ChangePasswordUseCase(authRepository: _authRepository);
    return _changePasswordUseCase!;
  }

  GetCurrentUserUseCase get getCurrentUserUseCase {
    _getCurrentUserUseCase ??= GetCurrentUserUseCase(authRepository: _authRepository);
    return _getCurrentUserUseCase!;
  }

  RefreshTokenUseCase get refreshTokenUseCase {
    _refreshTokenUseCase ??= RefreshTokenUseCase(authRepository: _authRepository);
    return _refreshTokenUseCase!;
  }

  SendVerificationCodeUseCase get sendVerificationCodeUseCase {
    _sendVerificationCodeUseCase ??= SendVerificationCodeUseCase(authRepository: _authRepository);
    return _sendVerificationCodeUseCase!;
  }

  ResetPasswordUseCase get resetPasswordUseCase {
    _resetPasswordUseCase ??= ResetPasswordUseCase(authRepository: _authRepository);
    return _resetPasswordUseCase!;
  }

  DeleteAccountUseCase get deleteAccountUseCase {
    _deleteAccountUseCase ??= DeleteAccountUseCase(authRepository: _authRepository);
    return _deleteAccountUseCase!;
  }
}
