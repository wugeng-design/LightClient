/// Transfer Owner UseCase
///
/// 转让群主的业务逻辑
///
/// 群聊功能增强 Phase 2
///
/// 职责：
/// - 检查操作权限（仅群主可操作）
/// - 将自己降级为管理员
/// - 将目标成员升级为群主
///
/// 架构位置：
/// ```
/// UI → TransferOwnerUseCase → GroupRepository → XMPP MUC
/// ```
import '../../../core/utils/jid_helper.dart';
import '../../entities/group.dart';
import '../../repositories/group_repository.dart';

/// 转让群主请求
class TransferOwnerRequest {
  /// 群组 bareJid
  final String groupBareJid;

  /// 新群主的成员 bareJid
  final String newOwnerBareJid;

  const TransferOwnerRequest({
    required this.groupBareJid,
    required this.newOwnerBareJid,
  });
}

/// 转让群主结果
class TransferOwnerResult {
  /// 是否成功
  final bool success;

  /// 错误信息（失败时）
  final String? errorMessage;

  const TransferOwnerResult.success()
      : success = true,
        errorMessage = null;

  const TransferOwnerResult.failure(this.errorMessage) : success = false;
}

/// Transfer Owner UseCase
class TransferOwnerUseCase {
  final GroupRepository _groupRepository;
  final String _currentUserBareJid;

  TransferOwnerUseCase({
    required GroupRepository groupRepository,
    required String currentUserBareJid,
  })  : _groupRepository = groupRepository,
        _currentUserBareJid = currentUserBareJid;

  /// 执行转让群主
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查群组是否存在
  /// 3. 检查操作权限（仅群主可操作）
  /// 4. 检查目标成员
  /// 5. 执行转让（将新群主设为 owner，将自己降级为 admin）
  Future<TransferOwnerResult> execute(TransferOwnerRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const TransferOwnerResult.failure('群组 JID 不能为空');
    }

    if (request.newOwnerBareJid.isEmpty) {
      return const TransferOwnerResult.failure('新群主 JID 不能为空');
    }

    // 不能转让给自己
    if (JidHelper.equalsBareJid(request.newOwnerBareJid, _currentUserBareJid)) {
      return const TransferOwnerResult.failure('不能转让给自己');
    }

    try {
      // 2. 检查群组是否存在
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (group == null) {
        return const TransferOwnerResult.failure('群组不存在');
      }

      if (!group.isJoined) {
        return const TransferOwnerResult.failure('您不在该群组中');
      }

      // 3. 检查操作权限（仅群主可操作）
      if (!group.isOwner) {
        return const TransferOwnerResult.failure('只有群主可以转让群');
      }

      // 4. 检查目标成员
      final members = await _groupRepository.getGroupMembers(request.groupBareJid);
      final targetMember = members.where(
        (m) => JidHelper.equalsBareJid(m.memberXmppJid, request.newOwnerBareJid),
      ).firstOrNull;

      if (targetMember == null) {
        return const TransferOwnerResult.failure('该成员不在群组中');
      }

      // 5. 执行转让
      // 5.1 将新群主设为 owner
      await _groupRepository.updateMemberRole(
        request.groupBareJid,
        request.newOwnerBareJid,
        GroupRole.owner,
      );

      // 5.2 将自己降级为 admin
      await _groupRepository.updateMemberRole(
        request.groupBareJid,
        _currentUserBareJid,
        GroupRole.admin,
      );

      // 5.3 更新本地群组信息（我的角色变为 admin）
      await _groupRepository.updateGroupInfo(
        groupBareJid: request.groupBareJid,
      );

      return const TransferOwnerResult.success();
    } catch (e) {
      return TransferOwnerResult.failure('转让群主失败: $e');
    }
  }
}
