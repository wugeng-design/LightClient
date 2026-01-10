/// Join Group UseCase
///
/// 加入群组的业务逻辑
///
/// Phase 13: 群聊功能
///
/// 职责：
/// - 发送 XMPP presence 加入群组
/// - 更新本地数据库
/// - 同步群组信息和成员列表
///
/// 架构位置：
/// ```
/// UI → JoinGroupUseCase → GroupRepository → XMPP MUC
/// ```
import '../../../core/logging/im_logger.dart';
import '../../entities/group.dart';
import '../../repositories/group_repository.dart';

/// 加入群组请求
class JoinGroupRequest {
  /// 群组 JID
  final String groupBareJid;

  /// 我的昵称（在群组中显示）
  final String nickname;

  /// 群组显示名称（可选，用于班级群等已知名称的场景）
  final String? displayName;

  const JoinGroupRequest({
    required this.groupBareJid,
    required this.nickname,
    this.displayName,
  });
}

/// 加入群组结果
class JoinGroupResult {
  /// 是否成功
  final bool success;

  /// 加入的群组信息（成功时）
  final ImGroup? group;

  /// 错误信息（失败时）
  final String? errorMessage;

  const JoinGroupResult.success(this.group)
      : success = true,
        errorMessage = null;

  const JoinGroupResult.failure(this.errorMessage)
      : success = false,
        group = null;
}

/// Join Group UseCase
class JoinGroupUseCase {
  final GroupRepository _groupRepository;

  JoinGroupUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行加入群组
  ///
  /// 流程：
  /// 1. 验证参数
  /// 2. 检查是否已加入
  /// 3. 发送加入请求
  /// 4. 同步群组信息
  Future<JoinGroupResult> execute(JoinGroupRequest request) async {
    imLog('execute: groupBareJid=${request.groupBareJid}, nickname=${request.nickname}', tag: 'JoinGroup');

    // 1. 验证参数
    if (request.groupBareJid.isEmpty) {
      imLogError('群组 JID 不能为空', tag: 'JoinGroup');
      return const JoinGroupResult.failure('群组 JID 不能为空');
    }

    if (request.nickname.trim().isEmpty) {
      imLogError('昵称不能为空', tag: 'JoinGroup');
      return const JoinGroupResult.failure('昵称不能为空');
    }

    try {
      // 2. 检查是否已加入
      final existingGroup = await _groupRepository.getGroupByJid(request.groupBareJid);
      if (existingGroup != null && existingGroup.isJoined) {
        return JoinGroupResult.success(existingGroup);
      }

      // 3. 调用 Repository 加入群组
      await _groupRepository.joinGroup(
        request.groupBareJid,
        request.nickname.trim(),
        displayName: request.displayName,
      );

      // 4. 获取更新后的群组信息
      final group = await _groupRepository.getGroupByJid(request.groupBareJid);
      return JoinGroupResult.success(group);
    } on UnimplementedError catch (e) {
      imLogWarn('UnimplementedError: $e', tag: 'JoinGroup');
      return const JoinGroupResult.failure(
        '加入群组功能正在开发中（需要 XMPP MUC 支持）',
      );
    } catch (e, stack) {
      imLogError('加入群组失败', tag: 'JoinGroup', error: e, stackTrace: stack);
      return JoinGroupResult.failure('加入群组失败: $e');
    }
  }
}
