import 'package:whixp/whixp.dart' show MucAffiliation;

import '../../core/utils/jid_helper.dart';
import '../../core/logging/im_logger.dart';
import '../../domain/entities/group.dart';
import '../../domain/entities/group_member.dart';
import '../../domain/repositories/group_repository.dart';
import '../module/send_coordinator.dart';
import '../infrastructure/database/daos/api_groups_dao.dart';
import '../infrastructure/database/daos/groups_dao.dart';
import '../mappers/group_mapper.dart';

/// 群组仓库实现
///
/// 使用 Drift 数据库实现群组数据访问
/// 依赖: GroupsDao (数据访问), GroupMapper (数据映射)
///
/// Phase 13: 群聊功能
/// Phase 13.2.4: XMPP MUC 协议实现
///
/// 注意：
/// - 本地数据操作直接调用 DAO
/// - XMPP MUC 操作通过 SendCoordinator
class GroupRepositoryImpl implements GroupRepository {
  final GroupsDao _dao;
  final ApiGroupsDao _apiGroupsDao;
  final SendCoordinator _sendCoordinator;

  /// MUC 服务域名（从 ImSession.mucDomain 获取）
  final String _mucDomain;

  /// 当前用户昵称（从 ImSession.nickname 获取）
  ///
  /// ⚠️ 不要从 JID 提取 localpart 作为昵称！
  final String _currentUserNickname;

  /// 当前用户 bare JID（用于成员 JID 标识）
  final String _currentUserBareJid;

  GroupRepositoryImpl(
    this._dao, {
    required ApiGroupsDao apiGroupsDao,
    required SendCoordinator sendCoordinator,
    required String mucDomain,
    required String currentUserNickname,
    required String currentUserBareJid,
  })  : _apiGroupsDao = apiGroupsDao,
        _sendCoordinator = sendCoordinator,
        _mucDomain = mucDomain,
        _currentUserNickname = currentUserNickname,
        _currentUserBareJid = currentUserBareJid;

  // ============ 群组查询 ============

  @override
  Stream<List<ImGroup>> watchJoinedGroups() {
    return _dao.watchJoinedGroups().asyncMap((dbGroupList) async {
      // 为每个群组获取成员数量
      final groups = <ImGroup>[];
      try {
        for (final dbGroup in dbGroupList) {
          final memberCount = await _dao.getGroupMemberCount(dbGroup.roomBareJid);
          groups.add(GroupMapper.toDomain(dbGroup, memberCount: memberCount));
        }
      } catch (e) {
        // 数据库关闭错误：静默处理，等待 Provider 重建
        final errorStr = e.toString();
        if (errorStr.contains("re-open") || errorStr.contains("after closing")) {
          return <ImGroup>[];
        }
        rethrow;
      }
      return groups;
    });
  }

  @override
  Future<List<ImGroup>> getJoinedGroups() async {
    final dbGroupList = await _dao.getJoinedGroups();
    final groups = <ImGroup>[];
    for (final dbGroup in dbGroupList) {
      final memberCount = await _dao.getGroupMemberCount(dbGroup.roomBareJid);
      groups.add(GroupMapper.toDomain(dbGroup, memberCount: memberCount));
    }
    return groups;
  }

  @override
  Future<ImGroup?> getGroupByJid(String roomBareJid) async {
    final dbGroup = await _dao.getGroup(roomBareJid);
    if (dbGroup == null) return null;
    final memberCount = await _dao.getGroupMemberCount(roomBareJid);
    return GroupMapper.toDomain(dbGroup, memberCount: memberCount);
  }

  @override
  Future<int> getJoinedGroupsCount() async {
    return await _dao.getJoinedGroupsCount();
  }

  // ============ 群组操作 ============

  @override
  Future<ImGroup> createGroup({
    required String name,
    required List<String> memberBareJids,
    String? description,
  }) async {
    imLog('创建群组: $name (${memberBareJids.length} 成员)', tag: 'GroupRepo');

    // Phase 13.2.4: XMPP MUC 群组创建
    // 在 XMPP MUC 中，加入不存在的房间会自动创建

    // 1. 生成群组 JID (room@conference.domain)
    final roomId = _generateRoomId();
    // ⭐ 规范化 JID：确保小写化
    final groupBareJid = JidHelper.normalizeBareJid('$roomId@$_mucDomain');

    // 2. 使用当前用户昵称（从 ImSession 获取）
    final nickname = _currentUserNickname;

    // 3. 发送 presence 创建/加入房间
    await _sendCoordinator.joinRoom(groupBareJid, nickname);

    // 4. 保存到本地数据库
    final group = ImGroup(
      roomBareJid: groupBareJid,
      name: name,
      description: description,
      isJoined: true,
      myNickname: nickname,
      myRole: GroupRole.owner, // 创建者是群主
      memberCount: 1, // 初始只有自己
      createdAt: DateTime.now().toUtc(),
    );
    await saveGroup(group);

    // 5. 保存自己为成员
    await saveMember(ImGroupMember(
      roomBareJid: groupBareJid,
      memberXmppJid: _currentUserBareJid,
      nickname: nickname,
      role: GroupRole.owner,
      isOnline: true,
      joinedAt: DateTime.now().toUtc(),
    ));

    // 6. 邀请初始成员（如果有）
    if (memberBareJids.isNotEmpty) {
      await inviteMembers(groupBareJid, memberBareJids);
    }

    imLogSuccess('群组创建完成: $groupBareJid', tag: 'GroupRepo');
    return group;
  }

  /// 生成唯一房间 ID
  String _generateRoomId() {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final random = DateTime.now().microsecond.toRadixString(36);
    return 'room_$timestamp$random';
  }

  @override
  Future<void> joinGroup(String groupBareJid, String nickname, {String? displayName}) async {
    imLog('加入群组: $groupBareJid${displayName != null ? " ($displayName)" : ""}', tag: 'GroupRepo');

    // Phase 13.2.4: XMPP MUC 加入群组
    await _sendCoordinator.joinRoom(groupBareJid, nickname);

    // 保存到本地数据库（标记为已加入）
    final existingGroup = await getGroupByJid(groupBareJid);

    if (existingGroup != null) {
      // 已有群组记录，更新状态
      // ⭐ 修复：如果提供了 displayName（如班级名称），始终更新群名称
      // 确保班级群的标题能正确显示班级名称
      await saveGroup(existingGroup.copyWith(
        isJoined: true,
        myNickname: nickname,
        name: displayName ?? existingGroup.name,  // displayName 优先，fallback 到原名称
      ));
    } else {
      // 新群组，创建基础记录
      // TODO(business-name): JID localpart 仅作为临时占位，群名应从业务 API 获取
      await saveGroup(ImGroup(
        roomBareJid: groupBareJid,
        name: displayName ?? JidHelper.getJidLocalpart(groupBareJid) ?? groupBareJid,
        isJoined: true,
        myNickname: nickname,
        createdAt: DateTime.now().toUtc(),
      ));
    }
  }

  @override
  Future<void> leaveGroup(String groupBareJid) async {
    imLog('离开群组: $groupBareJid', tag: 'GroupRepo');

    // Phase 13.2.4: XMPP MUC 离开群组
    final group = await getGroupByJid(groupBareJid);
    final nickname = group?.myNickname ?? _currentUserNickname;

    await _sendCoordinator.leaveRoom(groupBareJid, nickname);
    await _dao.markGroupLeft(groupBareJid);
  }

  @override
  Future<void> disbandGroup(String groupBareJid) async {
    imLog('解散群组: $groupBareJid', tag: 'GroupRepo');

    // Phase 18.2: XMPP MUC 解散群组
    final group = await getGroupByJid(groupBareJid);

    if (group == null) {
      imLogError('解散群组失败: 群组不存在', tag: 'GroupRepo');
      throw Exception('群组不存在');
    }
    if (group.myRole != GroupRole.owner) {
      imLogError('解散群组失败: 权限不足 (role=${group.myRole})', tag: 'GroupRepo');
      throw Exception('只有群主可以解散群');
    }

    await _sendCoordinator.destroyRoom(groupBareJid, reason: '群组已解散');
    await _dao.deleteGroup(groupBareJid);
    imLogSuccess('群组已解散: $groupBareJid', tag: 'GroupRepo');
  }

  @override
  Future<void> updateGroupInfo({
    required String groupBareJid,
    String? name,
    String? description,
    String? subject,
  }) async {
    final group = await getGroupByJid(groupBareJid);
    if (group == null) {
      imLogWarn('更新群组失败: 群组不存在 $groupBareJid', tag: 'GroupRepo');
      return;
    }

    // 如果有 subject 更新，发送 XMPP 消息同步到服务器
    if (subject != null) {
      await _sendCoordinator.setRoomSubject(groupBareJid, subject);
    }

    // 更新本地数据库
    await saveGroup(group.copyWith(
      name: name ?? group.name,
      description: description ?? group.description,
      subject: subject ?? group.subject,
    ));
    imLog('更新群组信息: $groupBareJid', tag: 'GroupRepo');
  }

  @override
  Future<void> saveGroup(ImGroup group) async {
    final companion = GroupMapper.toCompanion(group);
    await _dao.upsertGroup(companion);
  }

  @override
  Future<void> deleteGroup(String groupBareJid) async {
    await _dao.deleteGroup(groupBareJid);
  }

  @override
  Future<void> updateClassId(String roomBareJid, int classId) async {
    // v18: classId 存储在 ApiGroups 表（业务 API 数据）
    await _apiGroupsDao.updateClassId(roomBareJid, classId);
  }

  @override
  Stream<ImGroup?> watchGroup(String groupBareJid) {
    return _dao.watchGroup(groupBareJid).map((dbGroup) {
      if (dbGroup == null) return null;
      return GroupMapper.toDomain(dbGroup);
    });
  }

  // ============ 成员查询 ============

  @override
  Stream<List<ImGroupMember>> watchGroupMembers(String groupBareJid) {
    // v2.7.1: 使用 JOIN ImUserCache 的查询结果
    return _dao.watchGroupMembers(groupBareJid).map((dataList) {
      return GroupMapper.memberToDomainListWithCache(dataList);
    });
  }

  @override
  Future<List<ImGroupMember>> getGroupMembers(String groupBareJid) async {
    // v2.7.1: 使用 JOIN ImUserCache 的查询结果
    final dataList = await _dao.getGroupMembers(groupBareJid);
    return GroupMapper.memberToDomainListWithCache(dataList);
  }

  @override
  Future<int> getGroupMemberCount(String groupBareJid) async {
    return await _dao.getGroupMemberCount(groupBareJid);
  }

  // ============ 成员操作 ============

  @override
  Future<void> inviteMembers(String groupBareJid, List<String> memberBareJids) async {
    imLog('邀请成员: ${memberBareJids.length} 人 → $groupBareJid', tag: 'GroupRepo');

    // Phase 13.2.4: XMPP MUC 邀请成员
    for (final memberBareJid in memberBareJids) {
      await _sendCoordinator.inviteToRoom(groupBareJid, memberBareJid);
    }
  }

  @override
  Future<void> removeMember(String groupBareJid, String memberBareJid) async {
    imLog('移除成员: $memberBareJid from $groupBareJid', tag: 'GroupRepo');

    // XEP-0045: MUC Admin - 移除成员 (affiliation=none)
    await _sendCoordinator.setRoomAffiliation(
      groupBareJid,
      memberBareJid,
      MucAffiliation.none,
      reason: '被群管理员移除',
    );

    await _dao.deleteMember(groupBareJid, memberBareJid);
  }

  @override
  Future<void> updateMemberRole(
    String groupBareJid,
    String memberBareJid,
    GroupRole role,
  ) async {
    imLog('更新成员角色: $memberBareJid → $role in $groupBareJid', tag: 'GroupRepo');

    // XEP-0045: 发送 XMPP IQ 修改成员 affiliation
    final affiliation = _roleToAffiliation(role);

    await _sendCoordinator.setRoomAffiliation(
      groupBareJid,
      memberBareJid,
      affiliation,
    );

    await _dao.updateMemberRole(groupBareJid, memberBareJid, role.toValue());
  }

  /// 将 GroupRole 转换为 MucAffiliation
  ///
  /// XEP-0045: MUC Affiliation 与 GroupRole 对应关系
  MucAffiliation _roleToAffiliation(GroupRole role) {
    return switch (role) {
      GroupRole.owner => MucAffiliation.owner,
      GroupRole.admin => MucAffiliation.admin,
      GroupRole.member => MucAffiliation.member,
      GroupRole.visitor => MucAffiliation.none,  // visitor 对应 affiliation=none
      GroupRole.unknown => MucAffiliation.none,
    };
  }

  @override
  Future<void> saveMember(ImGroupMember member) async {
    final companion = GroupMapper.memberToCompanion(member);
    // ⭐ v2.7.2: 使用选择性更新，避免覆盖其他来源已设置的字段
    await _dao.upsertMemberSelective(companion);
  }

  @override
  Future<void> saveMembers(List<ImGroupMember> members) async {
    // ⭐ v2.7.2: 逐个使用选择性更新，避免批量 replace 覆盖已有数据
    for (final member in members) {
      final companion = GroupMapper.memberToCompanion(member);
      await _dao.upsertMemberSelective(companion);
    }
  }

  @override
  Future<void> deleteMember(String groupBareJid, String memberBareJid) async {
    await _dao.deleteMember(groupBareJid, memberBareJid);
  }

  @override
  Future<void> updateMemberOnlineStatus(
    String groupBareJid,
    String memberBareJid,
    bool isOnline,
  ) async {
    await _dao.updateMemberOnlineStatus(groupBareJid, memberBareJid, isOnline);
  }

  @override
  Future<void> setAllMembersOffline(String groupBareJid) async {
    await _dao.setAllMembersOffline(groupBareJid);
  }
}
