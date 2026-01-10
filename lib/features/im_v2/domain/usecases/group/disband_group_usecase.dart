/// Disband Group UseCase
///
/// 解散群组的业务逻辑
///
/// 群聊功能增强 Phase 2
///
/// 职责：
/// - 检查操作权限（仅群主可操作）
/// - 发送 XMPP 销毁房间请求
/// - 删除本地群组数据
///
/// 架构位置：
/// ```
/// UI → DisbandGroupUseCase → GroupRepository → XMPP MUC
/// ```
import '../../entities/group.dart';
import '../../repositories/group_repository.dart';

/// 解散群组请求
class DisbandGroupRequest {
  /// 群组 JID
  final String groupBareJid;

  /// 解散原因（可选）
  final String? reason;

  const DisbandGroupRequest({
    required this.groupBareJid,
    this.reason,
  });
}

/// 解散群组结果
class DisbandGroupResult {
  /// 是否成功
  final bool success;

  /// 错误信息（失败时）
  final String? errorMessage;

  const DisbandGroupResult.success()
      : success = true,
        errorMessage = null;

  const DisbandGroupResult.failure(this.errorMessage) : success = false;
}

/// Disband Group UseCase
class DisbandGroupUseCase {
  final GroupRepository _groupRepository;

  DisbandGroupUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行解散群组
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查群组是否存在
  /// 3. 检查操作权限（仅群主可操作）
  /// 4. 发送解散请求
  Future<DisbandGroupResult> execute(DisbandGroupRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const DisbandGroupResult.failure('群组 JID 不能为空');
    }

    try {
      // 2. 检查群组是否存在
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (group == null) {
        return const DisbandGroupResult.failure('群组不存在');
      }

      if (!group.isJoined) {
        return const DisbandGroupResult.failure('您不在该群组中');
      }

      // 3. 检查操作权限（仅群主可操作）
      if (group.myRole != GroupRole.owner) {
        return const DisbandGroupResult.failure('只有群主可以解散群组');
      }

      // 4. 调用 Repository 解散群组
      await _groupRepository.disbandGroup(request.groupBareJid);

      return const DisbandGroupResult.success();
    } catch (e) {
      return DisbandGroupResult.failure('解散群组失败: $e');
    }
  }
}
