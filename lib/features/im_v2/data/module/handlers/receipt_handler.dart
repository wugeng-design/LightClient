/// 回执处理器
///
/// 职责：
/// - 监听 ReceiptRequested 事件
/// - 根据配置自动发送送达回执 (XEP-0184)
///
/// 使用示例：
/// ```dart
/// // 在应用启动或连接建立后，确保回执处理器被初始化
/// ref.read(receiptHandlerProvider);
/// ```
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/data/protocol/serializers/message_serializer.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

import '../../features/messaging/senders/sender_types.dart';

/// 回执处理器
///
/// 监听 ReceiptRequested 事件，自动发送送达回执
///
/// 安全特性：
/// - 构造时绑定 userBareJid，用于日志追踪
/// - dispose 后不再处理事件，防止用户切换后的竞态问题
class ReceiptHandler {
  final EventBus _eventBus;
  final MessageSerializer _serializer;
  final SendStanzaCallback _send;
  final ImConfig _config;

  /// 当前绑定的用户 bare JID（用于日志标识和防护）
  final String _boundUserBareJid;

  /// 是否已销毁
  bool _disposed = false;

  StreamSubscription<ReceiptRequested>? _subscription;

  ReceiptHandler({
    required EventBus eventBus,
    required MessageSerializer serializer,
    required SendStanzaCallback send,
    required ImConfig config,
    required String userBareJid,
  })  : _eventBus = eventBus,
        _serializer = serializer,
        _send = send,
        _config = config,
        _boundUserBareJid = userBareJid;

  /// 启动回执处理
  ///
  /// 订阅 ReceiptRequested 事件流
  void start() {
    if (_disposed) {
      imLogError('已销毁，无法启动 (user=$_boundUserBareJid)', tag: 'ReceiptHandler');
      if (kDebugMode) {
        throw StateError('ReceiptHandler 已销毁，无法启动');
      }
      return;
    }

    if (_subscription != null) {
      imLogWarn('已经在运行 (user=$_boundUserBareJid)', tag: 'ReceiptHandler');
      return;
    }

    _subscription = _eventBus.on<ReceiptRequested>().listen(_handleReceiptRequested);
    imLogSuccess('已启动 (user=$_boundUserBareJid, autoSendReceipt=${_config.autoSendReceipt})', tag: 'ReceiptHandler');
  }

  /// 处理回执请求事件
  Future<void> _handleReceiptRequested(ReceiptRequested event) async {
    // 安全检查：是否已销毁
    if (_disposed) {
      imLogError(
        '收到事件但已销毁，忽略 (user=$_boundUserBareJid, msg=${event.messageId})',
        tag: 'ReceiptHandler',
      );
      if (kDebugMode) {
        throw StateError('ReceiptHandler 已销毁但仍收到事件: ${event.messageId}');
      }
      return;
    }

    // 检查配置是否启用自动发送回执
    if (!_config.autoSendReceipt) {
      imLog('自动回执已禁用，跳过 ${event.messageId}', tag: 'ReceiptHandler');
      return;
    }

    try {
      // 检测是否是群聊消息（MUC）
      // 群聊消息的 toJid 格式: room@conference.server/nickname
      final isMucMessage = _isMucFullJid(event.toJid);

      String targetJid;
      String? messageType;

      if (isMucMessage) {
        // 群聊消息：回执发送到群聊房间的 bareJid，type=groupchat
        targetJid = _extractMucBareJid(event.toJid);
        messageType = 'groupchat';
        imLog('群聊回执，目标转换 ${event.toJid} → $targetJid', tag: 'ReceiptHandler');
      } else {
        // 单聊消息：回执发送到原发送者
        targetJid = event.toJid;
        messageType = null; // 使用默认 type
      }

      // 序列化送达回执
      final stanza = _serializer.serializeDeliveryReceipt(
        event.messageId,
        targetJid,
        type: messageType,
      );

      // 发送回执
      await _send(stanza);

      imLogSuccess('已发送送达回执 → $targetJid (msg: ${event.messageId}, type: ${messageType ?? 'chat'})', tag: 'ReceiptHandler');
    } catch (e) {
      imLogError('发送回执失败', tag: 'ReceiptHandler', error: e);
    }
  }

  /// 判断 JID 是否是群聊成员的 fullJid
  ///
  /// 格式: room@conference.server/nickname
  bool _isMucFullJid(String fullJid) {
    // 检查是否包含 conference 子域名且有资源部分（/nickname）
    return fullJid.contains('@conference.') && fullJid.contains('/');
  }

  /// 从群聊成员的 fullJid 提取房间的 bareJid
  ///
  /// room@conference.server/nickname → room@conference.server
  String _extractMucBareJid(String fullJid) {
    final slashIndex = fullJid.indexOf('/');
    if (slashIndex > 0) {
      return fullJid.substring(0, slashIndex);
    }
    return fullJid;
  }

  /// 停止回执处理
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    imLog('已停止 (user=$_boundUserBareJid)', tag: 'ReceiptHandler');
  }
}
