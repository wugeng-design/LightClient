import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../infrastructure/database/app_database.dart'
    show ApiUser, ApiUsersCompanion;
import '../../../infrastructure/database/daos/api_users_dao.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'user_info_data_source.dart';
import 'user_info_dto.dart';

/// API 用户信息数据源
///
/// API 增量模式：仅使用 ApiUsers 表获取用户信息
///
/// 数据来源：
/// - ApiUsers 表（业务 API 数据）
///
/// 特点：
/// - 无 VCards 兜底，未命中则返回 null
/// - 包含完整业务字段（userId, role, gender）
///
/// 适用场景：
/// - apiIncremental 数据源模式
/// - 完全依赖业务 API 的场景
class ApiUserInfoSource implements UserInfoDataSource {
  ApiUserInfoSource({
    required ApiUsersDao apiUsersDao,
  }) : _apiUsersDao = apiUsersDao;

  final ApiUsersDao _apiUsersDao;

  static const String _tag = 'ApiUserInfoSource';

  @override
  DataSourceMode get mode => DataSourceMode.apiIncremental;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  @override
  Future<UserInfoDto?> getUserInfo(String bareJid) async {
    final apiUser = await _apiUsersDao.getByBareJid(bareJid);
    if (apiUser == null) {
      return null;
    }
    return _fromApiUser(apiUser);
  }

  @override
  Stream<UserInfoDto?> watchUserInfo(String bareJid) {
    return _apiUsersDao.watchByBareJid(bareJid).map((apiUser) {
      if (apiUser == null) return null;
      return _fromApiUser(apiUser);
    });
  }

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  @override
  Future<Map<String, UserInfoDto>> getUserInfoBatch(List<String> bareJids) async {
    if (bareJids.isEmpty) return {};

    final apiUsers = await _apiUsersDao.getByJids(bareJids);
    final result = <String, UserInfoDto>{};

    for (final entry in apiUsers.entries) {
      result[entry.key] = _fromApiUser(entry.value);
    }

    return result;
  }

  // ===========================================================================
  // 数据更新
  // ===========================================================================

  @override
  Future<void> saveUserInfo(UserInfoDto userInfo) async {
    await _apiUsersDao.upsert(ApiUsersCompanion(
      bareJid: Value(userInfo.bareJid),
      uid: userInfo.userId != null ? Value(userInfo.userId) : const Value.absent(),
      name: Value(userInfo.displayName),
      avatar: Value(userInfo.avatarUrl),
      role: Value(userInfo.role),
      gender: Value(userInfo.gender),
    ));
    imLog('保存 ApiUser: ${userInfo.bareJid}', tag: _tag);
  }

  @override
  Future<void> saveUserInfoBatch(List<UserInfoDto> users) async {
    if (users.isEmpty) return;

    final apiUsers = users.map((u) => ApiUsersCompanion(
      bareJid: Value(u.bareJid),
      uid: u.userId != null ? Value(u.userId) : const Value.absent(),
      name: Value(u.displayName),
      avatar: Value(u.avatarUrl),
      role: Value(u.role),
      gender: Value(u.gender),
    )).toList();

    await _apiUsersDao.batchUpsert(apiUsers);
    imLog('批量保存 ${users.length} 个 ApiUser', tag: _tag);
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // ApiUsersDao 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 从 ApiUser 转换为 UserInfoDto
  UserInfoDto _fromApiUser(ApiUser apiUser) {
    return UserInfoDto(
      bareJid: apiUser.bareJid,
      userId: apiUser.uid,
      displayName: apiUser.name,
      avatarUrl: apiUser.avatar,
      phone: null, // ApiUsers 表当前不包含手机号
      role: apiUser.role,
      gender: apiUser.gender,
    );
  }
}
