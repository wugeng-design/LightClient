import '../models/user_dto.dart';

/// User remote datasource interface
///
/// 用户信息远程数据源
/// API: POST /api/v1/users/batch, POST /api/v1/users/me
abstract class UserRemoteDatasource {
  /// 获取当前登录用户信息
  ///
  /// API: POST /api/v1/users/me
  /// 只返回用户显示信息（nickname, avatar, gender 等），不涉及 token
  Future<UserDto> getCurrentUser();

  /// 批量获取用户信息（通过 UID）
  ///
  /// API: POST /api/v1/users/batch
  /// [userIds] 用户 ID 列表，最多 50 个
  /// 返回用户 DTO 列表
  Future<List<UserDto>> batchGetUsers(List<int> userIds);

  /// 批量获取用户信息（通过 bareJid）
  ///
  /// API: POST /api/v1/users/batch-jid
  /// [bareJids] bareJid 列表，最多 50 个
  /// 返回用户 DTO 列表
  Future<List<UserDto>> batchGetUsersByJids(List<String> bareJids);

  /// 获取单个用户信息
  ///
  /// API: POST /api/v1/users/batch
  /// 请求体: {"userIds": [userId]}
  /// [userId] 用户 ID
  Future<UserDto> getUserById(int userId);

  /// 更新当前用户信息
  ///
  /// API: POST /api/v1/users/me
  /// 返回更新后的用户信息
  Future<UserDto> updateCurrentUser({
    String? nickname,
    String? avatar,
  });
}
