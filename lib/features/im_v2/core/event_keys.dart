// TODO: 需要再次判断是否需要这个文件，如果需要，则需要重新整理代码，如果不需要，则需要删除这个文件

/// EventBus 订阅 Key 常量（暂未使用）
///
/// **状态**: 已注释，暂不使用
/// **原因**: 当前设计采用标准 Dart StreamSubscription 模式更简单
/// **保留理由**: 将来如需集中管理大量订阅时可以启用
///
/// ---
/// **设计决策记录 (2025-11-20)**:
///
/// **方案 A: 标准 StreamSubscription (当前采用)**
/// ```dart
/// StreamSubscription<T>? _subscription;
/// _subscription = eventBus.on<T>().listen(handler);
/// _subscription?.cancel();
/// ```
/// 优点: Dart 标准 API，简单，类型安全，IDE 支持好
/// 缺点: 需要为每个订阅定义字段（1-3 个，可接受）
///
/// **方案 B: Key-based subscribe (已注释)**
/// ```dart
/// eventBus.subscribe<T>(EventKeys.someKey, handler);
/// eventBus.unsubscribe(EventKeys.someKey);
/// ```
/// 优点: 集中管理，代码稍简洁
/// 缺点: 运行时字符串，需要维护 EventKeys，学习成本，可能过度设计
///
/// **结论**: 遵循"相对最佳，解决副作用"原则，选择方案 A
/// ---
///
/// 用途（如果启用）：
/// - 防止字符串拼写错误
/// - 统一管理订阅标识符
/// - 便于追踪和取消订阅
///
/// 使用示例（如果启用）：
/// ```dart
/// // 推荐：使用常量
/// eventBus.subscribe<ConnectionStateChanged>(
///   EventKeys.connectionProvider,
///   _handleConnectionStateChanged,
/// );
///
/// // 避免：硬编码字符串
/// eventBus.subscribe<ConnectionStateChanged>(
///   'connection_provider', // 容易拼写错误
///   _handleConnectionStateChanged,
/// );
/// ```
library;

/* 已注释 - 暂不使用
/// EventBus 订阅 Key 常量类
///
/// 命名规范：
/// - 使用下划线分隔的小写字母
/// - 格式：`{模块}_{组件}_{用途}`
/// - 示例：`transient_state_chat_state`
abstract class EventKeys {
  // ==========================================================================
  // Presentation Layer - Providers
  // ==========================================================================

  /// ConnectionProvider 订阅连接状态变化
  static const String connectionProvider = 'connection_provider';

  /// TransientStateNotifier 订阅聊天状态变化
  static const String transientStateChatState = 'transient_state_chat_state';

  /// TransientStateNotifier 订阅在线状态变化
  static const String transientStatePresence = 'transient_state_presence';

  /// TransientStateNotifier 订阅系统错误
  static const String transientStateError = 'transient_state_error';

  /// MessagesProvider 订阅消息相关事件（预留）
  static const String messagesProvider = 'messages_provider';

  /// ConversationsProvider 订阅会话相关事件（预留）
  static const String conversationsProvider = 'conversations_provider';

  // ==========================================================================
  // Data Layer - Pipeline and Handlers
  // ==========================================================================

  /// InboundPipeline 内部订阅（如果需要）
  static const String inboundPipeline = 'inbound_pipeline';

  /// OutboundPipeline 订阅发送确认事件（预留）
  static const String outboundPipeline = 'outbound_pipeline';

  // ==========================================================================
  // UI Layer - Pages and Widgets
  // ==========================================================================

  /// ChatDetailPage 订阅聊天相关事件（预留）
  static const String chatDetailPage = 'chat_detail_page';

  /// ConversationListPage 订阅会话列表事件（预留）
  static const String conversationListPage = 'conversation_list_page';

  /// ContactListPage 订阅联系人事件（预留）
  static const String contactListPage = 'contact_list_page';

  // ==========================================================================
  // Testing - 测试专用 Key
  // ==========================================================================

  /// 单元测试订阅 Key
  static const String testSubscription = 'test_subscription';

  /// 集成测试订阅 Key
  static const String integrationTest = 'integration_test';

  // ==========================================================================
  // Helper Methods
  // ==========================================================================

  /// 生成带后缀的 Key（用于同一组件的多个订阅）
  ///
  /// 示例：
  /// ```dart
  /// final key1 = EventKeys.withSuffix(EventKeys.chatDetailPage, 'message');
  /// // 结果: 'chat_detail_page_message'
  ///
  /// final key2 = EventKeys.withSuffix(EventKeys.chatDetailPage, 'status');
  /// // 结果: 'chat_detail_page_status'
  /// ```
  static String withSuffix(String base, String suffix) => '${base}_$suffix';

  /// 生成实例级别的 Key（用于同一组件的多个实例）
  ///
  /// 示例：
  /// ```dart
  /// final key = EventKeys.forInstance(EventKeys.chatDetailPage, 'user123');
  /// // 结果: 'chat_detail_page:user123'
  /// ```
  static String forInstance(String base, String instanceId) =>
      '$base:$instanceId';
}
*/ // 已注释结束
