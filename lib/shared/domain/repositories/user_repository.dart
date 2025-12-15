import '../entities/user.dart';

/// User repository interface
///
/// 用户信息相关操作
/// - 当前用户: 从 AuthState 获取，或通过 fetchCurrentUser 刷新
/// - 其他用户: 通过 API 获取 (POST /api/v1/users/batch)
abstract class UserRepository {
  /// 获取当前登录用户最新信息
  ///
  /// API: POST /api/v1/users/me
  /// 只返回用户显示信息（nickname, avatar, gender 等），不涉及 token
  /// 用于在 Profile 页刷新用户信息
  Future<User> fetchCurrentUser();

  /// 获取指定用户信息
  ///
  /// API: POST /api/v1/users/batch (复用批量接口)
  Future<User> getUserById(int userId);

  /// 批量获取用户信息
  ///
  /// API: POST /api/v1/users/batch
  /// 最多 50 个用户
  Future<List<User>> batchGetUsers(List<int> userIds);

  /// 更新当前用户信息
  ///
  /// API: POST /api/v1/users/me
  Future<User> updateCurrentUser({
    String? nickname,
    String? avatar,
  });
}
