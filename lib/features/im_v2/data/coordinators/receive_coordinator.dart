// TODO: 废弃了就清理一下吧，还有对称的SendCOordinator也要考虑是否有必要

/// 接收协调器 (Receive Coordinator)
///
/// @deprecated v20 架构重构后，请使用独立的 Receiver 替代：
/// - MessageReceiver: 处理 Message stanza
/// - PresenceReceiver: 处理 Presence stanza
/// - IQReceiver: 处理 IQ stanza
///
/// 此类保留用于向后兼容，将在未来版本中删除。
///
/// 原职责：
/// - 处理从 XMPP 服务器接收的消息、状态和 IQ 请求
/// - 流程: Parser → Processor → PersistenceQueue → EventBus
///
/// 历史说明：
/// - 原名 InboundPipeline (Phase 11)
/// - 重命名为 ReceiveCoordinator (Phase R1)
/// - v20: 已弃用，使用三个独立 Receiver 替代
library;

import 'dart:async';

import 'package:whixp/whixp.dart' show Message, Presence, IQ;

import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/message_journey.dart';

import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/event_dispatcher.dart';
import 'package:arise_edx/features/im_v2/core/im_metrics.dart';
import 'package:arise_edx/features/im_v2/data/parsers/message_parser.dart';
import 'package:arise_edx/features/im_v2/data/parsers/presence_parser.dart';
import 'package:arise_edx/features/im_v2/data/parsers/iq_parser.dart' show IQParser;
import 'package:arise_edx/features/im_v2/data/persistence/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/data/processors/processor_registry.dart';
import 'package:arise_edx/features/im_v2/data/stanzas/parsed_xmpp_stanza.dart';

/// 接收协调器
///
/// 整合 Parser、Processor、PersistenceQueue、EventDispatcher
///
/// 历史：InboundPipeline → ReceiveCoordinator (Phase R1)
/// v19: 使用 EventDispatcher 替代 EventBus.emitAll()，实现精准分发
class ReceiveCoordinator {
  final MessageParser _messageParser;
  final PresenceParser _presenceParser;
  final IQParser _iqParser;
  final ProcessorRegistry _registry;
  final PersistenceQueue _persistenceQueue;
  final EventBus _eventBus;
  final EventDispatcher? _eventDispatcher;
  final ImMetricsCollector? _metrics;

  /// 内部流控制器，用于串行化处理
  final _stanzaController = StreamController<_StanzaWrapper>.broadcast();
  StreamSubscription? _subscription;

  /// 是否已初始化
  bool _initialized = false;

  /// 🔧 P1 修复：是否已释放，防止 dispose 后继续操作
  bool _isDisposed = false;

  /// 初始化前的消息缓冲区
  /// 防止在 initialize() 调用前到达的消息丢失
  final List<_StanzaWrapper> _pendingBuffer = [];
  static const int _maxPendingSize = 100;

  ReceiveCoordinator({
    required MessageParser messageParser,
    required PresenceParser presenceParser,
    required IQParser iqParser,
    required ProcessorRegistry registry,
    required PersistenceQueue persistenceQueue,
    required EventBus eventBus,
    EventDispatcher? eventDispatcher,
    ImMetricsCollector? metrics,
  })  : _messageParser = messageParser,
        _presenceParser = presenceParser,
        _iqParser = iqParser,
        _registry = registry,
        _persistenceQueue = persistenceQueue,
        _eventBus = eventBus,
        _eventDispatcher = eventDispatcher,
        _metrics = metrics;

  /// 初始化协调器
  ///
  /// 设置内部流处理链，并处理缓冲区中的待处理消息
  void initialize() {
    if (_initialized) return;
    _initialized = true;

    _subscription = _stanzaController.stream
        .asyncMap(_processStanza)
        .listen(
          null, // 仅驱动流处理
          onError: (error, stackTrace) {
            // 理论上不会到这里，因为 _processStanza 内部有 try-catch
            // 但作为防御性编程，记录逃逸的错误
            imLogError('stream error: $error', tag: 'ReceiveCoordinator', error: error, stackTrace: stackTrace);
            _eventBus.emit(SystemError(
              source: 'ReceiveCoordinator.stream',
              error: error,
              stackTrace: stackTrace,
              severity: ErrorSeverity.error,
              recoverable: true,
            ));
          },
          onDone: () {
            imLogWarn('stream closed unexpectedly', tag: 'ReceiveCoordinator');
          },
          cancelOnError: false, // 发生错误后继续处理
        );

    // 处理初始化前缓冲的消息
    if (_pendingBuffer.isNotEmpty) {
      imLog('处理 ${_pendingBuffer.length} 条缓冲消息', tag: 'ReceiveCoordinator');
      for (final wrapper in _pendingBuffer) {
        _stanzaController.add(wrapper);
      }
      _pendingBuffer.clear();
    }
  }

  /// 处理 Message 类型的 Stanza
  ///
  /// 参数：
  /// - message: whixp Message 对象
  void ingestMessage(Message message) {
    imLog('ingestMessage: initialized=$_initialized, id=${message.id}, from=${message.from}', tag: 'ReceiveCoordinator');
    final wrapper = _StanzaWrapper.message(message);
    _ingest(wrapper);
  }

  /// 处理 Presence 类型的 Stanza
  ///
  /// 参数：
  /// - presence: whixp Presence 对象
  void ingestPresence(Presence presence) {
    final wrapper = _StanzaWrapper.presence(presence);
    _ingest(wrapper);
  }

  /// 处理 IQ 类型的 Stanza
  ///
  /// 参数：
  /// - iq: whixp IQ 对象
  void ingestIQ(IQ iq) {
    final wrapper = _StanzaWrapper.iq(iq);
    _ingest(wrapper);
  }

  /// 内部方法：处理或缓冲 stanza
  void _ingest(_StanzaWrapper wrapper) {
    if (_initialized) {
      _stanzaController.add(wrapper);
    } else {
      // 缓冲到初始化完成
      if (_pendingBuffer.length >= _maxPendingSize) {
        imLogWarn('缓冲区已满，丢弃最旧的 stanza', tag: 'ReceiveCoordinator');
        _pendingBuffer.removeAt(0);
      }
      _pendingBuffer.add(wrapper);
      imLog('缓冲 ${wrapper.type.name}（共 ${_pendingBuffer.length} 条）', tag: 'ReceiveCoordinator');
    }
  }

  // ===========================================================================
  // 入站处理方法
  // ===========================================================================

  /// 内部处理方法
  Future<void> _processStanza(_StanzaWrapper wrapper) async {
    // 🔧 P1 修复：dispose 后不再处理新消息，防止异常
    if (_isDisposed) return;

    final totalWatch = _metrics?.startOperation('message_inbound');

    // 🔍 MessageJourney: 追踪消息处理链路
    final stanzaId = wrapper.stanzaId ?? 'unknown';
    final journey = MessageJourney.receive(messageId: stanzaId);
    journey.step('ingest', data: {'type': wrapper.type.name});

    try {
      // 1. 解析
      journey.step('parse');
      final parsed = _parseStanza(wrapper);
      if (parsed == null) {
        journey.step('parse_failed');
        journey.crash(StateError('解析失败，parsed 为 null'));
        if (totalWatch != null) {
          _metrics!.endOperation('message_inbound', totalWatch, success: false);
        }
        return;
      }

      // 2. 处理
      journey.step('process');
      final result = _registry.process(parsed);
      if (result.isEmpty) {
        journey.step('process_empty');
        journey.arrive(); // 空结果不算错误，静默完成
        if (totalWatch != null) {
          _metrics!.endOperation('message_inbound', totalWatch);
        }
        return;
      }

      // 3. 持久化（非阻塞，批量处理）
      if (result.actions.isNotEmpty) {
        journey.step('persist', data: {'actions': result.actions.length});
        _persistenceQueue.enqueueAsync(result.actions);
      }

      // 4. 发送事件（使用 EventDispatcher 精准分发）
      if (result.events.isNotEmpty) {
        journey.step('emit', data: {'events': result.events.length});
        if (_eventDispatcher != null) {
          // v19: 使用 EventDispatcher 精准分发
          // - 瞬态事件 → TransientStateManager (ValueNotifier)
          // - 控制信号 → EventBus 广播
          // - 持久化相关 → 跳过（UI 监听 DB Stream）
          _eventDispatcher.dispatchAll(result.events);
        } else {
          // 兼容模式：直接使用 EventBus 广播
          _eventBus.emitAll(result.events);
        }
      }

      // 埋点成功
      if (totalWatch != null) {
        _metrics!.endOperation('message_inbound', totalWatch);
      }

      // ✅ 正常完成 - Journey 静默
      journey.arrive();

      // 保留最终结果日志
      imLogSuccess(
        '${wrapper.type.name} 处理完成 → ${result.events.length} events, ${result.actions.length} actions',
        tag: 'ReceiveCoordinator',
      );
    } catch (e, stack) {
      // 🔍 MessageJourney: 输出完整链路
      journey.crash(e, stack);

      // 埋点失败
      if (totalWatch != null) {
        _metrics!.endOperation(
          'message_inbound',
          totalWatch,
          success: false,
          errorType: e.runtimeType.toString(),
        );
      }

      // 发送错误事件
      _eventBus.emit(SystemError(
        source: 'ReceiveCoordinator',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.error,
        recoverable: true,
      ));
    }
  }

  /// 解析 Stanza
  ParsedXmppStanza? _parseStanza(_StanzaWrapper wrapper) {
    try {
      switch (wrapper.type) {
        case _StanzaType.message:
          return _messageParser.parse(wrapper.message!);
        case _StanzaType.presence:
          return _presenceParser.parse(wrapper.presence!);
        case _StanzaType.iq:
          return _iqParser.parse(wrapper.iq!);
      }
    } catch (e, stack) {
      imLogWarn('parse error: $e', tag: 'ReceiveCoordinator');

      // 发送解析错误事件（警告级别，因为可以跳过继续处理其他消息）
      _eventBus.emit(SystemError(
        source: 'ReceiveCoordinator.parse',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      return null;
    }
  }

  /// 等待所有待处理的操作完成
  ///
  /// 用于测试和关闭应用
  Future<void> flush() async {
    await _persistenceQueue.flush();
  }

  /// 是否已初始化
  bool get isInitialized => _initialized;

  /// 关闭协调器
  ///
  /// 🔧 P1 修复：设置 _isDisposed 标志，防止 dispose 后继续操作
  /// 释放资源
  void dispose() {
    _isDisposed = true;
    _subscription?.cancel();
    _stanzaController.close();
    _pendingBuffer.clear();
    _initialized = false;
  }
}

/// Stanza 类型
enum _StanzaType {
  message,
  presence,
  iq,
}

/// Stanza 包装器
///
/// 用于内部流处理，存储 whixp stanza 对象
class _StanzaWrapper {
  final _StanzaType type;
  final Message? message;
  final Presence? presence;
  final IQ? iq;

  _StanzaWrapper._({
    required this.type,
    this.message,
    this.presence,
    this.iq,
  });

  /// 创建 Message 包装器
  factory _StanzaWrapper.message(Message message) {
    return _StanzaWrapper._(type: _StanzaType.message, message: message);
  }

  /// 创建 Presence 包装器
  factory _StanzaWrapper.presence(Presence presence) {
    return _StanzaWrapper._(type: _StanzaType.presence, presence: presence);
  }

  /// 创建 IQ 包装器
  factory _StanzaWrapper.iq(IQ iq) {
    return _StanzaWrapper._(type: _StanzaType.iq, iq: iq);
  }

  /// 获取 Stanza ID（用于 MessageJourney 追踪）
  String? get stanzaId {
    return switch (type) {
      _StanzaType.message => message?.id,
      _StanzaType.presence => presence?.id,
      _StanzaType.iq => iq?.id,
    };
  }
}
