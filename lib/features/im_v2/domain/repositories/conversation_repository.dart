import '../entities/conversation.dart';

/// 会话仓库接口
///
/// 定义会话数据访问的抽象接口，遵循 Clean Architecture 原则
/// 具体实现在 data 层（ConversationRepositoryImpl）
///
/// Phase 11: 用于替换 mockConversationProvider，提供真实数据
abstract class ConversationRepository {
  /// 监听所有会话列表（响应式）
  ///
  /// 返回 Stream，数据库变化时自动推送更新
  /// 排序规则：置顶优先 → 最后消息时间倒序
  ///
  /// 用于 UI 层的 StreamProvider
  Stream<List<Conversation>> watchConversations();

  /// 获取所有会话（一次性）
  ///
  /// 用于非响应式场景（如数据导出）
  Future<List<Conversation>> getAllConversations();

  /// 根据 JID 获取单个会话
  ///
  /// 返回 null 如果会话不存在
  Future<Conversation?> getConversationByJid(String conversationBareJid);

  /// 切换置顶状态
  ///
  /// 如果当前已置顶，则取消置顶；反之亦然
  Future<void> togglePin(String conversationBareJid);

  /// 删除会话
  ///
  /// 注意：不会删除关联的消息记录，只删除会话元数据
  /// 如需同时删除消息，请使用 MessagesRepository
  Future<void> deleteConversation(String conversationBareJid);

  /// 更新最后一条消息
  ///
  /// 通常在收到新消息时调用
  /// [jid] 会话ID
  /// [lastMessageBody] 最后消息内容
  /// [lastMessageTimestamp] 最后消息时间（UTC毫秒时间戳）
  /// [force] 是否强制更新（跳过时间戳比较），用于删除消息后更新场景
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
    bool force = false,
  });

  /// 增加未读数
  ///
  /// 通常在收到新消息时调用（如果不是当前打开的会话）
  Future<void> incrementUnreadCount(String conversationBareJid);

  /// 重置未读数为 0
  ///
  /// 通常在进入会话详情页时调用
  Future<void> resetUnreadCount(String conversationBareJid);

  /// 保存草稿
  ///
  /// 用户在输入框输入但未发送时自动保存
  Future<void> saveDraft(String conversationBareJid, String draft);

  /// 获取草稿
  ///
  /// 返回 null 如果没有草稿
  Future<String?> getDraft(String conversationBareJid);

  /// 清除草稿
  ///
  /// 发送消息后调用
  Future<void> clearDraft(String conversationBareJid);

  /// 设置免打扰状态
  ///
  /// [isMuted] true=免打扰，false=取消免打扰
  Future<void> setMuted(String conversationBareJid, bool isMuted);
}
