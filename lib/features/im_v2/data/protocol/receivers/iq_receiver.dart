/// IQ Receiver - IQ 查询接收处理器
///
/// 职责：
/// - 接收 whixp IQ → 解析 → 处理 → 持久化 → 分发
/// - 完整处理 IQ 类型的 XMPP stanza
///
/// 处理类型：
/// - Roster（好友列表）→ 事件 + 数据库
/// - Bookmarks（群组收藏）→ 事件 + 数据库
/// - Disco Info/Items（服务发现）→ 事件
/// - MUC Admin（群成员）→ 数据库
/// - MAM（消息历史）→ 事件
/// - Ping/Version/VCard → 事件
///
/// 架构位置：
/// ```
/// XmppConnection.onIQ
///        ↓
/// IQReceiver.handle(IQ)
///   ├─ 1. IQParser.parse() → ParsedIQ
///   ├─ 2. IQProcessor.process() → ProcessResult(events, actions)
///   ├─ 3. PersistenceQueue.enqueue(actions)
///   └─ 4. EventDispatcher.dispatchAll(events)
/// ```
library;

import 'dart:async';

import 'package:whixp/whixp.dart' show IQ;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/events/event_dispatcher.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/protocol/parsers/iq_parser.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/iq_processor.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// IQ Receiver
///
/// 完整处理 IQ stanza：解析 → 处理 → 持久化 → 分发
class IQReceiver {
  final IQParser _parser;
  final IQProcessor _processor;
  final PersistenceQueue _persistenceQueue;
  final EventDispatcher _eventDispatcher;
  final EventBus _eventBus;

  /// 内部流控制器，用于串行化处理
  final _iqController = StreamController<IQ>.broadcast();
  StreamSubscription? _subscription;

  /// 是否已初始化
  bool _initialized = false;

  /// 是否已释放
  bool _isDisposed = false;

  /// 初始化前的缓冲区
  final List<IQ> _pendingBuffer = [];
  static const int _maxPendingSize = 100;

  IQReceiver({
    required IQParser parser,
    required IQProcessor processor,
    required PersistenceQueue persistenceQueue,
    required EventDispatcher eventDispatcher,
    required EventBus eventBus,
  })  : _parser = parser,
        _processor = processor,
        _persistenceQueue = persistenceQueue,
        _eventDispatcher = eventDispatcher,
        _eventBus = eventBus;

  /// 初始化
  void initialize() {
    if (_initialized) return;
    _initialized = true;

    _subscription = _iqController.stream
        .asyncMap(_processIQ)
        .listen(
          null,
          onError: (error, stackTrace) {
            imLogError('IQReceiver stream error: $error',
                tag: 'IQReceiver', error: error, stackTrace: stackTrace);
            _eventBus.emit(SystemError(
              source: 'IQReceiver.stream',
              error: error,
              stackTrace: stackTrace,
              severity: ErrorSeverity.error,
              recoverable: true,
            ));
          },
          cancelOnError: false,
        );

    // 处理初始化前缓冲的 IQ
    if (_pendingBuffer.isNotEmpty) {
      imLog('处理 ${_pendingBuffer.length} 条缓冲 IQ', tag: 'IQReceiver');
      for (final iq in _pendingBuffer) {
        _iqController.add(iq);
      }
      _pendingBuffer.clear();
    }
  }

  /// 处理入站 IQ
  void handle(IQ iq) {
    if (_initialized) {
      _iqController.add(iq);
    } else {
      // 缓冲到初始化完成
      if (_pendingBuffer.length >= _maxPendingSize) {
        imLogWarn('IQ 缓冲区已满，丢弃最旧的', tag: 'IQReceiver');
        _pendingBuffer.removeAt(0);
      }
      _pendingBuffer.add(iq);
      imLog('缓冲 IQ（共 ${_pendingBuffer.length} 条）', tag: 'IQReceiver');
    }
  }

  /// 内部处理方法
  Future<void> _processIQ(IQ iq) async {
    if (_isDisposed) return;

    final id = iq.id ?? 'unknown';
    final from = iq.from?.toString() ?? 'server';

    try {
      // 1. 解析
      final parsed = _parser.parse(iq);

      // 2. 处理
      final result = _processor.process(parsed);
      if (result.isEmpty) {
        return;
      }

      // 3. 持久化
      if (result.actions.isNotEmpty) {
        _persistenceQueue.enqueueAsync(result.actions);
      }

      // 4. 分发事件
      if (result.events.isNotEmpty) {
        _eventDispatcher.dispatchAll(result.events);
      }

      imLogSuccess(
        'IQ 处理完成 id=$id → ${result.events.length} events, ${result.actions.length} actions',
        tag: 'IQReceiver',
      );
    } catch (e, stack) {
      imLogError('IQ 处理失败: id=$id, from=$from',
          tag: 'IQReceiver', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'IQReceiver',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.error,
        recoverable: true,
      ));
    }
  }

  /// 等待所有待处理的操作完成
  Future<void> flush() async {
    await _persistenceQueue.flush();
  }

  /// 是否已初始化
  bool get isInitialized => _initialized;

  /// 准备关闭：停止接收新 IQ，清空缓冲区
  ///
  /// 🔧 Phase R24: 优雅关闭 - 停止接收新 IQ
  void prepareShutdown() {
    if (_isDisposed) return;

    final bufferedCount = _pendingBuffer.length;
    _pendingBuffer.clear();

    if (bufferedCount > 0) {
      imLog(
        '关闭准备：清空 $bufferedCount 条缓冲 IQ（重连后重新查询）',
        tag: 'IQReceiver',
      );
    }

    _isDisposed = true;
  }

  /// 释放资源
  void dispose() {
    _isDisposed = true;
    _subscription?.cancel();
    _iqController.close();
    _pendingBuffer.clear();
    _initialized = false;
  }
}
