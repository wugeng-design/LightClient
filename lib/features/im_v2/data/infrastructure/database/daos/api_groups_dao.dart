/// 业务 API 群组 DAO
///
/// v15: 管理业务 API 群列表数据（与 XMPP Groups 表独立）
///
/// 设计原则：
/// - 完全独立于 XMPP 表，互不覆盖
/// - 通过 roomBareJid 与 XMPP Groups 表关联
/// - 业务角色和群状态以此表为准
library;

import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../app_database.dart';
import '../tables.dart';

part 'api_groups_dao.g.dart';

/// 业务 API 群组 DAO
///
/// 提供业务群列表的 CRUD 操作，支持：
/// - 按社群分组查询
/// - 按状态过滤（active/frozen/hidden）
/// - 成员版本号对比（增量同步）
@DriftAccessor(tables: [ApiGroups])
class ApiGroupsDao extends DatabaseAccessor<AppDatabase> with _$ApiGroupsDaoMixin {
  ApiGroupsDao(super.db);

  // ============ CRUD 操作 ============

  /// 插入或更新群组
  ///
  /// 使用 upsert 策略：已存在则更新，不存在则创建
  Future<void> upsertGroup(ApiGroupsCompanion group) async {
    final bareJid = JidHelper.normalizeBareJid(group.roomBareJid.value);

    await into(apiGroups).insert(
      group.copyWith(roomBareJid: Value(bareJid)),
      onConflict: DoUpdate(
        (old) => ApiGroupsCompanion(
          title: group.title.present ? group.title : const Value.absent(),
          communityId: group.communityId.present ? group.communityId : const Value.absent(),
          communityName: group.communityName.present ? group.communityName : const Value.absent(),
          memberVersion: group.memberVersion.present ? group.memberVersion : const Value.absent(),
          myBusinessRole: group.myBusinessRole.present ? group.myBusinessRole : const Value.absent(),
          status: group.status.present ? group.status : const Value.absent(),
          extra: group.extra.present ? group.extra : const Value.absent(),
          syncedAt: Value(DateTime.now()),
        ),
        target: [apiGroups.roomBareJid],
      ),
    );
    imLogInfo('📁 ApiGroupsDao: upsert 群组 $bareJid');
  }

  /// 批量同步群组列表
  ///
  /// 策略：
  /// 1. 更新已存在的群组
  /// 2. 插入新群组
  /// 3. 返回需要更新成员的群列表（版本号变化的）
  ///
  /// [groups] API 返回的群组列表
  /// 返回 (roomBareJid, newVersion) 列表，这些群需要同步成员
  Future<List<({String roomBareJid, int newVersion})>> syncGroups(
    List<ApiGroupsCompanion> groups,
  ) async {
    final needsMemberSync = <({String roomBareJid, int newVersion})>[];

    for (final group in groups) {
      final bareJid = JidHelper.normalizeBareJid(group.roomBareJid.value);
      final newVersion = group.memberVersion.value;

      // 检查当前版本
      final existing = await getGroup(bareJid);
      final oldVersion = existing?.memberVersion ?? 0;

      // 保存群组
      await upsertGroup(group);

      // 版本变化 → 需要同步成员
      if (newVersion > oldVersion) {
        needsMemberSync.add((roomBareJid: bareJid, newVersion: newVersion));
      }
    }

    imLogInfo('📁 ApiGroupsDao: 同步 ${groups.length} 个群组，${needsMemberSync.length} 个需要更新成员');
    return needsMemberSync;
  }

  /// 获取单个群组
  Future<ApiGroup?> getGroup(String roomBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final query = select(apiGroups)..where((g) => g.roomBareJid.equals(bareJid));
    return await query.getSingleOrNull();
  }

  /// 监听单个群组变化
  Stream<ApiGroup?> watchGroup(String roomBareJid) {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final query = select(apiGroups)..where((g) => g.roomBareJid.equals(bareJid));
    return query.watchSingleOrNull();
  }

  /// 获取所有群组
  Future<List<ApiGroup>> getAllGroups() async {
    final query = select(apiGroups)
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return await query.get();
  }

  /// 监听所有群组变化
  Stream<List<ApiGroup>> watchAllGroups() {
    final query = select(apiGroups)
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return query.watch();
  }

  /// 删除群组
  Future<void> deleteGroup(String roomBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (delete(apiGroups)..where((g) => g.roomBareJid.equals(bareJid))).go();
    imLogInfo('🗑️ ApiGroupsDao: 删除群组 $bareJid');
  }

  // ============ 状态管理 ============

  /// 更新群状态
  ///
  /// [status] 状态值：active（正常）、frozen（冻结）、hidden（隐藏）
  Future<void> updateStatus(String roomBareJid, String status) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(apiGroups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      ApiGroupsCompanion(
        status: Value(status),
        syncedAt: Value(DateTime.now()),
      ),
    );
    imLogInfo('📁 ApiGroupsDao: 更新群状态 $bareJid → $status');
  }

  /// 更新班级 ID
  ///
  /// v18: 从 GroupsDao 迁移到此处
  /// 用于建立 roomBareJid ↔ classId 的映射关系
  Future<void> updateClassId(String roomBareJid, int classId) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);

    // 如果记录不存在，先创建一个基础记录
    final existing = await getGroup(bareJid);
    if (existing == null) {
      await into(apiGroups).insert(
        ApiGroupsCompanion(
          roomBareJid: Value(bareJid),
          title: const Value(''), // 将由 API 同步填充
          classId: Value(classId),
          syncedAt: Value(DateTime.now()),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    } else {
      await (update(apiGroups)..where((g) => g.roomBareJid.equals(bareJid))).write(
        ApiGroupsCompanion(
          classId: Value(classId),
          syncedAt: Value(DateTime.now()),
        ),
      );
    }
    imLogInfo('📁 ApiGroupsDao: 更新 classId $bareJid → $classId');
  }

  /// 按状态查询群组
  ///
  /// [status] 状态值：active、frozen、hidden
  Future<List<ApiGroup>> getGroupsByStatus(String status) async {
    final query = select(apiGroups)
      ..where((g) => g.status.equals(status))
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return await query.get();
  }

  /// 监听活跃群组（status = active）
  Stream<List<ApiGroup>> watchActiveGroups() {
    final query = select(apiGroups)
      ..where((g) => g.status.equals('active'))
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return query.watch();
  }

  /// 获取非隐藏群组（active + frozen）
  ///
  /// 用于会话列表显示
  Future<List<ApiGroup>> getVisibleGroups() async {
    final query = select(apiGroups)
      ..where((g) => g.status.isNotValue('hidden'))
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return await query.get();
  }

  /// 监听可见群组（active + frozen）
  Stream<List<ApiGroup>> watchVisibleGroups() {
    final query = select(apiGroups)
      ..where((g) => g.status.isNotValue('hidden'))
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return query.watch();
  }

  // ============ 社群分组 ============

  /// 按社群分组获取群组
  ///
  /// [communityId] 社群 ID
  Future<List<ApiGroup>> getGroupsByCommunity(String communityId) async {
    final query = select(apiGroups)
      ..where((g) => g.communityId.equals(communityId) & g.status.equals('active'))
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return await query.get();
  }

  /// 监听社群下的群组
  Stream<List<ApiGroup>> watchGroupsByCommunity(String communityId) {
    final query = select(apiGroups)
      ..where((g) => g.communityId.equals(communityId) & g.status.equals('active'))
      ..orderBy([(g) => OrderingTerm.desc(g.syncedAt)]);
    return query.watch();
  }

  /// 获取所有社群及其群数量
  ///
  /// 返回 (communityId, communityName, count) 列表
  Future<List<({String? communityId, String? communityName, int count})>> getCommunityStats() async {
    // 手动分组统计
    final allGroups = await (select(apiGroups)
          ..where((g) => g.status.equals('active')))
        .get();

    final stats = <String?, ({String? communityId, String? communityName, int count})>{};

    for (final group in allGroups) {
      final key = group.communityId;
      final existing = stats[key];
      if (existing != null) {
        stats[key] = (
          communityId: key,
          communityName: group.communityName ?? existing.communityName,
          count: existing.count + 1,
        );
      } else {
        stats[key] = (
          communityId: key,
          communityName: group.communityName,
          count: 1,
        );
      }
    }

    return stats.values.toList();
  }

  // ============ 版本同步 ============

  /// 获取需要同步成员的群组
  ///
  /// v18: 从 GroupsDao 迁移
  /// 查询 classId 不为空且 syncedAt 早于过期时间的群组
  ///
  /// [expiryTimestamp] Unix 时间戳（秒），比此时间早的群组需要同步
  Future<List<ApiGroup>> getGroupsNeedingMemberSync(int expiryTimestamp) async {
    final expiryDate =
        DateTime.fromMillisecondsSinceEpoch(expiryTimestamp * 1000);

    final query = select(apiGroups)
      ..where((g) =>
          g.classId.isNotNull() &
          (g.syncedAt.isSmallerThanValue(expiryDate) |
              g.memberVersion.equals(0)))
      ..orderBy([(g) => OrderingTerm.asc(g.syncedAt)]);

    return await query.get();
  }

  /// 更新成员同步时间
  ///
  /// v18: 从 GroupsDao 迁移
  /// 成员同步成功后更新 syncedAt
  ///
  /// [timestamp] Unix 时间戳（秒）
  Future<void> updateMemberSyncTime(String roomBareJid, int timestamp) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final syncDate = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);

    await (update(apiGroups)..where((g) => g.roomBareJid.equals(bareJid)))
        .write(ApiGroupsCompanion(syncedAt: Value(syncDate)));

    imLogInfo('📁 ApiGroupsDao: 更新成员同步时间 $bareJid');
  }

  /// 检查是否需要同步成员
  ///
  /// 比较本地版本与服务器版本
  Future<bool> needsMemberSync(String roomBareJid, int serverVersion) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final group = await getGroup(bareJid);
    if (group == null) return true; // 新群组，需要同步

    return serverVersion > group.memberVersion;
  }

  /// 更新成员版本号（API 返回的版本）
  ///
  /// API 响应时调用，记录服务器返回的版本号
  Future<void> updateMemberVersion(String roomBareJid, int version) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(apiGroups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      ApiGroupsCompanion(
        memberVersion: Value(version),
        syncedAt: Value(DateTime.now()),
      ),
    );
    imLogInfo('📁 ApiGroupsDao: 更新成员版本 $bareJid → v$version');
  }

  /// 更新已同步的成员版本号
  ///
  /// v22: 成员同步成功后调用，记录本地已同步到的版本
  /// 用于判断是否需要重新同步成员：
  /// - syncedMemberVersion == null → 从未同步过，需要同步
  /// - memberVersion > syncedMemberVersion → 版本有更新，需要同步
  /// - memberVersion <= syncedMemberVersion → 已是最新，跳过
  Future<void> updateSyncedMemberVersion(String roomBareJid, int version) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(apiGroups)..where((g) => g.roomBareJid.equals(bareJid))).write(
      ApiGroupsCompanion(
        syncedMemberVersion: Value(version),
        syncedAt: Value(DateTime.now()),
      ),
    );
    imLogInfo('📁 ApiGroupsDao: 更新已同步成员版本 $bareJid → synced v$version');
  }

  /// 检查是否需要同步成员（使用 syncedMemberVersion）
  ///
  /// v22: 比较 API 返回的版本与本地已同步版本
  /// 返回 true 如果：
  /// - syncedMemberVersion 为 null（从未同步过）
  /// - memberVersion > syncedMemberVersion（有更新）
  Future<bool> needsMemberSyncV2(String roomBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final group = await getGroup(bareJid);
    if (group == null) return true; // 新群组，需要同步

    final syncedVersion = group.syncedMemberVersion;
    if (syncedVersion == null) return true; // 从未同步过

    return group.memberVersion > syncedVersion;
  }

  // ============ 权限查询 ============

  /// 获取我的业务角色
  ///
  /// 返回值：admin、teacher、student、member
  Future<String?> getMyBusinessRole(String roomBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);
    final group = await getGroup(bareJid);
    return group?.myBusinessRole;
  }

  /// 检查我是否是管理员
  Future<bool> isAdmin(String roomBareJid) async {
    final role = await getMyBusinessRole(roomBareJid);
    return role == 'admin';
  }

  // ============ 批量操作 ============

  /// 标记不在列表中的群为冻结
  ///
  /// [activeJids] 当前 API 返回的活跃群列表
  /// 不在此列表中的群会被标记为 frozen
  Future<int> markMissingAsFrozen(List<String> activeJids) async {
    final normalizedJids = activeJids.map(JidHelper.normalizeBareJid).toSet();

    // 获取当前所有活跃群
    final currentActive = await getGroupsByStatus('active');

    int frozenCount = 0;
    for (final group in currentActive) {
      if (!normalizedJids.contains(group.roomBareJid)) {
        await updateStatus(group.roomBareJid, 'frozen');
        frozenCount++;
      }
    }

    if (frozenCount > 0) {
      imLogInfo('📁 ApiGroupsDao: 标记 $frozenCount 个群为 frozen');
    }

    return frozenCount;
  }

  /// 清空所有数据
  ///
  /// 用于登出或切换用户时
  Future<void> clearAll() async {
    await delete(apiGroups).go();
    imLogInfo('🗑️ ApiGroupsDao: 清空所有群组数据');
  }

  // ============ 统计 ============

  /// 获取群组数量（按状态）
  Future<({int active, int frozen, int hidden})> getGroupCounts() async {
    final all = await getAllGroups();

    int active = 0, frozen = 0, hidden = 0;
    for (final g in all) {
      switch (g.status) {
        case 'active':
          active++;
        case 'frozen':
          frozen++;
        case 'hidden':
          hidden++;
      }
    }

    return (active: active, frozen: frozen, hidden: hidden);
  }
}
