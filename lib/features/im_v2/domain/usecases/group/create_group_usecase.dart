/// Create Group UseCase
///
/// 创建群组的业务逻辑
///
/// Phase 13: 群聊功能
///
/// 职责：
/// - 验证创建权限（仅管理员可创建）
/// - 生成群组 JID
/// - 调用 Repository 创建群组
/// - 邀请初始成员
///
/// 架构位置：
/// ```
/// UI → CreateGroupUseCase → GroupRepository → XMPP MUC
/// ```
import '../../entities/group.dart';
import '../../repositories/group_repository.dart';

/// 创建群组请求
class CreateGroupRequest {
  /// 群组名称
  final String name;

  /// 群组描述（可选）
  final String? description;

  /// 初始成员 bareJid 列表
  final List<String> memberBareJids;

  /// 创建者是否为管理员（权限检查）
  final bool isCreatorAdmin;

  const CreateGroupRequest({
    required this.name,
    this.description,
    required this.memberBareJids,
    this.isCreatorAdmin = false,
  });
}

/// 创建群组结果
class CreateGroupResult {
  /// 是否成功
  final bool success;

  /// 创建的群组（成功时）
  final ImGroup? group;

  /// 错误信息（失败时）
  final String? errorMessage;

  const CreateGroupResult.success(this.group)
      : success = true,
        errorMessage = null;

  const CreateGroupResult.failure(this.errorMessage)
      : success = false,
        group = null;
}

/// 创建群组异常
class CreateGroupException implements Exception {
  final String message;
  const CreateGroupException(this.message);

  @override
  String toString() => 'CreateGroupException: $message';
}

/// Create Group UseCase
class CreateGroupUseCase {
  final GroupRepository _groupRepository;

  CreateGroupUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行创建群组
  ///
  /// 权限检查：仅管理员可创建群组
  ///
  /// 流程：
  /// 1. 检查创建权限
  /// 2. 验证群组名称
  /// 3. 调用 Repository 创建
  /// 4. 返回创建结果
  Future<CreateGroupResult> execute(CreateGroupRequest request) async {
    // 1. 权限检查
    if (!request.isCreatorAdmin) {
      return const CreateGroupResult.failure('仅管理员可创建群组');
    }

    // 2. 验证群组名称
    if (request.name.trim().isEmpty) {
      return const CreateGroupResult.failure('群组名称不能为空');
    }

    if (request.name.length > 50) {
      return const CreateGroupResult.failure('群组名称不能超过50个字符');
    }

    // 3. 验证成员列表
    if (request.memberBareJids.isEmpty) {
      return const CreateGroupResult.failure('至少需要一个群成员');
    }

    try {
      // 4. 调用 Repository 创建群组
      final group = await _groupRepository.createGroup(
        name: request.name.trim(),
        memberBareJids: request.memberBareJids,
        description: request.description?.trim(),
      );

      return CreateGroupResult.success(group);
    } on UnimplementedError {
      // XMPP MUC 未实现
      return const CreateGroupResult.failure(
        '群组创建功能正在开发中（需要 XMPP MUC 支持）',
      );
    } catch (e) {
      return CreateGroupResult.failure('创建群组失败: $e');
    }
  }
}
