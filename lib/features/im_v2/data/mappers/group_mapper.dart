import 'package:drift/drift.dart';
import '../../domain/entities/group.dart';
import '../../domain/entities/group_member.dart';
import '../database/app_database.dart' as db;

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
  /// - xmppName → name (v12: 字段重命名)
  /// - description → description
  /// - subject → subject
  /// - myNickname → myNickname
  /// - myRole (string) → myRole (enum)
  /// - isJoined → isJoined
  /// - createdAt → createdAt
  /// - lastActiveAt → lastActiveAt
  /// - memberSyncTime → memberSyncTime
  /// - classId → classId (v2.7.1: 班级群业务 API 集成)
  static ImGroup toDomain(db.Group dbGroup, {int? memberCount}) {
    return ImGroup(
      roomBareJid: dbGroup.roomBareJid,
      name: dbGroup.xmppName,
      description: dbGroup.description,
      subject: dbGroup.subject,
      myNickname: dbGroup.myNickname,
      myRole: GroupRole.fromString(dbGroup.myRole),
      isJoined: dbGroup.isJoined,
      createdAt: dbGroup.createdAt,
      lastActiveAt: dbGroup.lastActiveAt,
      memberCount: memberCount,
      memberSyncTime: dbGroup.memberSyncTime,
      classId: dbGroup.classId,
    );
  }

  /// Domain → Drift Companion (用于插入/更新)
  ///
  /// 将领域实体转换为 Drift Companion
  ///
  /// 注意: syncedAt 由数据库自动设置
  static db.GroupsCompanion toCompanion(ImGroup group) {
    return db.GroupsCompanion(
      roomBareJid: Value(group.roomBareJid),
      xmppName: Value(group.name),
      description: Value(group.description),
      subject: Value(group.subject),
      myNickname: Value(group.myNickname),
      myRole: Value(group.myRole.toValue()),
      isJoined: Value(group.isJoined),
      createdAt: Value(group.createdAt),
      lastActiveAt: Value(group.lastActiveAt),
      memberSyncTime: Value(group.memberSyncTime),
      classId: Value(group.classId),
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
  /// ⭐ v13: GroupMembers 表已删除 nickname 字段，只使用 ImUserCache
  /// 数据来源: ImUserCache.nickname（无 fallback）
  ///
  /// 字段映射:
  /// - roomBareJid → roomBareJid
  /// - memberJid → memberXmppJid (DB 使用 memberJid, Domain 使用 memberXmppJid)
  /// - nickname: ImUserCache.nickname（无 fallback，为空时返回空字符串）
  /// - avatar: ImUserCache.avatar
  /// - uid → uid (v7: 业务系统用户 ID)
  /// - role (string) → role (enum)
  /// - isOnline → isOnline
  /// - isAnonymous → isAnonymous
  /// - joinedAt → joinedAt
  /// - leftAt → leftAt
  static ImGroupMember memberToDomain(
    db.GroupMember dbMember,
    {db.ImUserCacheData? userCache}
  ) {
    // ⭐ v13: 只使用 ImUserCache.nickname，无 fallback（如无业务数据则为空）
    final displayName = userCache?.nickname ?? '';
    final avatarUrl = userCache?.avatar;

    return ImGroupMember(
      roomBareJid: dbMember.roomBareJid,
      memberXmppJid: dbMember.memberJid, // DB: memberJid → Domain: memberXmppJid
      nickname: displayName,  // ✅ 优先使用 ImUserCache.nickname
      uid: dbMember.uid,
      role: GroupRole.fromString(dbMember.role),
      isOnline: dbMember.isOnline,
      isAnonymous: dbMember.isAnonymous,
      joinedAt: dbMember.joinedAt,
      leftAt: dbMember.leftAt,
      avatar: avatarUrl,  // ✅ 使用 ImUserCache.avatar
    );
  }

  /// Domain → Drift Companion (用于插入/更新)
  ///
  /// 将领域实体转换为 Drift Companion
  /// v13: 删除 nickname 字段（改用 ImUserCache.nickname）
  static db.GroupMembersCompanion memberToCompanion(ImGroupMember member) {
    return db.GroupMembersCompanion(
      roomBareJid: Value(member.roomBareJid),
      memberJid: Value(member.memberXmppJid), // Domain: memberXmppJid → DB: memberJid
      // v13: nickname 字段已删除，不再写入数据库
      uid: Value(member.uid),
      role: Value(member.role.toValue()),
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
    List<({db.GroupMember member, db.ImUserCacheData? userCache})> dataList,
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
