/// VCards DAO
///
/// v18 新增：XMPP vCard 用户信息缓存（纯 XMPP 数据）
///
/// ## 设计原则
///
/// 本 DAO 只处理 XMPP vCard 数据（XEP-0054），不涉及任何业务字段。
/// 业务用户信息通过 [ApiUsersDao] 获取。
///
/// ## 数据来源
///
/// - XMPP vCard 请求
/// - Presence 中的 photo hash
///
/// ## 使用场景
///
/// - 消息显示发送者头像和昵称
/// - 联系人详情展示
/// - 历史消息中已离群成员的信息显示
///
/// ## 与其他 DAO 的关系
///
/// - VCardsDao：XMPP vCard 数据（本 DAO）
/// - RosterDao：XMPP 好友关系
/// - ApiUsersDao：业务用户信息
/// - ApiGroupMembersDao：群内业务角色
import 'package:drift/drift.dart';

import '../../../../core/utils/jid_helper.dart';
import '../../../../core/logging/im_logger.dart';
import '../app_database.dart';
import '../tables.dart';

part 'vcards_dao.g.dart';

/// VCards DAO - XMPP vCard 用户信息
@DriftAccessor(tables: [VCards])
class VCardsDao extends DatabaseAccessor<AppDatabase> with _$VCardsDaoMixin {
  VCardsDao(super.db);

  // ============ 单条操作 ============

  /// 插入或更新 vCard 信息
  ///
  /// 使用 upsert 策略：存在则更新，不存在则插入
  Future<void> upsert(VCardsCompanion vcard) async {
    // 规范化 bareJid
    final normalizedJid = vcard.bareJid.present
        ? JidHelper.normalizeBareJid(vcard.bareJid.value)
        : null;

    if (normalizedJid == null) {
      imLogWarn('upsert vCard 失败：bareJid 为空', tag: 'VCardsDao');
      return;
    }

    final normalizedVCard = vcard.copyWith(
      bareJid: Value(normalizedJid),
      updatedAt: Value(DateTime.now()),
    );

    await into(vCards).insert(
      normalizedVCard,
      onConflict: DoUpdate(
        (old) => VCardsCompanion(
          nickname: normalizedVCard.nickname.present
              ? normalizedVCard.nickname
              : const Value.absent(),
          fullName: normalizedVCard.fullName.present
              ? normalizedVCard.fullName
              : const Value.absent(),
          avatar: normalizedVCard.avatar.present
              ? normalizedVCard.avatar
              : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ),
        target: [vCards.bareJid],
      ),
    );
  }

  /// 便捷方法：更新 vCard 信息
  Future<void> upsertVCard({
    required String bareJid,
    String? nickname,
    String? fullName,
    String? avatar,
  }) async {
    await upsert(VCardsCompanion(
      bareJid: Value(bareJid),
      nickname: nickname != null ? Value(nickname) : const Value.absent(),
      fullName: fullName != null ? Value(fullName) : const Value.absent(),
      avatar: avatar != null ? Value(avatar) : const Value.absent(),
    ));
  }

  /// 通过 bareJid 获取 vCard
  Future<VCard?> getByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(vCards)
      ..where((p) => p.bareJid.equals(normalizedJid));
    return query.getSingleOrNull();
  }

  /// 监听 vCard 变化
  Stream<VCard?> watchByBareJid(String bareJid) {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(vCards)
      ..where((p) => p.bareJid.equals(normalizedJid));
    return query.watchSingleOrNull();
  }

  /// 删除 vCard
  Future<void> deleteByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    await (delete(vCards)..where((p) => p.bareJid.equals(normalizedJid))).go();
  }

  // ============ 批量操作 ============

  /// 批量插入或更新 vCard
  Future<void> batchUpsert(List<VCardsCompanion> vcards) async {
    if (vcards.isEmpty) return;

    await batch((batch) {
      for (final vcard in vcards) {
        final normalizedJid = vcard.bareJid.present
            ? JidHelper.normalizeBareJid(vcard.bareJid.value)
            : null;

        if (normalizedJid == null) continue;

        final normalizedVCard = vcard.copyWith(
          bareJid: Value(normalizedJid),
          updatedAt: Value(DateTime.now()),
        );

        batch.insert(
          vCards,
          normalizedVCard,
          onConflict: DoUpdate(
            (old) => VCardsCompanion(
              nickname: normalizedVCard.nickname.present
                  ? normalizedVCard.nickname
                  : const Value.absent(),
              fullName: normalizedVCard.fullName.present
                  ? normalizedVCard.fullName
                  : const Value.absent(),
              avatar: normalizedVCard.avatar.present
                  ? normalizedVCard.avatar
                  : const Value.absent(),
              updatedAt: Value(DateTime.now()),
            ),
            target: [vCards.bareJid],
          ),
        );
      }
    });

    imLog('批量保存 ${vcards.length} 个 vCard', tag: 'VCardsDao');
  }

  /// 批量查询 vCard（按 JID）
  Future<Map<String, VCard>> getByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    final normalizedBareJids =
        jids.map((j) => JidHelper.normalizeBareJid(j)).toList();
    final query = select(vCards)
      ..where((p) => p.bareJid.isIn(normalizedBareJids));
    final results = await query.get();

    return {for (final vcard in results) vcard.bareJid: vcard};
  }

  /// 获取所有 vCard
  Future<List<VCard>> getAll() async {
    final query = select(vCards)
      ..orderBy([(p) => OrderingTerm.asc(p.nickname)]);
    return query.get();
  }

  /// 获取 vCard 总数
  Future<int> getCount() async {
    final query = selectOnly(vCards)..addColumns([vCards.bareJid.count()]);
    final result = await query.getSingle();
    return result.read(vCards.bareJid.count()) ?? 0;
  }

  /// 获取最后更新时间（用于增量同步）
  Future<DateTime?> getLastUpdatedAt() async {
    final query = selectOnly(vCards)
      ..addColumns([vCards.updatedAt])
      ..orderBy([OrderingTerm.desc(vCards.updatedAt)])
      ..limit(1);

    final result = await query.getSingleOrNull();
    return result?.read(vCards.updatedAt);
  }

  /// 清空所有 vCard
  Future<void> deleteAll() async {
    await delete(vCards).go();
    imLog('已清空所有 vCard 缓存', tag: 'VCardsDao');
  }
}
