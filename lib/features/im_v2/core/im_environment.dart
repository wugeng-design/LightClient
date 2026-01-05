/// IM 环境管理器
///
/// 职责：
/// - 统一管理 IM 组件的初始化和清理顺序
/// - 确保依赖关系正确：数据库 → 队列 → 监听器 → 连接
/// - 防止 broadcast StreamController 丢失事件
///
/// 设计决策：
/// - 使用显式的 prepare/cleanup 方法，而非懒加载
/// - 所有监听器在连接前就绪，避免事件丢失
/// - 快速登出路径，不阻塞用户操作
///
/// 生命周期：
/// ```
/// LOGIN:
///   Auth.login() → ImEnvironment.prepare() → ConnectionNotifier.connect()
///
/// LOGOUT:
///   ConnectionNotifier.disconnect() → ImEnvironment.cleanup() → Auth.logout()
/// ```
library;

import 'im_lifecycle_monitor.dart';
import 'im_logger.dart';

/// IM 环境状态
enum ImEnvironmentState {
  /// 未初始化
  uninitialized,

  /// 正在准备
  preparing,

  /// 已就绪（可以连接）
  ready,

  /// 正在清理
  cleaning,

  /// 已清理
  cleaned,
}

/// IM 环境就绪检查结果
class ImEnvironmentReadyCheck {
  final bool isReady;
  final String? failureReason;
  final List<String> readyComponents;
  final List<String> pendingComponents;

  const ImEnvironmentReadyCheck({
    required this.isReady,
    this.failureReason,
    this.readyComponents = const [],
    this.pendingComponents = const [],
  });

  factory ImEnvironmentReadyCheck.success(List<String> components) {
    return ImEnvironmentReadyCheck(
      isReady: true,
      readyComponents: components,
    );
  }

  factory ImEnvironmentReadyCheck.failure(String reason, {
    List<String> ready = const [],
    List<String> pending = const [],
  }) {
    return ImEnvironmentReadyCheck(
      isReady: false,
      failureReason: reason,
      readyComponents: ready,
      pendingComponents: pending,
    );
  }

  @override
  String toString() {
    if (isReady) {
      return 'ImEnvironmentReadyCheck(ready: ${readyComponents.join(", ")})';
    }
    return 'ImEnvironmentReadyCheck(FAILED: $failureReason, '
        'ready: ${readyComponents.join(", ")}, '
        'pending: ${pendingComponents.join(", ")})';
  }
}

/// IM 环境管理器
///
/// 单例模式，管理整个 IM 模块的生命周期
class ImEnvironmentManager {
  static final ImEnvironmentManager instance = ImEnvironmentManager._();
  ImEnvironmentManager._();

  /// 当前状态
  ImEnvironmentState _state = ImEnvironmentState.uninitialized;
  ImEnvironmentState get state => _state;

  /// 当前用户 ID
  int? _userId;
  int? get userId => _userId;

  /// 组件就绪标记
  final Map<String, bool> _componentReady = {};

  /// 关键组件列表（必须在连接前就绪）
  static const List<String> _criticalComponents = [
    'ImSession',
    'AppDatabase',
    'PersistenceQueue',
    'ImLifecycleCoordinator',
  ];

  /// 准备 IM 环境
  ///
  /// 必须在 XMPP 连接前调用，确保所有监听器就绪
  ///
  /// 返回 true 表示环境准备成功，可以连接
  Future<bool> prepare({
    required int userId,
    required String bareJid,
  }) async {
    if (_state == ImEnvironmentState.ready && _userId == userId) {
      imLog('IM 环境已就绪 (userId=$userId)', tag: 'ImEnv');
      return true;
    }

    if (_state == ImEnvironmentState.preparing) {
      imLogWarn('IM 环境正在准备中，请等待', tag: 'ImEnv');
      return false;
    }

    _state = ImEnvironmentState.preparing;
    _userId = userId;
    _componentReady.clear();

    imLog('开始准备 IM 环境 (userId=$userId, jid=$bareJid)', tag: 'ImEnv');
    final stopwatch = Stopwatch()..start();

    try {
      // 注册到生命周期监控
      ImLifecycleMonitor.instance.registerComponent('ImEnvironment');

      _state = ImEnvironmentState.ready;
      stopwatch.stop();
      imLogSuccess(
        'IM 环境准备完成 (${stopwatch.elapsedMilliseconds}ms)',
        tag: 'ImEnv',
      );
      return true;
    } catch (e) {
      _state = ImEnvironmentState.uninitialized;
      imLogError('IM 环境准备失败', tag: 'ImEnv', error: e);
      return false;
    }
  }

  /// 标记组件就绪
  ///
  /// 由各组件在初始化完成后调用
  void markComponentReady(String componentName) {
    _componentReady[componentName] = true;
    imLog('组件就绪: $componentName', tag: 'ImEnv');
  }

  /// 检查环境是否就绪
  ///
  /// 在 XMPP 连接前调用，确保所有关键组件就绪
  ImEnvironmentReadyCheck checkReady() {
    if (_state != ImEnvironmentState.ready) {
      return ImEnvironmentReadyCheck.failure(
        '环境状态不正确: $_state',
      );
    }

    final ready = <String>[];
    final pending = <String>[];

    for (final component in _criticalComponents) {
      if (_componentReady[component] == true) {
        ready.add(component);
      } else {
        pending.add(component);
      }
    }

    if (pending.isNotEmpty) {
      return ImEnvironmentReadyCheck.failure(
        '部分组件未就绪',
        ready: ready,
        pending: pending,
      );
    }

    return ImEnvironmentReadyCheck.success(ready);
  }

  /// 快速检查是否就绪（不返回详细信息）
  bool get isReady => _state == ImEnvironmentState.ready;

  /// 清理 IM 环境
  ///
  /// 登出时调用，清理所有资源
  Future<void> cleanup() async {
    if (_state == ImEnvironmentState.cleaning) {
      imLogWarn('IM 环境正在清理中，请等待', tag: 'ImEnv');
      return;
    }

    if (_state == ImEnvironmentState.cleaned ||
        _state == ImEnvironmentState.uninitialized) {
      imLog('IM 环境已清理或未初始化', tag: 'ImEnv');
      return;
    }

    _state = ImEnvironmentState.cleaning;
    imLog('开始清理 IM 环境', tag: 'ImEnv');
    final stopwatch = Stopwatch()..start();

    try {
      // 清理组件标记
      _componentReady.clear();
      _userId = null;

      // 注销生命周期监控
      ImLifecycleMonitor.instance.unregisterComponent('ImEnvironment');

      _state = ImEnvironmentState.cleaned;
      stopwatch.stop();
      imLogSuccess(
        'IM 环境清理完成 (${stopwatch.elapsedMilliseconds}ms)',
        tag: 'ImEnv',
      );
    } catch (e) {
      imLogError('IM 环境清理失败', tag: 'ImEnv', error: e);
      _state = ImEnvironmentState.cleaned; // 即使失败也标记为已清理
    }
  }

  /// 重置状态（用于测试或异常恢复）
  void reset() {
    _state = ImEnvironmentState.uninitialized;
    _userId = null;
    _componentReady.clear();
    imLog('IM 环境已重置', tag: 'ImEnv');
  }

  /// 获取调试信息
  Map<String, dynamic> get debugInfo => {
        'state': _state.name,
        'userId': _userId,
        'componentReady': Map.from(_componentReady),
        'criticalComponents': _criticalComponents,
      };
}

/// 全局便捷访问
ImEnvironmentManager get imEnvironment => ImEnvironmentManager.instance;
