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
  /// 🔧 P1 修复：改为 async 以等待后台任务完成
  final Future<void> Function() _stopDataSync;

  /// 清理数据库缓存的回调
  ///
  /// 注意：当前设计中，数据库清理由 ConnectionNotifier.disconnect() 处理
  /// 此回调保留给未来需要在协调器层面主动清理的场景
  // ignore: unused_field
  final Future<void> Function() _closeDatabaseCache;

  /// 重试失败消息的回调
  ///
  /// 连接恢复时调用，自动重发之前因断网失败的消息
  /// - 查询数据库中 status=failed 的消息
  /// - 逐条调用 SendCoordinator.resendMessage()
  /// - 可选回调，不设置则不自动重发
  final Future<void> Function()? _retryFailedMessages;

  /// 连接状态变化订阅
  StreamSubscription<ConnectionStateChanged>? _connectionSubscription;

  /// Phase R19: 延迟重试消息的定时器
  /// 用于在断开连接或 dispose 时取消，避免异步任务在无效状态下执行
  Timer? _retryMessagesTimer;

  /// 是否已初始化
  bool _isInitialized = false;

  /// 是否已 dispose
  bool _isDisposed = false;

  ImLifecycleCoordinator({
    required EventBus eventBus,
    required void Function() initializeStreamBridge,
    required Future<void> Function() triggerDataSync,
    required Future<void> Function() stopDataSync,
    required Future<void> Function() closeDatabaseCache,
    Future<void> Function()? retryFailedMessages,
  })  : _eventBus = eventBus,
        _initializeStreamBridge = initializeStreamBridge,
        _triggerDataSync = triggerDataSync,
        _stopDataSync = stopDataSync,
        _closeDatabaseCache = closeDatabaseCache,
        _retryFailedMessages = retryFailedMessages;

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
      imLog('步骤 1/3: 初始化 XmppStreamBridge...', tag: 'ImLifecycle');
      _initializeStreamBridge();
      imLogSuccess('XmppStreamBridge 初始化完成', tag: 'ImLifecycle');

      // 2. 触发数据同步
      imLog('步骤 2/3: 触发数据同步...', tag: 'ImLifecycle');
      await _triggerDataSync();
      imLogSuccess('数据同步已触发', tag: 'ImLifecycle');

      // 3. 自动重发失败消息（可选）
      final retryCallback = _retryFailedMessages;
      if (retryCallback != null) {
        imLog('步骤 3/3: 重试失败消息（2秒后执行）...', tag: 'ImLifecycle');
        // Phase R19: 使用 Timer 替代 Future.delayed，支持取消
        // 异步执行，不阻塞主流程，等数据同步完成
        _retryMessagesTimer?.cancel(); // 取消之前的定时器
        _retryMessagesTimer = Timer(const Duration(seconds: 2), () async {
          // 执行前检查状态
          if (_isDisposed || !_isInitialized) {
            imLogWarn('已断开或 dispose，跳过失败消息重试', tag: 'ImLifecycle');
            return;
          }
          try {
            await retryCallback();
            imLogSuccess('失败消息重试完成', tag: 'ImLifecycle');
          } catch (e, stack) {
            imLogError('失败消息重试出错', tag: 'ImLifecycle', error: e, stackTrace: stack);
          }
        });
      }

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
  /// Phase R19: 取消延迟重试消息的定时器
  /// 🔧 P1 修复：改为 async 以等待后台任务完成
  Future<void> _onDisconnected() async {
    if (!_isInitialized) {
      imLog('未初始化，无需清理', tag: 'ImLifecycle');
      return;
    }

    imLog('连接断开，执行清理...', tag: 'ImLifecycle');

    // 1. 取消延迟重试消息定时器（Phase R19）
    _retryMessagesTimer?.cancel();
    _retryMessagesTimer = null;

    // 2. 停止数据同步（Phase R10）
    // 🔧 P1 修复：await 等待后台任务完成
    imLog('步骤 1: 停止数据同步...', tag: 'ImLifecycle');
    await _stopDataSync();

    // 3. 重置初始化状态
    _isInitialized = false;

    imLogSuccess('清理完成，准备下次连接', tag: 'ImLifecycle');
    // 注意：实际的资源清理（数据库关闭等）由 ConnectionNotifier.disconnect() 处理
  }

  /// 释放资源
  void dispose() {
    if (_isDisposed) return;

    imLog('释放资源...', tag: 'ImLifecycle');
    _isDisposed = true;

    // Phase R19: 取消延迟重试消息定时器
    _retryMessagesTimer?.cancel();
    _retryMessagesTimer = null;

    _connectionSubscription?.cancel();
    _connectionSubscription = null;
    imLogSuccess('资源已释放', tag: 'ImLifecycle');
  }
}
