/// 消息发送器
///
/// 职责：处理有状态消息的发送操作
/// - sendMessage: 发送新消息
/// - resendMessage: 重发失败消息
/// - editMessage: 编辑消息
/// - retractMessage: 撤回消息
///
/// 这些操作需要数据库状态追踪
///
/// 连接管理策略：
/// - 发送前：快速检查连接可用性（不发 ping）
/// - 发送失败：通知 ConnectionGuardian（由其决定是否重连）
/// - 不主动做 ping 或重连（交给 Guardian 统一管理）
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/message_journey.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/protocol/serializers/message_serializer.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/upload/cancellable_upload.dart';

import 'sender_types.dart';

/// 消息发送器
///
/// 处理需要数据库状态追踪的消息操作
class MessageSender {
  final PersistenceQueue _queue;
  final MessageSerializer _serializer;
  final SendStanzaCallback _send;
  final EventBus _eventBus;
  final ImConfig _config;
  final ImMetricsCollector? _metrics;

  /// 连接可用性检查（快速，不发网络请求）
  final IsConnectionAvailableCallback? _isConnectionAvailable;

  /// 发送失败通知（通知 Guardian 触发重连）
  final NotifySendFailureCallback? _notifySendFailure;

  MessageSender({
    required PersistenceQueue queue,
    required MessageSerializer serializer,
    required SendStanzaCallback send,
    required EventBus eventBus,
    required ImConfig config,
    ImMetricsCollector? metrics,
    IsConnectionAvailableCallback? isConnectionAvailable,
    NotifySendFailureCallback? notifySendFailure,
  })  : _queue = queue,
        _serializer = serializer,
        _send = send,
        _eventBus = eventBus,
        _config = config,
        _metrics = metrics,
        _isConnectionAvailable = isConnectionAvailable,
        _notifySendFailure = notifySendFailure;

  /// 发送聊天消息
  ///
  /// 流程：
  /// 1. 保存消息到数据库 (status=sending) - 乐观更新
  /// 2. 检查连接可用性（快速检查，不发 ping）
  /// 3. 序列化为 Stanza
  /// 4. 发送到 XMPP 服务器
  /// 5. 发送成功后更新状态为 sent
  /// 6. 如果发送失败或连接不可用，更新状态为 failed（可重试）
  Future<void> send(ImMessage message) async {
    final watch = _metrics?.startOperation('outbound_message');

    // 🔍 MessageJourney: 追踪发送链路
    final journey = MessageJourney.send(messageId: message.id);

    try {
      // 1. 保存到数据库 (status=sending) - 乐观更新，UI 立即显示
      journey.step('persist_sending');
      final sendingMessage = message.copyWith(status: MessageStatus.sending);
      await _queue.enqueue([SaveMessage(sendingMessage)]);

      imLog('保存消息 - ${message.id}', tag: 'MessageSender');

      // 2. 检查连接可用性（快速检查）
      journey.step('check_connection');
      if (!_checkConnectionAvailable(message.id)) {
        journey.step('connection_unavailable');
        await _queue.enqueue([
          UpdateMessageStatus(
            messageId: message.id,
            newStatus: MessageStatus.failed,
            errorMessage: '网络不可用，点击重试',
          ),
        ]);
        imLogWarn('连接不可用，消息暂存 - ${message.id}', tag: 'MessageSender');
        journey.arrive(); // 静默完成，不算错误
        if (watch != null) {
          _metrics!.endOperation('outbound_message', watch, success: false, errorType: 'connection_unavailable');
        }
        return;
      }

      // 3. 序列化为类型化 Stanza
      journey.step('serialize');
      final stanza = _serializer.serializeMessage(message, config: _config);

      // 4. 发送（带超时）
      journey.step('send_xmpp');
      await _sendWithTimeout(stanza, message.id);

      // 5. 发送成功，更新状态为 sent
      journey.step('persist_sent');
      await _queue.enqueue([
        UpdateMessageStatus(
          messageId: message.id,
          newStatus: MessageStatus.sent,
        ),
      ]);

      // 埋点成功
      if (watch != null) {
        _metrics!.endOperation('outbound_message', watch, bytes: message.body.length);
      }

      // ✅ 正常完成 - Journey 静默
      journey.arrive();

      imLogSuccess('发送成功 - ${message.id}', tag: 'MessageSender');
    } catch (e, stack) {
      // 🔍 MessageJourney: 输出完整链路
      journey.crash(e, stack);

      _handleError(
        operation: 'outbound_message',
        watch: watch,
        messageId: message.id,
        error: e,
        stack: stack,
        source: 'MessageSender.send',
      );
      rethrow;
    }
  }

  /// 重发失败的消息
  Future<void> resend(ImMessage message) async {
    final watch = _metrics?.startOperation('outbound_resend');

    try {
      // 1. 更新状态为 sending
      await _queue.enqueue([
        UpdateMessageStatus(
          messageId: message.id,
          newStatus: MessageStatus.sending,
        ),
      ]);

      imLog('重发消息 - ${message.id}', tag: 'MessageSender');

      // 2. 检查连接可用性（快速检查）
      // 连接不可用时静默失败，不崩溃
      if (!_checkConnectionAvailable(message.id)) {
        await _queue.enqueue([
          UpdateMessageStatus(
            messageId: message.id,
            newStatus: MessageStatus.failed,
            errorMessage: '网络不可用，点击重试',
          ),
        ]);
        imLogWarn('连接不可用，重发暂停 - ${message.id}', tag: 'MessageSender');
        if (watch != null) {
          _metrics!.endOperation('outbound_resend', watch, success: false, errorType: 'connection_unavailable');
        }
        return;
      }

      // 3. 序列化为类型化 Stanza
      final stanza = _serializer.serializeMessage(message, config: _config);

      // 4. 发送（带超时）
      await _sendWithTimeout(stanza, message.id);

      // 5. 发送成功，更新状态为 sent
      await _queue.enqueue([
        UpdateMessageStatus(
          messageId: message.id,
          newStatus: MessageStatus.sent,
        ),
      ]);

      if (watch != null) {
        _metrics!.endOperation('outbound_resend', watch, bytes: message.body.length);
      }

      imLogSuccess('重发成功 - ${message.id}', tag: 'MessageSender');
    } catch (e, stack) {
      _handleError(
        operation: 'outbound_resend',
        watch: watch,
        messageId: message.id,
        error: e,
        stack: stack,
        source: 'MessageSender.resend',
      );
      rethrow;
    }
  }

  /// 编辑消息 (XEP-0308: Last Message Correction)
  Future<void> edit({
    required ImMessage originalMessage,
    required String newBody,
  }) async {
    final watch = _metrics?.startOperation('outbound_edit');
    final editedAt = DateTime.now().toUtc();

    try {
      // 1. 更新本地消息内容
      await _queue.enqueue([
        UpdateMessageContent(
          messageId: originalMessage.id,
          newBody: newBody,
          editedAt: editedAt,
        ),
      ]);

      imLog('更新本地消息 - ${originalMessage.id}', tag: 'MessageSender');

      // 2. 创建编辑消息
      final editedMessage = originalMessage.copyWith(
        body: newBody,
        isEdited: true,
        originalMessageId: originalMessage.id,
        lastEditedAt: editedAt,
      );

      // 3. 序列化并发送
      final stanza = _serializer.serializeMessage(editedMessage, config: _config);
      await _sendWithTimeout(stanza, 'edit-${originalMessage.id}');

      if (watch != null) {
        _metrics!.endOperation('outbound_edit', watch);
      }

      imLogSuccess('编辑发送成功 - ${originalMessage.id}', tag: 'MessageSender');
    } catch (e, stack) {
      if (watch != null) {
        _metrics!.endOperation(
          'outbound_edit',
          watch,
          success: false,
          errorType: e.runtimeType.toString(),
        );
      }

      imLogError('编辑发送失败 - ${originalMessage.id}', tag: 'MessageSender', error: e, stackTrace: stack);

      _eventBus.emit(SystemError(
        source: 'MessageSender.edit',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      rethrow;
    }
  }

  /// 撤回消息
  Future<void> retract(String messageId, String to, String type) async {
    final watch = _metrics?.startOperation('outbound_retract');

    try {
      // 1. 取消正在进行的上传任务（如果有）
      // 消息发送中时撤回，需要中断上传，避免浪费流量
      final cancelled = UploadCancellationManager.instance.cancelTask(messageId);
      if (cancelled) {
        imLog('撤回时取消了上传任务 - $messageId', tag: 'MessageSender');
      }

      // 2. 标记本地消息为已撤回
      await _queue.enqueue([RetractMessage(messageId)]);

      // 3. 序列化撤回指令
      final stanza = _serializer.serializeRetraction(messageId, to, type);

      // 4. 发送
      await _sendWithTimeout(stanza, 'retract-$messageId');

      if (watch != null) {
        _metrics!.endOperation('outbound_retract', watch);
      }

      imLogSuccess('撤回成功 - $messageId', tag: 'MessageSender');
    } catch (e, stack) {
      if (watch != null) {
        _metrics!.endOperation(
          'outbound_retract',
          watch,
          success: false,
          errorType: e.runtimeType.toString(),
        );
      }

      imLogError('撤回失败 - $messageId', tag: 'MessageSender', error: e, stackTrace: stack);

      _eventBus.emit(SystemError(
        source: 'MessageSender.retract',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      rethrow;
    }
  }

  // ===========================================================================
  // 私有辅助方法
  // ===========================================================================

  /// 检查连接可用性
  ///
  /// 发送前快速检查连接状态（不发网络请求）
  /// 返回 true 表示可用，false 表示不可用
  ///
  /// 如果没有提供检查回调，则默认可用（向后兼容）
  bool _checkConnectionAvailable(String operationId) {
    final isConnectionAvailable = _isConnectionAvailable;

    // 没有配置连接回调，默认可用
    if (isConnectionAvailable == null) {
      return true;
    }

    final available = isConnectionAvailable();
    if (!available) {
      imLogWarn('连接不可用 - $operationId', tag: 'MessageSender');
    } else {
      imLog('连接可用 - $operationId', tag: 'MessageSender');
    }
    return available;
  }

  /// 带超时发送
  Future<void> _sendWithTimeout(Stanza stanza, String operationId) async {
    await _send(stanza).timeout(
      Duration(seconds: _config.messageSendTimeoutSec),
      onTimeout: () {
        throw TimeoutException(
          '发送超时: $operationId',
          Duration(seconds: _config.messageSendTimeoutSec),
        );
      },
    );
  }

  /// 统一错误处理
  void _handleError({
    required String operation,
    required Stopwatch? watch,
    required String messageId,
    required Object error,
    required StackTrace stack,
    required String source,
  }) {
    if (watch != null) {
      _metrics!.endOperation(
        operation,
        watch,
        success: false,
        errorType: error.runtimeType.toString(),
      );
    }

    imLogError('$source 失败 - $messageId', tag: 'MessageSender', error: error, stackTrace: stack);

    // 通知 Guardian 发送失败（触发重连）
    _notifySendFailure?.call(error);

    // 更新状态为 failed
    _queue.enqueue([
      UpdateMessageStatus(
        messageId: messageId,
        newStatus: MessageStatus.failed,
        errorMessage: error.toString(),
      ),
    ]);

    _eventBus.emit(SystemError(
      source: source,
      error: error,
      stackTrace: stack,
      severity: error is TimeoutException ? ErrorSeverity.warning : ErrorSeverity.error,
      recoverable: true,
    ));
  }
}
