/// 业务 API 群成员 DAO
///
/// v15: 管理业务 API 群成员数据（与 XMPP GroupMembers 表独立）
/// v16: 移除 businessRole 字段，改用 ImUserCache.role（跨群统一）
/// v2.9.1: JOIN ApiUsers 表获取用户详情（apiIncremental 模式）
///
/// 设计原则：
/// - 完全独立于 XMPP 表，互不覆盖
/// - 通过 memberJid JOIN ApiUsers 获取用户名称和头像
/// - 业务角色存储在 ApiGroupMembers.businessRole（群内角色）
library;

import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../app_database.dart';
import '../tables.dart';

part 'api_group_members_dao.g.dart';

/// 业务 API 群成员 DAO
///
/// 提供业务群成员的 CRUD 操作，支持：
/// - 按群查询成员
/// - 活跃成员过滤（isActive）
/// - LEFT JOIN ApiUsers 获取用户详情（名称、头像）
/// - LEFT JOIN VCards 作为昵称 fallback（当 ApiUsers.name 为空时）
@DriftAccessor(tables: [ApiGroupMembers, ApiUsers, VCards])
class ApiGroupMembersDao extends DatabaseAccessor<AppDatabase>
    with _$ApiGroupMembersDaoMixin {
  ApiGroupMembersDao(super.db);

  // ============ CRUD 操作 ============

  /// 插入或更新成员
  ///
  /// 使用 upsert 策略：已存在则更新，不存在则创建
  Future<void> upsertMember(ApiGroupMembersCompanion member) async {
    final bareRoomJid = JidHelper.normalizeBareJid(member.roomBareJid.value);
    final bareMemberJid = JidHelper.normalizeBareJid(member.memberJid.value);

    await into(apiGroupMembers).insert(
      member.copyWith(
        roomBareJid: Value(bareRoomJid),
        memberJid: Value(bareMemberJid),
      ),
      onConflict: DoUpdate(
        (old) => ApiGroupMembersCompanion(
          uid: member.uid.present ? member.uid : const Value.absent(),
          joinedAt: member.joinedAt.present ? member.joinedAt : const Value.absent(),
          isActive: member.isActive.present ? member.isActive : const Value.absent(),
          syncedAt: Value(DateTime.now()),
        ),
        target: [apiGroupMembers.roomBareJid, apiGroupMembers.memberJid],
      ),
    );
  }

  /// 批量同步成员
  ///
  /// 策略：
  /// 1. 将 API 返回的成员标记为 isActive = true
  /// 2. 不在列表中的现有成员标记为 isActive = false（保留信息）
  /// 3. 用户信息写入 ImUserCache（由调用方处理）
  ///
  /// [roomBareJid] 群组 JID
  /// [members] API 返回的成员列表
  /// [skipSoftDelete] 为 true 时跳过软删除（不将缺失成员标记为 inactive）
  /// 返回同步结果统计
  Future<({int added, int updated, int removed})> syncMembers(
    String roomBareJid,
    List<ApiGroupMembersCompanion> members, {
    bool skipSoftDelete = false,
  }) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final newMemberJids = <String>{};
    final seenUids = <int>{}; // 🔧 按 uid 去重

    int added = 0, updated = 0;

    imLogInfo('📁 ApiGroupMembersDao: 开始同步 ${members.length} 个成员到 $bareRoomJid');

    // 1. 插入/更新新成员
    for (final member in members) {
      final bareMemberJid = JidHelper.normalizeBareJid(member.memberJid.value);
      final uid = member.uid.present ? member.uid.value : null;

      // 🔧 优先按 uid 去重（同一用户可能有多个 JID）
      if (uid != null) {
        if (seenUids.contains(uid)) {
          imLogWarn('📁 ApiGroupMembersDao: 重复 uid 被跳过: uid=$uid, jid=$bareMemberJid');
          continue;
        }
        seenUids.add(uid);
      }

      // 检查 Set 添加前是否已存在（检测重复 JID）
      final wasAlreadyInSet = newMemberJids.contains(bareMemberJid);
      newMemberJids.add(bareMemberJid);

      if (wasAlreadyInSet) {
        imLogWarn('📁 ApiGroupMembersDao: 重复 JID 被跳过: $bareMemberJid (uid=$uid)');
        continue; // 跳过重复的 JID，避免覆盖
      }

      // 检查是否已存在
      final existing = await getMember(bareRoomJid, bareMemberJid);

      // 🔧 清理旧 JID：如果同一 uid 存在不同的旧 JID，删除旧记录
      if (uid != null) {
        final oldRecord = await getMemberByUid(bareRoomJid, uid);
        if (oldRecord != null && oldRecord.memberJid != bareMemberJid) {
          imLogInfo('📁 ApiGroupMembersDao: 清理旧 JID ${oldRecord.memberJid} (uid=$uid 迁移到 $bareMemberJid)');
          await deleteMember(bareRoomJid, oldRecord.memberJid);
        }
      }

      // 确保 isActive = true
      await upsertMember(member.copyWith(
        isActive: const Value(true),
      ));

      if (existing == null) {
        added++;
      } else {
        updated++;
      }
    }

    imLogInfo('📁 ApiGroupMembersDao: 处理完成 - 输入 ${members.length} 个，去重后 ${newMemberJids.length} 个');

    // 2. 标记不在列表中的成员为非活跃（可选）
    int removed = 0;
    if (!skipSoftDelete) {
      removed = await _markMissingAsInactive(bareRoomJid, newMemberJids);
    }

    imLogInfo('📁 ApiGroupMembersDao: 同步 $bareRoomJid 成员 - 新增 $added，更新 $updated，移除 $removed${skipSoftDelete ? ' (跳过软删除)' : ''}');

    return (added: added, updated: updated, removed: removed);
  }

  /// 标记不在列表中的成员为非活跃
  Future<int> _markMissingAsInactive(
    String roomBareJid,
    Set<String> activeMemberJids,
  ) async {
    // 获取当前所有活跃成员
    final currentActive = await getActiveMembers(roomBareJid);

    int removed = 0;
    for (final member in currentActive) {
      if (!activeMemberJids.contains(member.memberJid)) {
        await setMemberInactive(roomBareJid, member.memberJid);
        removed++;
      }
    }

    return removed;
  }

  /// 获取单个成员
  Future<ApiGroupMember?> getMember(String roomBareJid, String memberJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    final query = select(apiGroupMembers)
      ..where((m) =>
          m.roomBareJid.equals(bareRoomJid) & m.memberJid.equals(bareMemberJid));
    return await query.getSingleOrNull();
  }

  /// 获取单个成员（含用户详情）
  ///
  /// v2.9.1: JOIN ApiUsers 获取昵称、头像
  Future<({ApiGroupMember member, ApiUser? userInfo})?> getMemberWithDetails(
    String roomBareJid,
    String memberJid,
  ) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    final query = select(apiGroupMembers).join([
      leftOuterJoin(
        apiUsers,
        apiUsers.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
    ])
      ..where(apiGroupMembers.roomBareJid.equals(bareRoomJid) &
          apiGroupMembers.memberJid.equals(bareMemberJid));

    final row = await query.getSingleOrNull();
    if (row == null) return null;

    return (
      member: row.readTable(apiGroupMembers),
      userInfo: row.readTableOrNull(apiUsers),
    );
  }

  /// 删除成员
  Future<void> deleteMember(String roomBareJid, String memberJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    await (delete(apiGroupMembers)
          ..where((m) =>
              m.roomBareJid.equals(bareRoomJid) &
              m.memberJid.equals(bareMemberJid)))
        .go();
    imLogInfo('🗑️ ApiGroupMembersDao: 删除成员 $bareMemberJid from $bareRoomJid');
  }

  /// 删除群组所有成员
  Future<void> deleteAllMembers(String roomBareJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    await (delete(apiGroupMembers)
          ..where((m) => m.roomBareJid.equals(bareRoomJid)))
        .go();
    imLogInfo('🗑️ ApiGroupMembersDao: 删除群组所有成员 $bareRoomJid');
  }

  // ============ 活跃成员查询 ============

  /// 获取活跃成员列表（isActive = true）
  ///
  /// v16: 移除 businessRole 排序，仅按 memberJid 排序
  /// 如需按角色排序，请使用 getActiveMembersWithDetails 并通过 ImUserCache.role 排序
  Future<List<ApiGroupMember>> getActiveMembers(String roomBareJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers)
      ..where((m) =>
          m.roomBareJid.equals(bareRoomJid) & m.isActive.equals(true))
      ..orderBy([
        (m) => OrderingTerm.asc(m.memberJid),
      ]);

    return await query.get();
  }

  /// 监听活跃成员列表
  ///
  /// v16: 移除 businessRole 排序
  Stream<List<ApiGroupMember>> watchActiveMembers(String roomBareJid) {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers)
      ..where((m) =>
          m.roomBareJid.equals(bareRoomJid) & m.isActive.equals(true))
      ..orderBy([
        (m) => OrderingTerm.asc(m.memberJid),
      ]);

    return query.watch();
  }

  /// 获取活跃成员（含用户详情）
  ///
  /// LEFT JOIN ApiUsers 获取昵称、头像、角色等信息
  /// LEFT JOIN VCards 作为昵称 fallback（当 ApiUsers.name 为空时）
  /// v2.9.1: 改为 JOIN ApiUsers（apiIncremental 模式）
  Future<List<({ApiGroupMember member, ApiUser? userInfo, VCard? vcard})>>
      getActiveMembersWithDetails(String roomBareJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers).join([
      leftOuterJoin(
        apiUsers,
        apiUsers.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
      leftOuterJoin(
        vCards,
        vCards.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
    ])
      ..where(apiGroupMembers.roomBareJid.equals(bareRoomJid) &
          apiGroupMembers.isActive.equals(true))
      ..orderBy([
        // v18: 使用 ApiGroupMembers.businessRole 排序
        OrderingTerm.asc(apiGroupMembers.businessRole),
        OrderingTerm.asc(apiUsers.name),
      ]);

    final rows = await query.get();

    return rows.map((row) {
      return (
        member: row.readTable(apiGroupMembers),
        userInfo: row.readTableOrNull(apiUsers),
        vcard: row.readTableOrNull(vCards),
      );
    }).toList();
  }

  /// 监听活跃成员（含用户详情）
  ///
  /// LEFT JOIN VCards 作为昵称 fallback（当 ApiUsers.name 为空时）
  /// v2.9.1: 改为 JOIN ApiUsers（apiIncremental 模式）
  Stream<List<({ApiGroupMember member, ApiUser? userInfo, VCard? vcard})>>
      watchActiveMembersWithDetails(String roomBareJid) {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers).join([
      leftOuterJoin(
        apiUsers,
        apiUsers.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
      leftOuterJoin(
        vCards,
        vCards.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
    ])
      ..where(apiGroupMembers.roomBareJid.equals(bareRoomJid) &
          apiGroupMembers.isActive.equals(true))
      ..orderBy([
        // v18: 使用 ApiGroupMembers.businessRole 排序
        OrderingTerm.asc(apiGroupMembers.businessRole),
        OrderingTerm.asc(apiUsers.name),
      ]);

    return query.watch().map((rows) {
      return rows.map((row) {
        return (
          member: row.readTable(apiGroupMembers),
          userInfo: row.readTableOrNull(apiUsers),
          vcard: row.readTableOrNull(vCards),
        );
      }).toList();
    });
  }

  /// 获取活跃成员数量
  Future<int> getActiveMemberCount(String roomBareJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = selectOnly(apiGroupMembers)
      ..where(apiGroupMembers.roomBareJid.equals(bareRoomJid) &
          apiGroupMembers.isActive.equals(true))
      ..addColumns([apiGroupMembers.memberJid.count()]);

    final result = await query.getSingle();
    return result.read(apiGroupMembers.memberJid.count()) ?? 0;
  }

  // ============ 所有成员查询（含历史） ============

  /// 获取所有成员（包含非活跃）
  ///
  /// 用于历史消息发送者信息解析
  /// v16: 移除 businessRole 排序
  Future<List<ApiGroupMember>> getAllMembers(String roomBareJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers)
      ..where((m) => m.roomBareJid.equals(bareRoomJid))
      ..orderBy([
        (m) => OrderingTerm.desc(m.isActive), // 活跃成员优先
        (m) => OrderingTerm.asc(m.memberJid),
      ]);

    return await query.get();
  }

  /// 获取所有成员（含用户详情）
  ///
  /// v2.9.1: 改为 JOIN ApiUsers（apiIncremental 模式）
  Future<List<({ApiGroupMember member, ApiUser? userInfo})>>
      getAllMembersWithDetails(String roomBareJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers).join([
      leftOuterJoin(
        apiUsers,
        apiUsers.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
    ])
      ..where(apiGroupMembers.roomBareJid.equals(bareRoomJid))
      ..orderBy([
        OrderingTerm.desc(apiGroupMembers.isActive),
        // v18: 使用 ApiGroupMembers.businessRole 排序
        OrderingTerm.asc(apiGroupMembers.businessRole),
        OrderingTerm.asc(apiUsers.name),
      ]);

    final rows = await query.get();

    return rows.map((row) {
      return (
        member: row.readTable(apiGroupMembers),
        userInfo: row.readTableOrNull(apiUsers),
      );
    }).toList();
  }

  // ============ 状态管理 ============

  /// 设置成员为非活跃
  ///
  /// 不删除记录，只标记 isActive = false
  Future<void> setMemberInactive(String roomBareJid, String memberJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    await (update(apiGroupMembers)
          ..where((m) =>
              m.roomBareJid.equals(bareRoomJid) &
              m.memberJid.equals(bareMemberJid)))
        .write(ApiGroupMembersCompanion(
      isActive: const Value(false),
      syncedAt: Value(DateTime.now()),
    ));
  }

  /// 恢复成员为活跃
  ///
  /// 成员重新加入群组时调用
  Future<void> setMemberActive(String roomBareJid, String memberJid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    await (update(apiGroupMembers)
          ..where((m) =>
              m.roomBareJid.equals(bareRoomJid) &
              m.memberJid.equals(bareMemberJid)))
        .write(ApiGroupMembersCompanion(
      isActive: const Value(true),
      syncedAt: Value(DateTime.now()),
    ));
  }

  // ============ 按角色查询（通过 ApiGroupMembers.businessRole） ============

  /// 获取指定角色的成员（含用户详情）
  ///
  /// v2.9.1: 改为 JOIN ApiUsers（apiIncremental 模式）
  ///
  /// [roomBareJid] 群组 JID
  /// [role] 业务角色：student, teacher, admin 等
  Future<List<({ApiGroupMember member, ApiUser? userInfo})>>
      getMembersByRole(String roomBareJid, String role) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers).join([
      leftOuterJoin(
        apiUsers,
        apiUsers.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
    ])
      ..where(apiGroupMembers.roomBareJid.equals(bareRoomJid) &
          apiGroupMembers.isActive.equals(true) &
          // v18: 使用 ApiGroupMembers.businessRole 查询
          apiGroupMembers.businessRole.equals(role))
      ..orderBy([OrderingTerm.asc(apiUsers.name)]);

    final rows = await query.get();

    return rows.map((row) {
      return (
        member: row.readTable(apiGroupMembers),
        userInfo: row.readTableOrNull(apiUsers),
      );
    }).toList();
  }

  /// 获取群管理员列表（含用户详情）
  ///
  /// v2.9.1: 改为 JOIN ApiUsers
  Future<List<({ApiGroupMember member, ApiUser? userInfo})>>
      getAdmins(String roomBareJid) async {
    return await getMembersByRole(roomBareJid, 'admin');
  }

  /// 获取群老师列表（含用户详情）
  ///
  /// v2.9.1: 改为 JOIN ApiUsers
  Future<List<({ApiGroupMember member, ApiUser? userInfo})>>
      getTeachers(String roomBareJid) async {
    return await getMembersByRole(roomBareJid, 'teacher');
  }

  // ============ UID 关联 ============

  /// 根据 uid 查找成员
  Future<ApiGroupMember?> getMemberByUid(String roomBareJid, int uid) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers)
      ..where((m) =>
          m.roomBareJid.equals(bareRoomJid) & m.uid.equals(uid));

    return await query.getSingleOrNull();
  }

  /// 根据 uid 查找成员（含用户详情）
  ///
  /// v2.9.1: JOIN ApiUsers 获取昵称、头像
  Future<({ApiGroupMember member, ApiUser? userInfo})?> getMemberByUidWithDetails(
    String roomBareJid,
    int uid,
  ) async {
    final bareRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final query = select(apiGroupMembers).join([
      leftOuterJoin(
        apiUsers,
        apiUsers.bareJid.equalsExp(apiGroupMembers.memberJid),
      ),
    ])
      ..where(apiGroupMembers.roomBareJid.equals(bareRoomJid) &
          apiGroupMembers.uid.equals(uid));

    final row = await query.getSingleOrNull();
    if (row == null) return null;

    return (
      member: row.readTable(apiGroupMembers),
      userInfo: row.readTableOrNull(apiUsers),
    );
  }

  /// 根据 uid 获取成员 JID
  Future<String?> getJidByUid(String roomBareJid, int uid) async {
    final member = await getMemberByUid(roomBareJid, uid);
    return member?.memberJid;
  }

  // ============ 批量操作 ============

  /// 清空指定群组的所有成员
  Future<void> clearGroupMembers(String roomBareJid) async {
    await deleteAllMembers(roomBareJid);
  }

  /// 清空所有数据
  ///
  /// 用于登出或切换用户时
  Future<void> clearAll() async {
    await delete(apiGroupMembers).go();
    imLogInfo('🗑️ ApiGroupMembersDao: 清空所有成员数据');
  }

  // ============ 统计 ============

  /// 获取群成员统计
  Future<({int active, int inactive, int total})> getMemberStats(
    String roomBareJid,
  ) async {
    final all = await getAllMembers(roomBareJid);

    int active = 0, inactive = 0;
    for (final m in all) {
      if (m.isActive) {
        active++;
      } else {
        inactive++;
      }
    }

    return (active: active, inactive: inactive, total: all.length);
  }
}
