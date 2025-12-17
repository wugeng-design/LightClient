import '../models/member_info_dto.dart';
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
  /// 返回简化的用户信息列表（仅包含 id, bareJid, nickname, avatar, gender）
  ///
  /// 注意：此 API 返回的数据结构与 batchGetUsers 不同，
  /// 不包含 email, roles, active 等完整用户信息
  Future<List<MemberInfoDto>> batchGetUsersByJids(List<String> bareJids);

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
