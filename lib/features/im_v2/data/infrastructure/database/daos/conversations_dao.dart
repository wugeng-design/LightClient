/// 会话DAO
///
/// 提供会话元数据的CRUD操作

import 'package:drift/drift.dart';
import '../app_database.dart';
import '../../../../core/logging/im_logger.dart';
import '../tables.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';

part 'conversations_dao.g.dart';

/// 会话DAO
@DriftAccessor(tables: [Conversations])
class ConversationsDao extends DatabaseAccessor<AppDatabase> with _$ConversationsDaoMixin {
  ConversationsDao(super.db);

  /// 更新会话元数据
  Future<void> updateConversation(ConversationsCompanion conversation) async {
    // 防护：空 JID 不写入数据库
    if (!conversation.bareJid.present || conversation.bareJid.value.isEmpty) {
      imLogWarn('ConversationsDao: updateConversation 跳过空 JID', tag: 'ConversationsDao');
      return;
    }

    await into(conversations).insert(conversation, mode: InsertMode.replace);
  }

  /// 获取所有会话（按时间排序）
  Future<List<Conversation>> getAllConversations() async {
    imLog('getAllConversations 开始查询...', tag: 'ConversationsDao');
    final query = select(conversations)..orderBy([(c) => OrderingTerm.desc(c.lastMessageTimestamp)]);
    final results = await query.get();
    imLog('getAllConversations 返回 ${results.length} 条会话', tag: 'ConversationsDao');
    return results;
  }

  /// 监听所有会话（响应式查询）
  ///
  /// Database-driven 架构核心方法。
  /// 返回 Stream，当会话数据变化时自动触发更新。
  /// 会话按最后消息时间降序排列。
  ///
  /// 用于 V2 Provider 层的 Drift watch 模式。
  Stream<List<Conversation>> watchConversations() {
    final query = select(conversations)..orderBy([(c) => OrderingTerm.desc(c.lastMessageTimestamp)]);
    return query.watch();
  }

  /// 根据JID获取会话
  Future<Conversation?> getConversationByJid(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final query = select(conversations)..where((c) => c.bareJid.equals(bareJid));
    final results = await query.get();
    return results.isNotEmpty ? results.first : null;
  }

  /// 增加未读数（原子操作，避免 N+1 查询）
  ///
  /// [delta] 增加的数量，默认为 1
  ///
  /// 使用 SQLite UPSERT 语法：
  /// - 会话存在：unread_count += delta
  /// - 会话不存在：创建新会话，unread_count = delta
  Future<void> incrementUnreadCount(String conversationBareJid, {int delta = 1}) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await customStatement(
      'INSERT INTO conversations (bare_jid, unread_count) VALUES (?, ?) '
      'ON CONFLICT (bare_jid) DO UPDATE SET unread_count = unread_count + ?',
      [bareJid, delta, delta],
    );
    // ⭐ 手动通知 Drift：customStatement 不会自动触发 watch 更新
    db.notifyUpdates({TableUpdate.onTable(conversations)});
  }

  /// 重置未读数
  Future<void> resetUnreadCount(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await (update(conversations)..where((c) => c.bareJid.equals(bareJid)))
        .write(const ConversationsCompanion(unreadCount: Value(0)));
  }

  /// 删除会话
  Future<void> deleteConversation(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    imLog('deleteConversation: jid=$bareJid', tag: 'ConversationsDao');
    await (delete(conversations)..where((c) => c.bareJid.equals(bareJid))).go();
    imLogSuccess('会话已删除: $bareJid', tag: 'ConversationsDao');
  }

  /// 删除所有会话（清理所有会话元数据）
  Future<void> deleteAllConversations() async {
    imLogWarn('deleteAllConversations - 删除所有会话！', tag: 'ConversationsDao');
    await delete(conversations).go();
    imLogSuccess('所有会话已删除', tag: 'ConversationsDao');
  }

  /// 更新最后一条消息（原子操作，避免 N+1 查询）
  ///
  /// 使用 SQLite UPSERT 语法：
  /// - 会话存在：仅当新消息时间戳更大时才更新（避免历史消息覆盖新消息）
  /// - 会话不存在：创建新会话
  ///
  /// ⭐ Phase 24: 时间戳比较逻辑，防止 MAM 历史消息导致 lastMessage 跳动
  /// ⭐ Phase 25: 优化通知逻辑，只在实际更新时才 notifyUpdates（防止 UI 抖动）
  ///
  /// [force] 是否强制更新（跳过时间戳比较）。
  /// 用于删除消息后需要用更旧的消息更新 lastMessage 的场景。
  Future<void> updateLastMessage(String conversationBareJid, String lastMessageBody, int lastMessageTimestamp, {bool force = false}) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);

    // ⭐ 先检查是否需要更新（避免不必要的 notifyUpdates 导致 UI 抖动）
    // force=true 时跳过时间戳比较（用于删除消息后更新场景）
    if (!force) {
      final existing = await getConversationByJid(bareJid);
      if (existing != null && existing.lastMessageTimestamp >= lastMessageTimestamp) {
        // 本地已有更新的消息，无需更新
        imLog('updateLastMessage 跳过（本地更新）: jid=$bareJid, local=${existing.lastMessageTimestamp}, new=$lastMessageTimestamp', tag: 'ConversationsDao');
        return;
      }
    }

    imLog('updateLastMessage (UPSERT): jid=$bareJid, body=$lastMessageBody, timestamp=$lastMessageTimestamp, force=$force', tag: 'ConversationsDao');

    if (force) {
      // 强制更新模式：直接设置值，不检查时间戳
      // 用于删除消息后需要用更旧的消息更新 lastMessage 的场景
      await customStatement(
        '''
        INSERT INTO conversations (bare_jid, last_message_body, last_message_timestamp) VALUES (?, ?, ?)
        ON CONFLICT (bare_jid) DO UPDATE SET
          last_message_body = excluded.last_message_body,
          last_message_timestamp = excluded.last_message_timestamp
        ''',
        [bareJid, lastMessageBody, lastMessageTimestamp],
      );
    } else {
      // 正常模式：只在新时间戳更大时才更新（防止 MAM 历史消息覆盖）
      await customStatement(
        // UPSERT: 插入或更新，但只在新时间戳更大时才更新
        // 使用 CASE WHEN 实现条件更新：
        // - 如果新时间戳 > 旧时间戳：更新 body 和 timestamp
        // - 否则：保持原值不变
        '''
        INSERT INTO conversations (bare_jid, last_message_body, last_message_timestamp) VALUES (?, ?, ?)
        ON CONFLICT (bare_jid) DO UPDATE SET
          last_message_body = CASE
            WHEN excluded.last_message_timestamp > conversations.last_message_timestamp
            THEN excluded.last_message_body
            ELSE conversations.last_message_body
          END,
          last_message_timestamp = CASE
            WHEN excluded.last_message_timestamp > conversations.last_message_timestamp
            THEN excluded.last_message_timestamp
            ELSE conversations.last_message_timestamp
          END
        ''',
        [bareJid, lastMessageBody, lastMessageTimestamp],
      );
    }
    // ⭐ 手动通知 Drift：customStatement 不会自动触发 watch 更新
    // 只在确认需要更新时才通知，避免不必要的 UI 刷新
    db.notifyUpdates({TableUpdate.onTable(conversations)});
    imLogSuccess('updateLastMessage 执行完成', tag: 'ConversationsDao');
  }

  /// 保存草稿
  Future<void> saveDraft(String conversationBareJid, String draft) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final conversation = await getConversationByJid(bareJid);
    if (conversation != null) {
      await (update(conversations)..where((c) => c.bareJid.equals(bareJid)))
          .write(ConversationsCompanion(draft: Value(draft)));
    } else {
      // 如果会话不存在，创建新会话并保存草稿
      await into(conversations).insert(ConversationsCompanion(bareJid: Value(bareJid), draft: Value(draft)));
    }
  }

  /// 获取草稿
  Future<String?> getDraft(String conversationBareJid) async {
    // getConversationByJid 内部已规范化
    final conversation = await getConversationByJid(conversationBareJid);
    if (conversation == null) return null;
    final draft = conversation.draft;
    // 如果草稿为空字符串，返回null
    if (draft.isEmpty) return null;
    return draft;
  }

  /// 清除草稿
  Future<void> clearDraft(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await (update(conversations)..where((c) => c.bareJid.equals(bareJid)))
        .write(const ConversationsCompanion(draft: Value('')));
  }

  /// 确保会话存在（原子操作）
  ///
  /// 如果会话不存在则创建，如果已存在则忽略（不覆盖已有数据）。
  /// 使用 InsertMode.insertOrIgnore 实现原子的 "如果不存在则插入"。
  ///
  /// 用于 Bookmarks 同步等场景，确保群组出现在会话列表中。
  Future<void> ensureExists(String conversationBareJid) async {
    // 防护：空 JID 不写入数据库
    if (conversationBareJid.isEmpty) {
      imLogWarn('ConversationsDao: ensureExists 跳过空 JID', tag: 'ConversationsDao');
      return;
    }

    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await into(conversations).insert(
      ConversationsCompanion(
        bareJid: Value(bareJid),
        // 使用时间戳 0 确保新会话排在有消息的会话后面
        lastMessageTimestamp: const Value(0),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// 批量确保会话存在（优化：只触发一次 Stream 更新）
  ///
  /// 用于 Bookmarks 同步等批量场景，避免逐个 ensureExists 导致 UI 闪烁。
  /// 使用 Drift batch API，所有操作在一个事务中执行，最后只触发一次更新。
  Future<void> ensureExistsBatch(List<String> conversationBareJids) async {
    if (conversationBareJids.isEmpty) return;

    // 防护：过滤空 JID
    final filteredJids = conversationBareJids.where((jid) {
      if (jid.isEmpty) {
        imLogWarn('ConversationsDao: ensureExistsBatch 跳过空 JID', tag: 'ConversationsDao');
        return false;
      }
      return true;
    }).toList();

    if (filteredJids.isEmpty) return;

    await batch((b) {
      for (final jid in filteredJids) {
        final bareJid = JidHelper.normalizeBareJid(jid);
        b.insert(
          conversations,
          ConversationsCompanion(
            bareJid: Value(bareJid),
            lastMessageTimestamp: const Value(0),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  // =============================================================================
  // Phase 6 补充方法 (im_v2 PersistenceQueue 依赖)
  // =============================================================================

  /// 设置未读数（绝对值，原子操作，避免 N+1 查询）
  ///
  /// 与 incrementUnreadCount 不同，这里直接设置具体值。
  /// 使用 SQLite UPSERT 语法：
  /// - 会话存在：更新 unread_count
  /// - 会话不存在：创建新会话
  Future<void> setUnreadCount(String conversationBareJid, int count) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    await customStatement(
      'INSERT INTO conversations (bare_jid, unread_count) VALUES (?, ?) '
      'ON CONFLICT (bare_jid) DO UPDATE SET unread_count = excluded.unread_count',
      [bareJid, count],
    );
    // ⭐ 手动通知 Drift：customStatement 不会自动触发 watch 更新
    db.notifyUpdates({TableUpdate.onTable(conversations)});
  }

  // =============================================================================
  // v24: 会话隐藏功能
  // =============================================================================

  /// 隐藏会话（设置 hiddenAt 为当前时间）
  ///
  /// 用于左滑删除功能。会话被隐藏后：
  /// - 不出现在会话列表
  /// - 收到晚于 hiddenAt 的新消息后自动取消隐藏
  ///
  /// 使用 UPSERT：会话不存在时也会创建记录（标记为隐藏）
  Future<void> hideConversation(String conversationBareJid) async {
    // 防护：空 JID 不写入数据库
    if (conversationBareJid.isEmpty) {
      imLogWarn('ConversationsDao: hideConversation 跳过空 JID', tag: 'ConversationsDao');
      return;
    }

    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    imLog('hideConversation: jid=$bareJid', tag: 'ConversationsDao');

    // 使用 Drift 的类型安全方式，避免手动处理时间戳
    // 之前的 bug：使用 millisecondsSinceEpoch 导致存储了毫秒时间戳，
    // 但 Drift DateTimeColumn 期望秒级时间戳，读取时会得到异常年份（如 58013 年）
    await into(conversations).insertOnConflictUpdate(
      ConversationsCompanion(
        bareJid: Value(bareJid),
        hiddenAt: Value(DateTime.now()),
      ),
    );
    imLogSuccess('会话已隐藏: $bareJid', tag: 'ConversationsDao');
  }

  /// 取消隐藏会话（清除 hiddenAt）
  ///
  /// 用于收到新消息后自动恢复显示
  Future<void> unhideConversation(String conversationBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    imLog('unhideConversation: jid=$bareJid', tag: 'ConversationsDao');

    await (update(conversations)..where((c) => c.bareJid.equals(bareJid)))
        .write(const ConversationsCompanion(hiddenAt: Value(null)));
    imLogSuccess('会话已取消隐藏: $bareJid', tag: 'ConversationsDao');
  }

  /// 获取所有隐藏的会话信息
  ///
  /// 返回 Map<bareJid, hiddenAt>
  /// 用于 DataSource 启动时加载隐藏状态
  Future<Map<String, DateTime>> getHiddenConversations() async {
    final query = select(conversations)..where((c) => c.hiddenAt.isNotNull());
    final results = await query.get();

    final hiddenMap = <String, DateTime>{};
    final invalidJids = <String>[];

    // 合理的时间范围：2020-01-01 到 2100-01-01
    final minValidDate = DateTime(2020, 1, 1);
    final maxValidDate = DateTime(2100, 1, 1);

    for (final conv in results) {
      if (conv.hiddenAt != null) {
        final hiddenAt = conv.hiddenAt!;
        // 校验 hiddenAt 是否在合理范围内
        // 之前的 bug 导致存储了毫秒时间戳，读取后会变成 58013 年这样的异常值
        if (hiddenAt.isAfter(minValidDate) && hiddenAt.isBefore(maxValidDate)) {
          hiddenMap[conv.bareJid] = hiddenAt;
        } else {
          // 异常数据，记录并稍后清理
          invalidJids.add(conv.bareJid);
          imLogWarn(
            '发现异常 hiddenAt: ${conv.bareJid} -> $hiddenAt，将自动清理',
            tag: 'ConversationsDao',
          );
        }
      }
    }

    // 自动清理异常数据
    if (invalidJids.isNotEmpty) {
      imLog('清理 ${invalidJids.length} 个异常 hiddenAt 记录...', tag: 'ConversationsDao');
      for (final jid in invalidJids) {
        await unhideConversation(jid);
      }
      imLogSuccess('异常 hiddenAt 记录已清理', tag: 'ConversationsDao');
    }

    imLog('getHiddenConversations: 找到 ${hiddenMap.length} 个隐藏会话', tag: 'ConversationsDao');
    return hiddenMap;
  }

  /// 检查会话是否被隐藏
  ///
  /// 如果 hiddenAt != null 且在合理范围内，返回隐藏时间；否则返回 null
  Future<DateTime?> getHiddenAt(String conversationBareJid) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final conv = await getConversationByJid(bareJid);

    final hiddenAt = conv?.hiddenAt;
    if (hiddenAt == null) return null;

    // 校验时间范围，过滤异常数据
    // 之前的 bug 导致存储了毫秒时间戳，读取后会变成 58013 年这样的异常值
    final minValidDate = DateTime(2020, 1, 1);
    final maxValidDate = DateTime(2100, 1, 1);

    if (hiddenAt.isAfter(minValidDate) && hiddenAt.isBefore(maxValidDate)) {
      return hiddenAt;
    }

    // 异常数据，清理并返回 null
    imLogWarn(
      'getHiddenAt 发现异常值: $bareJid -> $hiddenAt，自动清理',
      tag: 'ConversationsDao',
    );
    await unhideConversation(bareJid);
    return null;
  }

}
