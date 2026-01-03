/// 取消令牌
///
/// 用于优雅中断长时间循环和异步操作，避免 `_isDisposed` 检查散落各处。
///
/// 设计参考：
/// - C# CancellationToken 模式
/// - Conversations MessageArchiveManager.kill() 机制
///
/// 使用场景：
/// - MAM 分页同步循环
/// - Gap Detection 批量检查
/// - 后台任务执行
///
/// 示例：
/// ```dart
/// final token = CancellationToken();
///
/// // 在循环中检查
/// for (final task in tasks) {
///   token.throwIfCancelled();
///   await executeTask(task);
/// }
///
/// // 或使用 Future.any 竞争
/// await Future.any([
///   longOperation(),
///   token.cancelled.then((_) => throw CancelledException()),
/// ]);
///
/// // 取消操作
/// token.cancel();
/// ```
library;

/// 操作被取消时抛出的异常
class CancelledException implements Exception {
  final String? message;

  const CancelledException([this.message]);

  @override
  String toString() =>
      message != null ? 'CancelledException: $message' : 'Operation was cancelled';
}

/// 可取消的异步操作令牌
///
/// 线程安全，可在多个异步操作间共享。
class CancellationToken {
  bool _isCancelled = false;
  final _callbacks = <void Function()>[];

  /// 是否已取消
  bool get isCancelled => _isCancelled;

  /// 执行取消
  ///
  /// 多次调用是安全的，只有第一次有效。
  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;

    // 执行所有回调
    for (final callback in _callbacks) {
      try {
        callback();
      } catch (_) {
        // 忽略回调异常，确保所有回调都能执行
      }
    }
    _callbacks.clear();
  }

  /// 检查并抛出异常
  ///
  /// 用于循环中的快速检查：
  /// ```dart
  /// for (final item in items) {
  ///   token.throwIfCancelled();
  ///   await process(item);
  /// }
  /// ```
  void throwIfCancelled([String? message]) {
    if (_isCancelled) {
      throw CancelledException(message);
    }
  }

  /// 注册取消回调
  ///
  /// 当 token 被取消时执行。如果已经取消，立即执行。
  /// 返回取消注册的函数。
  void Function() onCancel(void Function() callback) {
    if (_isCancelled) {
      callback();
      return () {};
    }

    _callbacks.add(callback);
    return () => _callbacks.remove(callback);
  }

  /// 创建一个子令牌
  ///
  /// 当父令牌取消时，子令牌也会取消。
  /// 子令牌可以独立取消，不影响父令牌。
  CancellationToken createChild() {
    final child = CancellationToken();
    if (_isCancelled) {
      child.cancel();
    } else {
      onCancel(child.cancel);
    }
    return child;
  }
}

/// 组合多个取消令牌
///
/// 任意一个源令牌取消时，组合令牌也会取消。
class LinkedCancellationToken extends CancellationToken {
  final List<void Function()> _unsubscribes = [];

  LinkedCancellationToken(List<CancellationToken> tokens) {
    for (final token in tokens) {
      if (token.isCancelled) {
        cancel();
        return;
      }
      _unsubscribes.add(token.onCancel(cancel));
    }
  }

  @override
  void cancel() {
    // 先取消订阅，避免循环触发
    for (final unsub in _unsubscribes) {
      unsub();
    }
    _unsubscribes.clear();
    super.cancel();
  }
}
