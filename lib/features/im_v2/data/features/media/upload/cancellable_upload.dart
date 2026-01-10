/// 可取消上传服务
///
/// 提供上传任务的取消功能，支持取消正在进行的上传
library;

import 'dart:async';

import '../../../../core/logging/im_logger.dart';

/// 可取消上传控制器
///
/// 管理单个上传任务的取消状态
///
/// 使用示例：
/// ```dart
/// final controller = CancellableUploadController('upload_123');
///
/// // 在上传循环中检查取消
/// for (final chunk in chunks) {
///   controller.checkCancellation(); // 如果已取消会抛出异常
///   await uploadChunk(chunk);
/// }
///
/// // 用户点击取消按钮
/// controller.cancel();
/// ```
class CancellableUploadController {
  final String _taskId;
  bool _isCancelled = false;
  final Completer<void> _cancelCompleter = Completer<void>();

  CancellableUploadController(this._taskId);

  /// 任务ID
  String get taskId => _taskId;

  /// 是否已取消
  bool get isCancelled => _isCancelled;

  /// 取消信号 Future
  Future<void> get onCancel => _cancelCompleter.future;

  /// 取消上传
  void cancel() {
    if (!_isCancelled) {
      _isCancelled = true;
      if (!_cancelCompleter.isCompleted) {
        _cancelCompleter.complete();
      }
      imLogWarn('任务已取消 $_taskId', tag: 'CancellableUpload');
    }
  }

  /// 检查是否应该继续上传
  ///
  /// 在上传过程中定期调用此方法检查是否被取消
  /// 如果已取消，会抛出 [UploadCancelledException]
  void checkCancellation() {
    if (_isCancelled) {
      throw const UploadCancelledException('上传已被用户取消');
    }
  }

  /// 包装异步操作，支持取消
  ///
  /// [operation] 要执行的异步操作
  ///
  /// 如果操作执行过程中调用了 cancel()，会抛出 [UploadCancelledException]
  Future<T> wrapCancellable<T>(Future<T> Function() operation) async {
    checkCancellation();

    // 竞争：操作完成 vs 取消信号
    return await Future.any([
      operation(),
      onCancel.then((_) => throw const UploadCancelledException('上传已被用户取消')),
    ]);
  }
}

/// 上传取消异常
class UploadCancelledException implements Exception {
  final String message;

  const UploadCancelledException(this.message);

  @override
  String toString() => 'UploadCancelledException: $message';
}

/// 全局上传取消管理器
///
/// 管理所有正在进行的上传任务的取消状态
///
/// 使用示例：
/// ```dart
/// // 创建控制器
/// final controller = UploadCancellationManager.instance.createController('task_1');
///
/// // 取消特定任务
/// UploadCancellationManager.instance.cancelTask('task_1');
///
/// // 取消所有任务
/// UploadCancellationManager.instance.cancelAll();
/// ```
class UploadCancellationManager {
  static final UploadCancellationManager _instance =
      UploadCancellationManager._internal();
  static UploadCancellationManager get instance => _instance;

  UploadCancellationManager._internal();

  /// 活动的控制器映射
  final Map<String, CancellableUploadController> _controllers = {};

  /// 创建新的取消控制器
  ///
  /// [taskId] 上传任务ID（会覆盖已存在的同ID控制器）
  CancellableUploadController createController(String taskId) {
    // 如果已存在，先清理
    _controllers.remove(taskId);

    final controller = CancellableUploadController(taskId);
    _controllers[taskId] = controller;

    imLog('创建控制器 $taskId', tag: 'CancellationManager');
    return controller;
  }

  /// 获取控制器
  CancellableUploadController? getController(String taskId) {
    return _controllers[taskId];
  }

  /// 取消特定任务
  ///
  /// [taskId] 要取消的任务ID
  ///
  /// 返回是否成功找到并取消
  bool cancelTask(String taskId) {
    final controller = _controllers[taskId];
    if (controller != null) {
      controller.cancel();
      return true;
    }
    imLogWarn('找不到任务 $taskId', tag: 'CancellationManager');
    return false;
  }

  /// 取消所有任务
  ///
  /// 返回取消的任务数量
  int cancelAll() {
    final count = _controllers.length;
    for (final controller in _controllers.values) {
      controller.cancel();
    }
    imLogWarn('取消所有任务 ($count 个)', tag: 'CancellationManager');
    return count;
  }

  /// 移除控制器（任务完成后调用）
  void removeController(String taskId) {
    _controllers.remove(taskId);
    imLog('移除控制器 $taskId', tag: 'CancellationManager');
  }

  /// 清理已取消的控制器
  void cleanupCancelled() {
    _controllers.removeWhere((_, controller) => controller.isCancelled);
    imLog('清理已取消的控制器', tag: 'CancellationManager');
  }

  /// 获取活动任务数
  int get activeCount => _controllers.length;

  /// 获取已取消任务数
  int get cancelledCount =>
      _controllers.values.where((c) => c.isCancelled).length;

  /// 获取所有任务ID
  List<String> get taskIds => _controllers.keys.toList();

  /// 检查任务是否已取消
  bool isTaskCancelled(String taskId) {
    return _controllers[taskId]?.isCancelled ?? false;
  }
}

/// 可取消上传任务包装器
///
/// 将普通的上传操作包装为可取消的
///
/// 使用示例：
/// ```dart
/// final task = CancellableUploadTask(
///   taskId: 'upload_123',
///   task: (controller) async {
///     for (final chunk in chunks) {
///       controller.checkCancellation();
///       await uploadChunk(chunk);
///     }
///     return 'success';
///   },
/// );
///
/// // 执行任务
/// final result = await task.execute();
///
/// // 或者取消任务
/// task.cancel();
/// ```
class CancellableUploadTask<T> {
  final String taskId;
  final Future<T> Function(CancellableUploadController controller) _task;
  late final CancellableUploadController _controller;
  Completer<T>? _completer;

  CancellableUploadTask({
    required this.taskId,
    required Future<T> Function(CancellableUploadController controller) task,
  }) : _task = task {
    _controller = UploadCancellationManager.instance.createController(taskId);
  }

  /// 执行任务
  Future<T> execute() async {
    _completer = Completer<T>();

    try {
      imLog('开始执行 $taskId', tag: 'CancellableTask');

      final result = await _task(_controller);

      if (!_completer!.isCompleted) {
        _completer!.complete(result);
      }

      imLogSuccess('完成 $taskId', tag: 'CancellableTask');
      return result;
    } on UploadCancelledException catch (e) {
      imLogWarn('已取消 $taskId', tag: 'CancellableTask');
      if (!_completer!.isCompleted) {
        _completer!.completeError(e);
      }
      rethrow;
    } catch (e) {
      imLogError('失败 $taskId', tag: 'CancellableTask', error: e);
      if (!_completer!.isCompleted) {
        _completer!.completeError(e);
      }
      rethrow;
    } finally {
      UploadCancellationManager.instance.removeController(taskId);
    }
  }

  /// 取消任务
  void cancel() => _controller.cancel();

  /// 是否已取消
  bool get isCancelled => _controller.isCancelled;
}
