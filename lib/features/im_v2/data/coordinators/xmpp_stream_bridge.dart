/// XMPP 流桥接器
///
/// 职责：
/// - 订阅 XmppConnection 的 onMessage/onPresence/onIQ 事件流
/// - 将 whixp Stanza 对象路由到 ReceiveCoordinator 的 ingest 方法
/// - 管理订阅生命周期
///
/// 使用示例：
/// ```dart
/// // 在应用启动或连接建立后，确保桥接器被初始化
/// ref.read(xmppStreamBridgeProvider);
/// ```
library;

import 'dart:async';

import 'package:whixp/whixp.dart' show Message, Presence, IQ, MucUserX;

import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'receive_coordinator.dart';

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
  /// - coordinator: 接收协调器
  factory XmppStreamBridge.connect({
    required Stream<Message> onMessage,
    required Stream<Presence> onPresence,
    required Stream<IQ> onIQ,
    required ReceiveCoordinator coordinator,
  }) {
    imLog('正在订阅 XMPP 事件流...', tag: 'XmppStreamBridge');

    final messageSubscription = onMessage.listen((message) {
      imLog('收到 Message (from: ${message.from}, id: ${message.id}), 转发给 ReceiveCoordinator', tag: 'XmppStreamBridge');
      coordinator.ingestMessage(message);
    });

    final presenceSubscription = onPresence.listen((presence) {
      // 🔍 调试：详细输出 MUC Presence 信息
      final from = presence.from?.toString() ?? '';
      final isMucLike = from.contains('/') && from.contains('@conference');

      if (isMucLike) {
        final mucUserX = presence.get<MucUserX>();
        if (mucUserX != null) {
          imLog(
            '🏠 MUC Presence 收到: from=$from, '
            'itemsCount=${mucUserX.items.length}, '
            'statusCodes=${mucUserX.statusCodes}, '
            'role=${mucUserX.role?.name}, '
            'affiliation=${mucUserX.affiliation?.name}, '
            'payloads=${presence.payloads.map((p) => p.runtimeType).toList()}',
            tag: 'XmppStreamBridge',
          );
        } else {
          imLogWarn(
            '⚠️ MUC-like Presence 但无 MucUserX: from=$from, '
            'payloads=${presence.payloads.map((p) => p.runtimeType).toList()}',
            tag: 'XmppStreamBridge',
          );
        }
      } else {
        imLog('收到 Presence (from: $from)', tag: 'XmppStreamBridge');
      }

      coordinator.ingestPresence(presence);
    });

    final iqSubscription = onIQ.listen((iq) {
      imLog('收到 IQ', tag: 'XmppStreamBridge');
      coordinator.ingestIQ(iq);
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
