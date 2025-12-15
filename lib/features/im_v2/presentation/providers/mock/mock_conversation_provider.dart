import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../domain/entities/conversation.dart';

/// Mock 会话数据 Provider (可修改)
///
/// 用于 Phase 11 UI 开发，提供假数据
/// 支持置顶/取消置顶、删除操作（演示 UI 交互）
/// 集成真实数据后将被替换
@Deprecated('仅用于 UI 开发，集成时替换为真实 Provider')
final mockConversationProvider =
    StateNotifierProvider<MockConversationNotifier, List<Conversation>>((ref) {
  return MockConversationNotifier();
});

/// Mock 会话数据 Notifier
///
/// 支持的操作:
/// - togglePin(): 切换置顶状态
/// - delete(): 删除会话
class MockConversationNotifier extends StateNotifier<List<Conversation>> {
  MockConversationNotifier() : super(MockConversationData.conversations);

  /// 切换置顶状态
  ///
  /// [conversationBareJid] 单聊为 userBareJid，群聊为 roomBareJid
  void togglePin(String conversationBareJid) {
    state = [
      for (final conv in state)
        if (conv.id == conversationBareJid)
          conv.copyWith(isPinned: !conv.isPinned)
        else
          conv,
    ];
  }

  /// 删除会话
  ///
  /// [conversationBareJid] 单聊为 userBareJid，群聊为 roomBareJid
  void delete(String conversationBareJid) {
    state = state.where((conv) => conv.id != conversationBareJid).toList();
  }
}

/// Mock 会话数据
///
/// 10 条假数据，覆盖所有 UI 状态
class MockConversationData {
  MockConversationData._();

  static final List<Conversation> conversations = [
    // 1. 置顶 + 未读 + 单聊 + 今天
    Conversation(
      id: 'user_001',
      name: '张三',
      avatarUrl: null, // 占位符
      lastMessage: '好的，明天见！',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      unreadCount: 3,
      isPinned: true,
      isMuted: false,
      isGroup: false,
    ),

    // 2. 置顶 + 免打扰 + 群聊 + 今天
    Conversation(
      id: 'group_001',
      name: '项目讨论组',
      avatarUrl: null,
      lastMessage: '李四: 文档已更新，请查收',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      unreadCount: 99, // 测试 99+ 显示
      isPinned: true,
      isMuted: true, // 免打扰：显示数字但不提示音
      isGroup: true,
    ),

    // 3. 未读 + 单聊 + 昨天
    Conversation(
      id: 'user_002',
      name: '李四',
      avatarUrl: null,
      lastMessage: '收到，谢谢！',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(days: 1, hours: 3)),
      unreadCount: 1,
      isPinned: false,
      isMuted: false,
      isGroup: false,
    ),

    // 4. 未读 + 群聊 + 本周（3天前）
    Conversation(
      id: 'group_002',
      name: '技术交流群',
      avatarUrl: null,
      lastMessage: '王五: Flutter 3.16 发布了',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(days: 3)),
      unreadCount: 15,
      isPinned: false,
      isMuted: false,
      isGroup: true,
    ),

    // 5. 草稿 + 单聊 + 本周（5天前）
    Conversation(
      id: 'user_003',
      name: 'Alice',
      avatarUrl: null,
      lastMessage: 'See you tomorrow!',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(days: 5)),
      unreadCount: 0,
      isPinned: false,
      isMuted: false,
      isGroup: false,
      draft: '好的，我知道了', // 草稿优先显示
    ),

    // 6. 已读 + 群聊 + 本年（20天前）
    Conversation(
      id: 'group_003',
      name: '周末聚会',
      avatarUrl: null,
      lastMessage: '赵六: 好的，我会准时到',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(days: 20)),
      unreadCount: 0,
      isPinned: false,
      isMuted: false,
      isGroup: true,
    ),

    // 7. 已读 + 单聊 + 本年（60天前）
    Conversation(
      id: 'user_004',
      name: 'Bob',
      avatarUrl: null,
      lastMessage: 'Thanks for your help!',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(days: 60)),
      unreadCount: 0,
      isPinned: false,
      isMuted: false,
      isGroup: false,
    ),

    // 8. 免打扰 + 单聊 + 更早（去年）
    Conversation(
      id: 'user_005',
      name: '陈七',
      avatarUrl: null,
      lastMessage: '新年快乐！',
      lastMessageTime: DateTime(DateTime.now().year - 1, 12, 31).toUtc(),
      unreadCount: 5,
      isPinned: false,
      isMuted: true,
      isGroup: false,
    ),

    // 9. 空消息 + 单聊（新会话）
    Conversation(
      id: 'user_006',
      name: '周八',
      avatarUrl: null,
      lastMessage: null, // 无消息记录
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      unreadCount: 0,
      isPinned: false,
      isMuted: false,
      isGroup: false,
    ),

    // 10. 长消息 + 群聊（测试文本截断）
    Conversation(
      id: 'group_004',
      name: '产品需求讨论组',
      avatarUrl: null,
      lastMessage: '吴九: 关于新功能的设计方案，我有一些想法想和大家讨论一下，主要是关于用户体验方面的优化...',
      lastMessageTime: DateTime.now().toUtc().subtract(const Duration(days: 2)),
      unreadCount: 0,
      isPinned: false,
      isMuted: false,
      isGroup: true,
    ),
  ];
}
