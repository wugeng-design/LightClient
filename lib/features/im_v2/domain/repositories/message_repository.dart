/// Message Repository Interface
///
/// 消息数据访问的领域层抽象接口
///
/// 职责：
/// - 定义消息相关的数据访问契约
/// - 隐藏底层实现细节（Coordinator、Database、XMPP）
/// - 为 UseCase 提供统一的消息操作接口
///
/// 架构位置：
/// ```
/// UseCase → MessageRepository (interface) ← MessageRepositoryImpl
///                                                    ↓
///                                          SendCoordinator + MessagesDao
/// ```
///
/// 设计原则：
/// - 依赖倒置：UseCase 依赖抽象接口，不依赖具体实现
/// - 单一职责：只处理消息相关操作
/// - 接口隔离：按使用场景分组方法
library;

import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';

/// 消息仓库接口
///
/// 提供消息的完整 CRUD 操作和同步功能。
///
/// 使用示例：
/// ```dart
/// class SendMessageUseCase {
///   final MessageRepository _repository;
///
///   Future<void> execute(ImMessage message) async {
///     await _repository.sendMessage(message);
///   }
/// }
/// ```
abstract class MessageRepository {
  // ===========================================================================
  // 写操作 - 消息发送与状态变更
  // ===========================================================================

  /// 发送新消息
  ///
  /// 流程：
  /// 1. 保存消息到本地数据库（状态=sending）
  /// 2. 序列化为 XMPP XML
  /// 3. 发送到 XMPP 服务器
  /// 4. 等待服务器确认（可选）
  ///
  /// [message] 要发送的消息实体
  ///
  /// Throws:
  /// - [StateError] 如果未连接到服务器
  /// - [ArgumentError] 如果消息数据无效
  Future<void> sendMessage(ImMessage message);

  /// 重发失败的消息（文本消息）
  ///
  /// 用于文本消息发送失败后的重试。消息已存在于数据库中。
  ///
  /// 流程：
  /// 1. 更新消息状态为 sending
  /// 2. 重新序列化并发送
  /// 3. 失败时更新状态为 failed
  ///
  /// [message] 要重发的消息实体
  Future<void> resendMessage(ImMessage message);

  /// 重试发送失败的媒体消息（图片/视频/文件）
  ///
  /// 用于媒体消息上传失败后的重试。
  /// 与 [resendMessage] 不同，此方法会：
  /// 1. 检查本地文件是否存在
  /// 2. 重新上传媒体文件
  /// 3. 发送 XMPP 消息
  ///
  /// 流程：
  /// 1. 检查本地文件
  /// 2. 重置上传任务状态
  /// 3. 重新压缩/处理媒体
  /// 4. HTTP 上传到文件服务器
  /// 5. 发送包含远程 URL 的 XMPP 消息
  ///
  /// [messageId] 要重试的消息 ID
  ///
  /// Throws:
  /// - [Exception] 如果本地文件已删除
  /// - [Exception] 如果消息不存在
  /// - [Exception] 如果消息不是媒体类型
  Future<void> retryMediaMessage(String messageId);

  /// 撤回消息
  ///
  /// 发送撤回请求到服务器，并更新本地状态。
  ///
  /// [messageId] 要撤回的消息 ID
  /// [toJid] 消息接收方 JID
  ///
  /// Throws:
  /// - [StateError] 如果消息不存在或无法撤回
  Future<void> retractMessage({
    required String messageId,
    required String toJid,
  });

  /// 编辑消息（XEP-0308 Message Correction）
  ///
  /// [messageId] 原消息 ID
  /// [newBody] 新的消息内容
  Future<void> editMessage({
    required String messageId,
    required String newBody,
  });

  /// 标记消息已读
  ///
  /// 发送已读回执并更新本地状态。
  ///
  /// [messageId] 消息 ID
  /// [fromJid] 消息发送方 JID（用于发送回执）
  Future<void> markAsRead({
    required String messageId,
    required String fromJid,
  });

  /// 批量标记会话消息已读
  ///
  /// [conversationBareJid] 会话 JID
  /// [untilMessageId] 可选，标记到指定消息（含）之前的所有消息
  Future<void> markConversationAsRead(
    String conversationBareJid, {
    String? untilMessageId,
  });

  /// 删除本地消息
  ///
  /// 仅删除本地存储，不影响服务器。
  ///
  /// [messageId] 消息 ID
  Future<void> deleteLocalMessage(String messageId);

  /// 删除会话的所有本地消息
  ///
  /// [conversationBareJid] 会话 JID
  Future<void> deleteConversationMessages(String conversationBareJid);

  // ===========================================================================
  // 读操作 - 消息查询与监听
  // ===========================================================================

  /// 监听会话消息列表
  ///
  /// 返回实时更新的消息流，当有新消息或状态变化时自动推送。
  ///
  /// [conversationBareJid] 会话 JID
  ///
  /// 返回按时间倒序排列的消息列表流。
  Stream<List<ImMessage>> watchMessages(String conversationBareJid);

  /// 获取会话消息列表（分页）
  ///
  /// [conversationBareJid] 会话 JID
  /// [limit] 返回数量限制，默认 50
  /// [beforeMessageId] 可选，获取此消息之前的历史消息（更早）
  /// [afterMessageId] 可选，获取此消息之后的消息（更新）
  ///
  /// 注意：beforeMessageId 和 afterMessageId 互斥，不能同时使用。
  /// 用于"跳转到消息"场景时，先用 afterMessageId 加载目标消息之后的内容。
  ///
  /// 返回按时间倒序排列的消息列表。
  Future<List<ImMessage>> getMessages(
    String conversationBareJid, {
    int limit = 50,
    String? beforeMessageId,
    String? afterMessageId,
  });

  /// 搜索消息
  ///
  /// 在所有会话中搜索包含关键词的消息。
  ///
  /// [keyword] 搜索关键词
  /// [conversationBareJid] 可选，限定在某个会话内搜索
  /// [limit] 返回数量限制，默认 100
  ///
  /// 返回按相关性排序的消息列表。
  Future<List<ImMessage>> searchMessages(
    String keyword, {
    String? conversationBareJid,
    int limit = 100,
  });

  /// 分页搜索消息（游标分页）
  ///
  /// Phase 1 优化：使用时间戳游标分页替代 offset 分页，
  /// 避免深分页性能问题，支持无限滚动加载更多。
  ///
  /// [keyword] 搜索关键词
  /// [beforeTimestamp] 游标：加载此时间戳之前的消息（用于"加载更多"）
  /// [conversationBareJid] 可选，限定在某个会话内搜索
  /// [limit] 返回数量限制，默认 50
  ///
  /// 返回按时间降序排列的消息列表。
  Future<List<ImMessage>> searchMessagesPaginated(
    String keyword, {
    int? beforeTimestamp,
    String? conversationBareJid,
    int limit = 50,
  });

  /// 根据 ID 获取单条消息
  ///
  /// [messageId] 消息 ID
  ///
  /// 返回消息实体，如果不存在返回 null。
  Future<ImMessage?> getMessageById(String messageId);

  /// 获取会话未读消息数
  ///
  /// [conversationBareJid] 会话 JID
  Future<int> getUnreadCount(String conversationBareJid);

  /// 获取所有会话的总未读数
  Future<int> getTotalUnreadCount();

  // ===========================================================================
  // 同步操作 - 历史消息同步
  // ===========================================================================

  /// 同步历史消息（MAM - XEP-0313）
  ///
  /// 从服务器获取历史消息并存储到本地。
  ///
  /// [conversationBareJid] 会话 JID
  /// [since] 可选，获取此时间之后的消息
  /// [until] 可选，获取此时间之前的消息
  /// [limit] 单次请求数量限制，默认 50
  ///
  /// 返回是否还有更多历史消息。
  Future<bool> syncHistory(
    String conversationBareJid, {
    DateTime? since,
    DateTime? until,
    int limit = 50,
  });

  /// 同步所有会话的最新消息
  ///
  /// 用于应用启动时的初始同步。
  ///
  /// [since] 可选，获取此时间之后的消息
  Future<void> syncAllConversations({DateTime? since});
}
