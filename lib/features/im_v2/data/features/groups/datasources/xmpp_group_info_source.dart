import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../infrastructure/database/app_database.dart'
    show Group, GroupsCompanion;
import '../../../infrastructure/database/daos/groups_dao.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'group_info_data_source.dart';
import 'group_info_dto.dart';

/// XMPP 群信息数据源
///
/// 纯 XMPP 模式：仅使用 Groups 表获取群信息
///
/// 数据来源：
/// - Groups 表（XMPP MUC 数据）
///
/// 特点：
/// - 包含 XMPP 特有字段（subject, description, isJoined, lastActiveAt）
/// - 不包含业务字段（classId, communityId, memberVersion）
///
/// 适用场景：
/// - xmpp 数据源模式
/// - 业务 API 不可用时的降级方案
class XmppGroupInfoSource implements GroupInfoDataSource {
  XmppGroupInfoSource({
    required GroupsDao groupsDao,
  }) : _groupsDao = groupsDao;

  final GroupsDao _groupsDao;

  static const String _tag = 'XmppGroupInfoSource';

  @override
  DataSourceMode get mode => DataSourceMode.xmpp;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  @override
  Future<GroupInfoDto?> getGroupInfo(String roomBareJid) async {
    final group = await _groupsDao.getGroup(roomBareJid);
    if (group == null) {
      return null;
    }
    return _fromGroup(group);
  }

  @override
  Stream<GroupInfoDto?> watchGroupInfo(String roomBareJid) {
    return _groupsDao.watchGroup(roomBareJid).map((group) {
      if (group == null) return null;
      return _fromGroup(group);
    });
  }

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  @override
  Future<Map<String, GroupInfoDto>> getGroupInfoBatch(List<String> roomBareJids) async {
    if (roomBareJids.isEmpty) return {};

    final result = <String, GroupInfoDto>{};

    // GroupsDao 没有批量查询方法，逐个查询
    for (final jid in roomBareJids) {
      final group = await _groupsDao.getGroup(jid);
      if (group != null) {
        result[jid] = _fromGroup(group);
      }
    }

    return result;
  }

  // ===========================================================================
  // 数据更新
  // ===========================================================================

  @override
  Future<void> saveGroupInfo(GroupInfoDto groupInfo) async {
    await _groupsDao.upsertGroup(GroupsCompanion(
      roomBareJid: Value(groupInfo.roomBareJid),
      name: groupInfo.name != null ? Value(groupInfo.name!) : const Value.absent(),
      subject: Value(groupInfo.subject),
      description: Value(groupInfo.description),
      isJoined: groupInfo.isJoined != null
          ? Value(groupInfo.isJoined!)
          : const Value.absent(),
      myRole: Value(groupInfo.myRole),
      lastActiveAt: groupInfo.lastActiveAt != null
          ? Value(groupInfo.lastActiveAt!)
          : const Value.absent(),
    ));
    imLog('保存 Group: ${groupInfo.roomBareJid}', tag: _tag);
  }

  @override
  Future<void> saveGroupInfoBatch(List<GroupInfoDto> groups) async {
    if (groups.isEmpty) return;

    // GroupsDao.insertGroups 使用 insertOrIgnore，不会更新已存在的记录
    // 这里改为逐个 upsert 以确保更新
    for (final g in groups) {
      await _groupsDao.upsertGroup(GroupsCompanion(
        roomBareJid: Value(g.roomBareJid),
        name: g.name != null ? Value(g.name!) : const Value.absent(),
        subject: Value(g.subject),
        description: Value(g.description),
        isJoined: g.isJoined != null ? Value(g.isJoined!) : const Value.absent(),
        myRole: Value(g.myRole),
        lastActiveAt: g.lastActiveAt != null
            ? Value(g.lastActiveAt!)
            : const Value.absent(),
      ));
    }
    imLog('批量保存 ${groups.length} 个 Group', tag: _tag);
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // GroupsDao 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 从 Group 转换为 GroupInfoDto
  GroupInfoDto _fromGroup(Group group) {
    return GroupInfoDto(
      roomBareJid: group.roomBareJid,
      name: group.name,
      subject: group.subject,
      description: group.description,
      avatarUrl: null, // Groups 表暂无头像字段
      memberCount: null, // Groups 表暂无成员数字段
      classId: null, // XMPP 模式无业务 ID
      communityId: null,
      communityName: null,
      memberVersion: null,
      myRole: group.myRole,
      status: null, // XMPP 模式无状态字段
      isJoined: group.isJoined,
      lastActiveAt: group.lastActiveAt,
    );
  }
}
