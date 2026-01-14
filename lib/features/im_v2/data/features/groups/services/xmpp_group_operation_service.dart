import '../../../../core/logging/im_logger.dart';
import '../../../../domain/entities/group.dart';
import '../../../../domain/repositories/group_repository.dart';
import '../../conversations/datasources/data_source_mode.dart';
import 'group_operation_service.dart';

/// XMPP 群管理操作服务
///
/// 纯 XMPP 模式：使用 XMPP 协议 (XEP-0045) 执行群管理操作
///
/// 实现方式：
/// - 委托给 GroupRepository（已封装 SendCoordinator）
/// - 将 Repository 的异常转换为 Result 类型
///
/// 适用场景：
/// - xmpp 数据源模式
/// - 所有群管理操作通过 XMPP 协议
class XmppGroupOperationService implements GroupOperationService {
  XmppGroupOperationService({
    required GroupRepository groupRepository,
    required String currentUserBareJid,
  })  : _groupRepository = groupRepository,
        _currentUserBareJid = currentUserBareJid;

  final GroupRepository _groupRepository;
  final String _currentUserBareJid;

  static const String _tag = 'XmppGroupOperationService';

  @override
  DataSourceMode get mode => DataSourceMode.xmpp;

  // ===========================================================================
  // 群组生命周期
  // ===========================================================================

  @override
  Future<CreateGroupResult> createGroup({
    required String name,
    List<String> memberJids = const [],
    List<int> memberUserIds = const [],  // XMPP 模式不使用，仅为接口兼容
    String? description,
  }) async {
    try {
      imLog('创建群组: $name, 成员: ${memberJids.length}', tag: _tag);

      final group = await _groupRepository.createGroup(
        name: name,
        memberBareJids: memberJids,
        description: description,
      );

      imLog('群组创建成功: ${group.roomBareJid}', tag: _tag);
      return CreateGroupResult.success(roomBareJid: group.roomBareJid);
    } catch (e) {
      imLogError('创建群组失败: $e', tag: _tag);
      return CreateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<JoinGroupResult> joinGroup({
    required String roomBareJid,
    required String nickname,
    String? password,
  }) async {
    try {
      imLog('加入群组: $roomBareJid', tag: _tag);

      await _groupRepository.joinGroup(roomBareJid, nickname);

      imLog('加入群组成功', tag: _tag);
      return JoinGroupResult.success();
    } catch (e) {
      imLogError('加入群组失败: $e', tag: _tag);
      return JoinGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<LeaveGroupResult> leaveGroup(String roomBareJid) async {
    try {
      imLog('退出群组: $roomBareJid', tag: _tag);

      // 检查是否为群主
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return LeaveGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      if (group.myRole == GroupRole.owner) {
        return LeaveGroupResult.failure(
          errorCode: GroupOperationErrorCodes.ownerCannotLeave,
          errorMessage: '群主不能直接退出，请先转让群主或解散群组',
        );
      }

      await _groupRepository.leaveGroup(roomBareJid);

      imLog('退出群组成功', tag: _tag);
      return LeaveGroupResult.success();
    } catch (e) {
      imLogError('退出群组失败: $e', tag: _tag);
      return LeaveGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<DisbandGroupResult> disbandGroup(String roomBareJid, {String? reason}) async {
    try {
      imLog('解散群组: $roomBareJid', tag: _tag);

      // 检查是否为群主
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return DisbandGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      if (group.myRole != GroupRole.owner) {
        return DisbandGroupResult.failure(
          errorCode: GroupOperationErrorCodes.notOwner,
          errorMessage: '只有群主可以解散群组',
        );
      }

      await _groupRepository.disbandGroup(roomBareJid);

      imLog('解散群组成功', tag: _tag);
      return DisbandGroupResult.success();
    } catch (e) {
      imLogError('解散群组失败: $e', tag: _tag);
      return DisbandGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  // ===========================================================================
  // 成员管理
  // ===========================================================================

  @override
  Future<InviteMembersResult> inviteMembers({
    required String roomBareJid,
    List<String> memberJids = const [],
    List<int> memberUserIds = const [],  // XMPP 模式不使用，仅为接口兼容
    String? reason,
  }) async {
    try {
      imLog('邀请成员: $roomBareJid, 成员数: ${memberJids.length}', tag: _tag);

      if (memberJids.isEmpty) {
        return InviteMembersResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '请选择要邀请的成员',
        );
      }

      // 检查权限
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return InviteMembersResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      if (!group.myRole.canInviteMember) {
        return InviteMembersResult.failure(
          errorCode: GroupOperationErrorCodes.insufficientPermission,
          errorMessage: '您没有邀请成员的权限',
        );
      }

      await _groupRepository.inviteMembers(roomBareJid, memberJids);

      imLog('邀请成员成功', tag: _tag);
      return InviteMembersResult.success(invitedCount: memberJids.length);
    } catch (e) {
      imLogError('邀请成员失败: $e', tag: _tag);
      return InviteMembersResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<RemoveMemberResult> removeMember({
    required String roomBareJid,
    required String memberJid,
    int? memberUserId, // XMPP 模式忽略此参数
    String? reason,
  }) async {
    try {
      imLog('移除成员: $roomBareJid, 成员: $memberJid', tag: _tag);

      // 检查权限
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      if (!group.myRole.canRemoveMember) {
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.insufficientPermission,
          errorMessage: '您没有移除成员的权限',
        );
      }

      // 检查目标成员
      final members = await _groupRepository.getGroupMembers(roomBareJid);
      final targetMember = members.where((m) => m.memberXmppJid == memberJid).firstOrNull;

      if (targetMember == null) {
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.memberNotFound,
          errorMessage: '成员不存在',
        );
      }

      if (targetMember.role == GroupRole.owner) {
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.cannotRemoveOwner,
          errorMessage: '不能移除群主',
        );
      }

      // 管理员不能移除其他管理员
      if (group.myRole == GroupRole.admin && targetMember.role == GroupRole.admin) {
        return RemoveMemberResult.failure(
          errorCode: GroupOperationErrorCodes.insufficientPermission,
          errorMessage: '管理员不能移除其他管理员',
        );
      }

      await _groupRepository.removeMember(roomBareJid, memberJid);

      imLog('移除成员成功', tag: _tag);
      return RemoveMemberResult.success();
    } catch (e) {
      imLogError('移除成员失败: $e', tag: _tag);
      return RemoveMemberResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<SetMemberRoleResult> setMemberRole({
    required String roomBareJid,
    required String memberJid,
    int? memberUserId, // XMPP 模式忽略此参数
    required GroupMemberRole role,
  }) async {
    try {
      imLog('设置成员角色: $roomBareJid, 成员: $memberJid, 角色: $role', tag: _tag);

      // 检查权限
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      // 只有群主可以设置角色
      if (group.myRole != GroupRole.owner) {
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.notOwner,
          errorMessage: '只有群主可以设置成员角色',
        );
      }

      // 检查目标成员
      final members = await _groupRepository.getGroupMembers(roomBareJid);
      final targetMember = members.where((m) => m.memberXmppJid == memberJid).firstOrNull;

      if (targetMember == null) {
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.memberNotFound,
          errorMessage: '成员不存在',
        );
      }

      // 不能修改群主角色（需要用 transferOwner）
      if (targetMember.role == GroupRole.owner) {
        return SetMemberRoleResult.failure(
          errorCode: GroupOperationErrorCodes.cannotModifyOwnerRole,
          errorMessage: '不能修改群主角色，请使用转让群主功能',
        );
      }

      // 转换角色类型
      final groupRole = _memberRoleToGroupRole(role);
      await _groupRepository.updateMemberRole(roomBareJid, memberJid, groupRole);

      imLog('设置成员角色成功', tag: _tag);
      return SetMemberRoleResult.success();
    } catch (e) {
      imLogError('设置成员角色失败: $e', tag: _tag);
      return SetMemberRoleResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<TransferOwnerResult> transferOwner({
    required String roomBareJid,
    required String newOwnerJid,
    int? newOwnerUserId, // XMPP 模式忽略此参数
  }) async {
    try {
      imLog('转让群主: $roomBareJid -> $newOwnerJid', tag: _tag);

      // 检查权限
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      if (group.myRole != GroupRole.owner) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.notOwner,
          errorMessage: '只有群主可以转让群主',
        );
      }

      // 检查新群主
      final members = await _groupRepository.getGroupMembers(roomBareJid);
      final newOwner = members.where((m) => m.memberXmppJid == newOwnerJid).firstOrNull;

      if (newOwner == null) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.memberNotFound,
          errorMessage: '新群主不是群成员',
        );
      }

      if (newOwnerJid == _currentUserBareJid) {
        return TransferOwnerResult.failure(
          errorCode: GroupOperationErrorCodes.unknown,
          errorMessage: '不能转让给自己',
        );
      }

      // 执行转让：两步操作
      // 1. 设置新群主
      await _groupRepository.updateMemberRole(roomBareJid, newOwnerJid, GroupRole.owner);
      // 2. 将自己降级为管理员
      await _groupRepository.updateMemberRole(roomBareJid, _currentUserBareJid, GroupRole.admin);

      imLog('转让群主成功', tag: _tag);
      return TransferOwnerResult.success();
    } catch (e) {
      imLogError('转让群主失败: $e', tag: _tag);
      return TransferOwnerResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  // ===========================================================================
  // 群信息修改
  // ===========================================================================

  @override
  Future<UpdateGroupResult> updateGroupName({
    required String roomBareJid,
    required String newName,
  }) async {
    try {
      imLog('修改群名称: $roomBareJid -> $newName', tag: _tag);

      if (newName.trim().isEmpty) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.invalidGroupName,
          errorMessage: '群名称不能为空',
        );
      }

      // 检查权限
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      if (!group.myRole.isAdmin) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.notAdmin,
          errorMessage: '只有管理员可以修改群名称',
        );
      }

      await _groupRepository.updateGroupInfo(
        groupBareJid: roomBareJid,
        name: newName,
      );

      imLog('修改群名称成功', tag: _tag);
      return UpdateGroupResult.success();
    } catch (e) {
      imLogError('修改群名称失败: $e', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<UpdateGroupResult> setAnnouncement({
    required String roomBareJid,
    required String announcement,
  }) async {
    try {
      imLog('设置群公告: $roomBareJid', tag: _tag);

      // 检查权限
      final group = await _groupRepository.getGroupByJid(roomBareJid);
      if (group == null) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.groupNotFound,
          errorMessage: '群组不存在',
        );
      }

      if (!group.myRole.isAdmin) {
        return UpdateGroupResult.failure(
          errorCode: GroupOperationErrorCodes.notAdmin,
          errorMessage: '只有管理员可以设置群公告',
        );
      }

      await _groupRepository.updateGroupInfo(
        groupBareJid: roomBareJid,
        subject: announcement,
      );

      imLog('设置群公告成功', tag: _tag);
      return UpdateGroupResult.success();
    } catch (e) {
      imLogError('设置群公告失败: $e', tag: _tag);
      return UpdateGroupResult.failure(
        errorCode: GroupOperationErrorCodes.unknown,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<UpdateGroupResult> setMuteAll({
    required String roomBareJid,
    required bool muteAll,
  }) async {
    // XMPP 模式暂不支持全员禁言
    imLogWarn('setMuteAll: XMPP 模式暂不支持全员禁言', tag: _tag);
    return UpdateGroupResult.failure(
      errorCode: GroupOperationErrorCodes.unknown,
      errorMessage: 'XMPP 模式暂不支持全员禁言',
    );
  }

  @override
  Future<UpdateGroupResult> muteMember({
    required String roomBareJid,
    required String memberJid,
    int? memberUserId, // XMPP 模式忽略此参数
    required bool muted,
    int? duration,
  }) async {
    // XMPP 模式暂不支持禁言成员
    imLogWarn('muteMember: XMPP 模式暂不支持禁言成员', tag: _tag);
    return UpdateGroupResult.failure(
      errorCode: GroupOperationErrorCodes.unknown,
      errorMessage: 'XMPP 模式暂不支持禁言成员',
    );
  }

  @override
  Future<UpdateGroupResult> updateMyNickname({
    required String roomBareJid,
    required String nickname,
  }) async {
    // XMPP 模式暂不支持修改群内昵称
    imLogWarn('updateMyNickname: XMPP 模式暂不支持修改群内昵称', tag: _tag);
    return UpdateGroupResult.failure(
      errorCode: GroupOperationErrorCodes.unknown,
      errorMessage: 'XMPP 模式暂不支持修改群内昵称',
    );
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // GroupRepository 由 Provider 管理，无需手动释放
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// GroupMemberRole -> GroupRole 转换
  GroupRole _memberRoleToGroupRole(GroupMemberRole role) {
    switch (role) {
      case GroupMemberRole.owner:
        return GroupRole.owner;
      case GroupMemberRole.admin:
        return GroupRole.admin;
      case GroupMemberRole.member:
        return GroupRole.member;
      case GroupMemberRole.visitor:
        return GroupRole.visitor;
    }
  }
}
