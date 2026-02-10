import 'dart:convert';

import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../../../core/core.dart';
import '../datasources/auth_remote_datasource.dart';
import '../../../../shared/data/models/user_dto.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required AuthRemoteDatasource remoteDatasource,
    required SecureStorageService secureStorage,
  })  : _remoteDatasource = remoteDatasource,
        _secureStorage = secureStorage;

  final AuthRemoteDatasource _remoteDatasource;
  final SecureStorageService _secureStorage;

  // ===========================================================================
  // MVP 临时方案：存储用户密码用于 IM 登录
  // TODO: 服务器 IM Token 支持修复后移除此临时方案
  // ===========================================================================
  /// 用于存储用户密码的 SecureStorage key（仅供 IM 登录使用）
  static const String imAuthPasswordKey = 'im_auth_password';

  @override
  Future<AuthSession> login(String email, String password) async {
    try {
      Logger.info('AuthRepository: Starting login - email: $email');
      final loginResultDto = await _remoteDatasource.login(
        email: email,
        password: password,
      );
      final loginResult = loginResultDto.toEntity();

      final session = AuthSession(
        accessToken: loginResult.accessToken,
        refreshToken: loginResult.refreshToken,
        expiresAt: DateTime.now().add(Duration(seconds: loginResult.expiresIn)),
        user: loginResult.user,
        createdAt: DateTime.now(),
        isFirstLogin: loginResult.isFirstLogin,
      );

      await _saveSession(session);

      // MVP 临时方案：存储用户密码用于 IM 登录
      // TODO: 服务器 IM Token 支持修复后移除
      await _secureStorage.write(imAuthPasswordKey, password);

      Logger.info('AuthRepository: Login successful - user: ${loginResult.user.email}');

      return session;
    } catch (e) {
      Logger.error('AuthRepository: Login failed', error: e);
      rethrow;
    }
  }

  @override
  Future<void> logout() async {
    try {
      Logger.info('AuthRepository: Starting logout');
      await _remoteDatasource.logout();
    } catch (e) {
      Logger.warning('AuthRepository: Remote logout failed, clearing local data', error: e);
    } finally {
      await clearSession();
      Logger.info('AuthRepository: Logout completed');
    }
  }

  @override
  Future<void> changePassword(String oldPassword, String newPassword) async {
    try {
      await _remoteDatasource.changePassword(
        oldPassword: oldPassword,
        newPassword: newPassword,
      );
    } catch (e) {
      Logger.error('AuthRepository: Change password failed', error: e);
      rethrow;
    }
  }

  @override
  Future<AuthSession> refreshToken(String refreshToken) async {
    try {
      Logger.info('AuthRepository: Refreshing token');
      final tokenResultDto = await _remoteDatasource.refreshToken(
        refreshToken: refreshToken,
      );
      final tokenResult = tokenResultDto.toEntity();

      // Get current session to preserve user info
      final currentSession = await getCurrentSession();
      if (currentSession == null) {
        throw Exception('No current session found');
      }

      final session = AuthSession(
        accessToken: tokenResult.accessToken,
        refreshToken: tokenResult.refreshToken,
        expiresAt: DateTime.now().add(Duration(seconds: tokenResult.expiresIn)),
        user: currentSession.user,
        createdAt: DateTime.now(),
      );

      await _saveSession(session);
      Logger.info('AuthRepository: Token refresh successful');

      return session;
    } catch (e) {
      Logger.error('AuthRepository: Token refresh failed', error: e);
      rethrow;
    }
  }

  @override
  Future<bool> isLoggedIn() async {
    final session = await getCurrentSession();
    return session != null && session.isValid;
  }

  @override
  Future<AuthSession?> getCurrentSession() async {
    try {
      final accessToken = await _secureStorage.read('auth_access_token');
      final refreshToken = await _secureStorage.read('auth_refresh_token');
      final expiresAtStr = await _secureStorage.read('auth_expires_at');
      final createdAtStr = await _secureStorage.read('auth_created_at');
      final userInfoStr = await _secureStorage.read('user_info');

      if (accessToken == null ||
          refreshToken == null ||
          expiresAtStr == null ||
          createdAtStr == null ||
          userInfoStr == null) {
        return null;
      }

      final userData = jsonDecode(userInfoStr) as Map<String, dynamic>;
      final userDto = UserDto.fromJson(userData);
      final user = userDto.toEntity();

      final session = AuthSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(int.parse(expiresAtStr)),
        user: user,
        createdAt: DateTime.fromMillisecondsSinceEpoch(int.parse(createdAtStr)),
      );

      // 注意：即使 session 过期也返回，让 InitializeAuthUseCase 决定是否刷新
      // 不在这里清除数据，避免阻断 refresh token 流程
      return session;
    } catch (e) {
      // 读取异常时记录日志，但不清除 session
      // 可能是 SecureStorage 暂时不可用（如 iOS 冷启动时 Keychain 未就绪）
      Logger.warning('AuthRepository: 读取 session 失败', error: e);
      return null;
    }
  }

  @override
  Future<void> clearAuthData() async {
    await clearSession();
  }

  @override
  Future<void> clearSession() async {
    await _secureStorage.delete('auth_access_token');
    await _secureStorage.delete('auth_refresh_token');
    await _secureStorage.delete('auth_expires_at');
    await _secureStorage.delete('auth_created_at');
    await _secureStorage.delete('user_info');

    // MVP 临时方案：清除存储的 IM 登录密码
    // TODO: 服务器 IM Token 支持修复后移除
    await _secureStorage.delete(imAuthPasswordKey);
  }

  Future<void> _saveSession(AuthSession session) async {
    final userDto = UserDto(
      id: session.user.id,
      bareJid: session.user.bareJid,
      email: session.user.email,
      nickname: session.user.nickname,
      avatar: session.user.avatar,
      gender: session.user.gender.value,
      roles: session.user.roles.map((e) => e.value).toList(),
      active: session.user.active,
    );

    await _secureStorage.write('auth_access_token', session.accessToken);
    await _secureStorage.write('auth_refresh_token', session.refreshToken);
    await _secureStorage.write('auth_expires_at', session.expiresAt.millisecondsSinceEpoch.toString());
    await _secureStorage.write('auth_created_at', session.createdAt.millisecondsSinceEpoch.toString());
    await _secureStorage.write('user_info', jsonEncode(userDto.toJson()));
  }

  @override
  Future<VerificationCodeResult> sendVerificationCode(String email) async {
    try {
      final resultDto = await _remoteDatasource.sendVerificationCode(email: email);
      return resultDto.toEntity();
    } catch (e) {
      Logger.error('AuthRepository: Send verification code failed', error: e);
      rethrow;
    }
  }

  @override
  Future<void> resetPassword(String email, String verificationCode, String newPassword) async {
    try {
      await _remoteDatasource.resetPassword(
        email: email,
        verificationCode: verificationCode,
        newPassword: newPassword,
      );
    } catch (e) {
      Logger.error('AuthRepository: Reset password failed', error: e);
      rethrow;
    }
  }

  @override
  Future<void> deleteAccount() async {
    try {
      Logger.info('AuthRepository: Starting account deletion');
      await _remoteDatasource.deleteAccount();
      Logger.info('AuthRepository: Account deleted successfully, clearing local data');
    } catch (e) {
      Logger.error('AuthRepository: Delete account failed', error: e);
      rethrow;
    } finally {
      // 清除本地数据（无论删除成功与否）
      await clearSession();
      Logger.info('AuthRepository: Account deletion completed');
    }
  }
}
