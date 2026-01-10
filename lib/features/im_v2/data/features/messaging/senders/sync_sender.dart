/// 同步发送器
///
/// 职责：处理无状态信号和数据同步请求
/// - 回执：sendReadReceipt, sendDeliveryReceipt
/// - 状态：sendChatState, sendPresence
/// - 同步：requestMamHistory
///
/// 这些操作不需要数据库状态追踪（除了 readReceipt 需要标记已读）
///
/// 设计说明：
/// - Roster 操作已拆分到 [RosterSender]
/// - Bookmarks 操作已拆分到 [BookmarksSender]
/// - MAM 操作使用 Serializer + send（whixp 未提供对应 Manager）
library;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/protocol/serializers/message_serializer.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

import 'sender_types.dart';

/// 同步发送器
///
/// 处理无状态信号和数据同步请求
class SyncSender {
  final PersistenceQueue _queue;
  final MessageSerializer _serializer;
  final SendStanzaCallback _send;
  final EventBus _eventBus;
  final ImMetricsCollector? _metrics;

  SyncSender({
    required PersistenceQueue queue,
    required MessageSerializer serializer,
    required SendStanzaCallback send,
    required EventBus eventBus,
    ImMetricsCollector? metrics,
  })  : _queue = queue,
        _serializer = serializer,
        _send = send,
        _eventBus = eventBus,
        _metrics = metrics;

  // ===========================================================================
  // 回执与状态
  // ===========================================================================

  /// 发送已读回执
  ///
  /// 标记消息为已读，并发送 displayed marker 到对方
  Future<void> sendReadReceipt(String messageId, String to, {String type = 'chat'}) async {
    try {
      // 1. 标记本地消息为已读
      await _queue.enqueue([MarkMessageAsRead(messageId)]);

      // 2. 序列化并发送
      final stanza = _serializer.serializeReadReceipt(messageId, to, type: type);
      await _send(stanza);

      imLog('已读回执 - $messageId', tag: 'SyncSender');
    } catch (e) {
      imLogWarn('已读回执失败 - $messageId: $e', tag: 'SyncSender');
      // 已读回执失败不抛出异常，不影响主流程
    }
  }

  /// 发送送达回执
  ///
  /// 通知对方消息已送达
  Future<void> sendDeliveryReceipt(String messageId, String to) async {
    try {
      final stanza = _serializer.serializeDeliveryReceipt(messageId, to);
      await _send(stanza);

      imLog('送达回执 - $messageId', tag: 'SyncSender');
    } catch (e) {
      imLogWarn('送达回执失败 - $messageId: $e', tag: 'SyncSender');
      // 送达回执失败不抛出异常
    }
  }

  /// 发送输入状态
  ///
  /// 通知对方正在输入/已暂停
  Future<void> sendChatState(String to, ChatState state, {String type = 'chat'}) async {
    try {
      final stanza = _serializer.serializeChatState(to, state, type: type);
      await _send(stanza);

      imLog('输入状态 - ${state.name} to $to', tag: 'SyncSender');
    } catch (e) {
      imLogWarn('输入状态失败 - $e', tag: 'SyncSender');
      // 输入状态失败不抛出异常
    }
  }

  /// 发送在线状态
  ///
  /// 更新自己的在线状态
  Future<void> sendPresence(ImPresence presence) async {
    try {
      final stanza = _serializer.serializePresence(presence);
      await _send(stanza);

      imLog('在线状态 - ${presence.show ?? "available"}', tag: 'SyncSender');
    } catch (e) {
      imLogWarn('在线状态失败 - $e', tag: 'SyncSender');
      // 在线状态失败不抛出异常
    }
  }

  // ===========================================================================
  // 数据同步请求 - MAM
  // ===========================================================================
  // TODO: 放在这里合适吗？上面是用户状态同步，这个是消息mam拉取，感觉不是很合适
  /// 请求单聊 MAM 历史消息
  ///
  /// 查询用户自己的 archive，使用 with 过滤对方 bareJid
  ///
  /// 时间过滤:
  /// - [before]: 结束时间（获取此时间之前的消息）
  /// - [after]: 开始时间（获取此时间之后的消息）
  ///
  /// RSM 分页:
  /// - [beforeId]: 获取此消息 ID 之前的消息（向后翻页，获取更旧的）
  ///   传空字符串 '' 表示从最新开始
  /// - [afterId]: 获取此消息 ID 之后的消息（向前翻页，获取更新的）
  Future<void> requestMamHistory({
    required String with_,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) async {
    final watch = _metrics?.startOperation('outbound_mam');

    try {
      final stanza = _serializer.serializeMamQuery(
        with_: with_,
        before: before,
        after: after,
        max: max,
        beforeId: beforeId,
        afterId: afterId,
        queryId: queryId,
      );

      await _send(stanza);

      if (watch != null) {
        _metrics!.endOperation('outbound_mam', watch);
      }

      imLog('MAM 查询 (单聊) - $with_', tag: 'SyncSender');
    } catch (e, stack) {
      if (watch != null) {
        _metrics!.endOperation(
          'outbound_mam',
          watch,
          success: false,
          errorType: e.runtimeType.toString(),
        );
      }

      imLogError('MAM 查询失败', tag: 'SyncSender', error: e, stackTrace: stack);

      _eventBus.emit(SystemError(
        source: 'SyncSender.requestMamHistory',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      rethrow;
    }
  }

  /// 请求群聊 (MUC) MAM 历史消息
  ///
  /// 查询群聊房间的 archive，IQ 发送到群聊房间的 bareJid
  ///
  /// [mucBareJid]: 群聊房间的 bareJid（如 room@conference.server.com）
  ///
  /// RSM 分页:
  /// - [beforeId]: 获取此消息 ID 之前的消息（向后翻页）
  ///   传空字符串 '' 表示从最新开始
  /// - [afterId]: 获取此消息 ID 之后的消息（向前翻页）
  Future<void> requestMucMamHistory({
    required String mucBareJid,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) async {
    final watch = _metrics?.startOperation('outbound_muc_mam');

    try {
      final stanza = _serializer.serializeMucMamQuery(
        mucBareJid: mucBareJid,
        before: before,
        after: after,
        max: max,
        beforeId: beforeId,
        afterId: afterId,
        queryId: queryId,
      );

      await _send(stanza);

      if (watch != null) {
        _metrics!.endOperation('outbound_muc_mam', watch);
      }

      imLog('MAM 查询 (群聊) - $mucBareJid', tag: 'SyncSender');
    } catch (e, stack) {
      if (watch != null) {
        _metrics!.endOperation(
          'outbound_muc_mam',
          watch,
          success: false,
          errorType: e.runtimeType.toString(),
        );
      }

      imLogError('MUC MAM 查询失败', tag: 'SyncSender', error: e, stackTrace: stack);

      _eventBus.emit(SystemError(
        source: 'SyncSender.requestMucMamHistory',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      rethrow;
    }
  }
  //TODO: 这些不应该在mam中被处理的吗？
  // ===========================================================================
  // MAM Metadata (Gap Detection)
  // ===========================================================================

  /// 请求单聊 MAM Metadata
  ///
  /// 用于 Gap Detection：获取服务器 archive 的最新 stanzaId
  Future<void> requestMamMetadata() async {
    try {
      final stanza = _serializer.serializeMamMetadataQuery();
      await _send(stanza);

      imLog('MAM Metadata 查询 (单聊)', tag: 'SyncSender');
    } catch (e, stack) {
      imLogError('MAM Metadata 查询失败', tag: 'SyncSender', error: e, stackTrace: stack);

      _eventBus.emit(SystemError(
        source: 'SyncSender.requestMamMetadata',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      rethrow;
    }
  }

  /// 请求群聊 (MUC) MAM Metadata
  ///
  /// 用于 Gap Detection：获取群聊 archive 的最新 stanzaId
  Future<void> requestMucMamMetadata({required String mucBareJid}) async {
    try {
      final stanza = _serializer.serializeMucMamMetadataQuery(
        mucBareJid: mucBareJid,
      );
      await _send(stanza);

      imLog('MAM Metadata 查询 (群聊) - $mucBareJid', tag: 'SyncSender');
    } catch (e, stack) {
      imLogError('MUC MAM Metadata 查询失败', tag: 'SyncSender', error: e, stackTrace: stack);

      _eventBus.emit(SystemError(
        source: 'SyncSender.requestMucMamMetadata',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));

      rethrow;
    }
  }
}
