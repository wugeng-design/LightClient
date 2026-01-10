import 'package:drift/drift.dart';
import '../../domain/entities/group.dart';
import '../../domain/entities/group_member.dart';
import '../infrastructure/database/app_database.dart' as db;

/// 群组数据映射器
///
/// 负责 Drift Group/GroupMember 模型 ↔ Domain ImGroup/ImGroupMember 实体的转换
///
/// Phase 13: 群聊功能
///
/// 命名约定:
/// - Drift model: db.Group, db.GroupMember (来自 app_database.g.dart)
/// - Domain entity: ImGroup, ImGroupMember (来自 domain/entities/)
class GroupMapper {
  // ============ 群组映射 ============

  /// Drift → Domain
  ///
  /// 将数据库群组模型转换为领域实体
  ///
  /// 字段映射:
  /// - jid → jid
  /// - name → name (v20: 恢复字段名，v12 时曾改为 xmppName)
  /// - description → description
  /// - subject → subject
  /// - myNickname → myNickname
  /// - myRole (string) → myRole (enum)
  /// - isJoined → isJoined
  /// - createdAt → createdAt
  /// - lastActiveAt → lastActiveAt
  ///
  /// v18: 业务字段已迁移到 ApiGroups 表
  /// - memberSyncTime → ApiGroups.memberVersion (此 mapper 使用默认值 0)
  /// - classId → ApiGroups.classId (此 mapper 使用默认值 null)
  static ImGroup toDomain(db.Group dbGroup, {int? memberCount}) {
    return ImGroup(
      roomBareJid: dbGroup.roomBareJid,
      name: dbGroup.name,
      description: dbGroup.description,
      subject: dbGroup.subject,
      myNickname: dbGroup.myNickname,
      myRole: GroupRole.fromString(dbGroup.myRole),
      isJoined: dbGroup.isJoined,
      createdAt: dbGroup.createdAt,
      lastActiveAt: dbGroup.lastActiveAt,
      memberCount: memberCount,
      // v18: 业务字段使用默认值，实际数据从 ApiGroups 获取
      memberSyncTime: 0,
      classId: null,
    );
  }

  /// Domain → Drift Companion (用于插入/更新)
  ///
  /// 将领域实体转换为 Drift Companion
  ///
  /// 注意: syncedAt 由数据库自动设置
  ///
  /// v18: 业务字段已迁移到 ApiGroups 表，此 mapper 不再写入
  /// - memberSyncTime → ApiGroups.memberVersion
  /// - classId → ApiGroups.classId
  static db.GroupsCompanion toCompanion(ImGroup group) {
    return db.GroupsCompanion(
      roomBareJid: Value(group.roomBareJid),
      name: Value(group.name),
      description: Value(group.description),
      subject: Value(group.subject),
      myNickname: Value(group.myNickname),
      myRole: Value(group.myRole.toValue()),
      isJoined: Value(group.isJoined),
      createdAt: Value(group.createdAt),
      lastActiveAt: Value(group.lastActiveAt),
      // v18: 业务字段不再写入 Groups 表，使用 ApiGroups 表
    );
  }

  /// 批量转换 Drift → Domain
  static List<ImGroup> toDomainList(List<db.Group> dbGroupList) {
    return dbGroupList.map((g) => toDomain(g)).toList();
  }

  /// 批量转换 Domain → Drift Companion
  static List<db.GroupsCompanion> toCompanionList(List<ImGroup> groupList) {
    return groupList.map(toCompanion).toList();
  }

  // ============ 群组成员映射 ============

  /// Drift → Domain
  ///
  /// 将数据库群组成员模型转换为领域实体
  ///
  /// ⭐ v13: GroupMembers 表已删除 nickname 字段，只使用 VCard
  /// 数据来源: VCard.nickname（无 fallback）
  ///
  /// 字段映射:
  /// - roomBareJid → roomBareJid
  /// - memberJid → memberXmppJid (DB 使用 memberJid, Domain 使用 memberXmppJid)
  /// - nickname: VCard.nickname（无 fallback，为空时返回空字符串）
  /// - avatar: VCard.avatar
  /// - role (string) → role (enum) - 注意：使用 affiliation 作为角色
  /// - isOnline → isOnline
  /// - isAnonymous → isAnonymous
  /// - joinedAt → joinedAt
  /// - leftAt → leftAt
  ///
  /// v18: 业务字段已迁移到 ApiGroupMembers 表
  /// - uid → ApiGroupMembers.uid (此 mapper 使用默认值 null)
  static ImGroupMember memberToDomain(
    db.GroupMember dbMember,
    {db.VCard? userCache}
  ) {
    // ⭐ v13: 只使用 VCard.nickname，无 fallback（如无业务数据则为空）
    final displayName = userCache?.nickname ?? '';
    final avatarUrl = userCache?.avatar;

    return ImGroupMember(
      roomBareJid: dbMember.roomBareJid,
      memberXmppJid: dbMember.memberJid, // DB: memberJid → Domain: memberXmppJid
      nickname: displayName,  // ✅ 优先使用 VCard.nickname
      // v18: uid 已迁移到 ApiGroupMembers，此处使用 null
      uid: null,
      role: GroupRole.fromString(dbMember.affiliation),
      isOnline: dbMember.isOnline,
      isAnonymous: dbMember.isAnonymous,
      joinedAt: dbMember.joinedAt,
      leftAt: dbMember.leftAt,
      avatar: avatarUrl,  // ✅ 使用 VCard.avatar
    );
  }

  /// Domain → Drift Companion (用于插入/更新)
  ///
  /// 将领域实体转换为 Drift Companion
  /// v13: 删除 nickname 字段（改用 VCard.nickname）
  /// v18: 删除 uid 字段（迁移到 ApiGroupMembers 表）
  static db.GroupMembersCompanion memberToCompanion(ImGroupMember member) {
    return db.GroupMembersCompanion(
      roomBareJid: Value(member.roomBareJid),
      memberJid: Value(member.memberXmppJid), // Domain: memberXmppJid → DB: memberJid
      // v13: nickname 字段已删除，不再写入数据库
      // v18: uid 字段已迁移到 ApiGroupMembers，不再写入 GroupMembers 表
      affiliation: Value(member.role.toValue()),
      isOnline: Value(member.isOnline),
      isAnonymous: Value(member.isAnonymous),
      joinedAt: Value(member.joinedAt),
      leftAt: Value(member.leftAt),
    );
  }

  /// 批量转换 Drift → Domain（旧版本，不含 userCache）
  ///
  /// ⚠️ Deprecated: 请使用 memberToDomainListWithCache()
  static List<ImGroupMember> memberToDomainList(List<db.GroupMember> dbMemberList) {
    return dbMemberList.map((m) => memberToDomain(m)).toList();
  }

  /// v2.7.1: 批量转换 Drift → Domain（支持 ImUserCache）
  ///
  /// 用于从 GroupsDao.watchGroupMembers() 的 JOIN 结果转换为 Domain 实体
  static List<ImGroupMember> memberToDomainListWithCache(
    List<({db.GroupMember member, db.VCard? userCache})> dataList,
  ) {
    return dataList.map((item) => memberToDomain(
      item.member,
      userCache: item.userCache,
    )).toList();
  }

  /// 批量转换 Domain → Drift Companion
  static List<db.GroupMembersCompanion> memberToCompanionList(
    List<ImGroupMember> memberList,
  ) {
    return memberList.map(memberToCompanion).toList();
  }
}
