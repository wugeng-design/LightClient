/// Completer 注册表
///
/// 统一管理所有等待中的 Completer，确保 dispose 时能正确清理。
///
/// 解决的问题：
/// - 散落的 `_mamResponseCompleters`、`_metadataCompleters` 等 Map
/// - dispose 时遗漏清理导致的内存泄漏
/// - 未完成的 Completer 导致的悬挂 Future
///
/// 设计参考：
/// - Conversations Query.callback 机制
/// - 当前 MamSyncManager 的 completer 管理
///
/// 示例：
/// ```dart
/// final registry = CompleterRegistry<String, MamPageResult>();
///
/// // 注册等待
/// final future = registry.register('query_123');
///
/// // 发送请求...
///
/// // 收到响应时完成
/// registry.complete('query_123', result);
///
/// // 或超时/错误时
/// registry.completeError('query_123', TimeoutException());
///
/// // dispose 时清理所有
/// registry.dispose();
/// ```
library;

import 'dart:async';

import 'cancellation_token.dart';

/// Completer 注册表
///
/// 类型参数：
/// - [K] 键类型（如 queryId）
/// - [V] 值类型（如 MamPageResult）
class CompleterRegistry<K, V> {
  final Map<K, Completer<V>> _completers = {};
  bool _isDisposed = false;

  /// 当前等待中的数量
  int get pendingCount => _completers.length;

  /// 是否已 dispose
  bool get isDisposed => _isDisposed;

  /// 所有等待中的键
  Iterable<K> get pendingKeys => _completers.keys;

  /// 注册一个等待
  ///
  /// 返回可等待的 Future。
  /// 如果键已存在，抛出 StateError。
  Future<V> register(K key) {
    _checkDisposed();

    if (_completers.containsKey(key)) {
      throw StateError('Key already registered: $key');
    }

    final completer = Completer<V>();
    _completers[key] = completer;
    return completer.future;
  }

  /// 注册一个等待（带超时）
  ///
  /// 超时后自动移除并抛出 TimeoutException。
  Future<V> registerWithTimeout(
    K key,
    Duration timeout, {
    String? timeoutMessage,
  }) {
    final future = register(key);

    return future.timeout(
      timeout,
      onTimeout: () {
        _completers.remove(key);
        throw TimeoutException(
          timeoutMessage ?? 'Timeout waiting for $key',
          timeout,
        );
      },
    );
  }

  /// 注册一个等待（支持取消）
  ///
  /// 当 token 取消时，自动移除并抛出 CancelledException。
  Future<V> registerWithCancellation(K key, CancellationToken token) {
    _checkDisposed();

    if (_completers.containsKey(key)) {
      throw StateError('Key already registered: $key');
    }

    final completer = Completer<V>();
    _completers[key] = completer;

    // 注册取消回调
    final unsubscribe = token.onCancel(() {
      if (_completers.containsKey(key)) {
        _completers.remove(key);
        if (!completer.isCompleted) {
          completer.completeError(CancelledException('Cancelled: $key'));
        }
      }
    });

    // Future 完成时取消订阅
    completer.future.whenComplete(unsubscribe);

    return completer.future;
  }

  /// 完成一个等待
  ///
  /// 如果键不存在或已完成，静默忽略。
  /// 返回是否成功完成。
  bool complete(K key, V value) {
    final completer = _completers.remove(key);
    if (completer != null && !completer.isCompleted) {
      completer.complete(value);
      return true;
    }
    return false;
  }

  /// 以错误完成一个等待
  ///
  /// 如果键不存在或已完成，静默忽略。
  /// 返回是否成功完成。
  bool completeError(K key, Object error, [StackTrace? stackTrace]) {
    final completer = _completers.remove(key);
    if (completer != null && !completer.isCompleted) {
      completer.completeError(error, stackTrace);
      return true;
    }
    return false;
  }

  /// 检查键是否正在等待
  bool isPending(K key) => _completers.containsKey(key);

  /// 移除一个等待（不完成）
  ///
  /// 返回是否移除成功。
  /// 注意：这会导致对应的 Future 永远不会完成，谨慎使用。
  bool remove(K key) {
    return _completers.remove(key) != null;
  }

  /// 取消所有等待
  ///
  /// 所有等待中的 Future 会收到 CancelledException。
  void cancelAll([String? reason]) {
    final keys = List<K>.from(_completers.keys);
    for (final key in keys) {
      completeError(key, CancelledException(reason ?? 'All cancelled'));
    }
  }

  /// 清理所有等待（不触发错误）
  ///
  /// 用于资源释放，Future 不会收到任何完成信号。
  /// 调用者需要确保不再等待这些 Future。
  void clear() {
    _completers.clear();
  }

  /// 释放资源
  ///
  /// 取消所有等待并标记为已 dispose。
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    cancelAll('Registry disposed');
  }

  void _checkDisposed() {
    if (_isDisposed) {
      throw StateError('CompleterRegistry has been disposed');
    }
  }
}

/// 带过期时间的 Completer 注册表
///
/// 自动清理超时的等待，防止内存泄漏。
class ExpiringCompleterRegistry<K, V> extends CompleterRegistry<K, V> {
  final Duration defaultTimeout;
  final Map<K, Timer> _timers = {};

  ExpiringCompleterRegistry({
    this.defaultTimeout = const Duration(seconds: 30),
  });

  @override
  Future<V> register(K key, [Duration? timeout]) {
    final future = super.register(key);

    // 设置过期定时器
    _timers[key] = Timer(timeout ?? defaultTimeout, () {
      completeError(key, TimeoutException('Expired: $key'));
    });

    return future;
  }

  @override
  bool complete(K key, V value) {
    _timers.remove(key)?.cancel();
    return super.complete(key, value);
  }

  @override
  bool completeError(K key, Object error, [StackTrace? stackTrace]) {
    _timers.remove(key)?.cancel();
    return super.completeError(key, error, stackTrace);
  }

  @override
  bool remove(K key) {
    _timers.remove(key)?.cancel();
    return super.remove(key);
  }

  @override
  void clear() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    super.clear();
  }

  @override
  void dispose() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }
}
