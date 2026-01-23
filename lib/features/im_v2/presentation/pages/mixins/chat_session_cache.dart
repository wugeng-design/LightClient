/// 聊天会话级缓存管理器
///
/// 统一管理聊天页面的各类缓存，提供：
/// 1. 消息 ID -> ImMessage 映射（O(1) 查找）
/// 2. 消息列表缓存 key（避免重复计算）
/// 3. 图片尺寸缓存（避免重复计算显示尺寸）
/// 4. 操作防重入保护
///
/// 生命周期：
/// - 创建：进入聊天页面时
/// - 清理：退出聊天页面时调用 dispose()
///
/// 使用示例：
/// ```dart
/// class ChatDetailPage extends StatefulWidget {
///   late final ChatSessionCache sessionCache;
///
///   @override
///   void initState() {
///     sessionCache = ChatSessionCache();
///   }
///
///   @override
///   void dispose() {
///     sessionCache.dispose();
///     super.dispose();
///   }
/// }
/// ```
library;

import 'dart:ui' show Size;

import '../../../../../../features/im_v2/domain/entities/im_message.dart';

/// 聊天会话缓存
///
/// 集中管理会话级别的所有缓存，确保：
/// - 类型安全（ImMessage 而非 dynamic）
/// - 统一生命周期（一处 dispose）
/// - 清晰的职责边界
class ChatSessionCache {
  // ===========================================================================
  // 消息缓存
  // ===========================================================================

  /// 消息 ID -> ImMessage 映射
  ///
  /// 用于回复消息查找原消息时的 O(1) 查找
  final Map<String, ImMessage> _messages = {};

  /// 获取消息（O(1) 查找）
  ImMessage? getMessage(String id) => _messages[id];

  /// 更新消息缓存
  ///
  /// 通常在消息列表变化时调用
  void updateMessages(List<ImMessage> messages) {
    _messages.clear();
    for (final m in messages) {
      _messages[m.id] = m;
    }
  }

  /// 消息数量
  int get messageCount => _messages.length;

  /// 获取缓存的消息列表
  ///
  /// 用于 loading 状态时复用已有消息，避免白屏闪烁
  List<ImMessage>? get cachedMessages {
    if (_messages.isEmpty) return null;
    return _messages.values.toList();
  }

  // ===========================================================================
  // 消息列表缓存 Key
  // ===========================================================================

  /// 上次处理的消息列表缓存 key
  ///
  /// 格式：消息数量_首条ID_末条ID_首条时间戳_末条时间戳
  String? _lastMessagesCacheKey;

  /// 检查是否需要重新计算消息列表
  ///
  /// 返回 true 表示消息列表有变化，需要重新排序/转换
  /// 返回 false 表示可以复用之前的结果
  bool needsRecompute(String newCacheKey) {
    if (newCacheKey == _lastMessagesCacheKey) {
      return false;
    }
    _lastMessagesCacheKey = newCacheKey;
    return true;
  }

  /// 使缓存 key 失效，强制下次重新计算
  ///
  /// v25.3: 用于用户信息更新后强制刷新消息列表
  /// 场景：batch-jid API 返回后，需要重新渲染消息气泡以显示最新的昵称/头像
  void invalidateCacheKey() {
    _lastMessagesCacheKey = null;
  }

  /// 构建消息列表缓存 key
  ///
  /// 格式：数量_首ID_末ID_首时间戳_末时间戳_状态Hash
  ///
  /// 🔧 修复：包含消息状态变化（撤回、编辑），避免撤回后 UI 不刷新
  static String buildCacheKey(List<ImMessage> messages) {
    if (messages.isEmpty) return 'empty';
    final first = messages.first;
    final last = messages.last;

    // 计算状态 hash：撤回/编辑/状态 都会影响 UI 显示
    // 使用简单的计数器而非完整遍历，保持性能
    var stateHash = 0;
    for (final m in messages) {
      if (m.isRetracted) stateHash += m.id.hashCode;
      if (m.isEdited) stateHash += m.id.hashCode * 2;
      stateHash += m.status.index;
    }

    return '${messages.length}_${first.id}_${last.id}'
        '_${first.timestamp.millisecondsSinceEpoch}'
        '_${last.timestamp.millisecondsSinceEpoch}'
        '_$stateHash';
  }

  // ===========================================================================
  // 图片尺寸缓存
  // ===========================================================================

  /// 图片显示尺寸缓存
  ///
  /// Key: messageId_maxWidth（支持横竖屏切换）
  /// Value: 计算后的显示尺寸
  final Map<String, Size> _imageSizes = {};

  /// 获取或计算图片显示尺寸
  ///
  /// [messageId] 消息 ID
  /// [maxWidth] 当前最大宽度（用于缓存 key，支持横竖屏）
  /// [compute] 计算函数（仅在缓存未命中时调用）
  Size getOrComputeImageSize(
    String messageId,
    double maxWidth,
    Size Function() compute,
  ) {
    final cacheKey = '${messageId}_${maxWidth.toInt()}';
    return _imageSizes.putIfAbsent(cacheKey, compute);
  }

  /// 图片尺寸缓存数量
  int get imageSizeCount => _imageSizes.length;

  // ===========================================================================
  // 操作防重入
  // ===========================================================================

  /// 正在执行的操作集合
  ///
  /// Key: 操作标识符（如 'markAsRead', 'loadMore'）
  final Set<String> _runningOperations = {};

  /// 执行带防重入保护的操作
  ///
  /// 如果同名操作正在执行，返回 null
  /// 否则执行操作并返回结果
  ///
  /// 使用示例：
  /// ```dart
  /// await sessionCache.runGuarded('markAsRead', () async {
  ///   await markConversationAsRead();
  /// });
  /// ```
  Future<T?> runGuarded<T>(
    String operationId,
    Future<T> Function() operation,
  ) async {
    if (_runningOperations.contains(operationId)) {
      return null; // 操作正在进行，跳过
    }

    _runningOperations.add(operationId);
    try {
      return await operation();
    } finally {
      _runningOperations.remove(operationId);
    }
  }

  /// 检查操作是否正在执行
  bool isOperationRunning(String operationId) =>
      _runningOperations.contains(operationId);

  // ===========================================================================
  // 生命周期管理
  // ===========================================================================

  /// 清理所有缓存
  ///
  /// 在退出聊天页面时调用
  void dispose() {
    _messages.clear();
    _lastMessagesCacheKey = null;
    _imageSizes.clear();
    _runningOperations.clear();
  }

  /// 获取缓存统计信息（调试用）
  Map<String, int> get stats => {
        'messages': _messages.length,
        'imageSizes': _imageSizes.length,
        'runningOps': _runningOperations.length,
      };

  @override
  String toString() => 'ChatSessionCache(stats: $stats)';
}
