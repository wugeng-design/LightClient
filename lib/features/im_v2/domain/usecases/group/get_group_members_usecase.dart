/// Get Group Members UseCase
///
/// 获取群组成员列表的业务逻辑
///
/// Phase 13: 群聊功能
///
/// 职责：
/// - 从数据库查询指定群组的成员
/// - 提供响应式监听
/// - 按角色和昵称排序
///
/// 架构位置：
/// ```
/// UI → GetGroupMembersUseCase → GroupRepository → GroupsDao
/// ```
import '../../entities/group_member.dart';
import '../../repositories/group_repository.dart';

/// 获取群组成员请求
class GetGroupMembersRequest {
  final String groupBareJid;

  const GetGroupMembersRequest({
    required this.groupBareJid,
  });
}

/// 获取群组成员结果
class GetGroupMembersResult {
  final List<ImGroupMember> members;
  final int totalCount;

  const GetGroupMembersResult({
    required this.members,
    required this.totalCount,
  });
}

/// Get Group Members UseCase
class GetGroupMembersUseCase {
  final GroupRepository _groupRepository;

  GetGroupMembersUseCase({
    required GroupRepository groupRepository,
  }) : _groupRepository = groupRepository;

  /// 执行获取成员列表
  ///
  /// 返回排序后的成员列表：owner > admin > member > visitor
  Future<GetGroupMembersResult> execute(GetGroupMembersRequest request) async {
    final members = await _groupRepository.getGroupMembers(request.groupBareJid);
    final count = await _groupRepository.getGroupMemberCount(request.groupBareJid);

    return GetGroupMembersResult(
      members: members,
      totalCount: count,
    );
  }

  /// 监听群组成员变化（响应式）
  ///
  /// 返回 Stream，成员变化时自动推送更新
  Stream<List<ImGroupMember>> watch(String groupBareJid) {
    return _groupRepository.watchGroupMembers(groupBareJid);
  }
}
