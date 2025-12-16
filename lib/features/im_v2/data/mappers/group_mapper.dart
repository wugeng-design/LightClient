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
  /// - name → name
  /// - description → description
  /// - subject → subject
  /// - myNickname → myNickname
  /// - myRole (string) → myRole (enum)
  /// - isJoined → isJoined
  /// - createdAt → createdAt
  /// - lastActiveAt → lastActiveAt
  /// - memberSyncTime → memberSyncTime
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
      memberSyncTime: dbGroup.memberSyncTime,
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
      name: Value(group.name),
      description: Value(group.description),
      subject: Value(group.subject),
      myNickname: Value(group.myNickname),
      myRole: Value(group.myRole.toValue()),
      isJoined: Value(group.isJoined),
      createdAt: Value(group.createdAt),
      lastActiveAt: Value(group.lastActiveAt),
      memberSyncTime: Value(group.memberSyncTime),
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
  /// 字段映射:
  /// - roomBareJid → roomBareJid
  /// - memberJid → memberXmppJid (DB 使用 memberJid, Domain 使用 memberXmppJid)
  /// - nickname → nickname
  /// - role (string) → role (enum)
  /// - isOnline → isOnline
  /// - isAnonymous → isAnonymous
  /// - joinedAt → joinedAt
  static ImGroupMember memberToDomain(db.GroupMember dbMember, {String? avatar}) {
    return ImGroupMember(
      roomBareJid: dbMember.roomBareJid,
      memberXmppJid: dbMember.memberJid, // DB: memberJid → Domain: memberXmppJid
      nickname: dbMember.nickname,
      role: GroupRole.fromString(dbMember.role),
      isOnline: dbMember.isOnline,
      isAnonymous: dbMember.isAnonymous,
      joinedAt: dbMember.joinedAt,
      avatar: avatar,
    );
  }

  /// Domain → Drift Companion (用于插入/更新)
  ///
  /// 将领域实体转换为 Drift Companion
  static db.GroupMembersCompanion memberToCompanion(ImGroupMember member) {
    return db.GroupMembersCompanion(
      roomBareJid: Value(member.roomBareJid),
      memberJid: Value(member.memberXmppJid), // Domain: memberXmppJid → DB: memberJid
      nickname: Value(member.nickname),
      role: Value(member.role.toValue()),
      isOnline: Value(member.isOnline),
      isAnonymous: Value(member.isAnonymous),
      joinedAt: Value(member.joinedAt),
    );
  }

  /// 批量转换 Drift → Domain
  static List<ImGroupMember> memberToDomainList(List<db.GroupMember> dbMemberList) {
    return dbMemberList.map((m) => memberToDomain(m)).toList();
  }

  /// 批量转换 Domain → Drift Companion
  static List<db.GroupMembersCompanion> memberToCompanionList(
    List<ImGroupMember> memberList,
  ) {
    return memberList.map(memberToCompanion).toList();
  }
}
