/// 撤回消息原文DAO
///
/// Phase 24: 重新编辑撤回消息功能
/// 临时存储撤回消息的原始内容，5分钟后自动清理

import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables.dart';

part 'retracted_originals_dao.g.dart';

/// 撤回消息原文DAO
///
/// 职责：
/// - 保存撤回消息的原始内容
/// - 查询原始内容（用于"重新编辑"）
/// - 清理过期记录（5分钟后）
@DriftAccessor(tables: [RetractedOriginals])
class RetractedOriginalsDao extends DatabaseAccessor<AppDatabase>
    with _$RetractedOriginalsDaoMixin {
  RetractedOriginalsDao(super.db);

  /// 保存撤回消息的原始内容
  ///
  /// [messageId] 消息ID
  /// [originalBody] 原始消息内容
  Future<void> saveOriginal(String messageId, String originalBody) async {
    await into(retractedOriginals).insert(
      RetractedOriginalsCompanion(
        messageId: Value(messageId),
        originalBody: Value(originalBody),
        retractedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
      mode: InsertMode.replace,
    );
  }

  /// 获取撤回消息的原始内容
  ///
  /// 返回 null 表示：
  /// - 消息未找到
  /// - 已超过5分钟被清理
  Future<String?> getOriginal(String messageId) async {
    final query = select(retractedOriginals)
      ..where((r) => r.messageId.equals(messageId));
    final result = await query.getSingleOrNull();
    return result?.originalBody;
  }

  /// 获取撤回时间
  Future<DateTime?> getRetractedAt(String messageId) async {
    final query = select(retractedOriginals)
      ..where((r) => r.messageId.equals(messageId));
    final result = await query.getSingleOrNull();
    if (result == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(result.retractedAt);
  }

  /// 删除单条记录
  Future<void> deleteOriginal(String messageId) async {
    await (delete(retractedOriginals)
          ..where((r) => r.messageId.equals(messageId)))
        .go();
  }

  /// 清理过期记录（超过指定时间的记录）
  ///
  /// [expireDuration] 过期时间，默认5分钟
  Future<int> cleanupExpired({
    Duration expireDuration = const Duration(minutes: 5),
  }) async {
    final expiryTime =
        DateTime.now().subtract(expireDuration).millisecondsSinceEpoch;
    return await (delete(retractedOriginals)
          ..where((r) => r.retractedAt.isSmallerThanValue(expiryTime)))
        .go();
  }
}
