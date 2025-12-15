/// ImUserCache DAO
///
/// v7 新增：用户详情缓存（仅存储用户信息，不含关系数据）
///
/// 数据来源：
/// - 通讯录 API：同步联系人信息
/// - 班级成员 API：同步群成员信息
///
/// 使用场景：
/// - 消息显示发送者头像和昵称
/// - 联系人列表展示
/// - 群成员列表展示
/// - @提及选择
///
/// 与 ImRoster 的区别：
/// - ImUserCache：存储用户详情（nickname, avatar, gender）
/// - ImRoster：存储 XMPP 好友关系（subscription, rosterGroups）
import 'package:drift/drift.dart';

import '../../../core/jid_helper.dart';
import '../../../core/im_logger.dart';
import '../app_database.dart';
import '../tables.dart';

part 'im_user_cache_dao.g.dart';

/// ImUserCache DAO
@DriftAccessor(tables: [ImUserCache])
class ImUserCacheDao extends DatabaseAccessor<AppDatabase>
    with _$ImUserCacheDaoMixin {
  ImUserCacheDao(super.db);

  // ============ 单条操作 ============

  /// 插入或更新用户信息
  ///
  /// 使用 upsert 策略：存在则更新，不存在则插入
  Future<void> upsert(ImUserCacheCompanion user) async {
    // 规范化 bareJid
    final normalizedJid = user.bareJid.present
        ? JidHelper.normalizeBareJid(user.bareJid.value)
        : null;

    if (normalizedJid == null) {
      imLogWarn('upsert 用户信息失败：bareJid 为空', tag: 'ImUserCacheDao');
      return;
    }

    final normalizedUser = user.copyWith(
      bareJid: Value(normalizedJid),
      updatedAt: Value(DateTime.now()),
    );

    await into(imUserCache).insert(
      normalizedUser,
      onConflict: DoUpdate(
        (old) => ImUserCacheCompanion(
          uid: normalizedUser.uid.present
              ? normalizedUser.uid
              : const Value.absent(),
          nickname: normalizedUser.nickname.present
              ? normalizedUser.nickname
              : const Value.absent(),
          avatar: normalizedUser.avatar.present
              ? normalizedUser.avatar
              : const Value.absent(),
          gender: normalizedUser.gender.present
              ? normalizedUser.gender
              : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ),
        target: [imUserCache.bareJid],
      ),
    );
  }

  /// 通过 bareJid 获取用户信息
  Future<ImUserCacheData?> getByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(imUserCache)
      ..where((p) => p.bareJid.equals(normalizedJid));
    return query.getSingleOrNull();
  }

  /// 通过 uid 获取用户信息
  Future<ImUserCacheData?> getByUid(int uid) async {
    final query = select(imUserCache)..where((p) => p.uid.equals(uid));
    return query.getSingleOrNull();
  }

  /// 删除用户信息
  Future<void> deleteByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    await (delete(imUserCache)
          ..where((p) => p.bareJid.equals(normalizedJid)))
        .go();
  }

  // ============ 批量操作 ============

  /// 批量插入或更新用户信息
  ///
  /// 用于通讯录同步、群成员同步
  Future<void> batchUpsert(List<ImUserCacheCompanion> users) async {
    if (users.isEmpty) return;

    await batch((batch) {
      for (final user in users) {
        final normalizedJid = user.bareJid.present
            ? JidHelper.normalizeBareJid(user.bareJid.value)
            : null;

        if (normalizedJid == null) continue;

        final normalizedUser = user.copyWith(
          bareJid: Value(normalizedJid),
          updatedAt: Value(DateTime.now()),
        );

        batch.insert(
          imUserCache,
          normalizedUser,
          onConflict: DoUpdate(
            (old) => ImUserCacheCompanion(
              uid: normalizedUser.uid.present
                  ? normalizedUser.uid
                  : const Value.absent(),
              nickname: normalizedUser.nickname.present
                  ? normalizedUser.nickname
                  : const Value.absent(),
              avatar: normalizedUser.avatar.present
                  ? normalizedUser.avatar
                  : const Value.absent(),
              gender: normalizedUser.gender.present
                  ? normalizedUser.gender
                  : const Value.absent(),
              updatedAt: Value(DateTime.now()),
            ),
            target: [imUserCache.bareJid],
          ),
        );
      }
    });

    imLog('批量保存 ${users.length} 个用户信息', tag: 'ImUserCacheDao');
  }

  /// 获取所有用户
  Future<List<ImUserCacheData>> getAll() async {
    final query = select(imUserCache)
      ..orderBy([(p) => OrderingTerm.asc(p.nickname)]);
    return query.get();
  }

  /// 监听所有用户变化
  Stream<List<ImUserCacheData>> watchAll() {
    final query = select(imUserCache)
      ..orderBy([(p) => OrderingTerm.asc(p.nickname)]);
    return query.watch();
  }

  // ============ 批量查询 ============

  /// 批量查询用户（按 JID）
  Future<Map<String, ImUserCacheData>> getByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    final normalizedBareJids =
        jids.map((j) => JidHelper.normalizeBareJid(j)).toList();
    final query = select(imUserCache)
      ..where((p) => p.bareJid.isIn(normalizedBareJids));
    final results = await query.get();

    return {for (final user in results) user.bareJid: user};
  }

  /// 批量查询用户（按 UID）
  Future<Map<int, ImUserCacheData>> getByUids(List<int> uids) async {
    if (uids.isEmpty) return {};

    final query = select(imUserCache)..where((p) => p.uid.isIn(uids));
    final results = await query.get();

    return {for (final user in results) if (user.uid != null) user.uid!: user};
  }

  // ============ 统计查询 ============

  /// 获取用户总数
  Future<int> getCount() async {
    final query = selectOnly(imUserCache)
      ..addColumns([imUserCache.bareJid.count()]);
    final result = await query.getSingle();
    return result.read(imUserCache.bareJid.count()) ?? 0;
  }

  /// 获取最后更新时间（用于增量同步）
  Future<DateTime?> getLastUpdatedAt() async {
    final query = selectOnly(imUserCache)
      ..addColumns([imUserCache.updatedAt])
      ..orderBy([OrderingTerm.desc(imUserCache.updatedAt)])
      ..limit(1);

    final result = await query.getSingleOrNull();
    return result?.read(imUserCache.updatedAt);
  }

  /// 清空所有用户信息
  Future<void> deleteAll() async {
    await delete(imUserCache).go();
    imLog('已清空所有用户缓存', tag: 'ImUserCacheDao');
  }
}
