/// IM 组件生命周期监控器
///
/// 职责：
/// - 追踪各组件的创建/销毁时间
/// - 追踪异步任务的启动/完成状态
/// - 检测未清理的资源（内存泄漏预警）
/// - 提供调试面板数据源
///
/// 使用方式：
/// ```dart
/// // 组件创建时
/// ImLifecycleMonitor.instance.registerComponent('XmppConnection');
///
/// // 异步任务开始
/// final taskId = ImLifecycleMonitor.instance.startTask('MAM_SYNC', 'MAM 历史消息同步');
///
/// // 异步任务完成
/// ImLifecycleMonitor.instance.endTask(taskId);
///
/// // 组件销毁时
/// ImLifecycleMonitor.instance.unregisterComponent('XmppConnection');
/// ```
library;

import 'dart:async';

import '../logging/im_logger.dart';

/// 组件状态
enum ComponentStatus {
  /// 已创建，正常运行
  active,

  /// 正在停止中
  stopping,

  /// 已停止/销毁
  disposed,
}

/// 组件信息
class ComponentInfo {
  final String name;
  final DateTime createdAt;
  DateTime? disposedAt;
  ComponentStatus status;

  /// 该组件关联的活跃任务数
  int activeTaskCount;

  ComponentInfo({
    required this.name,
    required this.createdAt,
    this.status = ComponentStatus.active,
    this.activeTaskCount = 0,
  });

  Duration get lifetime => (disposedAt ?? DateTime.now()).difference(createdAt);

  bool get isActive => status == ComponentStatus.active;
  bool get hasActiveTasks => activeTaskCount > 0;

  Map<String, dynamic> toJson() => {
        'name': name,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'disposedAt': disposedAt?.toIso8601String(),
        'lifetimeMs': lifetime.inMilliseconds,
        'activeTaskCount': activeTaskCount,
      };
}

/// 异步任务信息
class TaskInfo {
  final String id;
  final String name;
  final String description;
  final String? componentName;
  final DateTime startedAt;
  DateTime? completedAt;
  bool isCancelled;
  String? error;

  TaskInfo({
    required this.id,
    required this.name,
    required this.description,
    this.componentName,
    required this.startedAt,
    this.isCancelled = false,
  });

  Duration get duration =>
      (completedAt ?? DateTime.now()).difference(startedAt);

  bool get isRunning => completedAt == null && !isCancelled;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'componentName': componentName,
        'startedAt': startedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'durationMs': duration.inMilliseconds,
        'isRunning': isRunning,
        'isCancelled': isCancelled,
        'error': error,
      };
}

/// 断开操作记录
class DisconnectRecord {
  final DateTime startedAt;
  DateTime? completedAt;
  final List<String> steps;
  final Map<String, Duration> stepDurations;
  String? error;

  DisconnectRecord({required this.startedAt})
      : steps = [],
        stepDurations = {};

  void addStep(String step) {
    steps.add('${DateTime.now().toIso8601String()} - $step');
  }

  void recordStepDuration(String step, Duration duration) {
    stepDurations[step] = duration;
  }

  Duration get totalDuration =>
      (completedAt ?? DateTime.now()).difference(startedAt);

  Map<String, dynamic> toJson() => {
        'startedAt': startedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'totalDurationMs': totalDuration.inMilliseconds,
        'steps': steps,
        'stepDurations':
            stepDurations.map((k, v) => MapEntry(k, v.inMilliseconds)),
        'error': error,
      };
}

/// IM 生命周期监控器
///
/// 单例模式，全局追踪 IM 组件状态
class ImLifecycleMonitor {
  ImLifecycleMonitor._();
  static final ImLifecycleMonitor instance = ImLifecycleMonitor._();

  /// 已注册的组件
  final Map<String, ComponentInfo> _components = {};

  /// 活跃的异步任务
  final Map<String, TaskInfo> _activeTasks = {};

  /// 已完成的任务（保留最近 100 条）
  final List<TaskInfo> _completedTasks = [];
  static const int _maxCompletedTasks = 100;

  /// 断开操作记录（保留最近 10 条）
  final List<DisconnectRecord> _disconnectRecords = [];
  static const int _maxDisconnectRecords = 10;

  /// 当前正在进行的断开操作
  DisconnectRecord? _currentDisconnect;

  /// 任务 ID 计数器
  int _taskIdCounter = 0;

  /// 状态变化通知流
  final _stateController = StreamController<void>.broadcast();
  Stream<void> get onStateChange => _stateController.stream;

  // ===========================================================================
  // 组件生命周期
  // ===========================================================================

  /// 注册组件
  void registerComponent(String name) {
    if (_components.containsKey(name)) {
      final existing = _components[name]!;
      if (existing.isActive) {
        imLogWarn(
          '⚠️ 组件重复注册: $name (已存在且活跃)',
          tag: 'LifecycleMonitor',
        );
        return;
      }
    }

    _components[name] = ComponentInfo(
      name: name,
      createdAt: DateTime.now(),
    );
    imLog('📦 组件注册: $name', tag: 'LifecycleMonitor');
    _notifyStateChange();
  }

  /// 标记组件开始停止
  void markComponentStopping(String name) {
    final component = _components[name];
    if (component == null) {
      imLogWarn('组件未注册: $name', tag: 'LifecycleMonitor');
      return;
    }

    component.status = ComponentStatus.stopping;
    imLog('⏳ 组件停止中: $name', tag: 'LifecycleMonitor');
    _notifyStateChange();
  }

  /// 注销组件
  void unregisterComponent(String name) {
    final component = _components[name];
    if (component == null) {
      imLogWarn('组件未注册，无法注销: $name', tag: 'LifecycleMonitor');
      return;
    }

    // 检查是否有未完成的任务
    if (component.hasActiveTasks) {
      imLogWarn(
        '⚠️ 组件销毁时仍有 ${component.activeTaskCount} 个活跃任务: $name',
        tag: 'LifecycleMonitor',
      );
    }

    component.status = ComponentStatus.disposed;
    component.disposedAt = DateTime.now();
    imLog(
      '🗑️ 组件注销: $name (存活 ${component.lifetime.inSeconds}s)',
      tag: 'LifecycleMonitor',
    );
    _notifyStateChange();
  }

  // ===========================================================================
  // 异步任务追踪
  // ===========================================================================

  /// 开始追踪一个异步任务
  ///
  /// 返回任务 ID，用于后续结束任务
  String startTask(
    String name,
    String description, {
    String? componentName,
  }) {
    final id = '${name}_${++_taskIdCounter}';
    final task = TaskInfo(
      id: id,
      name: name,
      description: description,
      componentName: componentName,
      startedAt: DateTime.now(),
    );

    _activeTasks[id] = task;

    // 更新组件的任务计数
    if (componentName != null) {
      final component = _components[componentName];
      if (component != null) {
        component.activeTaskCount++;
      }
    }

    imLog('▶️ 任务开始: $name ($description)', tag: 'LifecycleMonitor');
    _notifyStateChange();
    return id;
  }

  /// 结束任务（成功）
  void endTask(String taskId, {String? result}) {
    final task = _activeTasks.remove(taskId);
    if (task == null) {
      imLogWarn('任务不存在: $taskId', tag: 'LifecycleMonitor');
      return;
    }

    task.completedAt = DateTime.now();

    // 更新组件的任务计数
    if (task.componentName != null) {
      final component = _components[task.componentName];
      if (component != null && component.activeTaskCount > 0) {
        component.activeTaskCount--;
      }
    }

    // 保存到已完成列表
    _addCompletedTask(task);

    imLog(
      '✅ 任务完成: ${task.name} (${task.duration.inMilliseconds}ms)',
      tag: 'LifecycleMonitor',
    );
    _notifyStateChange();
  }

  /// 结束任务（失败）
  void failTask(String taskId, String error) {
    final task = _activeTasks.remove(taskId);
    if (task == null) {
      imLogWarn('任务不存在: $taskId', tag: 'LifecycleMonitor');
      return;
    }

    task.completedAt = DateTime.now();
    task.error = error;

    // 更新组件的任务计数
    if (task.componentName != null) {
      final component = _components[task.componentName];
      if (component != null && component.activeTaskCount > 0) {
        component.activeTaskCount--;
      }
    }

    _addCompletedTask(task);

    imLogWarn(
      '❌ 任务失败: ${task.name} - $error (${task.duration.inMilliseconds}ms)',
      tag: 'LifecycleMonitor',
    );
    _notifyStateChange();
  }

  /// 取消任务
  void cancelTask(String taskId) {
    final task = _activeTasks.remove(taskId);
    if (task == null) return;

    task.isCancelled = true;
    task.completedAt = DateTime.now();

    // 更新组件的任务计数
    if (task.componentName != null) {
      final component = _components[task.componentName];
      if (component != null && component.activeTaskCount > 0) {
        component.activeTaskCount--;
      }
    }

    _addCompletedTask(task);

    imLog(
      '🚫 任务取消: ${task.name} (${task.duration.inMilliseconds}ms)',
      tag: 'LifecycleMonitor',
    );
    _notifyStateChange();
  }

  void _addCompletedTask(TaskInfo task) {
    _completedTasks.insert(0, task);
    if (_completedTasks.length > _maxCompletedTasks) {
      _completedTasks.removeLast();
    }
  }

  // ===========================================================================
  // 断开操作追踪
  // ===========================================================================

  /// 开始断开操作
  DisconnectRecord startDisconnect() {
    final record = DisconnectRecord(startedAt: DateTime.now());
    _currentDisconnect = record;

    imLog('🔌 断开操作开始', tag: 'LifecycleMonitor');
    record.addStep('开始断开');
    _notifyStateChange();
    return record;
  }

  /// 记录断开步骤
  void recordDisconnectStep(String step) {
    _currentDisconnect?.addStep(step);
    imLog('   └─ $step', tag: 'LifecycleMonitor');
  }

  /// 记录断开步骤耗时
  void recordDisconnectStepDuration(String step, Duration duration) {
    _currentDisconnect?.recordStepDuration(step, duration);
    imLog(
      '   └─ $step 完成 (${duration.inMilliseconds}ms)',
      tag: 'LifecycleMonitor',
    );
  }

  /// 完成断开操作
  void endDisconnect({String? error}) {
    final record = _currentDisconnect;
    if (record == null) return;

    record.completedAt = DateTime.now();
    record.error = error;
    record.addStep(error != null ? '断开失败: $error' : '断开完成');

    _disconnectRecords.insert(0, record);
    if (_disconnectRecords.length > _maxDisconnectRecords) {
      _disconnectRecords.removeLast();
    }

    _currentDisconnect = null;

    if (error != null) {
      imLogError(
        '❌ 断开操作失败 (${record.totalDuration.inMilliseconds}ms): $error',
        tag: 'LifecycleMonitor',
      );
    } else {
      imLogSuccess(
        '断开操作完成 (${record.totalDuration.inMilliseconds}ms)',
        tag: 'LifecycleMonitor',
      );
    }
    _notifyStateChange();
  }

  // ===========================================================================
  // 状态查询
  // ===========================================================================

  /// 获取所有活跃组件
  List<ComponentInfo> get activeComponents =>
      _components.values.where((c) => c.isActive).toList();

  /// 获取所有组件（包括已销毁）
  List<ComponentInfo> get allComponents => _components.values.toList();

  /// 获取所有活跃任务
  List<TaskInfo> get activeTasks => _activeTasks.values.toList();

  /// 获取最近完成的任务
  List<TaskInfo> get recentCompletedTasks => List.unmodifiable(_completedTasks);

  /// 获取断开操作记录
  List<DisconnectRecord> get disconnectRecords =>
      List.unmodifiable(_disconnectRecords);

  /// 当前是否正在断开
  bool get isDisconnecting => _currentDisconnect != null;

  /// 当前断开操作
  DisconnectRecord? get currentDisconnect => _currentDisconnect;

  /// 是否有未清理的资源
  bool get hasLeaks {
    // 检查已停止但有活跃任务的组件
    for (final component in _components.values) {
      if (component.status == ComponentStatus.disposed &&
          component.hasActiveTasks) {
        return true;
      }
    }
    // 检查长时间运行的任务（超过 5 分钟）
    final now = DateTime.now();
    for (final task in _activeTasks.values) {
      if (now.difference(task.startedAt).inMinutes > 5) {
        return true;
      }
    }
    return false;
  }

  /// 获取诊断报告
  Map<String, dynamic> getDiagnostics() => {
        'components': _components.values.map((c) => c.toJson()).toList(),
        'activeTasks': _activeTasks.values.map((t) => t.toJson()).toList(),
        'recentCompletedTasks':
            _completedTasks.take(20).map((t) => t.toJson()).toList(),
        'disconnectRecords':
            _disconnectRecords.map((r) => r.toJson()).toList(),
        'isDisconnecting': isDisconnecting,
        'hasLeaks': hasLeaks,
        'summary': {
          'activeComponents': activeComponents.length,
          'totalComponents': _components.length,
          'activeTasks': _activeTasks.length,
          'completedTasks': _completedTasks.length,
        },
      };

  // ===========================================================================
  // 重置
  // ===========================================================================

  /// 重置所有状态（仅用于测试或完全重启）
  void reset() {
    // 警告所有未完成的任务
    for (final task in _activeTasks.values) {
      imLogWarn(
        '⚠️ 重置时丢弃未完成任务: ${task.name}',
        tag: 'LifecycleMonitor',
      );
    }

    _components.clear();
    _activeTasks.clear();
    _completedTasks.clear();
    _disconnectRecords.clear();
    _currentDisconnect = null;
    _taskIdCounter = 0;

    imLog('🔄 监控器已重置', tag: 'LifecycleMonitor');
    _notifyStateChange();
  }

  void _notifyStateChange() {
    if (!_stateController.isClosed) {
      _stateController.add(null);
    }
  }

  /// 释放资源
  void dispose() {
    _stateController.close();
  }
}

// ===========================================================================
// 便捷扩展
// ===========================================================================

/// 任务追踪辅助函数
///
/// 自动追踪异步任务的开始和结束
///
/// 用法：
/// ```dart
/// await trackTask(
///   'MAM_SYNC',
///   '同步历史消息',
///   componentName: 'DataSyncOrchestrator',
///   task: () async {
///     // 执行同步
///   },
/// );
/// ```
Future<T> trackTask<T>(
  String name,
  String description, {
  String? componentName,
  required Future<T> Function() task,
}) async {
  final monitor = ImLifecycleMonitor.instance;
  final taskId = monitor.startTask(name, description, componentName: componentName);

  try {
    final result = await task();
    monitor.endTask(taskId);
    return result;
  } catch (e) {
    monitor.failTask(taskId, e.toString());
    rethrow;
  }
}

/// 可取消的任务追踪
///
/// 返回任务 ID，支持手动取消
class TrackedTask<T> {
  final String taskId;
  final Future<T> future;

  TrackedTask(this.taskId, this.future);

  void cancel() {
    ImLifecycleMonitor.instance.cancelTask(taskId);
  }
}

TrackedTask<T> trackCancellableTask<T>(
  String name,
  String description, {
  String? componentName,
  required Future<T> Function() task,
}) {
  final monitor = ImLifecycleMonitor.instance;
  final taskId = monitor.startTask(name, description, componentName: componentName);

  final future = task().then((result) {
    monitor.endTask(taskId);
    return result;
  }).catchError((e) {
    monitor.failTask(taskId, e.toString());
    throw e;
  });

  return TrackedTask(taskId, future);
}
