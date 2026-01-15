/// XMPP 流桥接器
///
/// 职责：
/// - 订阅 XmppConnection 的 onMessage/onPresence/onIQ 事件流
/// - 将 whixp Stanza 对象路由到对应的 Receiver
/// - 管理订阅生命周期
///
/// v20 重构：
/// - 移除 ReceiveCoordinator 依赖
/// - 直接使用三个独立的 Receiver（MessageReceiver, PresenceReceiver, IQReceiver）
///
/// 架构位置：
/// ```
/// XmppConnection
///   ├─ onMessage → XmppStreamBridge → MessageReceiver.handle()
///   ├─ onPresence → XmppStreamBridge → PresenceReceiver.handle()
///   └─ onIQ → XmppStreamBridge → IQReceiver.handle()
/// ```
library;

import 'dart:async';

import 'package:whixp/whixp.dart' show Message, Presence, IQ, MucUserX;

import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/message_receiver.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/presence_receiver.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/iq_receiver.dart';

/// XMPP 流桥接器
class XmppStreamBridge {
  final StreamSubscription<Message>? _messageSubscription;
  final StreamSubscription<Presence>? _presenceSubscription;
  final StreamSubscription<IQ>? _iqSubscription;

  XmppStreamBridge._({
    StreamSubscription<Message>? messageSubscription,
    StreamSubscription<Presence>? presenceSubscription,
    StreamSubscription<IQ>? iqSubscription,
  })  : _messageSubscription = messageSubscription,
        _presenceSubscription = presenceSubscription,
        _iqSubscription = iqSubscription;

  /// 创建并启动桥接
  ///
  /// 参数：
  /// - onMessage: whixp Message 流
  /// - onPresence: whixp Presence 流
  /// - onIQ: whixp IQ 流
  /// - messageReceiver: 消息接收器
  /// - presenceReceiver: 在线状态接收器
  /// - iqReceiver: IQ 查询接收器
  factory XmppStreamBridge.connect({
    required Stream<Message> onMessage,
    required Stream<Presence> onPresence,
    required Stream<IQ> onIQ,
    required MessageReceiver messageReceiver,
    required PresenceReceiver presenceReceiver,
    required IQReceiver iqReceiver,
  }) {
    imLog('正在订阅 XMPP 事件流...', tag: 'XmppStreamBridge');

    final messageSubscription = onMessage.listen((message) {
      messageReceiver.handle(message);
    });

    final presenceSubscription = onPresence.listen((presence) {
      // 只在异常情况下打印 WARN（排除 error presence）
      final from = presence.from?.toString() ?? '';
      final type = presence.type;
      final isMucLike = from.contains('/') && from.contains('@conference');
      if (isMucLike && type != 'error') {
        final mucUserX = presence.get<MucUserX>();
        if (mucUserX == null) {
          imLogWarn(
            '⚠️ MUC Presence 但无 MucUserX: from=$from',
            tag: 'XmppStreamBridge',
          );
        }
      }

      presenceReceiver.handle(presence);
    });

    final iqSubscription = onIQ.listen((iq) {
      iqReceiver.handle(iq);
    });

    imLogSuccess('事件流订阅已建立（等待 XMPP 连接）', tag: 'XmppStreamBridge');

    return XmppStreamBridge._(
      messageSubscription: messageSubscription,
      presenceSubscription: presenceSubscription,
      iqSubscription: iqSubscription,
    );
  }

  /// 释放资源
  void dispose() {
    imLog('正在断开连接...', tag: 'XmppStreamBridge');
    _messageSubscription?.cancel();
    _presenceSubscription?.cancel();
    _iqSubscription?.cancel();
    imLogSuccess('连接已断开', tag: 'XmppStreamBridge');
  }
}
