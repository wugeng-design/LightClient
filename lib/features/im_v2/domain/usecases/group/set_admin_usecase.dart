/// Set Admin UseCase
///
/// 设置/取消管理员的业务逻辑
///
/// 群聊功能增强 Phase 2
///
/// 职责：
/// - 检查操作权限（仅群主可操作）
/// - 更新成员角色
/// - 更新本地数据库
///
/// 架构位置：
/// ```
/// UI → SetAdminUseCase → GroupRepository → XMPP MUC
/// ```
import '../../../core/utils/jid_helper.dart';
import '../../entities/group.dart';
import '../../repositories/group_repository.dart';

/// 设置管理员请求
class SetAdminRequest {
  /// 群组 bareJid
  final String groupBareJid;

  /// 目标成员 bareJid
  final String memberBareJid;

  /// 是否设为管理员（true=设为管理员，false=取消管理员）
  final bool isAdmin;

  const SetAdminRequest({
    required this.groupBareJid,
    required this.memberBareJid,
    required this.isAdmin,
  });
}

/// 设置管理员结果
class SetAdminResult {
  /// 是否成功
  final bool success;

  /// 错误信息（失败时）
  final String? errorMessage;

  const SetAdminResult.success()
      : success = true,
        errorMessage = null;

  const SetAdminResult.failure(this.errorMessage) : success = false;
}

/// Set Admin UseCase
class SetAdminUseCase {
  final GroupRepository _groupRepository;

  SetAdminUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行设置/取消管理员
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查群组是否存在
  /// 3. 检查操作权限（仅群主可操作）
  /// 4. 检查目标成员
  /// 5. 更新成员角色
  Future<SetAdminResult> execute(SetAdminRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const SetAdminResult.failure('群组 JID 不能为空');
    }

    if (request.memberBareJid.isEmpty) {
      return const SetAdminResult.failure('成员 JID 不能为空');
    }

    try {
      // 2. 检查群组是否存在
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (group == null) {
        return const SetAdminResult.failure('群组不存在');
      }

      if (!group.isJoined) {
        return const SetAdminResult.failure('您不在该群组中');
      }

      // 3. 检查操作权限（仅群主可操作）
      if (!group.isOwner) {
        return const SetAdminResult.failure('只有群主可以设置管理员');
      }

      // 4. 检查目标成员
      final members = await _groupRepository.getGroupMembers(request.groupBareJid);
      final targetMember = members.where(
        (m) => JidHelper.equalsBareJid(m.memberXmppJid, request.memberBareJid),
      ).firstOrNull;

      if (targetMember == null) {
        return const SetAdminResult.failure('该成员不在群组中');
      }

      // 不能修改群主角色
      if (targetMember.isOwner) {
        return const SetAdminResult.failure('不能修改群主的角色');
      }

      // 检查当前角色是否需要修改
      final targetRole = request.isAdmin ? GroupRole.admin : GroupRole.member;
      if (targetMember.role == targetRole) {
        // 已经是目标角色，直接返回成功
        return const SetAdminResult.success();
      }

      // 5. 更新成员角色
      await _groupRepository.updateMemberRole(
        request.groupBareJid,
        request.memberBareJid,
        targetRole,
      );

      return const SetAdminResult.success();
    } catch (e) {
      final action = request.isAdmin ? '设置管理员' : '取消管理员';
      return SetAdminResult.failure('$action失败: $e');
    }
  }
}
