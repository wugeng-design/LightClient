/// 会话同步元数据 DAO
///
/// MAM 完整性同步系统 - 同步元数据管理
/// 负责会话同步状态的 CRUD 操作

import 'package:drift/drift.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import '../app_database.dart';
import '../tables.dart';

part 'conversation_sync_meta_dao.g.dart';

/// 会话同步元数据 DAO
///
/// 职责：
/// - 管理会话的同步状态
/// - 记录最后同步时间点
/// - 记录在线 stanzaId（用于 Gap Detection）
/// - 控制同步开关
@DriftAccessor(tables: [ConversationSyncMeta])
class ConversationSyncMetaDao extends DatabaseAccessor<AppDatabase>
    with _$ConversationSyncMetaDaoMixin {
  ConversationSyncMetaDao(super.db);

  /// 获取会话的同步元数据
  Future<ConversationSyncMetaData?> get(String conversationBareJid) async {
    final query = select(conversationSyncMeta)
      ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid)));
    return await query.getSingleOrNull();
  }

  /// 确保会话有同步元数据记录（不存在则创建）
  Future<void> ensureExists(String conversationBareJid) async {
    final existing = await get(conversationBareJid);
    if (existing == null) {
      await into(conversationSyncMeta).insert(
        ConversationSyncMetaCompanion(
          conversationBareJid: Value(JidHelper.normalizeBareJid(conversationBareJid)),
          syncEnabled: const Value(true),
        ),
      );
    }
  }

  /// 更新最后同步时间点
  ///
  /// 当同步任务完成时调用，设置下次同步的起点
  Future<void> updateLastSyncedUntil(
    String conversationBareJid,
    DateTime syncedUntil,
  ) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        lastSyncedUntil: Value(syncedUntil),
      ),
    );
  }

  /// 更新在线 stanzaId
  ///
  /// 在线收到消息时调用，用于 Gap Detection
  Future<void> updateOnlineStanzaId(
    String conversationBareJid,
    String stanzaId,
    DateTime timestamp,
  ) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        lastOnlineStanzaId: Value(stanzaId),
        lastOnlineTimestamp: Value(timestamp),
      ),
    );
  }

  /// 重置会话的同步元数据
  ///
  /// 用于群聊重入场景：被踢后重新加入时，需要重置同步起点
  Future<void> reset(String conversationBareJid) async {
    await (delete(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .go();
  }

  /// 设置同步开关
  Future<void> setSyncEnabled(String conversationBareJid, bool enabled) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        syncEnabled: Value(enabled),
      ),
    );
  }

  /// 获取所有需要同步的会话元数据
  Future<List<ConversationSyncMetaData>> getAllEnabled() async {
    final query = select(conversationSyncMeta)
      ..where((m) => m.syncEnabled.equals(true));
    return await query.get();
  }

  /// 批量初始化会话的同步元数据
  ///
  /// 从现有会话列表初始化，设置 lastSyncedUntil 为会话更新时间
  Future<void> initFromConversations(
    List<({String conversationBareJid, DateTime updatedAt})> conversations,
  ) async {
    await batch((b) {
      for (final conv in conversations) {
        b.insert(
          conversationSyncMeta,
          ConversationSyncMetaCompanion(
            conversationBareJid: Value(JidHelper.normalizeBareJid(conv.conversationBareJid)),
            lastSyncedUntil: Value(conv.updatedAt),
            syncEnabled: const Value(true),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  // ===========================================================================
  // ⭐ Phase 3: 分段同步支持
  // ===========================================================================

  /// 开始分段同步
  ///
  /// 标记 isSyncInProgress = true，记录当前段的时间范围
  Future<void> startSegmentedSync(
    String conversationBareJid, {
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        isSyncInProgress: const Value(true),
        currentSyncRangeStart: Value(rangeStart),
        currentSyncRangeEnd: Value(rangeEnd),
        currentSyncedCount: const Value(0),
        currentSyncCursor: const Value(null), // 清空游标
      ),
    );
  }

  /// 更新同步进度
  ///
  /// 在分页同步过程中调用，更新游标和已同步消息数
  Future<void> updateSyncProgress(
    String conversationBareJid, {
    required String? cursor,
    required int syncedCount,
  }) async {
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        currentSyncCursor: Value(cursor),
        currentSyncedCount: Value(syncedCount),
      ),
    );
  }

  /// 完成当前段同步
  ///
  /// 更新 lastSyncedUntil 到当前段的 rangeEnd，重置进度字段
  Future<void> completeCurrentSegment(
    String conversationBareJid,
    DateTime completedUntil,
  ) async {
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        lastSyncedUntil: Value(completedUntil),
        isSyncInProgress: const Value(false),
        currentSyncCursor: const Value(null),
        currentSyncRangeStart: const Value(null),
        currentSyncRangeEnd: const Value(null),
        currentSyncedCount: const Value(0),
      ),
    );
  }

  /// 重置同步进度字段
  ///
  /// 用于异常恢复场景：同步状态异常时清除进度
  Future<void> resetSyncProgress(String conversationBareJid) async {
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      const ConversationSyncMetaCompanion(
        isSyncInProgress: Value(false),
        currentSyncCursor: Value(null),
        currentSyncRangeStart: Value(null),
        currentSyncRangeEnd: Value(null),
        currentSyncedCount: Value(0),
      ),
    );
  }

  // ===========================================================================
  // ⭐ Phase 3: MAM Catchup 增强
  // ===========================================================================

  /// 更新 hasMessagesLeftOnServer 状态
  ///
  /// 当 MAM Catchup 达到上限时设为 true
  /// 当完全同步完成时设为 false
  Future<void> updateHasMessagesLeftOnServer(
    String conversationBareJid,
    bool hasMore,
  ) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        hasMessagesLeftOnServer: Value(hasMore),
      ),
    );
  }

  /// 更新 MAM 锚点（Catchup 锚点）
  ///
  /// [reference] MamReference 序列化字符串
  Future<void> updateMamReferenceCatchup(
    String conversationBareJid,
    String? reference,
  ) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        mamReferenceCatchup: Value(reference),
      ),
    );
  }

  /// 更新 MAM 锚点（Always 锚点）
  ///
  /// [reference] MamReference 序列化字符串
  Future<void> updateMamReferenceAlways(
    String conversationBareJid,
    String? reference,
  ) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        mamReferenceAlways: Value(reference),
      ),
    );
  }

  /// 完成 MAM Catchup
  ///
  /// 原子更新多个字段：
  /// - hasMessagesLeftOnServer: 是否还有更多消息
  /// - mamReferenceCatchup: 更新 Catchup 锚点
  /// - lastSyncedUntil: 更新同步完成时间
  Future<void> completeCatchup(
    String conversationBareJid, {
    required bool hasMessagesLeft,
    required String? catchupReference,
    required DateTime syncedUntil,
  }) async {
    await ensureExists(conversationBareJid);
    await (update(conversationSyncMeta)
          ..where((m) => m.conversationBareJid.equals(JidHelper.normalizeBareJid(conversationBareJid))))
        .write(
      ConversationSyncMetaCompanion(
        hasMessagesLeftOnServer: Value(hasMessagesLeft),
        mamReferenceCatchup: Value(catchupReference),
        lastSyncedUntil: Value(syncedUntil),
        isSyncInProgress: const Value(false),
        currentSyncCursor: const Value(null),
        currentSyncRangeStart: const Value(null),
        currentSyncRangeEnd: const Value(null),
        currentSyncedCount: const Value(0),
      ),
    );
  }

  /// 获取有更多服务器消息的会话列表
  ///
  /// 用于 UI 显示 "加载更多" 提示
  Future<List<String>> getConversationsWithMoreMessages() async {
    final query = select(conversationSyncMeta)
      ..where((m) => m.hasMessagesLeftOnServer.equals(true));
    final results = await query.get();
    return results.map((m) => m.conversationBareJid).toList();
  }
}
