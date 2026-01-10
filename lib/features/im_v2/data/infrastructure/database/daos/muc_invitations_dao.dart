/// MucInvitations DAO
///
/// v19 新增：MUC 群组邀请持久化
///
/// ## 设计原则
///
/// 存储收到的 MUC 邀请，防止重连后丢失未处理的邀请。
///
/// ## 数据来源
///
/// - XEP-0249: Direct MUC Invitations
/// - XEP-0045: Mediated Invitations (message with x element)
///
/// ## 生命周期
///
/// - 收到邀请时插入（upsert 避免重复）
/// - 用户接受或拒绝后删除
/// - 邀请过期后可清理（可选）
import 'package:drift/drift.dart';

import '../../../../core/utils/jid_helper.dart';
import '../../../../core/logging/im_logger.dart';
import '../app_database.dart';
import '../tables.dart';

part 'muc_invitations_dao.g.dart';

/// MucInvitations DAO - MUC 群组邀请
@DriftAccessor(tables: [MucInvitations])
class MucInvitationsDao extends DatabaseAccessor<AppDatabase>
    with _$MucInvitationsDaoMixin {
  MucInvitationsDao(super.db);

  // ============ 单条操作 ============

  /// 保存 MUC 邀请（upsert）
  ///
  /// 如果已存在相同 roomBareJid 的邀请，更新信息
  Future<void> upsert({
    required String roomBareJid,
    required String inviterJid,
    String? reason,
    String? password,
  }) async {
    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    final normalizedInviterJid = JidHelper.normalizeBareJid(inviterJid);

    // 先检查是否已有该房间的邀请
    final existing = await getByRoomJid(normalizedRoomJid);

    if (existing != null) {
      // 更新现有邀请
      await (update(mucInvitations)..where((t) => t.id.equals(existing.id)))
          .write(MucInvitationsCompanion(
        inviterJid: Value(normalizedInviterJid),
        reason: Value(reason),
        password: Value(password),
        receivedAt: Value(DateTime.now()),
        status: const Value('pending'),
      ));
      imLog('📨 更新 MUC 邀请: room=$normalizedRoomJid', tag: 'MucInvitationsDao');
    } else {
      // 插入新邀请
      await into(mucInvitations).insert(MucInvitationsCompanion(
        roomBareJid: Value(normalizedRoomJid),
        inviterJid: Value(normalizedInviterJid),
        reason: Value(reason),
        password: Value(password),
        receivedAt: Value(DateTime.now()),
        status: const Value('pending'),
      ));
      imLog('📨 保存 MUC 邀请: room=$normalizedRoomJid, from=$normalizedInviterJid',
          tag: 'MucInvitationsDao');
    }
  }

  /// 通过房间 JID 获取邀请
  Future<MucInvitation?> getByRoomJid(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    final query = select(mucInvitations)
      ..where((t) => t.roomBareJid.equals(normalizedJid));
    return query.getSingleOrNull();
  }

  /// 获取所有待处理的邀请
  Future<List<MucInvitation>> getPendingInvitations() async {
    final query = select(mucInvitations)
      ..where((t) => t.status.equals('pending'))
      ..orderBy([(t) => OrderingTerm.desc(t.receivedAt)]);
    return query.get();
  }

  /// 监听待处理的邀请
  Stream<List<MucInvitation>> watchPendingInvitations() {
    final query = select(mucInvitations)
      ..where((t) => t.status.equals('pending'))
      ..orderBy([(t) => OrderingTerm.desc(t.receivedAt)]);
    return query.watch();
  }

  /// 删除邀请（接受或拒绝后）
  Future<void> deleteByRoomJid(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    await (delete(mucInvitations)
          ..where((t) => t.roomBareJid.equals(normalizedJid)))
        .go();
    imLog('🗑️ 删除 MUC 邀请: room=$normalizedJid', tag: 'MucInvitationsDao');
  }

  /// 更新邀请状态
  Future<void> updateStatus(String roomBareJid, String status) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    await (update(mucInvitations)
          ..where((t) => t.roomBareJid.equals(normalizedJid)))
        .write(MucInvitationsCompanion(status: Value(status)));
  }

  // ============ 批量操作 ============

  /// 获取邀请总数
  Future<int> getCount() async {
    final query = selectOnly(mucInvitations)
      ..addColumns([mucInvitations.id.count()]);
    final result = await query.getSingle();
    return result.read(mucInvitations.id.count()) ?? 0;
  }

  /// 获取待处理邀请数量
  Future<int> getPendingCount() async {
    final query = selectOnly(mucInvitations)
      ..where(mucInvitations.status.equals('pending'))
      ..addColumns([mucInvitations.id.count()]);
    final result = await query.getSingle();
    return result.read(mucInvitations.id.count()) ?? 0;
  }

  /// 清除所有邀请
  Future<void> deleteAll() async {
    await delete(mucInvitations).go();
    imLog('🗑️ 清除所有 MUC 邀请', tag: 'MucInvitationsDao');
  }

  /// 清除过期邀请（可选，超过指定天数的邀请）
  Future<int> deleteExpired({int days = 7}) async {
    final expireDate = DateTime.now().subtract(Duration(days: days));
    final count = await (delete(mucInvitations)
          ..where((t) => t.receivedAt.isSmallerThanValue(expireDate)))
        .go();
    if (count > 0) {
      imLog('🗑️ 清除 $count 个过期 MUC 邀请', tag: 'MucInvitationsDao');
    }
    return count;
  }
}
