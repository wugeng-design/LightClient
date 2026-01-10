/// Set Announcement UseCase
///
/// 设置群公告的业务逻辑
///
/// 群聊功能增强 Phase 3
///
/// 职责：
/// - 检查操作权限（仅管理员及以上可操作）
/// - 发送 XMPP subject 消息
/// - 更新本地群组信息
///
/// 架构位置：
/// ```
/// UI → SetAnnouncementUseCase → GroupRepository → XMPP MUC
/// ```
import '../../repositories/group_repository.dart';

/// 设置群公告请求
class SetAnnouncementRequest {
  /// 群组 JID
  final String groupBareJid;

  /// 公告内容（空字符串表示清空公告）
  final String announcement;

  const SetAnnouncementRequest({
    required this.groupBareJid,
    required this.announcement,
  });
}

/// 设置群公告结果
class SetAnnouncementResult {
  /// 是否成功
  final bool success;

  /// 错误信息（失败时）
  final String? errorMessage;

  const SetAnnouncementResult.success()
      : success = true,
        errorMessage = null;

  const SetAnnouncementResult.failure(this.errorMessage) : success = false;
}

/// Set Announcement UseCase
class SetAnnouncementUseCase {
  final GroupRepository _groupRepository;

  SetAnnouncementUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行设置群公告
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查群组是否存在
  /// 3. 检查操作权限（管理员及以上）
  /// 4. 发送公告更新
  Future<SetAnnouncementResult> execute(SetAnnouncementRequest request) async {
    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      return const SetAnnouncementResult.failure('群组 JID 不能为空');
    }

    // 公告内容可以为空（清空公告）
    final announcement = request.announcement.trim();

    try {
      // 2. 检查群组是否存在
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (group == null) {
        return const SetAnnouncementResult.failure('群组不存在');
      }

      if (!group.isJoined) {
        return const SetAnnouncementResult.failure('您不在该群组中');
      }

      // 3. 检查操作权限（管理员及以上可设置公告）
      if (!group.myRole.isAdmin) {
        return const SetAnnouncementResult.failure('只有管理员可以设置群公告');
      }

      // 4. 调用 Repository 更新群信息
      await _groupRepository.updateGroupInfo(
        groupBareJid: request.groupBareJid,
        subject: announcement,
      );

      return const SetAnnouncementResult.success();
    } catch (e) {
      return SetAnnouncementResult.failure('设置群公告失败: $e');
    }
  }
}
