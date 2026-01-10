import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../infrastructure/database/app_database.dart'
    show ApiGroup, ApiGroupsCompanion;
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'group_info_data_source.dart';
import 'group_info_dto.dart';

/// API 群信息数据源
///
/// API 增量模式：仅使用 ApiGroups 表获取群信息
///
/// 数据来源：
/// - ApiGroups 表（业务 API 数据）
///
/// 特点：
/// - 无 Groups 兜底，未命中则返回 null
/// - 包含完整业务字段（classId, communityId, memberVersion）
/// - 不包含 XMPP 字段（subject, description, isJoined, lastActiveAt）
///
/// 适用场景：
/// - apiIncremental 数据源模式
/// - 完全依赖业务 API 的场景
class ApiGroupInfoSource implements GroupInfoDataSource {
  ApiGroupInfoSource({
    required ApiGroupsDao apiGroupsDao,
  }) : _apiGroupsDao = apiGroupsDao;

  final ApiGroupsDao _apiGroupsDao;

  static const String _tag = 'ApiGroupInfoSource';

  @override
  DataSourceMode get mode => DataSourceMode.apiIncremental;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  @override
  Future<GroupInfoDto?> getGroupInfo(String roomBareJid) async {
    final apiGroup = await _apiGroupsDao.getGroup(roomBareJid);
    if (apiGroup == null) {
      return null;
    }
    return _fromApiGroup(apiGroup);
  }

  @override
  Stream<GroupInfoDto?> watchGroupInfo(String roomBareJid) {
    return _apiGroupsDao.watchGroup(roomBareJid).map((apiGroup) {
      if (apiGroup == null) return null;
      return _fromApiGroup(apiGroup);
    });
  }

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  @override
  Future<Map<String, GroupInfoDto>> getGroupInfoBatch(List<String> roomBareJids) async {
    if (roomBareJids.isEmpty) return {};

    final result = <String, GroupInfoDto>{};

    // ApiGroupsDao 没有批量查询方法，逐个查询
    for (final jid in roomBareJids) {
      final apiGroup = await _apiGroupsDao.getGroup(jid);
      if (apiGroup != null) {
        result[jid] = _fromApiGroup(apiGroup);
      }
    }

    return result;
  }

  // ===========================================================================
  // 数据更新
  // ===========================================================================

  @override
  Future<void> saveGroupInfo(GroupInfoDto groupInfo) async {
    await _apiGroupsDao.upsertGroup(ApiGroupsCompanion(
      roomBareJid: Value(groupInfo.roomBareJid),
      title: Value(groupInfo.name ?? ''),
      classId: groupInfo.classId != null
          ? Value(groupInfo.classId!)
          : const Value.absent(),
      communityId: Value(groupInfo.communityId),
      communityName: Value(groupInfo.communityName),
      memberVersion: groupInfo.memberVersion != null
          ? Value(groupInfo.memberVersion!)
          : const Value.absent(),
      myBusinessRole: groupInfo.myRole != null
          ? Value(groupInfo.myRole!)
          : const Value.absent(),
      status: groupInfo.status != null
          ? Value(groupInfo.status!)
          : const Value.absent(),
    ));
    imLog('保存 ApiGroup: ${groupInfo.roomBareJid}', tag: _tag);
  }

  @override
  Future<void> saveGroupInfoBatch(List<GroupInfoDto> groups) async {
    if (groups.isEmpty) return;

    // 使用 syncGroups 进行批量更新
    final companions = groups.map((g) => ApiGroupsCompanion(
      roomBareJid: Value(g.roomBareJid),
      title: Value(g.name ?? ''),
      classId: g.classId != null ? Value(g.classId!) : const Value.absent(),
      communityId: Value(g.communityId),
      communityName: Value(g.communityName),
      memberVersion: g.memberVersion != null
          ? Value(g.memberVersion!)
          : const Value.absent(),
      myBusinessRole: g.myRole != null ? Value(g.myRole!) : const Value.absent(),
      status: g.status != null ? Value(g.status!) : const Value.absent(),
    )).toList();

    await _apiGroupsDao.syncGroups(companions);
    imLog('批量保存 ${groups.length} 个 ApiGroup', tag: _tag);
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // ApiGroupsDao 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 从 ApiGroup 转换为 GroupInfoDto
  GroupInfoDto _fromApiGroup(ApiGroup apiGroup) {
    return GroupInfoDto(
      roomBareJid: apiGroup.roomBareJid,
      name: apiGroup.title,
      subject: null, // ApiGroups 表无主题字段
      description: null, // ApiGroups 表无描述字段
      avatarUrl: null, // ApiGroups 表暂无头像字段
      memberCount: null, // ApiGroups 表暂无成员数字段
      classId: apiGroup.classId,
      communityId: apiGroup.communityId,
      communityName: apiGroup.communityName,
      memberVersion: apiGroup.memberVersion,
      myRole: apiGroup.myBusinessRole,
      status: apiGroup.status,
      isJoined: null, // API 模式无加入状态字段
      lastActiveAt: null, // API 模式无最后活跃时间
    );
  }
}
