/// 消息DAO
///
/// 提供消息的CRUD操作

import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';

part 'messages_dao.g.dart';

/// 消息DAO
@DriftAccessor(tables: [Messages])
class MessagesDao extends DatabaseAccessor<AppDatabase> with _$MessagesDaoMixin {
  MessagesDao(super.db);

  // ===========================================================================
  // 会话 JID 匹配辅助方法
  // ===========================================================================

  /// 构建会话 JID 匹配条件（群聊）
  ///
  /// 群聊消息特征：
  /// - 收到的消息：fromJid = room@conference.server 或 room@conference.server/nickname
  /// - 自己发送的消息：toJid = room@conference.server
  Expression<bool> _matchGroupConversation(Messages m, String bareJid) {
    return (m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%')) |
           m.toJid.equals(bareJid);
  }

  /// 构建会话 JID 匹配条件（单聊）
  ///
  /// 单聊消息特征：
  /// - fromJid 或 toJid 匹配对方 bareJid
  Expression<bool> _matchDirectConversation(Messages m, String bareJid) {
    return (m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%')) |
           (m.toJid.equals(bareJid) | m.toJid.like('$bareJid/%'));
  }

  // ===========================================================================
  // 辅助方法 - 消息去重（Phase 3: 三重去重策略）
  // ===========================================================================

  /// 去重策略常量
  ///
  /// 时间窗口去重：相同发送者、相同内容、时间差 < 阈值 视为重复
  static const _timeWindowDedupMs = 5000; // 5秒时间窗口

  /// 时间窗口去重：查找相同发送者、相同内容、时间接近的消息
  ///
  /// Phase 3 三重去重策略的第三层：
  /// 当消息没有 stanzaId（如某些旧客户端发送的消息）时，
  /// 使用 (fromJid, body, timestamp±5秒) 作为去重依据
  ///
  /// 注意：这是模糊匹配，可能误判不同消息为重复，仅作为兜底策略
  Future<Message?> _findByTimeWindow({
    required String conversationBareJid,
    required String fromJid,
    required String body,
    required int timestamp,
  }) async {
    try {
      // 空消息体不参与时间窗口去重（避免误判）
      if (body.isEmpty) return null;

      final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
      final isGroupChat = JidHelper.isGroupJid(bareJid);

      // 计算时间窗口范围
      final minTime = timestamp - _timeWindowDedupMs;
      final maxTime = timestamp + _timeWindowDedupMs;

      Expression<bool> Function(Messages m) whereCondition;

      if (isGroupChat) {
        whereCondition = (m) =>
            m.fromJid.equals(fromJid) &
            m.body.equals(body) &
            m.timestamp.isBiggerOrEqualValue(minTime) &
            m.timestamp.isSmallerOrEqualValue(maxTime) &
            m.type.equals('groupchat') &
            _matchGroupConversation(m, bareJid);
      } else {
        whereCondition = (m) =>
            m.fromJid.equals(fromJid) &
            m.body.equals(body) &
            m.timestamp.isBiggerOrEqualValue(minTime) &
            m.timestamp.isSmallerOrEqualValue(maxTime) &
            m.type.equals('groupchat').not() &
            _matchDirectConversation(m, bareJid);
      }

      final query = select(messages)
        ..where(whereCondition)
        ..limit(1);

      final results = await query.get();
      return results.isNotEmpty ? results.first : null;
    } catch (e, stack) {
      imLogError('📝 MessagesDao: 时间窗口去重查询失败', tag: 'MessagesDao', error: e, stackTrace: stack);
      return null;
    }
  }

  /// 通过 stanzaId 查找消息（用于去重）
  ///
  /// 注意：需要同时传入 conversationBareJid 和 stanzaIdBy 以利用联合索引
  /// 性能：使用 idx_messages_conversation_stanza 索引，查询 <5ms
  /// Phase 5: 添加异常捕获，确保查询失败时降级处理
  /// Phase 6: 添加 stanzaIdBy 参数，符合 XEP-0359 规范（stanza-id 是 (id, by) 元组）
  Future<Message?> _findByStanzaId({
    required String conversationBareJid,
    required String stanzaId,
    String? stanzaIdBy, // Phase 6: 可选参数，兼容旧数据
  }) async {
    try {
      final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
      final isGroupChat = JidHelper.isGroupJid(bareJid);

      Expression<bool> Function(Messages m) whereCondition;

      // Phase 6: 构建查询条件，包含 stanzaIdBy（如果提供）
      final stanzaIdCondition = stanzaIdBy != null
          ? (Messages m) => m.stanzaId.equals(stanzaId) & m.stanzaIdBy.equals(stanzaIdBy)
          : (Messages m) => m.stanzaId.equals(stanzaId);

      if (isGroupChat) {
        whereCondition = (m) =>
            stanzaIdCondition(m) &
            m.type.equals('groupchat') &
            _matchGroupConversation(m, bareJid);
      } else {
        whereCondition = (m) =>
            stanzaIdCondition(m) &
            m.type.equals('groupchat').not() &
            _matchDirectConversation(m, bareJid);
      }

      final query = select(messages)
        ..where(whereCondition)
        ..limit(1);

      final results = await query.get();
      return results.isNotEmpty ? results.first : null;
    } catch (e, stack) {
      // Phase 5: 数据库查询异常时降级处理
      // 返回 null 允许消息插入，避免因查询失败导致消息丢失
      imLogError('📝 MessagesDao: 查询重复消息失败，跳过去重', tag: 'MessagesDao', error: e, stackTrace: stack);
      return null;
    }
  }

  /// 从 MessagesCompanion 提取会话 JID
  ///
  /// 用于去重查询时推断会话 JID，优先从 toJid 提取
  String? _extractConversationJid(MessagesCompanion message) {
    // 优先从 toJid 提取（发送的消息）
    if (message.toJid.present && message.toJid.value.isNotEmpty) {
      final toJid = message.toJid.value;
      if (JidHelper.isGroupJid(toJid)) {
        return toJid;  // 群聊
      }
      return toJid;  // 单聊
    }

    // 从 fromJid 提取（接收的消息）
    if (message.fromJid.present && message.fromJid.value.isNotEmpty) {
      final fromJid = message.fromJid.value;
      if (JidHelper.isGroupJid(fromJid)) {
        return JidHelper.toBareJid(fromJid);  // 群聊，去掉 resource
      }
      return fromJid;  // 单聊
    }

    return null;
  }

  // ===========================================================================
  // CRUD 操作
  // ===========================================================================

  /// 插入消息（幂等操作，自动去重）
  ///
  /// Phase 3: 三重去重策略
  /// 1. stanzaId 去重（XEP-0359）：使用 (stanzaId, stanzaIdBy) 元组
  /// 2. messageId 去重：处理群聊回显场景
  /// 3. 时间窗口去重（兜底）：(fromJid, body, timestamp±5秒)
  ///
  /// Phase 6: 返回是否插入了新消息
  /// - 返回 true: 消息是新插入的（用于增加未读计数）
  /// - 返回 false: 消息已存在，只更新了状态（不应增加未读）
  ///
  /// 性能：使用 idx_messages_conversation_stanza 索引，查询 <5ms
  Future<bool> insertMessage(MessagesCompanion message) async {
    final stanzaId = message.stanzaId.value;
    final stanzaIdBy = message.stanzaIdBy.value; // Phase 6: 提取 'by' 属性

    // 1. 如果有 stanzaId，检查是否已存在
    if (stanzaId != null && stanzaId.isNotEmpty) {
      final conversationJid = _extractConversationJid(message);

      if (conversationJid != null) {
        // Phase 6: 传递 stanzaIdBy 参数，使用 (id, by) 元组去重（符合 XEP-0359）
        final existing = await _findByStanzaId(
          conversationBareJid: conversationJid,
          stanzaId: stanzaId,
          stanzaIdBy: stanzaIdBy, // 传递 'by' 属性
        );

        if (existing != null) {
          // 2. 已存在，更新状态（幂等操作）
          imLogInfo('📝 MessagesDao: 消息已存在 (stanzaId: $stanzaId)，更新状态', tag: 'MessagesDao');

          await (update(messages)..where((m) => m.id.equals(existing.id)))
              .write(
            MessagesCompanion(
              status: message.status,
              isRead: message.isRead,
              stanzaId: message.stanzaId,
              // 保留原消息内容，只更新状态字段
              body: message.body.present ? message.body : Value(existing.body),
            ),
          );
          return false; // Phase 6: 消息已存在，返回 false
        }
      } else {
        // Phase 5: 无法提取 conversationJid 时记录警告
        imLogWarn('⚠️ MessagesDao: 无法提取 conversationJid，跳过去重检查 - stanzaId: $stanzaId', tag: 'MessagesDao');
      }
    }

    // 3. 检查消息 ID 是否已存在（处理群聊回显场景）
    //
    // 场景：用户发送群聊消息时，消息无 stanzaId
    // 服务器回显时，消息带有 stanzaId 但使用相同的消息 ID
    // 需要更新原消息的 stanzaId，但不增加未读数
    final messageId = message.id.value;
    if (messageId.isNotEmpty) {
      final existingById = await getById(messageId);
      if (existingById != null) {
        // 消息已存在，更新 stanzaId（如果有新值）
        imLogInfo('📝 MessagesDao: 消息已存在 (id: $messageId)，更新 stanzaId', tag: 'MessagesDao');
        if (stanzaId != null && stanzaId.isNotEmpty) {
          await (update(messages)..where((m) => m.id.equals(messageId)))
              .write(MessagesCompanion(
                stanzaId: Value(stanzaId),
                stanzaIdBy: message.stanzaIdBy,
              ));
        }
        return false; // 消息已存在，返回 false
      }
    }

    // 4. Phase 3: 时间窗口去重（兜底策略）
    //
    // 当消息没有 stanzaId 时，使用 (fromJid, body, timestamp±5秒) 作为去重依据
    // 这可以处理某些旧客户端发送的没有 stanzaId 的消息
    if (stanzaId == null || stanzaId.isEmpty) {
      final conversationJid = _extractConversationJid(message);
      final fromJid = message.fromJid.value;
      final body = message.body.value;
      final timestamp = message.timestamp.value;

      if (conversationJid != null && fromJid.isNotEmpty && timestamp != null) {
        final existingByTime = await _findByTimeWindow(
          conversationBareJid: conversationJid,
          fromJid: fromJid,
          body: body,
          timestamp: timestamp,
        );

        if (existingByTime != null) {
          imLogInfo(
            '📝 MessagesDao: 消息已存在 (时间窗口去重: from=$fromJid, ts=$timestamp)',
            tag: 'MessagesDao',
          );
          return false; // 消息已存在，返回 false
        }
      }
    }

    // 5. 消息不存在，插入新消息
    await into(messages).insert(message, mode: InsertMode.insertOrIgnore);
    return true; // 消息是新插入的，返回 true
  }

  /// 批量插入消息（幂等操作，自动去重）
  ///
  /// Phase 3: 三重去重策略（批量版本）
  /// 1. stanzaId 去重（XEP-0359）：使用 (stanzaId, stanzaIdBy) 元组
  /// 2. 时间窗口去重（兜底）：无 stanzaId 时使用 (fromJid, body, timestamp±5秒)
  ///
  /// - 跳过重复消息，只插入新消息
  /// - 统计插入和跳过数量，用于调试
  /// Phase 5: 添加单条失败隔离，确保批量操作不会因单条失败而中断
  Future<void> insertMessages(List<MessagesCompanion> messageList) async {
    int duplicateCount = 0;
    int insertedCount = 0;
    int failedCount = 0;

    for (final message in messageList) {
      try {
        final stanzaId = message.stanzaId.value;
        final stanzaIdBy = message.stanzaIdBy.value; // Phase 3: 提取 'by' 属性
        final conversationJid = _extractConversationJid(message);

        // Phase 3 三重去重策略
        bool isDuplicate = false;

        // 第一层：stanzaId 去重（XEP-0359）
        if (stanzaId != null && stanzaId.isNotEmpty && conversationJid != null) {
          final existing = await _findByStanzaId(
            conversationBareJid: conversationJid,
            stanzaId: stanzaId,
            stanzaIdBy: stanzaIdBy, // Phase 3: 传递 'by' 属性
          );
          isDuplicate = existing != null;
        }

        // 第二层：时间窗口去重（无 stanzaId 时的兜底）
        if (!isDuplicate && (stanzaId == null || stanzaId.isEmpty)) {
          final fromJid = message.fromJid.value;
          final body = message.body.value;
          final timestamp = message.timestamp.value;

          if (conversationJid != null && fromJid.isNotEmpty && timestamp != null) {
            final existing = await _findByTimeWindow(
              conversationBareJid: conversationJid,
              fromJid: fromJid,
              body: body,
              timestamp: timestamp,
            );
            isDuplicate = existing != null;
          }
        }

        if (isDuplicate) {
          duplicateCount++;
          continue; // 跳过重复消息
        }

        await into(messages).insert(message, mode: InsertMode.insertOrIgnore);
        insertedCount++;
      } catch (e) {
        // Phase 5: 单条消息插入失败不中断批量操作
        failedCount++;
        imLogWarn(
          '📦 MessagesDao: 单条消息插入失败，跳过继续 - stanzaId: ${message.stanzaId.value}',
          tag: 'MessagesDao',
          error: e,
        );
        continue; // 继续处理后续消息
      }
    }

    imLogInfo(
      '📦 MessagesDao: 批量插入完成 - 插入: $insertedCount, 跳过重复: $duplicateCount, 失败: $failedCount',
      tag: 'MessagesDao',
    );
  }

  /// 获取会话消息（分页）
  ///
  /// 根据JID类型自动区分单聊和群聊：
  /// - 包含 'conference.' 的JID视为群聊
  /// - 其他JID视为单聊
  Future<List<Message>> getConversationMessages(String conversationBareJid, {int limit = 50, int offset = 0}) async {
    final query = _buildConversationMessagesQuery(conversationBareJid, limit: limit, offset: offset);
    final results = await query.get();

    // 打印查询结果用于调试
    final bareJid = conversationBareJid.split('/').first;
    if (results.isNotEmpty) {
      imLogInfo('📜 MessagesDao: 查询到 ${results.length} 条消息', tag: 'MessagesDao');
      for (int i = 0; i < results.length.clamp(0, 3); i++) {
        final msg = results[i];
        imLogInfo('   [$i] type=${msg.type}, from=${msg.fromJid}, to=${msg.toJid}', tag: 'MessagesDao');
      }
    } else {
      imLogInfo('📜 MessagesDao: 未查询到消息 (JID: $bareJid)', tag: 'MessagesDao');
    }

    return results;
  }

  /// 监听会话消息（响应式查询）
  ///
  /// Database-driven 架构核心方法。
  /// 返回 Stream，当数据库中相关消息变化时自动触发更新。
  ///
  /// 用于 V2 Provider 层的 Drift watch 模式。
  Stream<List<Message>> watchConversationMessages(String conversationBareJid, {int limit = 50, int offset = 0}) {
    final query = _buildConversationMessagesQuery(conversationBareJid, limit: limit, offset: offset);
    return query.watch();
  }

  /// 构建会话消息查询（内部方法）
  ///
  /// 抽取共享逻辑，供 getConversationMessages 和 watchConversationMessages 使用
  SimpleSelectStatement<Messages, Message> _buildConversationMessagesQuery(
    String conversationBareJid, {
    int limit = 50,
    int offset = 0,
  }) {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    // 使用辅助方法构建会话匹配条件
    if (isGroupChat) {
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.isDeleted.equals(false);
    } else {
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.isDeleted.equals(false);
    }

    return select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit, offset: offset);
  }

  /// 更新消息状态
  Future<void> updateMessageStatus(String messageId, String status) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(MessagesCompanion(status: Value(status)));
  }

  /// 更新消息状态和错误信息
  Future<void> updateMessageStatusWithError(String messageId, String status, String? errorMessage) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      MessagesCompanion(status: Value(status), errorMessage: Value(errorMessage)),
    );
  }

  /// 更新消息内容（编辑消息）
  Future<void> updateMessageContent(String messageId, String newBody, DateTime editedAt) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      MessagesCompanion(
        body: Value(newBody),
        isEdited: const Value(true),
        lastEditedAt: Value(editedAt.millisecondsSinceEpoch),
      ),
    );
    imLogInfo('📝 MessagesDao: 消息内容已更新 - ID: $messageId', tag: 'MessagesDao');
  }

  /// 更新消息媒体信息（上传完成后更新远程 URL）
  ///
  /// 用于乐观发送场景：占位消息使用本地路径，上传成功后更新为远程 URL
  Future<void> updateMessageMedia(
    String messageId,
    String fileUrl,
    String? thumbnailUrl,
  ) async {
    final companion = MessagesCompanion(
      fileUrl: Value(fileUrl),
      thumbnailUrl: Value(thumbnailUrl),
    );
    await (update(messages)..where((m) => m.id.equals(messageId))).write(companion);
    imLogInfo('📸 MessagesDao: 消息媒体已更新 - ID: $messageId, URL: $fileUrl', tag: 'MessagesDao');
  }

  /// 标记消息为已撤回
  ///
  /// 仅更新 Messages 表：
  /// - 设置 isRetracted = true
  /// - 将 body 改为 '[消息已撤回]'
  ///
  /// 注意：原消息内容需要单独保存到 RetractedOriginals 表（由调用方处理）
  Future<void> markMessageAsRetracted(String messageId) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      const MessagesCompanion(
        isRetracted: Value(true),
        body: Value('[消息已撤回]'),
      ),
    );
    imLogInfo('🚫 MessagesDao: 消息已标记为撤回 - ID: $messageId', tag: 'MessagesDao');
  }

  /// 标记会话为已读
  Future<void> markConversationAsRead(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    // 标记已读只针对收到的消息（fromJid 匹配）
    if (isGroupChat) {
      await (update(messages)
            ..where((m) =>
                m.type.equals('groupchat') &
                (m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%')) &
                m.isRead.equals(false)))
          .write(const MessagesCompanion(isRead: Value(true)));
    } else {
      await (update(messages)
            ..where((m) =>
                m.type.equals('groupchat').not() &
                (m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%')) &
                m.isRead.equals(false)))
          .write(const MessagesCompanion(isRead: Value(true)));
    }
  }

  /// 删除会话消息
  Future<void> deleteConversationMessages(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    imLogInfo('🗑️🗑️ [MessagesDao] deleteConversationMessages: jid=$bareJid, isGroupChat=$isGroupChat', tag: 'MessagesDao');
    imLogInfo('🗑️🗑️ [MessagesDao] Stack trace:', tag: 'MessagesDao');
    // 打印调用栈帮助定位调用来源
    try {
      throw Exception('Stack trace capture');
    } catch (e, stack) {
      imLogInfo('$stack', tag: 'MessagesDao');
    }

    if (isGroupChat) {
      await (delete(messages)..where((m) =>
          m.type.equals('groupchat') & _matchGroupConversation(m, bareJid)
      )).go();
      imLogInfo('🗑️ MessagesDao: 已删除群聊消息 (Room: $bareJid)', tag: 'MessagesDao');
    } else {
      await (delete(messages)..where((m) =>
          m.type.equals('groupchat').not() & _matchDirectConversation(m, bareJid)
      )).go();
      imLogInfo('🗑️ MessagesDao: 已删除单聊消息 (User: $bareJid)', tag: 'MessagesDao');
    }
  }

  /// 删除所有消息（清理历史数据）
  Future<void> deleteAllMessages() async {
    imLogInfo('🗑️🗑️🗑️ [MessagesDao] deleteAllMessages - 删除所有消息！', tag: 'MessagesDao');
    imLogInfo('🗑️🗑️🗑️ [MessagesDao] Stack trace:', tag: 'MessagesDao');
    // 打印调用栈帮助定位调用来源
    try {
      throw Exception('Stack trace capture');
    } catch (e, stack) {
      imLogInfo('$stack', tag: 'MessagesDao');
    }
    await delete(messages).go();
    imLogInfo('🗑️ MessagesDao: 已删除所有消息', tag: 'MessagesDao');
  }

  /// 搜索消息（全局搜索）
  ///
  /// 只搜索文本消息，排除媒体消息（图片、文件、音频、视频的 body 是 URL）
  Future<List<Message>> searchMessages(String keyword, {int limit = 100}) async {
    final query = select(messages)
      ..where((m) =>
          m.body.like('%$keyword%') &
          m.contentType.equals('text') & // 只搜索文本消息
          m.isDeleted.equals(false))
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);

    return await query.get();
  }

  /// 在指定会话内搜索消息（SQL 层筛选）
  ///
  /// Phase 1 优化：将会话筛选从内存移至 SQL 层，减少数据传输和内存操作。
  /// 只搜索文本消息，排除媒体消息（图片、文件、音频、视频的 body 是 URL）
  ///
  /// [keyword] 搜索关键词
  /// [conversationBareJid] 会话 JID（会自动规范化为 bareJid）
  /// [limit] 返回数量限制
  Future<List<Message>> searchMessagesInConversation(
    String keyword, {
    required String conversationBareJid,
    int limit = 100,
  }) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    if (isGroupChat) {
      whereCondition = (m) =>
          m.body.like('%$keyword%') &
          m.contentType.equals('text') & // 只搜索文本消息
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          m.isDeleted.equals(false);
    } else {
      whereCondition = (m) =>
          m.body.like('%$keyword%') &
          m.contentType.equals('text') & // 只搜索文本消息
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          m.isDeleted.equals(false);
    }

    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);

    imLogInfo('🔍 MessagesDao: 会话内搜索 (JID: $bareJid, keyword: $keyword)', tag: 'MessagesDao');
    return await query.get();
  }

  /// 分页搜索消息（游标分页）
  ///
  /// Phase 1 优化：使用时间戳游标代替 offset，避免深分页性能问题。
  /// 只搜索文本消息，排除媒体消息（图片、文件、音频、视频的 body 是 URL）
  ///
  /// [keyword] 搜索关键词
  /// [beforeTimestamp] 可选，获取此时间之前的消息（用于加载更多）
  /// [conversationBareJid] 可选，限定在某个会话内搜索
  /// [limit] 返回数量限制
  Future<List<Message>> searchMessagesPaginated(
    String keyword, {
    int? beforeTimestamp,
    String? conversationBareJid,
    int limit = 50,
  }) async {
    // 基础条件：关键词匹配 + 只搜索文本消息 + 未删除
    Expression<bool> baseCondition(Messages m) =>
        m.body.like('%$keyword%') &
        m.contentType.equals('text') & // 只搜索文本消息
        m.isDeleted.equals(false);

    // 时间条件：如果有游标
    Expression<bool> timeCondition(Messages m) => beforeTimestamp != null
        ? m.timestamp.isSmallerThanValue(beforeTimestamp)
        : const Constant(true);

    // 会话条件：如果指定了会话
    Expression<bool> conversationCondition(Messages m) {
      if (conversationBareJid == null) return const Constant(true);

      final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
      final isGroupChat = JidHelper.isGroupJid(bareJid);

      if (isGroupChat) {
        return m.type.equals('groupchat') & _matchGroupConversation(m, bareJid);
      } else {
        return m.type.equals('groupchat').not() & _matchDirectConversation(m, bareJid);
      }
    }

    final query = select(messages)
      ..where((m) => baseCondition(m) & timeCondition(m) & conversationCondition(m))
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);

    imLogInfo('🔍 MessagesDao: 分页搜索 (keyword: $keyword, before: $beforeTimestamp)', tag: 'MessagesDao');
    return await query.get();
  }

  /// 获取最后一条消息
  Future<Message?> getLastMessage(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    // 🔧 修复：与 UI 使用相同的过滤条件（排除空消息）
    // UI (_buildConversationMessagesQuery) 过滤 body 为空且无 fileUrl 的消息
    // 这里也需要相同过滤，否则 getLastMessage 返回的消息和 UI 显示的不一致
    // 导致编辑消息后 lastMessage.id != messageId，跳过更新
    if (isGroupChat) {
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.isDeleted.equals(false);
    } else {
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.isDeleted.equals(false);
    }

    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(1);

    final results = await query.get();
    return results.isNotEmpty ? results.first : null;
  }

  /// 获取倒数第二条消息（排除指定消息）
  ///
  /// 🔧 P0 修复：删除消息后需要查询新的最后一条消息。
  /// 该方法返回排除 [excludeMessageId] 后的最后一条消息。
  ///
  /// [conversationBareJid] 会话 JID
  /// [excludeMessageId] 要排除的消息 ID（即将被删除的消息）
  Future<Message?> getSecondLastMessage(
    String conversationBareJid,
    String excludeMessageId,
  ) async {
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    // 🔧 修复：与 UI 使用相同的过滤条件（排除空消息）
    if (isGroupChat) {
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.isDeleted.equals(false) &
          m.id.equals(excludeMessageId).not();
    } else {
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.isDeleted.equals(false) &
          m.id.equals(excludeMessageId).not();
    }

    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(1);

    final results = await query.get();
    return results.isNotEmpty ? results.first : null;
  }

  /// 获取未读消息数量
  Future<int> getUnreadCount(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    final query = selectOnly(messages, distinct: true);

    if (isGroupChat) {
      // 群聊：匹配 fromJid（群消息来自房间）
      query.where(
        messages.type.equals('groupchat') &
        (messages.fromJid.equals(bareJid) | messages.fromJid.like('$bareJid/%')) &
        messages.isRead.equals(false) &
        messages.isDeleted.equals(false),
      );
    } else {
      // 单聊：匹配 fromJid（收到的消息 = 对方发给我的）
      // ⚠️ 修复：之前错误地匹配 toJid，实际应该匹配 fromJid
      query.where(
        messages.type.equals('groupchat').not() &
        (messages.fromJid.equals(bareJid) | messages.fromJid.like('$bareJid/%')) &
        messages.isRead.equals(false) &
        messages.isDeleted.equals(false),
      );
    }

    query.addColumns([messages.id.count()]);
    final result = await query.getSingle();
    return result.read(messages.id.count()) ?? 0;
  }

  /// 获取未读消息列表（调试用）
  ///
  /// 返回指定会话的所有未读消息，用于调试检查哪些消息被计入了未读
  Future<List<Message>> getUnreadMessages(String conversationBareJid, {int limit = 100}) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    if (isGroupChat) {
      // 群聊：匹配 fromJid（群消息来自房间）
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          (m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%')) &
          m.isRead.equals(false) &
          m.isDeleted.equals(false);
    } else {
      // 单聊：匹配 fromJid（收到的消息 = 对方发给我的）
      // ⚠️ 修复：之前错误地匹配 toJid，实际应该匹配 fromJid
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          (m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%')) &
          m.isRead.equals(false) &
          m.isDeleted.equals(false);
    }

    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);

    return await query.get();
  }

  /// 获取所有消息数量（调试用）
  Future<int> getAllMessagesCount() async {
    final query = selectOnly(messages)..addColumns([messages.id.count()]);
    final result = await query.getSingle();
    return result.read(messages.id.count()) ?? 0;
  }

  /// 获取指定会话的消息数量（调试用）
  Future<int> getConversationMessagesCount(String conversationBareJid) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    final query = selectOnly(messages);

    if (isGroupChat) {
      query.where(messages.type.equals('groupchat') &
          _matchGroupConversation(messages, bareJid));
    } else {
      query.where(messages.type.equals('groupchat').not() &
          _matchDirectConversation(messages, bareJid));
    }

    query.addColumns([messages.id.count()]);
    final result = await query.getSingle();
    return result.read(messages.id.count()) ?? 0;
  }

  /// 获取所有消息（调试用，限制数量）
  Future<List<Message>> getAllMessages({int limit = 100}) async {
    final query = select(messages)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);
    return await query.get();
  }

  /// 诊断：统计消息类型分布（调试用）
  ///
  /// 返回每种消息类型的数量，用于检测数据库中是否有错误类型的消息
  Future<Map<String, int>> getMessageTypeDistribution() async {
    final allMsgs = await (select(messages)..limit(1000)).get();
    final distribution = <String, int>{};

    for (final msg in allMsgs) {
      final type = msg.type;
      distribution[type] = (distribution[type] ?? 0) + 1;
    }

    // 打印详细统计
    imLogInfo('📊 消息类型分布统计:', tag: 'MessagesDao');
    for (final entry in distribution.entries) {
      imLogInfo('   ${entry.key}: ${entry.value} 条', tag: 'MessagesDao');
    }

    // 同时打印一些示例消息
    imLogInfo('📋 最近10条消息示例:', tag: 'MessagesDao');
    for (int i = 0; i < allMsgs.length.clamp(0, 10); i++) {
      final msg = allMsgs[i];
      final isGroup = JidHelper.isGroupJid(msg.fromJid);
      imLogInfo('   [$i] type="${msg.type}", isGroupJid=$isGroup', tag: 'MessagesDao');
      imLogInfo('       from: ${msg.fromJid}', tag: 'MessagesDao');
      imLogInfo('       to: ${msg.toJid}', tag: 'MessagesDao');
      imLogInfo('       body: "${msg.body.length > 30 ? "${msg.body.substring(0, 30)}..." : msg.body}"', tag: 'MessagesDao');
    }

    return distribution;
  }

  // =============================================================================
  // Phase 6 补充方法 (im_v2 PersistenceQueue 依赖)
  // =============================================================================

  /// 根据ID获取消息
  ///
  /// 用于幂等性检查，避免重复插入
  Future<Message?> getById(String id) async {
    final query = select(messages)..where((m) => m.id.equals(id));
    final results = await query.get();
    return results.isNotEmpty ? results.first : null;
  }

  /// 获取指定时间戳之前的会话消息（高效分页）
  ///
  /// 用于历史消息分页，比 offset 方式更高效：
  /// - 直接使用索引 (timestamp < beforeTimestamp)
  /// - 无需遍历前面的所有消息
  ///
  /// [beforeTimestamp] 毫秒时间戳，获取此时间之前的消息
  Future<List<Message>> getMessagesBefore(
    String conversationBareJid, {
    required int beforeTimestamp,
    int limit = 50,
  }) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    if (isGroupChat) {
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.timestamp.isSmallerThanValue(beforeTimestamp) &
          m.isDeleted.equals(false);
    } else {
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.timestamp.isSmallerThanValue(beforeTimestamp) &
          m.isDeleted.equals(false);
    }

    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);

    return await query.get();
  }

  /// 获取指定时间戳之后的会话消息（高效分页）
  ///
  /// 用于"跳转到消息"场景，加载目标消息之后（更新）的消息：
  /// - 直接使用索引 (timestamp > afterTimestamp)
  /// - 返回按时间倒序排列（与其他方法一致）
  ///
  /// [afterTimestamp] 毫秒时间戳，获取此时间之后的消息
  Future<List<Message>> getMessagesAfter(
    String conversationBareJid, {
    required int afterTimestamp,
    int limit = 50,
  }) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    if (isGroupChat) {
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.timestamp.isBiggerThanValue(afterTimestamp) &
          m.isDeleted.equals(false);
    } else {
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          (m.body.equals('').not() | m.fileUrl.isNotNull()) &
          m.timestamp.isBiggerThanValue(afterTimestamp) &
          m.isDeleted.equals(false);
    }

    // 先按时间升序取最早的 N 条（离 afterTimestamp 最近的）
    // 然后反转，保持与其他方法一致的时间倒序
    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.asc(m.timestamp)])
      ..limit(limit);

    final results = await query.get();
    // 反转为时间倒序（最新在前）
    return results.reversed.toList();
  }

  /// 软删除单条消息
  ///
  /// 不真正删除记录，而是：
  /// 1. 设置 isDeleted = true
  /// 2. 清空 body, fileUrl, thumbnailUrl 等内容字段
  /// 3. 保留 id, fromJid, toJid, timestamp 用于 MAM 去重
  ///
  /// 这样即使 MAM 重新拉取历史，也不会因为消息 ID 存在而跳过，
  /// 同时也不会泄露已删除消息的内容。
  Future<void> deleteMessage(String messageId) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      const MessagesCompanion(
        isDeleted: Value(true),
        // 清空内容字段
        body: Value(''),
        fileUrl: Value(null),
        fileName: Value(null),
        fileSize: Value(null),
        mimeType: Value(null),
        thumbnailUrl: Value(null),
        mediaWidth: Value(null),
        mediaHeight: Value(null),
        mediaDuration: Value(null),
        audioWaveform: Value(null),
        // 清空回复信息
        replyToId: Value(null),
        replyToBody: Value(null),
        replyToSenderName: Value(null),
      ),
    );
    imLogInfo('🗑️ MessagesDao: 已软删除消息 - ID: $messageId', tag: 'MessagesDao');
  }

  /// 标记单条消息为已读
  Future<void> markMessageAsRead(String messageId) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      const MessagesCompanion(isRead: Value(true)),
    );
  }

  // =============================================================================
  // Phase 20: 媒体文件列表
  // =============================================================================

  /// 获取会话中的媒体消息（图片、文件、音频、视频）
  ///
  /// 返回所有有 fileUrl 的消息，按时间倒序排列
  /// 用于文件列表页展示
  Future<List<Message>> getMediaMessages(String conversationBareJid, {int limit = 100}) async {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    if (isGroupChat) {
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          m.fileUrl.isNotNull() &
          m.isDeleted.equals(false);
    } else {
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          m.fileUrl.isNotNull() &
          m.isDeleted.equals(false);
    }

    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);

    return await query.get();
  }

  /// 监听会话中的媒体消息
  Stream<List<Message>> watchMediaMessages(String conversationBareJid, {int limit = 100}) {
    // ⭐ 入口规范化：确保 JID 小写化
    final bareJid = JidHelper.normalizeBareJid(conversationBareJid);
    final isGroupChat = JidHelper.isGroupJid(bareJid);

    Expression<bool> Function(Messages m) whereCondition;

    if (isGroupChat) {
      whereCondition = (m) =>
          m.type.equals('groupchat') &
          _matchGroupConversation(m, bareJid) &
          m.fileUrl.isNotNull() &
          m.isDeleted.equals(false);
    } else {
      whereCondition = (m) =>
          m.type.equals('groupchat').not() &
          _matchDirectConversation(m, bareJid) &
          m.fileUrl.isNotNull() &
          m.isDeleted.equals(false);
    }

    final query = select(messages)
      ..where(whereCondition)
      ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
      ..limit(limit);

    return query.watch();
  }

  // =============================================================================
  // v14: 消息重发队列支持
  // =============================================================================

  /// 获取可重试的失败消息
  ///
  /// 筛选条件：
  /// 1. status = 'failed' （发送失败）
  /// 2. isSentByMe = true （是自己发送的）
  /// 3. isDeleted = false （未被删除）
  /// 4. retryCount < maxRetryCount （未超过最大重试次数）
  /// 5. timestamp > expireTimestamp （未过期，默认24小时内）
  ///
  /// 返回按时间升序排列（先发送的先重试）
  ///
  /// [maxRetryCount] 最大重试次数（默认3次）
  /// [expireHours] 消息过期时间（默认24小时，超过则不再重试）
  /// [limit] 返回数量限制
  Future<List<Message>> getRetryableFailedMessages({
    int maxRetryCount = 3,
    int expireHours = 24,
    int limit = 50,
  }) async {
    // 计算过期时间戳（当前时间 - expireHours 小时）
    final expireTimestamp = DateTime.now()
        .subtract(Duration(hours: expireHours))
        .millisecondsSinceEpoch;

    final query = select(messages)
      ..where((m) =>
          m.status.equals('failed') &
          m.isSentByMe.equals(true) &
          m.isDeleted.equals(false) &
          // v2.8: 撤回的消息不重发
          m.isRetracted.equals(false) &
          m.retryCount.isSmallerThanValue(maxRetryCount) &
          m.timestamp.isBiggerThanValue(expireTimestamp) &
          // v2.8: 媒体消息且资源未上传成功的不重发
          // 条件：contentType='text' OR (fileUrl IS NOT NULL AND fileUrl != '')
          // 即：纯文本消息 或 媒体消息已有有效远程 URL
          (m.contentType.equals('text') |
              (m.fileUrl.isNotNull() & m.fileUrl.isNotIn(['']))))
      ..orderBy([(m) => OrderingTerm.asc(m.timestamp)]) // 先发送的先重试
      ..limit(limit);

    final results = await query.get();

    if (results.isNotEmpty) {
      imLogInfo(
        '🔄 MessagesDao: 查询到 ${results.length} 条可重试的失败消息 '
        '(maxRetry=$maxRetryCount, expireHours=$expireHours)',
        tag: 'MessagesDao',
      );
    }

    return results;
  }

  /// 获取待发送的消息（Phase R17-fix）
  ///
  /// 查询条件：
  /// 1. status = 'pendingSend'（上传完成，等待连接恢复）
  /// 2. isSentByMe = true
  /// 3. isDeleted = false
  /// 4. isRetracted = false
  /// 5. fileUrl IS NOT NULL（媒体资源已上传）
  ///
  /// 返回按时间升序排列（先发送的先处理）
  ///
  /// [limit] 返回数量限制（默认50条）
  Future<List<Message>> getPendingSendMessages({int limit = 50}) async {
    final query = select(messages)
      ..where((m) =>
          m.status.equals('pendingSend') &
          m.isSentByMe.equals(true) &
          m.isDeleted.equals(false) &
          m.isRetracted.equals(false) &
          // pendingSend 状态的消息必须已有有效远程 URL（非空字符串）
          m.fileUrl.isNotNull() &
          m.fileUrl.isNotIn(['']))
      ..orderBy([(m) => OrderingTerm.asc(m.timestamp)])
      ..limit(limit);

    final results = await query.get();

    if (results.isNotEmpty) {
      imLogInfo(
        '📤 MessagesDao: 查询到 ${results.length} 条待发送消息',
        tag: 'MessagesDao',
      );
    }

    return results;
  }

  /// 增加消息重试次数
  ///
  /// 每次重试前调用，记录重试次数
  Future<void> incrementRetryCount(String messageId) async {
    // 先获取当前消息
    final msg = await getById(messageId);
    if (msg == null) {
      imLogWarn('🔄 MessagesDao: 消息不存在，无法增加重试次数 - ID: $messageId', tag: 'MessagesDao');
      return;
    }

    final newCount = msg.retryCount + 1;
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      MessagesCompanion(retryCount: Value(newCount)),
    );

    imLogInfo('🔄 MessagesDao: 消息重试次数更新 - ID: $messageId, count: $newCount', tag: 'MessagesDao');
  }

  /// 重置消息重试次数（发送成功时调用）
  Future<void> resetRetryCount(String messageId) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      const MessagesCompanion(retryCount: Value(0)),
    );
  }

  // =============================================================================
  // 媒体文件路径清理
  // =============================================================================

  /// 清理本地文件路径（当本地文件不存在时调用）
  ///
  /// 当 UI 组件检测到 localFilePath 对应的文件不存在时，
  /// 调用此方法清理数据库中的 localFilePath，避免下次仍尝试加载本地文件。
  ///
  /// 这是一个性能优化：避免每次都检查本地文件是否存在再 fallback 到远程 URL。
  Future<void> clearLocalFilePath(String messageId) async {
    await (update(messages)..where((m) => m.id.equals(messageId))).write(
      const MessagesCompanion(localFilePath: Value(null)),
    );
    imLogInfo('🗑️ MessagesDao: 已清理本地文件路径 - ID: $messageId', tag: 'MessagesDao');
  }
}
