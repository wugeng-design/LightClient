/// Remove Member UseCase
///
/// 移除群组成员的业务逻辑
///
/// Phase 13: 群聊功能
///
/// 职责：
/// - 检查移除权限（仅管理员可移除）
/// - 检查被移除者是否可被移除（群主不可被移除）
/// - 发送 XMPP kick 请求
/// - 更新本地成员列表
///
/// 架构位置：
/// ```
/// UI → RemoveMemberUseCase → GroupRepository → XMPP MUC
/// ```
import '../../../core/utils/jid_helper.dart';
import '../../entities/group_member.dart';
import '../../repositories/group_repository.dart';

/// 移除成员请求
class RemoveMemberRequest {
  /// 群组 bareJid
  final String groupBareJid;

  /// 被移除的成员 bareJid
  final String memberBareJid;

  const RemoveMemberRequest({
    required this.groupBareJid,
    required this.memberBareJid,
  });
}

/// 移除成员结果
class RemoveMemberResult {
  /// 是否成功
  final bool success;

  /// 错误信息（失败时）
  final String? errorMessage;

  const RemoveMemberResult.success()
      : success = true,
        errorMessage = null;

  const RemoveMemberResult.failure(this.errorMessage) : success = false;
}

/// Remove Member UseCase
class RemoveMemberUseCase {
  final GroupRepository _groupRepository;

  RemoveMemberUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行移除成员
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查群组是否存在
  /// 3. 检查移除权限（管理员及以上）
  /// 4. 检查被移除者是否可被移除
  /// 5. 发送移除请求
  Future<RemoveMemberResult> execute(RemoveMemberRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const RemoveMemberResult.failure('群组 JID 不能为空');
    }

    if (request.memberBareJid.isEmpty) {
      return const RemoveMemberResult.failure('成员 JID 不能为空');
    }

    try {
      // 2. 检查群组是否存在
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (group == null) {
        return const RemoveMemberResult.failure('群组不存在');
      }

      if (!group.isJoined) {
        return const RemoveMemberResult.failure('您不在该群组中');
      }

      // 3. 检查移除权限
      if (!group.myRole.canRemoveMember) {
        return const RemoveMemberResult.failure('只有管理员可以移除成员');
      }

      // 4. 检查被移除者
      final members = await _groupRepository.getGroupMembers(request.groupBareJid);
      final targetMember = members.firstWhere(
        (m) => JidHelper.equalsBareJid(m.memberXmppJid, request.memberBareJid),
        orElse: () => ImGroupMember(
          roomBareJid: request.groupBareJid,
          memberXmppJid: request.memberBareJid,
          nickname: '',
        ),
      );

      // 不能移除群主
      if (targetMember.isOwner) {
        return const RemoveMemberResult.failure('不能移除群主');
      }

      // 管理员不能移除其他管理员（除非是群主操作）
      if (targetMember.isAdmin && !group.isOwner) {
        return const RemoveMemberResult.failure('只有群主可以移除管理员');
      }

      // 5. 调用 Repository 移除成员
      await _groupRepository.removeMember(
        request.groupBareJid,
        request.memberBareJid,
      );

      return const RemoveMemberResult.success();
    } catch (e) {
      return RemoveMemberResult.failure('移除成员失败: $e');
    }
  }
}
