/// Message Receiver - 消息接收处理器
///
/// 职责：
/// - 接收 whixp Message → 解析 → 处理 → 持久化 → 分发
/// - 完整处理 Message 类型的 XMPP stanza
///
/// 架构位置：
/// ```
/// XmppConnection.onMessage
///        ↓
/// MessageReceiver.handle(Message)
///   ├─ 1. MessageParser.parse() → ParsedMessage
///   ├─ 2. MessageProcessor.process() → ProcessResult(events, actions)
///   ├─ 3. PersistenceQueue.enqueue(actions)
///   └─ 4. EventDispatcher.dispatchAll(events)
/// ```
library;

import 'dart:async';

import 'package:whixp/whixp.dart' show Message;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/events/event_dispatcher.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/message_journey.dart';
import 'package:arise_edx/features/im_v2/data/protocol/parsers/message_parser.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/message_processor.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// Message Receiver
///
/// 完整处理 Message stanza：解析 → 处理 → 持久化 → 分发
class MessageReceiver {
  final MessageParser _parser;
  final MessageProcessor _processor;
  final PersistenceQueue _persistenceQueue;
  final EventDispatcher _eventDispatcher;
  final EventBus _eventBus;

  /// 内部流控制器，用于串行化处理
  final _messageController = StreamController<Message>.broadcast();
  StreamSubscription? _subscription;

  /// 是否已初始化
  bool _initialized = false;

  /// 是否已释放
  bool _isDisposed = false;

  /// 初始化前的消息缓冲区
  final List<Message> _pendingBuffer = [];
  static const int _maxPendingSize = 100;

  MessageReceiver({
    required MessageParser parser,
    required MessageProcessor processor,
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

    _subscription = _messageController.stream
        .asyncMap(_processMessage)
        .listen(
          null,
          onError: (error, stackTrace) {
            imLogError('MessageReceiver stream error: $error',
                tag: 'MessageReceiver', error: error, stackTrace: stackTrace);
            _eventBus.emit(SystemError(
              source: 'MessageReceiver.stream',
              error: error,
              stackTrace: stackTrace,
              severity: ErrorSeverity.error,
              recoverable: true,
            ));
          },
          cancelOnError: false,
        );

    // 处理初始化前缓冲的消息
    if (_pendingBuffer.isNotEmpty) {
      imLog('处理 ${_pendingBuffer.length} 条缓冲消息', tag: 'MessageReceiver');
      for (final msg in _pendingBuffer) {
        _messageController.add(msg);
      }
      _pendingBuffer.clear();
    }
  }

  /// 处理入站消息
  void handle(Message message) {
    if (_initialized) {
      _messageController.add(message);
    } else {
      // 缓冲到初始化完成
      if (_pendingBuffer.length >= _maxPendingSize) {
        imLogWarn('缓冲区已满，丢弃最旧的消息', tag: 'MessageReceiver');

        // 🔧 Phase R24: 缓冲区满时发送系统告警
        // 这表明消息接收速度超过初始化速度，可能需要优化启动流程
        _eventBus.emit(SystemError(
          source: 'MessageReceiver.buffer',
          error: Exception(
            '消息缓冲区已满($_maxPendingSize)，丢弃最旧消息。'
            '可能原因：初始化过慢、消息接收速率过高',
          ),
          severity: ErrorSeverity.warning,
          recoverable: true,
        ));

        _pendingBuffer.removeAt(0);
      }
      _pendingBuffer.add(message);
      imLog('缓冲 Message（共 ${_pendingBuffer.length} 条）', tag: 'MessageReceiver');
    }
  }

  /// 内部处理方法
  Future<void> _processMessage(Message message) async {
    if (_isDisposed) return;

    final messageId = message.id ?? 'unknown';
    final journey = MessageJourney.receive(messageId: messageId);
    journey.step('ingest', data: {'from': message.from?.toString()});

    try {
      // 1. 解析
      journey.step('parse');
      final parsed = _parser.parse(message);

      // 2. 处理
      journey.step('process');
      final result = _processor.process(parsed);
      if (result.isEmpty) {
        journey.step('process_empty');
        journey.arrive();
        return;
      }

      // 3. 持久化
      if (result.actions.isNotEmpty) {
        journey.step('persist', data: {'actions': result.actions.length});
        _persistenceQueue.enqueueAsync(result.actions);
      }

      // 4. 分发事件
      if (result.events.isNotEmpty) {
        journey.step('dispatch', data: {'events': result.events.length});
        _eventDispatcher.dispatchAll(result.events);
      }

      journey.arrive();
      imLogSuccess(
        'Message 处理完成 → ${result.events.length} events, ${result.actions.length} actions',
        tag: 'MessageReceiver',
      );
    } catch (e, stack) {
      journey.crash(e, stack);
      _eventBus.emit(SystemError(
        source: 'MessageReceiver',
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

  /// 准备关闭：停止接收新消息，清空缓冲区
  ///
  /// 🔧 Phase R24: 优雅关闭 - 停止接收新消息
  ///
  /// 作用：
  /// 1. 清空待处理缓冲区（这些消息可通过 MAM 恢复）
  /// 2. 标记为已释放，后续消息直接丢弃
  ///
  /// 注意：在调用此方法前应先断开 XMPP 连接，
  /// 确保不会再有新消息进入。
  void prepareShutdown() {
    if (_isDisposed) return;

    final bufferedCount = _pendingBuffer.length;
    _pendingBuffer.clear();

    if (bufferedCount > 0) {
      imLog(
        '关闭准备：清空 $bufferedCount 条缓冲消息（MAM 可恢复）',
        tag: 'MessageReceiver',
      );
    }

    // 标记为已释放，后续消息直接丢弃
    _isDisposed = true;
  }

  /// 是否已初始化
  bool get isInitialized => _initialized;

  /// 释放资源
  void dispose() {
    _isDisposed = true;
    _subscription?.cancel();
    _messageController.close();
    _pendingBuffer.clear();
    _initialized = false;
  }
}
