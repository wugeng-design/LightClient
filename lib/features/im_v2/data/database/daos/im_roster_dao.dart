/// ImRoster DAO
///
/// v7 新增：XMPP 好友关系管理（通讯录）
///
/// 数据来源：
/// - XMPP Roster Push：服务端推送好友关系变化
/// - XMPP Roster Get：主动获取好友列表
///
/// 使用场景：
/// - 通讯录列表展示
/// - 好友请求处理
/// - XMPP 订阅状态管理
///
/// 与 ImUserCache 的区别：
/// - ImRoster：存储 XMPP 好友关系（subscription, rosterGroups）
/// - ImUserCache：存储用户详情（nickname, avatar, gender）
///
/// 查询时通过 JOIN ImUserCache 获取完整用户信息
import 'package:drift/drift.dart';

import '../../../core/jid_helper.dart';
import '../../../core/im_logger.dart';
import '../app_database.dart';
import '../tables.dart';

part 'im_roster_dao.g.dart';

/// ImRoster DAO
@DriftAccessor(tables: [ImRoster])
class ImRosterDao extends DatabaseAccessor<AppDatabase>
    with _$ImRosterDaoMixin {
  ImRosterDao(super.db);

  // ============ 单条操作 ============

  /// 插入或更新好友关系
  Future<void> upsert(ImRosterCompanion roster) async {
    final normalizedJid = roster.bareJid.present
        ? JidHelper.normalizeBareJid(roster.bareJid.value)
        : null;

    if (normalizedJid == null) {
      imLogWarn('upsert 好友关系失败：bareJid 为空', tag: 'ImRosterDao');
      return;
    }

    final normalizedRoster = roster.copyWith(
      bareJid: Value(normalizedJid),
      updatedAt: Value(DateTime.now()),
    );

    await into(imRoster).insert(
      normalizedRoster,
      onConflict: DoUpdate(
        (old) => ImRosterCompanion(
          uid: normalizedRoster.uid.present
              ? normalizedRoster.uid
              : const Value.absent(),
          subscription: normalizedRoster.subscription.present
              ? normalizedRoster.subscription
              : const Value.absent(),
          rosterGroups: normalizedRoster.rosterGroups.present
              ? normalizedRoster.rosterGroups
              : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ),
        target: [imRoster.bareJid],
      ),
    );
  }

  /// 通过 bareJid 获取好友关系
  Future<ImRosterData?> getByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(imRoster)
      ..where((r) => r.bareJid.equals(normalizedJid));
    return query.getSingleOrNull();
  }

  /// 通过 uid 获取好友关系
  Future<ImRosterData?> getByUid(int uid) async {
    final query = select(imRoster)..where((r) => r.uid.equals(uid));
    return query.getSingleOrNull();
  }

  /// 删除好友关系
  Future<void> deleteByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    await (delete(imRoster)..where((r) => r.bareJid.equals(normalizedJid)))
        .go();
    imLog('删除好友关系: $normalizedJid', tag: 'ImRosterDao');
  }

  // ============ 批量操作 ============

  /// 批量插入或更新好友关系
  ///
  /// 用于 Roster 全量同步
  Future<void> batchUpsert(List<ImRosterCompanion> rosters) async {
    if (rosters.isEmpty) return;

    await batch((batch) {
      for (final roster in rosters) {
        final normalizedJid = roster.bareJid.present
            ? JidHelper.normalizeBareJid(roster.bareJid.value)
            : null;

        if (normalizedJid == null) continue;

        final normalizedRoster = roster.copyWith(
          bareJid: Value(normalizedJid),
          updatedAt: Value(DateTime.now()),
        );

        batch.insert(
          imRoster,
          normalizedRoster,
          onConflict: DoUpdate(
            (old) => ImRosterCompanion(
              uid: normalizedRoster.uid.present
                  ? normalizedRoster.uid
                  : const Value.absent(),
              subscription: normalizedRoster.subscription.present
                  ? normalizedRoster.subscription
                  : const Value.absent(),
              rosterGroups: normalizedRoster.rosterGroups.present
                  ? normalizedRoster.rosterGroups
                  : const Value.absent(),
              updatedAt: Value(DateTime.now()),
            ),
            target: [imRoster.bareJid],
          ),
        );
      }
    });

    imLog('批量保存 ${rosters.length} 个好友关系', tag: 'ImRosterDao');
  }

  /// 获取所有好友关系
  Future<List<ImRosterData>> getAll() async {
    return select(imRoster).get();
  }

  /// 监听所有好友关系变化
  Stream<List<ImRosterData>> watchAll() {
    return select(imRoster).watch();
  }

  // ============ 订阅状态查询 ============

  /// 获取有双向订阅的好友（subscription = 'both'）
  Future<List<ImRosterData>> getBothSubscribed() async {
    final query = select(imRoster)
      ..where((r) => r.subscription.equals('both'));
    return query.get();
  }

  /// 监听有双向订阅的好友变化
  Stream<List<ImRosterData>> watchBothSubscribed() {
    final query = select(imRoster)
      ..where((r) => r.subscription.equals('both'));
    return query.watch();
  }

  /// 获取待处理的好友请求（subscription = 'from'，对方已订阅我但我未订阅对方）
  Future<List<ImRosterData>> getPendingRequests() async {
    final query = select(imRoster)
      ..where((r) => r.subscription.equals('from'));
    return query.get();
  }

  /// 监听待处理的好友请求
  Stream<List<ImRosterData>> watchPendingRequests() {
    final query = select(imRoster)
      ..where((r) => r.subscription.equals('from'));
    return query.watch();
  }

  /// 获取已发送但未被接受的请求（subscription = 'to'，我已订阅对方但对方未订阅我）
  Future<List<ImRosterData>> getSentRequests() async {
    final query = select(imRoster)
      ..where((r) => r.subscription.equals('to'));
    return query.get();
  }

  // ============ 分组查询 ============

  /// 获取指定分组的好友
  ///
  /// [group] 分组名称
  /// 注意：rosterGroups 是 JSON 数组字符串，如 '["同事","朋友"]'
  Future<List<ImRosterData>> getByGroup(String group) async {
    final query = select(imRoster)
      ..where((r) => r.rosterGroups.like('%"$group"%'));
    return query.get();
  }

  // ============ 批量查询 ============

  /// 批量查询好友关系（按 JID）
  Future<Map<String, ImRosterData>> getByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    final normalizedBareJids =
        jids.map((j) => JidHelper.normalizeBareJid(j)).toList();
    final query = select(imRoster)
      ..where((r) => r.bareJid.isIn(normalizedBareJids));
    final results = await query.get();

    return {for (final roster in results) roster.bareJid: roster};
  }

  // ============ 统计查询 ============

  /// 获取好友总数
  Future<int> getCount() async {
    final query = selectOnly(imRoster)
      ..addColumns([imRoster.bareJid.count()]);
    final result = await query.getSingle();
    return result.read(imRoster.bareJid.count()) ?? 0;
  }

  /// 获取双向订阅的好友数
  Future<int> getBothSubscribedCount() async {
    final query = selectOnly(imRoster)
      ..addColumns([imRoster.bareJid.count()])
      ..where(imRoster.subscription.equals('both'));
    final result = await query.getSingle();
    return result.read(imRoster.bareJid.count()) ?? 0;
  }

  /// 获取最后更新时间（用于增量同步）
  Future<DateTime?> getLastUpdatedAt() async {
    final query = selectOnly(imRoster)
      ..addColumns([imRoster.updatedAt])
      ..orderBy([OrderingTerm.desc(imRoster.updatedAt)])
      ..limit(1);

    final result = await query.getSingleOrNull();
    return result?.read(imRoster.updatedAt);
  }

  /// 清空所有好友关系
  Future<void> deleteAll() async {
    await delete(imRoster).go();
    imLog('已清空所有好友关系', tag: 'ImRosterDao');
  }
}
