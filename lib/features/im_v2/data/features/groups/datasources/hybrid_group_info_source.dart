import 'dart:async';

import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../infrastructure/database/app_database.dart'
    show ApiGroup, ApiGroupsCompanion, Group, GroupsCompanion;
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/groups_dao.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'group_info_data_source.dart';
import 'group_info_dto.dart';

/// 混合群信息数据源
///
/// ClassId + XMPP 混合模式：ApiGroups 优先，Groups 兜底
///
/// 数据来源（优先级）：
/// 1. ApiGroups 表（业务 API 数据）
/// 2. Groups 表（XMPP MUC 数据）兜底
///
/// 显示名称优先级：
/// - ApiGroups.title > Groups.name
///
/// 字段合并策略：
/// - 业务字段（classId, communityId 等）：仅从 ApiGroups 获取
/// - XMPP 字段（subject, description 等）：仅从 Groups 获取
/// - 共有字段（name, myRole）：ApiGroups 优先
///
/// 适用场景：
/// - hybridClassId 数据源模式（当前默认）
/// - 需要业务数据但也保留 XMPP 兜底能力的场景
class HybridGroupInfoSource implements GroupInfoDataSource {
  HybridGroupInfoSource({
    required ApiGroupsDao apiGroupsDao,
    required GroupsDao groupsDao,
  })  : _apiGroupsDao = apiGroupsDao,
        _groupsDao = groupsDao;

  final ApiGroupsDao _apiGroupsDao;
  final GroupsDao _groupsDao;

  static const String _tag = 'HybridGroupInfoSource';

  @override
  DataSourceMode get mode => DataSourceMode.hybridClassId;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  @override
  Future<GroupInfoDto?> getGroupInfo(String roomBareJid) async {
    // 1. 先查 ApiGroups
    final apiGroup = await _apiGroupsDao.getGroup(roomBareJid);
    if (apiGroup != null) {
      // 2. 同时获取 Groups 数据以补充 XMPP 字段
      final group = await _groupsDao.getGroup(roomBareJid);
      return _mergeGroupInfo(apiGroup, group);
    }

    // 3. ApiGroups 未命中，查 Groups 兜底
    final group = await _groupsDao.getGroup(roomBareJid);
    if (group != null) {
      return _fromGroup(group);
    }

    return null;
  }

  @override
  Stream<GroupInfoDto?> watchGroupInfo(String roomBareJid) {
    // 合并两个数据流：ApiGroups 优先，Groups 兜底
    // 使用 StreamController 手动合并，避免依赖 rxdart
    late StreamController<GroupInfoDto?> controller;
    StreamSubscription<ApiGroup?>? apiSub;
    StreamSubscription<Group?>? groupSub;

    ApiGroup? latestApiGroup;
    Group? latestGroup;

    void emitCombined() {
      GroupInfoDto? result;
      if (latestApiGroup != null) {
        // ApiGroups 有数据：合并 XMPP 字段
        result = _mergeGroupInfo(latestApiGroup!, latestGroup);
      } else if (latestGroup != null) {
        // 仅 Groups 有数据：兜底
        result = _fromGroup(latestGroup!);
      }
      controller.add(result);
    }

    controller = StreamController<GroupInfoDto?>.broadcast(
      onListen: () {
        apiSub = _apiGroupsDao.watchGroup(roomBareJid).listen((apiGroup) {
          latestApiGroup = apiGroup;
          emitCombined();
        });
        groupSub = _groupsDao.watchGroup(roomBareJid).listen((group) {
          latestGroup = group;
          emitCombined();
        });
      },
      onCancel: () {
        apiSub?.cancel();
        groupSub?.cancel();
      },
    );

    return controller.stream;
  }

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  @override
  Future<Map<String, GroupInfoDto>> getGroupInfoBatch(List<String> roomBareJids) async {
    if (roomBareJids.isEmpty) return {};

    final result = <String, GroupInfoDto>{};

    // 逐个查询（没有批量方法）
    for (final jid in roomBareJids) {
      final apiGroup = await _apiGroupsDao.getGroup(jid);
      final group = await _groupsDao.getGroup(jid);

      if (apiGroup != null) {
        // ApiGroups 有数据：合并 XMPP 字段
        result[jid] = _mergeGroupInfo(apiGroup, group);
      } else if (group != null) {
        // 仅 Groups 有数据：兜底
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
    // Hybrid 模式：同时保存到两个表
    // ApiGroups 保存业务数据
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

    // Groups 保存 XMPP 数据（用于降级场景）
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

    imLog('保存群信息（ApiGroups + Groups）: ${groupInfo.roomBareJid}', tag: _tag);
  }

  @override
  Future<void> saveGroupInfoBatch(List<GroupInfoDto> groups) async {
    if (groups.isEmpty) return;

    // 批量保存到 ApiGroups
    final apiGroups = groups.map((g) => ApiGroupsCompanion(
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
    await _apiGroupsDao.syncGroups(apiGroups);

    // 批量保存到 Groups（逐个 upsert）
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

    imLog('批量保存 ${groups.length} 个群信息（ApiGroups + Groups）', tag: _tag);
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // DAOs 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 合并 ApiGroup 和 Group 数据
  ///
  /// 业务字段从 ApiGroup 获取，XMPP 字段从 Group 获取
  GroupInfoDto _mergeGroupInfo(ApiGroup apiGroup, Group? group) {
    return GroupInfoDto(
      roomBareJid: apiGroup.roomBareJid,
      // 名称：ApiGroups.title 优先
      name: apiGroup.title.isNotEmpty ? apiGroup.title : group?.name,
      // XMPP 字段：仅从 Group 获取
      subject: group?.subject,
      description: group?.description,
      avatarUrl: null, // 暂无头像字段
      memberCount: null, // 暂无成员数字段
      // 业务字段：仅从 ApiGroup 获取
      classId: apiGroup.classId,
      communityId: apiGroup.communityId,
      communityName: apiGroup.communityName,
      memberVersion: apiGroup.memberVersion,
      // 角色：ApiGroups.myBusinessRole 优先
      myRole: apiGroup.myBusinessRole,
      status: apiGroup.status,
      // XMPP 字段：仅从 Group 获取
      isJoined: group?.isJoined,
      lastActiveAt: group?.lastActiveAt,
    );
  }

  /// 从 Group 转换为 GroupInfoDto（兜底场景）
  GroupInfoDto _fromGroup(Group group) {
    return GroupInfoDto(
      roomBareJid: group.roomBareJid,
      name: group.name,
      subject: group.subject,
      description: group.description,
      avatarUrl: null,
      memberCount: null,
      classId: null, // Groups 无业务 ID
      communityId: null,
      communityName: null,
      memberVersion: null,
      myRole: group.myRole,
      status: null,
      isJoined: group.isJoined,
      lastActiveAt: group.lastActiveAt,
    );
  }
}
