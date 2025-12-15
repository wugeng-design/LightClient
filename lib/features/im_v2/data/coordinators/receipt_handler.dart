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

import 'package:arise_edx/features/im_v2/core/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/data/outbound/message_serializer.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

import 'senders/sender_types.dart';

/// 回执处理器
///
/// 监听 ReceiptRequested 事件，自动发送送达回执
class ReceiptHandler {
  final EventBus _eventBus;
  final MessageSerializer _serializer;
  final SendStanzaCallback _send;
  final ImConfig _config;

  StreamSubscription<ReceiptRequested>? _subscription;

  ReceiptHandler({
    required EventBus eventBus,
    required MessageSerializer serializer,
    required SendStanzaCallback send,
    required ImConfig config,
  })  : _eventBus = eventBus,
        _serializer = serializer,
        _send = send,
        _config = config;

  /// 启动回执处理
  ///
  /// 订阅 ReceiptRequested 事件流
  void start() {
    if (_subscription != null) {
      imLogWarn('已经在运行', tag: 'ReceiptHandler');
      return;
    }

    _subscription = _eventBus.on<ReceiptRequested>().listen(_handleReceiptRequested);
    imLogSuccess('已启动，autoSendReceipt=${_config.autoSendReceipt}', tag: 'ReceiptHandler');
  }

  /// 处理回执请求事件
  Future<void> _handleReceiptRequested(ReceiptRequested event) async {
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
    _subscription?.cancel();
    _subscription = null;
    imLog('已停止', tag: 'ReceiptHandler');
  }
}
