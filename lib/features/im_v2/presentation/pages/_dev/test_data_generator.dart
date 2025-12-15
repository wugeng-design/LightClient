import 'package:drift/drift.dart';

import '../../../core/im_logger.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/daos/conversations_dao.dart';

/// 测试数据生成器
///
/// 用于 Phase 11 验证，向数据库插入测试会话数据
///
/// 使用方式:
/// ```dart
/// await TestDataGenerator.generateConversations(conversationsDao);
/// ```
class TestDataGenerator {
  TestDataGenerator._();

  /// 生成测试会话数据
  ///
  /// Phase 11-B: 使用真实 UID 格式（{uid}@{domain}）
  ///
  /// 插入 10 条测试会话，覆盖各种状态：
  /// - 置顶
  /// - 未读
  /// - 草稿
  /// - 免打扰
  /// - 空消息
  /// - 长消息
  ///
  /// Mock 数据源支持 UID 1-10，都有对应的用户信息
  static Future<void> generateConversations(ConversationsDao dao) async {
    final now = DateTime.now().toUtc();

    final testConversations = [
      // 1. 置顶 + 未读 + 今天（管理员Alice）
      ConversationsCompanion(
        bareJid: const Value('1@xmpp.server.com'),
        lastMessageBody: const Value('好的，明天见！'),
        lastMessageTimestamp: Value(now.subtract(const Duration(minutes: 5)).millisecondsSinceEpoch),
        unreadCount: const Value(3),
        isPinned: const Value(true),
        isMuted: const Value(false),
        draft: const Value(''),
      ),

      // 2. 置顶 + 免打扰 + 99+ 未读 + 今天（张三）
      ConversationsCompanion(
        bareJid: const Value('2@xmpp.server.com'),
        lastMessageBody: const Value('文档已更新，请查收'),
        lastMessageTimestamp: Value(now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch),
        unreadCount: const Value(99),
        isPinned: const Value(true),
        isMuted: const Value(true),
        draft: const Value(''),
      ),

      // 3. 未读 + 昨天（李四，无头像）
      ConversationsCompanion(
        bareJid: const Value('3@xmpp.server.com'),
        lastMessageBody: const Value('收到，谢谢！'),
        lastMessageTimestamp: Value(now.subtract(const Duration(days: 1, hours: 3)).millisecondsSinceEpoch),
        unreadCount: const Value(1),
        isPinned: const Value(false),
        isMuted: const Value(false),
        draft: const Value(''),
      ),

      // 4. 未读 + 本周（3天前）王五
      ConversationsCompanion(
        bareJid: const Value('4@xmpp.server.com'),
        lastMessageBody: const Value('Flutter 3.16 发布了'),
        lastMessageTimestamp: Value(now.subtract(const Duration(days: 3)).millisecondsSinceEpoch),
        unreadCount: const Value(15),
        isPinned: const Value(false),
        isMuted: const Value(false),
        draft: const Value(''),
      ),

      // 5. 草稿 + 本周（5天前）赵六（管理员）
      ConversationsCompanion(
        bareJid: const Value('5@xmpp.server.com'),
        lastMessageBody: const Value('See you tomorrow!'),
        lastMessageTimestamp: Value(now.subtract(const Duration(days: 5)).millisecondsSinceEpoch),
        unreadCount: const Value(0),
        isPinned: const Value(false),
        isMuted: const Value(false),
        draft: const Value('好的，我知道了'), // 草稿
      ),

      // 6. 已读 + 本年（20天前）Bob
      ConversationsCompanion(
        bareJid: const Value('6@xmpp.server.com'),
        lastMessageBody: const Value('好的，我会准时到'),
        lastMessageTimestamp: Value(now.subtract(const Duration(days: 20)).millisecondsSinceEpoch),
        unreadCount: const Value(0),
        isPinned: const Value(false),
        isMuted: const Value(false),
        draft: const Value(''),
      ),

      // 7. 已读 + 本年（60天前）Charlie（无头像，guest）
      ConversationsCompanion(
        bareJid: const Value('7@xmpp.server.com'),
        lastMessageBody: const Value('Thanks for your help!'),
        lastMessageTimestamp: Value(now.subtract(const Duration(days: 60)).millisecondsSinceEpoch),
        unreadCount: const Value(0),
        isPinned: const Value(false),
        isMuted: const Value(false),
        draft: const Value(''),
      ),

      // 8. 免打扰 + 更早（去年）孙七
      ConversationsCompanion(
        bareJid: const Value('8@xmpp.server.com'),
        lastMessageBody: const Value('新年快乐！'),
        lastMessageTimestamp: Value(DateTime(now.year - 1, 12, 31).toUtc().millisecondsSinceEpoch),
        unreadCount: const Value(5),
        isPinned: const Value(false),
        isMuted: const Value(true),
        draft: const Value(''),
      ),

      // 9. 空消息（新会话）周八
      ConversationsCompanion(
        bareJid: const Value('9@xmpp.server.com'),
        lastMessageBody: const Value(''),
        lastMessageTimestamp: Value(now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch),
        unreadCount: const Value(0),
        isPinned: const Value(false),
        isMuted: const Value(false),
        draft: const Value(''),
      ),

      // 10. 长消息（测试文本截断）吴九
      ConversationsCompanion(
        bareJid: const Value('10@xmpp.server.com'),
        lastMessageBody: const Value('关于新功能的设计方案，我有一些想法想和大家讨论一下，主要是关于用户体验方面的优化...'),
        lastMessageTimestamp: Value(now.subtract(const Duration(days: 2)).millisecondsSinceEpoch),
        unreadCount: const Value(0),
        isPinned: const Value(false),
        isMuted: const Value(false),
        draft: const Value(''),
      ),
    ];

    // 批量插入
    for (final conversation in testConversations) {
      await dao.updateConversation(conversation);
    }

    imLogSuccess('测试数据生成完成：插入 ${testConversations.length} 条会话', tag: 'TestData');
  }

  /// 清空所有会话数据
  ///
  /// 用于重置测试环境
  static Future<void> clearAll(ConversationsDao dao) async {
    await dao.deleteAllConversations();
    imLog('所有会话数据已清空', tag: 'TestData');
  }
}
