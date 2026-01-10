/// Leave Group UseCase
///
/// 离开群组的业务逻辑
///
/// Phase 13: 群聊功能
///
/// 职责：
/// - 检查是否可以离开（群主需要先转让或解散）
/// - 发送 XMPP unavailable presence
/// - 更新本地数据库
///
/// 架构位置：
/// ```
/// UI → LeaveGroupUseCase → GroupRepository → XMPP MUC
/// ```
import '../../entities/group.dart';
import '../../repositories/group_repository.dart';

/// 离开群组请求
class LeaveGroupRequest {
  /// 群组 JID
  final String groupBareJid;

  const LeaveGroupRequest({
    required this.groupBareJid,
  });
}

/// 离开群组结果
class LeaveGroupResult {
  /// 是否成功
  final bool success;

  /// 错误信息（失败时）
  final String? errorMessage;

  const LeaveGroupResult.success()
      : success = true,
        errorMessage = null;

  const LeaveGroupResult.failure(this.errorMessage) : success = false;
}

/// Leave Group UseCase
class LeaveGroupUseCase {
  final GroupRepository _groupRepository;

  LeaveGroupUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行离开群组
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查群组是否存在
  /// 3. 检查是否为群主（群主不能直接离开）
  /// 4. 发送离开请求
  Future<LeaveGroupResult> execute(LeaveGroupRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const LeaveGroupResult.failure('群组 JID 不能为空');
    }

    try {
      // 2. 检查群组是否存在
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (group == null) {
        return const LeaveGroupResult.failure('群组不存在');
      }

      if (!group.isJoined) {
        return const LeaveGroupResult.success(); // 已经不在群组中
      }

      // 3. 检查是否为群主
      if (group.myRole == GroupRole.owner) {
        return const LeaveGroupResult.failure(
          '群主不能直接离开群组，请先转让群主或解散群组',
        );
      }

      // 4. 调用 Repository 离开群组
      await _groupRepository.leaveGroup(request.groupBareJid);

      return const LeaveGroupResult.success();
    } catch (e) {
      return LeaveGroupResult.failure('离开群组失败: $e');
    }
  }
}
