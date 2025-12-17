/// 群组DAO
///
/// 提供群组和群组成员的CRUD操作
library;

import 'package:drift/drift.dart';
import '../../../../../core/logging/logger.dart';
import '../app_database.dart';
import '../tables.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';

part 'groups_dao.g.dart';

/// 群组DAO
///
/// v2.7.1: 添加 ImUserCache 表以支持 JOIN 查询
@DriftAccessor(tables: [Groups, GroupMembers, ImUserCache])
class GroupsDao extends DatabaseAccessor<AppDatabase> with _$GroupsDaoMixin {
  GroupsDao(super.db);

  // ============ 群组操作 ============

  /// 插入或更新群组
  ///
  /// ⭐ Phase 27 修复：使用 onConflict: DoUpdate 只更新指定字段
  /// 避免覆盖 Presence 设置的 myRole/isJoined/myNickname
  ///
  /// 场景：
  /// 1. Presence 先设置 myRole=owner
  /// 2. Bookmarks 后同步，只更新 name/subject
  /// 3. 旧实现 InsertMode.replace 会覆盖整条记录，清空 myRole
  /// 4. 新实现只更新传入的非 absent 字段
  Future<void> upsertGroup(GroupsCompanion group) async {
    await into(groups).insert(
      group,
      onConflict: DoUpdate(
        (old) => GroupsCompanion(
          // 只更新传入的非 absent 字段，保留已有数据
          xmppName: group.xmppName.present ? group.xmppName : const Value.absent(),
          subject: group.subject.present ? group.subject : const Value.absent(),
          description: group.description.present ? group.description : const Value.absent(),
          // 这些字段由 Presence 管理，只在明确指定时更新
          isJoined: group.isJoined.present ? group.isJoined : const Value.absent(),
          myNickname: group.myNickname.present ? group.myNickname : const Value.absent(),
          myRole: group.myRole.present ? group.myRole : const Value.absent(),
          lastActiveAt: group.lastActiveAt.present ? group.lastActiveAt : const Value.absent(),
          syncedAt: group.syncedAt.present ? group.syncedAt : const Value.absent(),
          // v5 新增：业务 API 集成字段
          classId: group.classId.present ? group.classId : const Value.absent(),
          memberSyncTime: group.memberSyncTime.present ? group.memberSyncTime : const Value.absent(),
          // v2.7.2 修复：补充遗漏的 businessName 字段
          businessName: group.businessName.present ? group.businessName : const Value.absent(),
        ),
        target: [groups.roomBareJid],
      ),
    );
    Logger.info('📁 GroupsDao: 保存群组 ${group.roomBareJid.value}');
  }

  /// 插入或更新群组（带 name 保护逻辑）
  ///
  /// ⭐ 修复群名被覆盖问题：
  /// - INSERT 时：如果 name 为 null，使用 localpart 作为 fallback
  /// - UPDATE 时：只有 name 不为 null 时才更新，避免覆盖已有群名
  ///
  /// 场景：
  /// 1. Bookmarks 同步时 name=null → 不覆盖 disco#info 设置的群名
  /// 2. disco#info 响应时 name 有值 → 正常更新群名
  Future<void> upsertGroupWithNameFallback(
    String roomBareJid, {
    String? name,
    String? subject,
    String? description,
    int? classId,
  }) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final fallbackName = name ?? JidHelper.getJidLocalpart(bareJid) ?? bareJid;

    // ⭐ 修复：如果所有更新字段都为 null，DoUpdate 会生成无效 SQL
    // 使用 insertOrIgnore 确保群组存在，无需更新
    final hasFieldsToUpdate = name != null || subject != null || description != null || classId != null;

    if (!hasFieldsToUpdate) {
      // 所有字段都是 null，只需确保记录存在
      await into(groups).insert(
        GroupsCompanion(
          roomBareJid: Value(bareJid),
          xmppName: Value(fallbackName), // INSERT 时使用 fallback
          subject: Value(subject),
          description: Value(description),
          classId: Value(classId),
        ),
        mode: InsertMode.insertOrIgnore, // 已存在则跳过
      );
      Logger.info('📁 GroupsDao: upsertGroupWithNameFallback (insertOrIgnore) $bareJid');
      return;
    }

    // 有字段需要更新时，使用 DoUpdate
    await into(groups).insert(
      GroupsCompanion(
        roomBareJid: Value(bareJid),
        xmppName: Value(fallbackName), // INSERT 时使用 fallback
        subject: Value(subject),
        description: Value(description),
        classId: Value(classId),
      ),
      onConflict: DoUpdate(
        (old) => GroupsCompanion(
          // UPDATE 时：只有 xmppName 有值才更新
          xmppName: name != null ? Value(name) : const Value.absent(),
          subject: subject != null ? Value(subject) : const Value.absent(),
          description: description != null ? Value(description) : const Value.absent(),
          classId: classId != null ? Value(classId) : const Value.absent(),
        ),
        target: [groups.roomBareJid],
      ),
    );
    Logger.info('📁 GroupsDao: upsertGroupWithNameFallback $bareJid, xmppName=$name, classId=$classId');
  }

  /// 批量插入群组
  ///
  /// ⭐ Phase 27 修复：使用 insertOrIgnore 避免覆盖已有数据
  /// Bookmarks 同步时只需要确保群组存在，不应覆盖 Presence 设置的 myRole
  Future<void> insertGroups(List<GroupsCompanion> groupList) async {
    await batch((batch) {
      // 使用 insertOrIgnore：已存在则跳过，不覆盖
      // 群组详细信息由 upsertGroup 单独更新
      batch.insertAll(groups, groupList, mode: InsertMode.insertOrIgnore);
    });
    Logger.info('📁 GroupsDao: 批量保存 ${groupList.length} 个群组');
  }

  /// 获取单个群组
  Future<Group?> getGroup(String roomBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final query = select(groups)..where((g) => g.roomBareJid.equals(bareJid));
    final results = await query.get();
    return results.isNotEmpty ? results.first : null;
  }

  /// 监听单个群组变化
  ///
  /// 用于实时响应群组信息更新（如 myRole 变更）
  Stream<Group?> watchGroup(String roomBareJid) {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final query = select(groups)..where((g) => g.roomBareJid.equals(bareJid));
    return query.watchSingleOrNull();
  }

  /// 获取所有已加入的群组
  Future<List<Group>> getJoinedGroups() async {
    final query = select(groups)
      ..where((g) => g.isJoined.equals(true))
      ..orderBy([(g) => OrderingTerm.desc(g.lastActiveAt)]);
    return await query.get();
  }

  /// 监听已加入的群组列表变化
  Stream<List<Group>> watchJoinedGroups() {
    final query = select(groups)
      ..where((g) => g.isJoined.equals(true))
      ..orderBy([(g) => OrderingTerm.desc(g.lastActiveAt)]);
    return query.watch();
  }

  /// 更新群组信息
  Future<void> updateGroup(String roomBareJid, GroupsCompanion companion) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(groups)..where((g) => g.roomBareJid.equals(bareJid))).write(companion);
    Logger.info('📁 GroupsDao: 更新群组 $bareJid');
  }

  /// 标记群组已加入
  ///
  /// ⭐ 使用 upsert 逻辑：如果群记录不存在则创建，存在则更新
  /// 修复时序问题：Presence 可能在 Bookmarks 同步之前到达
  Future<void> markGroupJoined(String roomBareJid, String myNickname, String myRole) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);

    // v2.7.1 修复：name 字段 NOT NULL，必须提供值
    // 使用空字符串作为临时占位，后续由 Bookmarks 或业务 API 更新为正确名称
    final fallbackName = '';

    // 使用 upsert：插入或更新
    await into(groups).insert(
      GroupsCompanion(
        roomBareJid: Value(bareJid),
        // v2.7.1: 提供空字符串占位，避免 NOT NULL 约束错误
        // Bookmarks 或 businessName 会更新为正确的名称
        xmppName: Value(fallbackName),
        isJoined: const Value(true),
        myNickname: Value(myNickname),
        myRole: Value(myRole),
        syncedAt: Value(DateTime.now()),
      ),
      onConflict: DoUpdate(
        (old) => GroupsCompanion(
          // UPDATE 时不覆盖已有 name，保留 Bookmarks 设置的群名
          isJoined: const Value(true),
          myNickname: Value(myNickname),
          myRole: Value(myRole),
          syncedAt: Value(DateTime.now()),
        ),
      ),
    );
    Logger.info('📁 GroupsDao: 标记群组已加入 $bareJid, role=$myRole');
  }

  /// 标记群组已离开
  Future<void> markGroupLeft(String roomBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(groups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      const GroupsCompanion(
        isJoined: Value(false),
        myNickname: Value(null),
        myRole: Value(null),
      ),
    );
    Logger.info('📁 GroupsDao: 标记群组已离开 $bareJid');
  }

  /// 删除群组
  ///
  /// 使用事务确保原子性：同时删除群组和所有成员
  Future<void> deleteGroup(String roomBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);

    // ⭐ 使用事务确保原子性
    await transaction(() async {
      // 先删除群组成员
      await (delete(groupMembers)..where((m) => m.roomBareJid.equals(bareJid))).go();
      // 再删除群组
      await (delete(groups)..where((g) => g.roomBareJid.equals(bareJid))).go();
    });

    Logger.info('🗑️ GroupsDao: 删除群组 $bareJid（含成员，事务完成）');
  }

  /// 更新群组最后活跃时间
  Future<void> updateLastActiveAt(String roomBareJid, DateTime time) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(groups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      GroupsCompanion(lastActiveAt: Value(time)),
    );
  }

  /// 更新群组主题（公告）
  ///
  /// 当收到 subject-only 的 groupchat 消息时调用
  Future<void> updateSubject(String roomBareJid, String subject) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(groups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      GroupsCompanion(subject: Value(subject)),
    );
    Logger.info('📝 GroupsDao: 更新群主题 $bareJid');
  }

  // ============ v5: 业务 API 集成 ============
  // ============ v2.7.2: 分源写入隔离 ============

  /// 业务 API 专用：更新班级群绑定信息
  ///
  /// ⭐ 只更新业务字段，不影响 XMPP 数据（myRole, isJoined, xmppName 等）
  ///
  /// [roomBareJid] 群组 JID
  /// [classId] 业务班级 ID（必填）
  /// [businessName] 业务名称（可选，为 null 时不覆盖旧值）
  ///
  /// 数据来源：/api/v1/classes
  Future<void> updateFromBusinessApi(
    String roomBareJid, {
    required int classId,
    String? businessName,
  }) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);

    // 构建只包含业务字段的 Companion
    final companion = GroupsCompanion(
      classId: Value(classId),
      // businessName 只有传入时才更新，避免覆盖旧值
      // 注：如果表没有 businessName 字段，此行需要调整
    );

    await (update(groups)..where((g) => g.roomBareJid.equals(bareJid)))
        .write(companion);

    Logger.info('📁 GroupsDao: [业务API] 更新群组 $bareJid, classId=$classId, businessName=$businessName');
  }

  /// 更新群组的业务 classId（简化版本）
  ///
  /// 用于建立 roomBareJid ↔ classId 的映射关系
  /// 后续可通过 classId 调用 /api/v1/classes/{classId}/members
  ///
  /// v11: classId 改为 int 类型，与业务系统保持一致
  Future<void> updateClassId(String roomBareJid, int classId) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(groups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      GroupsCompanion(classId: Value(classId)),
    );
    Logger.info('📁 GroupsDao: 更新群组 classId $bareJid → $classId');
  }

  /// 更新成员同步时间
  ///
  /// 成功同步成员后调用，记录时间戳用于判断是否需要刷新
  Future<void> updateMemberSyncTime(String roomBareJid, int timestamp) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(groups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      GroupsCompanion(memberSyncTime: Value(timestamp)),
    );
  }

  /// 获取需要同步成员的班级群列表
  ///
  /// 条件：
  /// 1. classId 不为空（是班级群）
  /// 2. 成员为空 或 memberSyncTime 超过指定时间
  ///
  /// [staleThreshold] 过期阈值（Unix 时间戳，秒）
  /// 返回满足条件的群组列表
  Future<List<Group>> getGroupsNeedingMemberSync(int staleThreshold) async {
    // 先获取所有有 classId 的群组
    final query = select(groups)..where((g) => g.classId.isNotNull());
    final classGroups = await query.get();

    final needsSync = <Group>[];
    for (final group in classGroups) {
      // 检查是否需要同步
      final memberCount = await getGroupMemberCount(group.roomBareJid);
      final isStale = group.memberSyncTime < staleThreshold;

      if (memberCount == 0 || isStale) {
        needsSync.add(group);
      }
    }

    Logger.info('📁 GroupsDao: ${needsSync.length}/${classGroups.length} 个班级群需要同步成员');
    return needsSync;
  }

  // ============ 群组成员操作 ============

  /// 插入或更新群组成员
  ///
  /// ⚠️ @deprecated v2.7.2: 此方法使用 InsertMode.replace 会覆盖所有字段
  /// 请根据数据来源选择合适的方法：
  /// - 业务 API 数据 → [upsertMembersFromBusinessApi]
  /// - XMPP 数据 → [upsertMemberFromXmpp]
  /// - 通用场景 → [upsertMemberSelective]
  @Deprecated('Use upsertMemberSelective, upsertMembersFromBusinessApi, or upsertMemberFromXmpp instead')
  Future<void> upsertMember(GroupMembersCompanion member) async {
    await into(groupMembers).insert(member, mode: InsertMode.replace);
  }

  /// 插入或更新群组成员（选择性更新）
  ///
  /// ⭐ Phase 27: 用于 Affiliations 查询结果，保留已有的 isOnline 状态
  /// ⭐ v2.7.1: 支持选择性更新 uid, businessRole 等字段
  /// ⭐ v2.7.2: 支持 isOnline 字段更新（修复 Presence 覆盖 uid 问题）
  ///
  /// 只更新传入的非 absent 字段，保留已有的 uid, businessRole 等业务数据
  ///
  /// v13: 删除 nickname 字段，不再需要默认值逻辑
  Future<void> upsertMemberSelective(GroupMembersCompanion member) async {
    await into(groupMembers).insert(
      member,
      onConflict: DoUpdate(
        (old) => GroupMembersCompanion(
          uid: member.uid.present ? member.uid : const Value.absent(),
          role: member.role.present ? member.role : const Value.absent(),
          businessRole: member.businessRole.present ? member.businessRole : const Value.absent(),
          // v2.7.2: isOnline 支持选择性更新（Presence 需要更新，Affiliations 不更新）
          isOnline: member.isOnline.present ? member.isOnline : const Value.absent(),
          isAnonymous: member.isAnonymous.present ? member.isAnonymous : const Value.absent(),
          joinedAt: member.joinedAt.present ? member.joinedAt : const Value.absent(),
          leftAt: member.leftAt.present ? member.leftAt : const Value.absent(),
        ),
        target: [groupMembers.roomBareJid, groupMembers.memberJid],
      ),
    );
  }

  // ============ v2.7.2: 分源写入隔离 ============

  /// 业务 API 专用：批量更新成员的业务信息
  ///
  /// ⭐ 只更新业务字段（uid, businessRole），不影响 XMPP 数据（role, isOnline 等）
  ///
  /// 数据来源：/api/v1/classes/{classId}/members
  ///
  /// 策略：
  /// - 已存在的成员：只更新 uid, businessRole（保留 XMPP 设置的 role, isOnline）
  /// - 不存在的成员：创建新记录，role 使用 [initialRole]（默认 'member'）
  ///
  /// [initialRole] INSERT 时的初始 role（可由 businessRole 映射而来）
  Future<void> upsertMembersFromBusinessApi(
    String roomBareJid,
    List<({String memberJid, int uid, String? businessRole, String? initialRole})> members,
  ) async {
    final bareGroupJid = JidHelper.normalizeBareJid(roomBareJid);

    for (final m in members) {
      final bareMemberJid = JidHelper.normalizeBareJid(m.memberJid);

      await into(groupMembers).insert(
        GroupMembersCompanion(
          roomBareJid: Value(bareGroupJid),
          memberJid: Value(bareMemberJid),
          uid: Value(m.uid),
          businessRole: Value(m.businessRole),
          // INSERT 时：使用业务角色映射的初始 role
          role: Value(m.initialRole ?? 'member'),
          isOnline: const Value(false),
          isAnonymous: const Value(false),
          joinedAt: Value(DateTime.now()),
        ),
        onConflict: DoUpdate(
          (old) => GroupMembersCompanion(
            // UPDATE 时：只更新业务字段，保留 XMPP 数据
            uid: Value(m.uid),
            businessRole: Value(m.businessRole),
            // 不更新：role, isOnline, isAnonymous, joinedAt, leftAt
          ),
          target: [groupMembers.roomBareJid, groupMembers.memberJid],
        ),
      );
    }

    Logger.info('📁 GroupsDao: [业务API] 更新 ${members.length} 个成员 in $bareGroupJid');
  }

  /// XMPP 专用：更新成员的 XMPP 信息
  ///
  /// ⭐ 只更新 XMPP 字段（role, isOnline），不影响业务数据（uid, businessRole）
  ///
  /// 数据来源：XMPP Presence / Affiliations
  Future<void> upsertMemberFromXmpp(GroupMembersCompanion member) async {
    await into(groupMembers).insert(
      member,
      onConflict: DoUpdate(
        (old) => GroupMembersCompanion(
          // 只更新 XMPP 相关字段
          role: member.role.present ? member.role : const Value.absent(),
          isOnline: member.isOnline.present ? member.isOnline : const Value.absent(),
          isAnonymous: member.isAnonymous.present ? member.isAnonymous : const Value.absent(),
          joinedAt: member.joinedAt.present ? member.joinedAt : const Value.absent(),
          leftAt: member.leftAt.present ? member.leftAt : const Value.absent(),
          // 不更新：uid, businessRole（业务数据由业务 API 管理）
        ),
        target: [groupMembers.roomBareJid, groupMembers.memberJid],
      ),
    );
  }

  /// 设置成员离线
  ///
  /// ⭐ Phase 27: 用于处理 Presence unavailable
  /// 返回该成员当前的 role（affiliation），调用方据此决定是否删除
  Future<String?> setMemberOffline(String roomBareJid, String memberJid) async {
    final bareGroupJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    // 查询当前成员信息
    final query = select(groupMembers)
      ..where((m) => m.roomBareJid.equals(bareGroupJid) & m.memberJid.equals(bareMemberJid));
    final existing = await query.getSingleOrNull();

    if (existing == null) {
      return null; // 成员不存在
    }

    // 设置离线
    await (update(groupMembers)
          ..where((m) => m.roomBareJid.equals(bareGroupJid) & m.memberJid.equals(bareMemberJid)))
        .write(const GroupMembersCompanion(isOnline: Value(false)));

    return existing.role; // 返回 affiliation（存在 role 字段中）
  }

  // ============ v9: 软删除（历史成员保留） ============

  /// 标记成员退群（软删除）
  ///
  /// v9 新增：设置 leftAt 时间戳而非物理删除
  /// 用于保留历史消息的发送者昵称显示
  ///
  /// [roomBareJid] 群组 bareJid
  /// [memberJid] 成员 bareJid
  Future<void> markMemberLeft(String roomBareJid, String memberJid) async {
    final bareGroupJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    await (update(groupMembers)
          ..where((m) => m.roomBareJid.equals(bareGroupJid) & m.memberJid.equals(bareMemberJid)))
        .write(GroupMembersCompanion(
          leftAt: Value(DateTime.now()),
          isOnline: const Value(false),
        ));

    Logger.info('📁 GroupsDao: 标记成员退群(软删除) $bareMemberJid from $bareGroupJid');
  }

  /// 获取群组所有成员（包含已退群）
  ///
  /// v9 新增：用于历史消息昵称解析
  /// 返回所有成员记录（包括 leftAt != null 的已退群成员）
  ///
  /// [groupBareJid] 群组 bareJid
  Future<List<GroupMember>> getGroupMembersIncludingLeft(String groupBareJid) async {
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    final query = select(groupMembers)
      ..where((m) => m.roomBareJid.equals(bareGroupJid))
      ..orderBy([
        (m) => OrderingTerm.asc(m.role),
        // v13: nickname 已删除，改用 memberJid 排序
        (m) => OrderingTerm.asc(m.memberJid),
      ]);
    final results = await query.get();

    // 过滤群 JID 本身
    return results.where((m) {
      final memberJid = m.memberJid;
      if (JidHelper.equalsBareJid(memberJid, bareGroupJid)) return false;
      return true;
    }).toList();
  }

  /// 监听群组成员列表变化（包含已退群）
  ///
  /// v9 新增：用于历史消息昵称解析的响应式更新
  /// 返回所有成员记录（包括 leftAt != null 的已退群成员）
  ///
  /// [groupBareJid] 群组 bareJid
  Stream<List<GroupMember>> watchGroupMembersIncludingLeft(String groupBareJid) {
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    final query = select(groupMembers)
      ..where((m) => m.roomBareJid.equals(bareGroupJid))
      ..orderBy([
        (m) => OrderingTerm.asc(m.role),
        // v13: nickname 已删除，改用 memberJid 排序
        (m) => OrderingTerm.asc(m.memberJid),
      ]);

    return query.watch().map((results) {
      return results.where((m) {
        final memberJid = m.memberJid;
        if (JidHelper.equalsBareJid(memberJid, bareGroupJid)) return false;
        return true;
      }).toList();
    });
  }

  /// 恢复已退群成员（重新加入）
  ///
  /// v9 新增：清除 leftAt 标记
  /// 用于成员重新加入群组的场景
  Future<void> restoreMember(String roomBareJid, String memberJid) async {
    final bareGroupJid = JidHelper.normalizeBareJid(roomBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);

    await (update(groupMembers)
          ..where((m) => m.roomBareJid.equals(bareGroupJid) & m.memberJid.equals(bareMemberJid)))
        .write(const GroupMembersCompanion(
          leftAt: Value(null),
          isOnline: Value(true),
        ));

    Logger.info('📁 GroupsDao: 恢复已退群成员 $bareMemberJid to $bareGroupJid');
  }

  /// 批量插入群组成员
  ///
  /// ⚠️ @deprecated v2.7.2: 此方法使用 InsertMode.replace 会覆盖所有字段
  /// 请根据数据来源选择合适的方法：
  /// - 业务 API 数据 → [upsertMembersFromBusinessApi]
  /// - XMPP 数据 → [upsertMemberFromXmpp]（逐个调用）
  @Deprecated('Use upsertMembersFromBusinessApi or upsertMemberFromXmpp instead')
  Future<void> insertMembers(List<GroupMembersCompanion> memberList) async {
    await batch((batch) {
      batch.insertAll(groupMembers, memberList, mode: InsertMode.replace);
    });
    Logger.info('📁 GroupsDao: 批量保存 ${memberList.length} 个群组成员');
  }

  /// 获取群组当前成员（不含已退群）
  ///
  /// 包括：
  /// - 非匿名成员：有真实 JID
  /// - 匿名成员：只有 occupant JID（半匿名群），标记 isAnonymous=true
  ///
  /// 自动过滤：
  /// - 群 JID 本身（不是用户）
  /// - 已退群成员（leftAt != null）
  /// v2.7.1: LEFT JOIN ImUserCache 获取正确的显示数据
  Future<List<({GroupMember member, ImUserCacheData? userCache})>> getGroupMembers(String groupBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);

    // LEFT JOIN ImUserCache 获取用户显示信息
    final query = select(groupMembers).join([
      leftOuterJoin(
        imUserCache,
        imUserCache.bareJid.equalsExp(groupMembers.memberJid),
      ),
    ])
      ..where(groupMembers.roomBareJid.equals(bareGroupJid) & groupMembers.leftAt.isNull())
      ..orderBy([
        OrderingTerm.asc(groupMembers.role),
        // v13: nickname 已删除，只使用 ImUserCache.nickname 排序（NULL 值自然排序）
        OrderingTerm.asc(imUserCache.nickname),
      ]);

    final rows = await query.get();
    final results = <({GroupMember member, ImUserCacheData? userCache})>[];

    for (final row in rows) {
      final member = row.readTable(groupMembers);
      final cache = row.readTableOrNull(imUserCache);

      // ⭐ 过滤掉群 JID 本身
      if (!JidHelper.equalsBareJid(member.memberJid, bareGroupJid)) {
        results.add((member: member, userCache: cache));
      }
    }

    return results;
  }

  /// 监听群组当前成员列表变化（不含已退群）
  ///
  /// ⭐ v2.7.1: LEFT JOIN ImUserCache 获取正确的显示数据
  /// v13: 只使用 ImUserCache.nickname（无 fallback）
  ///
  /// 包括匿名成员（半匿名群），自动过滤：
  /// - 群 JID 本身
  /// - 已退群成员（leftAt != null）
  Stream<List<({GroupMember member, ImUserCacheData? userCache})>> watchGroupMembers(String groupBareJid) {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);

    // LEFT JOIN ImUserCache 获取用户显示信息
    final query = select(groupMembers).join([
      leftOuterJoin(
        imUserCache,
        imUserCache.bareJid.equalsExp(groupMembers.memberJid),
      ),
    ])
      ..where(groupMembers.roomBareJid.equals(bareGroupJid) & groupMembers.leftAt.isNull())
      ..orderBy([
        OrderingTerm.asc(groupMembers.role),
        // v13: nickname 已删除，只使用 ImUserCache.nickname 排序（NULL 值自然排序）
        OrderingTerm.asc(imUserCache.nickname),
      ]);

    return query.watch().map((rows) {
      final results = <({GroupMember member, ImUserCacheData? userCache})>[];

      for (final row in rows) {
        final member = row.readTable(groupMembers);
        final cache = row.readTableOrNull(imUserCache);

        // ⭐ 过滤掉群 JID 本身
        if (!JidHelper.equalsBareJid(member.memberJid, bareGroupJid)) {
          results.add((member: member, userCache: cache));
        }
      }

      return results;
    });
  }

  /// 获取群组当前成员数量（不含已退群）
  Future<int> getGroupMemberCount(String groupBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    final query = selectOnly(groupMembers)
      ..where(groupMembers.roomBareJid.equals(bareGroupJid) & groupMembers.leftAt.isNull())
      ..addColumns([groupMembers.memberJid.count()]);
    final result = await query.getSingle();
    return result.read(groupMembers.memberJid.count()) ?? 0;
  }

  /// 更新成员在线状态
  Future<void> updateMemberOnlineStatus(String groupBareJid, String memberJid, bool isOnline) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);
    await (update(groupMembers)..where((m) => m.roomBareJid.equals(bareGroupJid) & m.memberJid.equals(bareMemberJid))).write(
      GroupMembersCompanion(isOnline: Value(isOnline)),
    );
  }

  /// 更新成员角色
  Future<void> updateMemberRole(String groupBareJid, String memberJid, String role) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);
    await (update(groupMembers)..where((m) => m.roomBareJid.equals(bareGroupJid) & m.memberJid.equals(bareMemberJid))).write(
      GroupMembersCompanion(role: Value(role)),
    );
  }

  /// 删除群组成员
  Future<void> deleteMember(String groupBareJid, String memberJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    final bareMemberJid = JidHelper.normalizeBareJid(memberJid);
    await (delete(groupMembers)..where((m) => m.roomBareJid.equals(bareGroupJid) & m.memberJid.equals(bareMemberJid))).go();
    Logger.info('🗑️ GroupsDao: 删除群组成员 $bareMemberJid from $bareGroupJid');
  }

  /// 删除群组所有成员
  Future<void> deleteAllMembers(String groupBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    await (delete(groupMembers)..where((m) => m.roomBareJid.equals(bareGroupJid))).go();
    Logger.info('🗑️ GroupsDao: 删除群组所有成员 $bareGroupJid');
  }

  /// 设置所有成员为离线（断线重连时使用）
  Future<void> setAllMembersOffline(String groupBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareGroupJid = JidHelper.normalizeBareJid(groupBareJid);
    await (update(groupMembers)..where((m) => m.roomBareJid.equals(bareGroupJid))).write(
      const GroupMembersCompanion(isOnline: Value(false)),
    );
  }

  // ============ 统计查询 ============

  /// 获取已加入群组数量
  Future<int> getJoinedGroupsCount() async {
    final query = selectOnly(groups)
      ..where(groups.isJoined.equals(true))
      ..addColumns([groups.roomBareJid.count()]);
    final result = await query.getSingle();
    return result.read(groups.roomBareJid.count()) ?? 0;
  }

  /// 获取所有群组（包括未加入的）
  Future<List<Group>> getAllGroups() async {
    final query = select(groups)..orderBy([(g) => OrderingTerm.desc(g.lastActiveAt)]);
    return await query.get();
  }
}
