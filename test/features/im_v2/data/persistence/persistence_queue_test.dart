/// PersistenceQueue 单元测试
///
/// 测试持久化操作队列的核心功能：
/// - 消息保存和幂等性
/// - 消息状态更新
/// - 会话操作
/// - Presence 缓存
/// - 批量操作

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/messages_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/roster_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/retracted_originals_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/presence_cache.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';

void main() {
  group('PersistenceQueue', () {
    late AppDatabase database;
    late MessagesDao messagesDao;
    late ConversationsDao conversationsDao;
    late RosterDao rosterDao;
    late GroupsDao groupsDao;
    late RetractedOriginalsDao retractedOriginalsDao;
    late PresenceCache presenceCache;
    late PersistenceQueue queue;

    setUp(() {
      // 创建内存数据库
      database = AppDatabase.forTesting(NativeDatabase.memory());
      messagesDao = MessagesDao(database);
      conversationsDao = ConversationsDao(database);
      rosterDao = RosterDao(database);
      groupsDao = GroupsDao(database);
      retractedOriginalsDao = RetractedOriginalsDao(database);
      presenceCache = PresenceCache();

      // 创建被测对象
      queue = PersistenceQueue(
        db: database,
        messagesDao: messagesDao,
        conversationsDao: conversationsDao,
        rosterDao: rosterDao,
        groupsDao: groupsDao,
        retractedOriginalsDao: retractedOriginalsDao,
        presenceCache: presenceCache,
      );
    });

    tearDown(() async {
      presenceCache.dispose();
      await database.close();
    });

    // =========================================================================
    // 测试辅助方法
    // =========================================================================

    /// 创建测试消息
    ImMessage createTestMessage({
      String? id,
      String? fromJid,
      String? toJid,
      String? body,
      DateTime? timestamp,
      MessageStatus status = MessageStatus.sent,
    }) {
      return ImMessage(
        id: id ?? 'msg_${DateTime.now().millisecondsSinceEpoch}',
        fromJid: fromJid ?? 'alice@example.com',
        toJid: toJid ?? 'bob@example.com',
        body: body ?? 'Test message',
        timestamp: timestamp ?? DateTime.now(),
        type: 'chat',
        status: status,
      );
    }

    // =========================================================================
    // SaveMessage 测试
    // =========================================================================

    group('SaveMessage', () {
      test('应该保存消息到数据库', () async {
        // Arrange
        final message = createTestMessage(id: 'msg_1', body: 'Hello');

        // Act
        await queue.enqueue([SaveMessage(message)]);

        // Assert
        final saved = await messagesDao.getById('msg_1');
        expect(saved, isNotNull);
        expect(saved!.body, 'Hello');
        expect(saved.fromJid, 'alice@example.com');
        expect(saved.toJid, 'bob@example.com');
      });

      test('应该正确映射所有字段', () async {
        // Arrange
        final timestamp = DateTime(2024, 1, 15, 10, 30);
        final message = ImMessage(
          id: 'msg_full',
          fromJid: 'sender@example.com',
          toJid: 'receiver@example.com',
          body: 'Full message',
          timestamp: timestamp,
          type: 'chat',
          isRead: true,
          isSentByMe: true,
          status: MessageStatus.delivered,
          senderNickname: 'Sender',
          contentType: MessageContentType.text,
        );

        // Act
        await queue.enqueue([SaveMessage(message)]);

        // Assert
        final saved = await messagesDao.getById('msg_full');
        expect(saved, isNotNull);
        expect(saved!.isRead, true);
        expect(saved.isSentByMe, true);
        expect(saved.status, 'delivered');
        expect(saved.senderNickname, 'Sender');
        expect(saved.contentType, 'text');
      });

      test('应该保持幂等性（重复消息不重复插入）', () async {
        // Arrange
        final message = createTestMessage(id: 'msg_dup', body: 'Original');

        // Act - 插入两次相同ID的消息
        await queue.enqueue([SaveMessage(message)]);
        await queue.enqueue([
          SaveMessage(message.copyWith(body: 'Modified')),
        ]);

        // Assert - 应该只有一条消息，且是原始内容
        final count = await messagesDao.getAllMessagesCount();
        expect(count, 1);

        final saved = await messagesDao.getById('msg_dup');
        expect(saved!.body, 'Original'); // 保持原始内容
      });

      test('应该在单次 enqueue 中保存多条消息', () async {
        // Arrange
        final messages = [
          createTestMessage(id: 'msg_1', body: 'First'),
          createTestMessage(id: 'msg_2', body: 'Second'),
          createTestMessage(id: 'msg_3', body: 'Third'),
        ];

        // Act
        await queue.enqueue(messages.map((m) => SaveMessage(m)).toList());

        // Assert
        final count = await messagesDao.getAllMessagesCount();
        expect(count, 3);
      });
    });

    // =========================================================================
    // UpdateMessageStatus 测试
    // =========================================================================

    group('UpdateMessageStatus', () {
      test('应该更新消息状态', () async {
        // Arrange
        final message = createTestMessage(
          id: 'msg_status',
          status: MessageStatus.sending,
        );
        await queue.enqueue([SaveMessage(message)]);

        // Act
        await queue.enqueue([
          UpdateMessageStatus(
            messageId: 'msg_status',
            newStatus: MessageStatus.sent,
          ),
        ]);

        // Assert
        final updated = await messagesDao.getById('msg_status');
        expect(updated!.status, 'sent');
      });

      test('应该更新状态并保存错误信息', () async {
        // Arrange
        final message = createTestMessage(
          id: 'msg_error',
          status: MessageStatus.sending,
        );
        await queue.enqueue([SaveMessage(message)]);

        // Act
        await queue.enqueue([
          UpdateMessageStatus(
            messageId: 'msg_error',
            newStatus: MessageStatus.failed,
            errorMessage: 'Network timeout',
          ),
        ]);

        // Assert
        final updated = await messagesDao.getById('msg_error');
        expect(updated!.status, 'failed');
        expect(updated.errorMessage, 'Network timeout');
      });
    });

    // =========================================================================
    // MarkMessageAsRead 测试
    // =========================================================================

    group('MarkMessageAsRead', () {
      test('应该标记单条消息为已读', () async {
        // Arrange
        final message = createTestMessage(id: 'msg_read');
        await queue.enqueue([SaveMessage(message)]);

        // Act
        await queue.enqueue([MarkMessageAsRead('msg_read')]);

        // Assert
        final updated = await messagesDao.getById('msg_read');
        expect(updated!.isRead, true);
      });
    });

    // =========================================================================
    // 会话操作测试
    // =========================================================================

    group('UpdateConversationMetadata', () {
      test('应该更新会话最后消息', () async {
        // Arrange
        final lastTime = DateTime(2024, 1, 15, 12, 0);

        // Act
        await queue.enqueue([
          UpdateConversationMetadata(
            conversationBareJid: 'bob@example.com',
            lastMessagePreview: 'Hello Bob',
            lastMessageTime: lastTime,
          ),
        ]);

        // Assert
        final conversation =
            await conversationsDao.getConversationByJid('bob@example.com');
        expect(conversation, isNotNull);
        expect(conversation!.lastMessageBody, 'Hello Bob');
        expect(
          conversation.lastMessageTimestamp,
          lastTime.millisecondsSinceEpoch,
        );
      });

      test('应该设置会话未读数', () async {
        // Arrange & Act
        await queue.enqueue([
          UpdateConversationMetadata(
            conversationBareJid: 'bob@example.com',
            unreadCount: 5,
          ),
        ]);

        // Assert
        final conversation =
            await conversationsDao.getConversationByJid('bob@example.com');
        expect(conversation!.unreadCount, 5);
      });
    });

    group('IncrementUnreadCount', () {
      test('应该增加会话未读数', () async {
        // Arrange - 先创建会话
        await queue.enqueue([
          UpdateConversationMetadata(
            conversationBareJid: 'bob@example.com',
            lastMessagePreview: 'Init',
            lastMessageTime: DateTime.now(),
          ),
        ]);

        // Act - 增加 3
        await queue.enqueue([
          IncrementUnreadCount('bob@example.com', delta: 3),
        ]);

        // Assert
        final conversation =
            await conversationsDao.getConversationByJid('bob@example.com');
        expect(conversation!.unreadCount, 3);
      });
    });

    group('MarkConversationAsRead', () {
      test('应该重置会话未读数为 0', () async {
        // Arrange - 先创建有未读消息的会话
        await queue.enqueue([
          UpdateConversationMetadata(
            conversationBareJid: 'bob@example.com',
            unreadCount: 10,
          ),
        ]);

        // Act
        await queue.enqueue([MarkConversationAsRead('bob@example.com')]);

        // Assert
        final conversation =
            await conversationsDao.getConversationByJid('bob@example.com');
        expect(conversation!.unreadCount, 0);
      });
    });

    group('DeleteConversation', () {
      test('应该删除会话和所有消息', () async {
        // Arrange
        final message = createTestMessage(
          id: 'msg_del',
          toJid: 'bob@example.com',
        );
        await queue.enqueue([SaveMessage(message)]);
        await queue.enqueue([
          UpdateConversationMetadata(
            conversationBareJid: 'bob@example.com',
            lastMessagePreview: 'Test',
            lastMessageTime: DateTime.now(),
          ),
        ]);

        // Act
        await queue.enqueue([DeleteConversation('bob@example.com')]);

        // Assert
        final conversation =
            await conversationsDao.getConversationByJid('bob@example.com');
        expect(conversation, isNull);

        final msgCount = await messagesDao.getAllMessagesCount();
        expect(msgCount, 0);
      });
    });

    // =========================================================================
    // Presence 缓存测试
    // =========================================================================

    group('SavePresence', () {
      test('应该保存到内存缓存而非数据库', () async {
        // Arrange
        final presence = ImPresence(
          from: 'alice@example.com/mobile',
          show: 'chat',
          status: 'Online',
        );

        // Act
        await queue.enqueue([SavePresence(presence)]);

        // Assert - 应该在缓存中
        final cached = presenceCache.get('alice@example.com');
        expect(cached, isNotNull);
        expect(cached!.show, 'chat');
        expect(cached.status, 'Online');
      });

      test('应该正确处理 bare JID', () async {
        // Arrange - 使用 full JID
        final presence = ImPresence(
          from: 'bob@example.com/desktop',
          show: 'away',
        );

        // Act
        await queue.enqueue([SavePresence(presence)]);

        // Assert - 使用 bare JID 查询
        final cached = presenceCache.get('bob@example.com');
        expect(cached, isNotNull);
        expect(cached!.show, 'away');
      });
    });

    group('DeletePresence', () {
      test('应该从缓存中删除', () async {
        // Arrange
        final presence = ImPresence(
          from: 'alice@example.com',
          show: 'chat',
        );
        await queue.enqueue([SavePresence(presence)]);

        // Act
        await queue.enqueue([DeletePresence('alice@example.com')]);

        // Assert
        final cached = presenceCache.get('alice@example.com');
        expect(cached, isNull);
      });
    });

    // =========================================================================
    // BatchActions 测试
    // =========================================================================

    group('BatchActions', () {
      test('应该执行所有嵌套操作', () async {
        // Arrange
        final message = createTestMessage(id: 'msg_batch');

        // Act
        await queue.enqueue([
          BatchActions([
            SaveMessage(message),
            UpdateConversationMetadata(
              conversationBareJid: 'bob@example.com',
              lastMessagePreview: 'Batch test',
              lastMessageTime: DateTime.now(),
            ),
            SavePresence(ImPresence(from: 'alice@example.com', show: 'chat')),
          ]),
        ]);

        // Assert
        final saved = await messagesDao.getById('msg_batch');
        expect(saved, isNotNull);

        final conversation =
            await conversationsDao.getConversationByJid('bob@example.com');
        expect(conversation, isNotNull);
        expect(conversation!.lastMessageBody, 'Batch test');

        final presence = presenceCache.get('alice@example.com');
        expect(presence, isNotNull);
      });
    });

    // =========================================================================
    // 队列状态测试
    // =========================================================================

    group('队列状态', () {
      test('空操作列表应该直接返回', () async {
        // Act
        await queue.enqueue([]);

        // Assert
        expect(queue.pendingCount, 0);
      });

      test('flush 应该等待所有操作完成', () async {
        // Arrange
        final messages = List.generate(
          10,
          (i) => createTestMessage(id: 'msg_flush_$i'),
        );

        // Act
        await queue.enqueue(messages.map((m) => SaveMessage(m)).toList());
        await queue.flush();

        // Assert
        final count = await messagesDao.getAllMessagesCount();
        expect(count, 10);
        expect(queue.isProcessing, false);
        expect(queue.pendingCount, 0);
      });
    });

    // =========================================================================
    // 联系人操作测试
    // =========================================================================

    group('SaveRosterItem', () {
      test('应该保存联系人', () async {
        // Arrange
        const item = RosterItem(
          contactBareJid: 'alice@example.com',
          name: 'Alice',
          subscription: 'both',
          groups: ['Friends', 'Work'],
        );

        // Act
        await queue.enqueue([SaveRosterItem(item)]);

        // Assert
        // v12: ImRoster 表存储 bareJid, uid, subscription, rosterGroups
        // name 等用户信息需从 ImUserCache 获取
        final roster =
            await rosterDao.getByBareJid('alice@example.com');
        expect(roster, isNotNull);
        expect(roster!.subscription, 'both');
        // rosterGroups 是 JSON 数组格式
        expect(roster.rosterGroups, contains('Friends'));
        expect(roster.rosterGroups, contains('Work'));
      });
    });

    group('UpdateRosterItemName (deprecated)', () {
      test('应该记录警告日志但不抛出异常', () async {
        // v12: UpdateRosterItemName 已废弃，用户信息应更新到 SharedDatabase
        // 此操作现在只记录警告日志

        // Arrange
        const item = RosterItem(
          contactBareJid: 'alice@example.com',
          name: 'Alice',
          subscription: 'both',
        );
        await queue.enqueue([SaveRosterItem(item)]);

        // Act - 不应抛出异常
        await queue.enqueue([
          UpdateRosterItemName('alice@example.com', 'Alice Smith'),
        ]);

        // Assert - Roster 仍然存在，但 name 字段在 ImUserCache 中
        final roster =
            await rosterDao.getByBareJid('alice@example.com');
        expect(roster, isNotNull);
      });
    });

    group('DeleteRosterItem', () {
      test('应该删除联系人', () async {
        // Arrange
        const item = RosterItem(
          contactBareJid: 'alice@example.com',
          name: 'Alice',
          subscription: 'both',
        );
        await queue.enqueue([SaveRosterItem(item)]);

        // Act
        await queue.enqueue([DeleteRosterItem('alice@example.com')]);

        // Assert
        final roster =
            await rosterDao.getByBareJid('alice@example.com');
        expect(roster, isNull);
      });
    });
  });
}
