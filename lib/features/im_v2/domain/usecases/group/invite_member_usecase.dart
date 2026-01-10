/// Invite Member UseCase
///
/// 邀请成员加入群组的业务逻辑
///
/// Phase 13: 群聊功能
///
/// 职责：
/// - 检查邀请权限（仅管理员可邀请）
/// - 发送 XMPP 邀请请求
/// - 更新本地成员列表
///
/// 架构位置：
/// ```
/// UI → InviteMemberUseCase → GroupRepository → XMPP MUC
/// ```
import '../../repositories/group_repository.dart';

/// 邀请成员请求
class InviteMemberRequest {
  /// 群组 JID
  final String groupBareJid;

  /// 被邀请的成员 JID 列表
  final List<String> memberJids;

  const InviteMemberRequest({
    required this.groupBareJid,
    required this.memberJids,
  });
}

/// 邀请成员结果
class InviteMemberResult {
  /// 是否成功
  final bool success;

  /// 成功邀请的人数
  final int invitedCount;

  /// 错误信息（失败时）
  final String? errorMessage;

  const InviteMemberResult.success(this.invitedCount)
      : success = true,
        errorMessage = null;

  const InviteMemberResult.failure(this.errorMessage)
      : success = false,
        invitedCount = 0;
}

/// Invite Member UseCase
class InviteMemberUseCase {
  final GroupRepository _groupRepository;

  InviteMemberUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行邀请成员
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查群组是否存在
  /// 3. 检查邀请权限（管理员及以上）
  /// 4. 发送邀请请求
  Future<InviteMemberResult> execute(InviteMemberRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const InviteMemberResult.failure('群组 JID 不能为空');
    }

    if (request.memberJids.isEmpty) {
      return const InviteMemberResult.failure('至少需要选择一个成员');
    }

    try {
      // 2. 检查群组是否存在
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (group == null) {
        return const InviteMemberResult.failure('群组不存在');
      }

      if (!group.isJoined) {
        return const InviteMemberResult.failure('您不在该群组中');
      }

      // 3. 检查邀请权限
      if (!group.myRole.canInviteMember) {
        return const InviteMemberResult.failure('只有管理员可以邀请成员');
      }

      // 4. 调用 Repository 邀请成员
      await _groupRepository.inviteMembers(
        request.groupBareJid,
        request.memberJids,
      );

      return InviteMemberResult.success(request.memberJids.length);
    } on UnimplementedError {
      return const InviteMemberResult.failure(
        '邀请成员功能正在开发中（需要 XMPP MUC 支持）',
      );
    } catch (e) {
      return InviteMemberResult.failure('邀请成员失败: $e');
    }
  }
}
