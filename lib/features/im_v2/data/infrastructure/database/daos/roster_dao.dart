/// Roster DAO
///
/// v18 新增：XMPP 好友关系管理（纯 XMPP 数据）
///
/// ## 设计原则
///
/// 本 DAO 只处理 XMPP Roster 数据（XEP-0144），不涉及任何业务字段。
/// 业务用户信息通过 [ApiUsersDao] 获取。
///
/// ## 数据来源
///
/// - XMPP Roster Push：服务端推送好友关系变化
/// - XMPP Roster Get：主动获取好友列表
///
/// ## 使用场景
///
/// - 通讯录列表展示
/// - 好友请求处理
/// - XMPP 订阅状态管理
/// - 在线状态可见性判断
///
/// ## 与其他 DAO 的关系
///
/// - RosterDao：XMPP 好友关系（本 DAO）
/// - VCardsDao：XMPP vCard 数据
/// - ApiUsersDao：业务用户信息
import 'package:drift/drift.dart';

import '../../../../core/utils/jid_helper.dart';
import '../../../../core/logging/im_logger.dart';
import '../app_database.dart';
import '../tables.dart';

part 'roster_dao.g.dart';

/// Roster DAO - XMPP 好友关系
@DriftAccessor(tables: [Roster])
class RosterDao extends DatabaseAccessor<AppDatabase> with _$RosterDaoMixin {
  RosterDao(super.db);

  // ============ 单条操作 ============

  /// 插入或更新好友关系
  Future<void> upsert(RosterCompanion roster) async {
    final normalizedJid = roster.bareJid.present
        ? JidHelper.normalizeBareJid(roster.bareJid.value)
        : null;

    if (normalizedJid == null) {
      imLogWarn('upsert 好友关系失败：bareJid 为空', tag: 'RosterDao');
      return;
    }

    final normalizedRoster = roster.copyWith(
      bareJid: Value(normalizedJid),
      updatedAt: Value(DateTime.now()),
    );

    await into(this.roster).insert(
      normalizedRoster,
      onConflict: DoUpdate(
        (old) => RosterCompanion(
          subscription: normalizedRoster.subscription.present
              ? normalizedRoster.subscription
              : const Value.absent(),
          name: normalizedRoster.name.present
              ? normalizedRoster.name
              : const Value.absent(),
          rosterGroups: normalizedRoster.rosterGroups.present
              ? normalizedRoster.rosterGroups
              : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ),
        target: [this.roster.bareJid],
      ),
    );
  }

  /// 便捷方法：更新好友关系
  Future<void> upsertRoster({
    required String bareJid,
    String? subscription,
    String? name,
    String? rosterGroups,
  }) async {
    await upsert(RosterCompanion(
      bareJid: Value(bareJid),
      subscription:
          subscription != null ? Value(subscription) : const Value.absent(),
      name: name != null ? Value(name) : const Value.absent(),
      rosterGroups:
          rosterGroups != null ? Value(rosterGroups) : const Value.absent(),
    ));
  }

  /// 通过 bareJid 获取好友关系
  Future<RosterData?> getByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(roster)
      ..where((r) => r.bareJid.equals(normalizedJid));
    return query.getSingleOrNull();
  }

  /// 监听好友关系变化
  Stream<RosterData?> watchByBareJid(String bareJid) {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(roster)
      ..where((r) => r.bareJid.equals(normalizedJid));
    return query.watchSingleOrNull();
  }

  /// 删除好友关系
  Future<void> deleteByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    await (delete(roster)..where((r) => r.bareJid.equals(normalizedJid))).go();
    imLog('删除好友关系: $normalizedJid', tag: 'RosterDao');
  }

  // ============ 批量操作 ============

  /// 批量插入或更新好友关系
  ///
  /// 用于 Roster 全量同步
  Future<void> batchUpsert(List<RosterCompanion> rosters) async {
    if (rosters.isEmpty) return;

    await batch((batch) {
      for (final rosterItem in rosters) {
        final normalizedJid = rosterItem.bareJid.present
            ? JidHelper.normalizeBareJid(rosterItem.bareJid.value)
            : null;

        if (normalizedJid == null) continue;

        final normalizedRoster = rosterItem.copyWith(
          bareJid: Value(normalizedJid),
          updatedAt: Value(DateTime.now()),
        );

        batch.insert(
          roster,
          normalizedRoster,
          onConflict: DoUpdate(
            (old) => RosterCompanion(
              subscription: normalizedRoster.subscription.present
                  ? normalizedRoster.subscription
                  : const Value.absent(),
              name: normalizedRoster.name.present
                  ? normalizedRoster.name
                  : const Value.absent(),
              rosterGroups: normalizedRoster.rosterGroups.present
                  ? normalizedRoster.rosterGroups
                  : const Value.absent(),
              updatedAt: Value(DateTime.now()),
            ),
            target: [roster.bareJid],
          ),
        );
      }
    });

    imLog('批量保存 ${rosters.length} 个好友关系', tag: 'RosterDao');
  }

  /// 获取所有好友关系
  Future<List<RosterData>> getAll() async {
    return select(roster).get();
  }

  /// 监听所有好友关系变化
  Stream<List<RosterData>> watchAll() {
    return select(roster).watch();
  }

  // ============ 订阅状态查询 ============

  /// 获取有双向订阅的好友（subscription = 'both'）
  Future<List<RosterData>> getBothSubscribed() async {
    final query = select(roster)..where((r) => r.subscription.equals('both'));
    return query.get();
  }

  /// 监听有双向订阅的好友变化
  Stream<List<RosterData>> watchBothSubscribed() {
    final query = select(roster)..where((r) => r.subscription.equals('both'));
    return query.watch();
  }

  /// 获取待处理的好友请求（subscription = 'from'，对方已订阅我但我未订阅对方）
  Future<List<RosterData>> getPendingRequests() async {
    final query = select(roster)..where((r) => r.subscription.equals('from'));
    return query.get();
  }

  /// 监听待处理的好友请求
  Stream<List<RosterData>> watchPendingRequests() {
    final query = select(roster)..where((r) => r.subscription.equals('from'));
    return query.watch();
  }

  /// 获取已发送但未被接受的请求（subscription = 'to'）
  Future<List<RosterData>> getSentRequests() async {
    final query = select(roster)..where((r) => r.subscription.equals('to'));
    return query.get();
  }

  // ============ 分组查询 ============

  /// 获取指定分组的好友
  ///
  /// [group] 分组名称
  /// 注意：rosterGroups 是 JSON 数组字符串，如 '["同事","朋友"]'
  Future<List<RosterData>> getByGroup(String group) async {
    final query = select(roster)
      ..where((r) => r.rosterGroups.like('%"$group"%'));
    return query.get();
  }

  // ============ 批量查询 ============

  /// 批量查询好友关系（按 JID）
  Future<Map<String, RosterData>> getByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    final normalizedBareJids =
        jids.map((j) => JidHelper.normalizeBareJid(j)).toList();
    final query = select(roster)
      ..where((r) => r.bareJid.isIn(normalizedBareJids));
    final results = await query.get();

    return {for (final r in results) r.bareJid: r};
  }

  // ============ 统计查询 ============

  /// 获取好友总数
  Future<int> getCount() async {
    final query = selectOnly(roster)..addColumns([roster.bareJid.count()]);
    final result = await query.getSingle();
    return result.read(roster.bareJid.count()) ?? 0;
  }

  /// 获取双向订阅的好友数
  Future<int> getBothSubscribedCount() async {
    final query = selectOnly(roster)
      ..addColumns([roster.bareJid.count()])
      ..where(roster.subscription.equals('both'));
    final result = await query.getSingle();
    return result.read(roster.bareJid.count()) ?? 0;
  }

  /// 获取最后更新时间（用于增量同步）
  Future<DateTime?> getLastUpdatedAt() async {
    final query = selectOnly(roster)
      ..addColumns([roster.updatedAt])
      ..orderBy([OrderingTerm.desc(roster.updatedAt)])
      ..limit(1);

    final result = await query.getSingleOrNull();
    return result?.read(roster.updatedAt);
  }

  /// 清空所有好友关系
  Future<void> deleteAll() async {
    await delete(roster).go();
    imLog('已清空所有好友关系', tag: 'RosterDao');
  }
}
