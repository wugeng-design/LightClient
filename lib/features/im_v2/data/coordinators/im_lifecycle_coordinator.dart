/// IM 生命周期协调器
///
/// 职责：
/// - 统一管理 IM 模块的初始化和销毁
/// - 协调各子协调器的启动/停止顺序
/// - 提供单一入口点（非 UI 层）
///
/// 架构位置：
/// ```
/// ConnectionNotifier.connect() 成功
///              ↓
///     EventBus.emit(ConnectionStateChanged.connected)
///              ↓
///     ImLifecycleCoordinator._onConnected()
///              ↓
///     ┌────────┴────────┐
///     ↓                 ↓
/// XmppStreamBridge  DataSyncCoordinator
///     ↓
/// ReceiptHandler, SubscriptionHandler, MucRejoinHandler
/// ```
///
/// 设计决策：
/// - 监听 EventBus 事件而非 Provider 状态
/// - 初始化逻辑从 UI 层移到 Data 层
/// - 显式的初始化/清理顺序
library;

import 'dart:async';

import '../../core/event_bus.dart';
import '../../core/im_logger.dart';
import '../../domain/events/im_event.dart';

/// IM 生命周期协调器
///
/// 监听连接状态变化，自动触发初始化/清理流程
class ImLifecycleCoordinator {
  final EventBus _eventBus;

  /// 触发 XmppStreamBridge 初始化的回调
  ///
  /// 注入回调而非直接依赖 Provider，避免循环依赖
  final void Function() _initializeStreamBridge;

  /// 触发数据同步的回调
  final Future<void> Function() _triggerDataSync;

  /// 停止数据同步的回调
  ///
  /// Phase R10: 解决"断开连接后仍有请求"的问题
  /// 在断开连接时调用，停止 DataSyncCoordinator 的后台任务
  final void Function() _stopDataSync;

  /// 清理数据库缓存的回调
  ///
  /// 注意：当前设计中，数据库清理由 ConnectionNotifier.disconnect() 处理
  /// 此回调保留给未来需要在协调器层面主动清理的场景
  // ignore: unused_field
  final Future<void> Function() _closeDatabaseCache;

  /// 连接状态变化订阅
  StreamSubscription<ConnectionStateChanged>? _connectionSubscription;

  /// 是否已初始化
  bool _isInitialized = false;

  /// 是否已 dispose
  bool _isDisposed = false;

  ImLifecycleCoordinator({
    required EventBus eventBus,
    required void Function() initializeStreamBridge,
    required Future<void> Function() triggerDataSync,
    required void Function() stopDataSync,
    required Future<void> Function() closeDatabaseCache,
  })  : _eventBus = eventBus,
        _initializeStreamBridge = initializeStreamBridge,
        _triggerDataSync = triggerDataSync,
        _stopDataSync = stopDataSync,
        _closeDatabaseCache = closeDatabaseCache;

  /// 开始监听连接状态变化
  ///
  /// 在 Provider 创建时调用
  void startListening() {
    if (_isDisposed) {
      imLogWarn('已 dispose，忽略 startListening', tag: 'ImLifecycle');
      return;
    }

    imLog('开始监听连接状态...', tag: 'ImLifecycle');

    _connectionSubscription = _eventBus
        .on<ConnectionStateChanged>()
        .listen(_handleConnectionStateChanged);
  }

  /// 处理连接状态变化
  void _handleConnectionStateChanged(ConnectionStateChanged event) {
    if (_isDisposed) return;

    imLog('收到连接状态变化: ${event.state}', tag: 'ImLifecycle');

    switch (event.state) {
      case ConnectionState.connected:
        _onConnected(event.connectedJid);

      case ConnectionState.disconnected:
        _onDisconnected();

      case ConnectionState.connecting:
      case ConnectionState.reconnecting:
      case ConnectionState.error:
        // 这些状态不触发初始化/清理
        break;
    }
  }

  /// 连接成功回调
  ///
  /// 初始化所有模块（明确的顺序）
  Future<void> _onConnected(String? connectedJid) async {
    if (_isInitialized) {
      imLogWarn('已初始化，忽略重复调用', tag: 'ImLifecycle');
      return;
    }

    imLogSuccess('连接成功，开始初始化模块...', tag: 'ImLifecycle');
    _isInitialized = true;

    try {
      // 1. 初始化 XmppStreamBridge（包含 Handler 初始化）
      imLog('步骤 1/2: 初始化 XmppStreamBridge...', tag: 'ImLifecycle');
      _initializeStreamBridge();
      imLogSuccess('XmppStreamBridge 初始化完成', tag: 'ImLifecycle');

      // 2. 触发数据同步
      imLog('步骤 2/2: 触发数据同步...', tag: 'ImLifecycle');
      await _triggerDataSync();
      imLogSuccess('数据同步已触发', tag: 'ImLifecycle');

      imLogSuccess('✅ IM 模块初始化完成', tag: 'ImLifecycle');
    } catch (e, stack) {
      imLogError('初始化失败', tag: 'ImLifecycle', error: e, stackTrace: stack);
      // 初始化失败不影响连接状态，但记录错误
      _eventBus.emit(SystemError(
        source: 'ImLifecycleCoordinator',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
    }
  }

  /// 断开连接回调
  ///
  /// 重置初始化状态，停止后台任务，准备下次连接
  ///
  /// Phase R10: 新增停止数据同步，解决"断开连接后仍有请求"问题
  void _onDisconnected() {
    if (!_isInitialized) {
      imLog('未初始化，无需清理', tag: 'ImLifecycle');
      return;
    }

    imLog('连接断开，执行清理...', tag: 'ImLifecycle');

    // 1. 停止数据同步（Phase R10）
    imLog('步骤 1: 停止数据同步...', tag: 'ImLifecycle');
    _stopDataSync();

    // 2. 重置初始化状态
    _isInitialized = false;

    imLogSuccess('清理完成，准备下次连接', tag: 'ImLifecycle');
    // 注意：实际的资源清理（数据库关闭等）由 ConnectionNotifier.disconnect() 处理
  }

  /// 释放资源
  void dispose() {
    if (_isDisposed) return;

    imLog('释放资源...', tag: 'ImLifecycle');
    _isDisposed = true;
    _connectionSubscription?.cancel();
    _connectionSubscription = null;
    imLogSuccess('资源已释放', tag: 'ImLifecycle');
  }
}
