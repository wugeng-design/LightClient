import '../entities/group.dart';
import '../entities/group_member.dart';

/// 群组仓库接口
///
/// 定义群组数据访问的抽象接口，遵循 Clean Architecture 原则
/// 具体实现在 data 层（GroupRepositoryImpl）
///
/// Phase 13: 群聊功能
abstract class GroupRepository {
  // ============ 群组查询 ============

  /// 监听已加入的群组列表（响应式）
  ///
  /// 返回 Stream，数据库变化时自动推送更新
  /// 排序规则：最后活跃时间倒序
  ///
  /// 用于 UI 层的 StreamProvider
  Stream<List<ImGroup>> watchJoinedGroups();

  /// 获取所有已加入的群组（一次性）
  ///
  /// 用于非响应式场景
  Future<List<ImGroup>> getJoinedGroups();

  /// 根据 JID 获取单个群组
  ///
  /// 返回 null 如果群组不存在
  Future<ImGroup?> getGroupByJid(String roomBareJid);

  /// 获取已加入群组数量
  Future<int> getJoinedGroupsCount();

  // ============ 群组操作 ============

  /// 创建群组
  ///
  /// [name] 群组名称
  /// [memberBareJids] 初始成员 bareJid 列表
  /// [description] 群组描述（可选）
  ///
  /// 返回创建的群组
  /// 注意：仅管理员可创建群组（权限检查在 UseCase 层）
  Future<ImGroup> createGroup({
    required String name,
    required List<String> memberBareJids,
    String? description,
  });

  /// 加入群组
  ///
  /// [groupBareJid] 群组 JID
  /// [nickname] 我的昵称（在群组中显示）
  /// [displayName] 群组显示名称（可选，用于班级群等已知名称的场景）
  Future<void> joinGroup(String groupBareJid, String nickname, {String? displayName});

  /// 离开群组
  ///
  /// [groupBareJid] 群组 JID
  /// 注意：群主不能直接离开，需要先转让或解散
  Future<void> leaveGroup(String groupBareJid);

  /// 解散群组
  ///
  /// [groupBareJid] 群组 JID
  /// 仅群主可操作
  Future<void> disbandGroup(String groupBareJid);

  /// 更新群组信息
  ///
  /// [groupBareJid] 群组 JID
  /// [name] 新名称（可选）
  /// [description] 新描述（可选）
  /// [subject] 新主题（可选）
  Future<void> updateGroupInfo({
    required String groupBareJid,
    String? name,
    String? description,
    String? subject,
  });

  /// 保存群组到本地（收到群组信息时调用）
  Future<void> saveGroup(ImGroup group);

  /// 更新群组的业务 classId
  ///
  /// v2.7.2: 收口到 Repository，Presentation 层不再直接访问 DAO
  /// 用于建立 roomBareJid ↔ classId 的映射关系
  Future<void> updateClassId(String roomBareJid, int classId);

  /// 删除本地群组数据
  Future<void> deleteGroup(String groupBareJid);

  /// 监听单个群组信息变化（响应式）
  ///
  /// 用于实时响应群组信息更新（如 myRole 变更）
  Stream<ImGroup?> watchGroup(String groupBareJid);

  // ============ 成员查询 ============

  /// 监听群组成员列表（响应式）
  ///
  /// 排序规则：角色优先（owner > admin > member > visitor）→ 昵称字母序
  Stream<List<ImGroupMember>> watchGroupMembers(String groupBareJid);

  /// 获取群组所有成员（一次性）
  Future<List<ImGroupMember>> getGroupMembers(String groupBareJid);

  /// 获取群组成员数量
  Future<int> getGroupMemberCount(String groupBareJid);

  // ============ 成员操作 ============

  /// 邀请成员加入群组
  ///
  /// [groupBareJid] 群组 JID
  /// [memberBareJids] 被邀请的成员 bareJid 列表
  /// 仅管理员可操作
  Future<void> inviteMembers(String groupBareJid, List<String> memberBareJids);

  /// 移除群组成员
  ///
  /// [groupBareJid] 群组 JID
  /// [memberBareJid] 被移除的成员 bareJid
  /// 仅管理员可操作，且不能移除群主
  Future<void> removeMember(String groupBareJid, String memberBareJid);

  /// 更新成员角色
  ///
  /// [groupBareJid] 群组 JID
  /// [memberBareJid] 成员 bareJid
  /// [role] 新角色
  /// 仅群主可操作
  Future<void> updateMemberRole(
    String groupBareJid,
    String memberBareJid,
    GroupRole role,
  );

  /// 保存成员到本地（收到成员信息时调用）
  Future<void> saveMember(ImGroupMember member);

  /// 批量保存成员
  Future<void> saveMembers(List<ImGroupMember> members);

  /// 删除本地成员数据
  Future<void> deleteMember(String groupBareJid, String memberBareJid);

  /// 更新成员在线状态
  Future<void> updateMemberOnlineStatus(
    String groupBareJid,
    String memberBareJid,
    bool isOnline,
  );

  /// 设置群组所有成员为离线（断线重连时使用）
  Future<void> setAllMembersOffline(String groupBareJid);
}
