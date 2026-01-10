/// 后台任务追踪器
///
/// 追踪所有正在执行的后台任务，确保 stop/dispose 时能等待完成。
///
/// 解决的问题：
/// - 断开连接时后台任务仍在执行
/// - dispose 时任务未完成导致的状态不一致
/// - 无法知道所有后台任务是否已完成
///
/// 设计参考：
/// - Conversations synchronized queries 集合
/// - Go context.WithCancel 模式
///
/// 示例：
/// ```dart
/// final tracker = BackgroundTaskTracker();
///
/// // 启动后台任务
/// tracker.track('sync_mam', () async {
///   await syncMamHistory();
/// });
///
/// // 等待所有任务完成
/// await tracker.waitForAll();
///
/// // 或带超时等待
/// await tracker.waitForAll(timeout: Duration(seconds: 10));
///
/// // dispose 时
/// tracker.dispose();
/// ```
library;

import 'dart:async';

import 'cancellation_token.dart';
import '../logging/im_logger.dart';

/// 后台任务追踪器
class BackgroundTaskTracker {
  final Map<String, _TrackedTask> _tasks = {};
  final CancellationToken _globalToken = CancellationToken();
  bool _isDisposed = false;

  /// 当前运行中的任务数
  int get runningCount => _tasks.length;

  /// 是否有任务在运行
  bool get hasRunningTasks => _tasks.isNotEmpty;

  /// 是否已 dispose
  bool get isDisposed => _isDisposed;

  /// 所有运行中的任务 ID
  Iterable<String> get runningTaskIds => _tasks.keys;

  /// 全局取消令牌
  ///
  /// 当 tracker dispose 时会取消此令牌。
  /// 任务可以监听此令牌来响应全局取消。
  CancellationToken get globalToken => _globalToken;

  /// 追踪一个后台任务
  ///
  /// [taskId] 任务唯一标识，重复 ID 会抛出异常
  /// [task] 任务函数
  /// [onError] 错误处理回调（可选）
  ///
  /// 返回任务的 Future。
  Future<T> track<T>(
    String taskId,
    Future<T> Function() task, {
    void Function(Object error, StackTrace stack)? onError,
  }) async {
    _checkDisposed();

    if (_tasks.containsKey(taskId)) {
      throw StateError('Task already running: $taskId');
    }

    final completer = Completer<T>();
    final childToken = _globalToken.createChild();

    _tasks[taskId] = _TrackedTask(
      id: taskId,
      startTime: DateTime.now(),
      completer: completer,
      token: childToken,
    );

    // 执行任务
    unawaited(_executeTask(taskId, task, completer, onError));

    return completer.future;
  }

  /// 追踪一个后台任务（允许重复 ID）
  ///
  /// 如果已有同 ID 任务在运行，会先等待其完成。
  Future<T> trackOrWait<T>(
    String taskId,
    Future<T> Function() task, {
    void Function(Object error, StackTrace stack)? onError,
  }) async {
    _checkDisposed();

    // 如果已有同名任务，等待其完成
    final existing = _tasks[taskId];
    if (existing != null) {
      try {
        await existing.completer.future;
      } catch (_) {
        // 忽略前一个任务的错误
      }
    }

    return track(taskId, task, onError: onError);
  }

  /// 取消指定任务
  ///
  /// 通过取消其 token 来请求任务停止。
  /// 任务需要自己检查 token 状态来响应取消。
  bool cancel(String taskId) {
    final task = _tasks[taskId];
    if (task != null) {
      task.token.cancel();
      return true;
    }
    return false;
  }

  /// 取消所有任务
  void cancelAll() {
    for (final task in _tasks.values) {
      task.token.cancel();
    }
  }

  /// 等待所有任务完成
  ///
  /// [timeout] 超时时间，超时后返回 false
  /// 返回是否所有任务都已完成
  Future<bool> waitForAll({Duration? timeout}) async {
    if (_tasks.isEmpty) return true;

    final futures = _tasks.values.map((t) => t.completer.future).toList();

    try {
      if (timeout != null) {
        await Future.wait(futures).timeout(timeout);
      } else {
        await Future.wait(futures);
      }
      return true;
    } on TimeoutException {
      imLogWarn('等待后台任务超时，剩余 ${_tasks.length} 个任务');
      return false;
    } catch (_) {
      // 有任务失败，但所有任务都已完成
      return true;
    }
  }

  /// 等待指定任务完成
  Future<void> waitFor(String taskId, {Duration? timeout}) async {
    final task = _tasks[taskId];
    if (task == null) return;

    if (timeout != null) {
      await task.completer.future.timeout(timeout);
    } else {
      await task.completer.future;
    }
  }

  /// 检查指定任务是否在运行
  bool isRunning(String taskId) => _tasks.containsKey(taskId);

  /// 获取任务运行时间
  Duration? getRunningDuration(String taskId) {
    final task = _tasks[taskId];
    if (task == null) return null;
    return DateTime.now().difference(task.startTime);
  }

  /// 优雅停止
  ///
  /// 取消所有任务并等待完成。
  Future<bool> stop({Duration? timeout}) async {
    cancelAll();
    return waitForAll(timeout: timeout);
  }

  /// 释放资源
  ///
  /// 取消全局 token 并清理状态。
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;

    _globalToken.cancel();
    _tasks.clear();
  }

  Future<void> _executeTask<T>(
    String taskId,
    Future<T> Function() task,
    Completer<T> completer,
    void Function(Object, StackTrace)? onError,
  ) async {
    try {
      final result = await task();
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    } catch (e, stack) {
      if (!completer.isCompleted) {
        completer.completeError(e, stack);
      }
      if (onError != null) {
        try {
          onError(e, stack);
        } catch (_) {
          // 忽略回调异常
        }
      }
    } finally {
      _tasks.remove(taskId);
    }
  }

  void _checkDisposed() {
    if (_isDisposed) {
      throw StateError('BackgroundTaskTracker has been disposed');
    }
  }
}

class _TrackedTask {
  final String id;
  final DateTime startTime;
  final Completer<dynamic> completer;
  final CancellationToken token;

  _TrackedTask({
    required this.id,
    required this.startTime,
    required this.completer,
    required this.token,
  });
}

/// 带限流的后台任务追踪器
///
/// 限制同时运行的任务数量。
class ThrottledTaskTracker extends BackgroundTaskTracker {
  final int maxConcurrent;
  final _queue = <_QueuedTask>[];
  int _running = 0;

  ThrottledTaskTracker({this.maxConcurrent = 5});

  @override
  Future<T> track<T>(
    String taskId,
    Future<T> Function() task, {
    void Function(Object error, StackTrace stack)? onError,
  }) async {
    _checkDisposed();

    if (_running < maxConcurrent) {
      _running++;
      try {
        return await super.track(taskId, task, onError: onError);
      } finally {
        _running--;
        _processQueue();
      }
    }

    // 排队等待
    final completer = Completer<T>();
    _queue.add(_QueuedTask(
      taskId: taskId,
      task: () async {
        try {
          final result = await super.track(taskId, task, onError: onError);
          completer.complete(result);
        } catch (e, stack) {
          completer.completeError(e, stack);
        }
      },
    ));

    return completer.future;
  }

  void _processQueue() {
    while (_queue.isNotEmpty && _running < maxConcurrent) {
      final queued = _queue.removeAt(0);
      _running++;
      unawaited(queued.task().whenComplete(() {
        _running--;
        _processQueue();
      }));
    }
  }

  @override
  void dispose() {
    _queue.clear();
    super.dispose();
  }
}

class _QueuedTask {
  final String taskId;
  final Future<void> Function() task;

  _QueuedTask({required this.taskId, required this.task});
}
