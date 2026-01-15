/// 房间发送器
///
/// 职责：处理 MUC (Multi-User Chat) 群聊操作
/// - joinRoom: 加入群聊
/// - leaveRoom: 离开群聊
/// - inviteToRoom: 邀请成员
/// - kickFromRoom: 踢出成员
/// - destroyRoom: 销毁群聊
/// - queryAffiliations: 查询成员列表
///
/// XEP-0045: Multi-User Chat
library;

import 'package:whixp/whixp.dart' show MucAffiliation;
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/data/protocol/serializers/message_serializer.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

import 'sender_types.dart';

/// 房间发送器
///
/// 处理 MUC 群聊相关操作
class RoomSender {
  final MessageSerializer _serializer;
  final SendStanzaCallback _send;
  final EventBus _eventBus;
  final ImMetricsCollector? _metrics;

  RoomSender({
    required MessageSerializer serializer,
    required SendStanzaCallback send,
    required EventBus eventBus,
    ImMetricsCollector? metrics,
  })  : _serializer = serializer,
        _send = send,
        _eventBus = eventBus,
        _metrics = metrics;

  /// 加入群聊
  ///
  /// [maxHistoryStanzas]: 请求的历史消息数量（null 表示服务器默认）
  /// [password]: 密码保护房间的密码
  Future<void> join(
    String roomJid,
    String nickname, {
    int? maxHistoryStanzas,
    String? password,
  }) async {
    // 🔍 DEBUG: 打印即将使用的 occupant JID
    final occupantJid = '$roomJid/$nickname';
    imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: 'MUC-JOIN');
    imLog('🚪 发送 MUC Join Presence', tag: 'MUC-JOIN');
    imLog('   roomJid: $roomJid', tag: 'MUC-JOIN');
    imLog('   nickname: $nickname', tag: 'MUC-JOIN');
    imLog('   → occupantJid: $occupantJid', tag: 'MUC-JOIN');
    imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: 'MUC-JOIN');

    try {
      final stanza = _serializer.serializeJoinRoom(
        roomJid,
        nickname,
        maxHistoryStanzas: maxHistoryStanzas,
        password: password,
      );

      await _send(stanza);
      imLog('✅ 加入群聊成功: $occupantJid', tag: 'MUC');
    } catch (e, stack) {
      imLogError('❌ 加入群聊失败: $occupantJid', tag: 'MUC', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.join',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }

  /// 离开群聊
  Future<void> leave(String roomJid, String nickname) async {
    // 🔍 DEBUG: 打印即将使用的 occupant JID
    final occupantJid = '$roomJid/$nickname';
    imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: 'MUC-LEAVE');
    imLog('🚶 发送 MUC Leave Presence', tag: 'MUC-LEAVE');
    imLog('   roomJid: $roomJid', tag: 'MUC-LEAVE');
    imLog('   nickname: $nickname', tag: 'MUC-LEAVE');
    imLog('   → occupantJid: $occupantJid', tag: 'MUC-LEAVE');
    imLog('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━', tag: 'MUC-LEAVE');

    try {
      final stanza = _serializer.serializeLeaveRoom(roomJid, nickname);
      await _send(stanza);
      imLog('✅ 离开群聊成功: $occupantJid', tag: 'MUC');
    } catch (e) {
      imLogWarn('❌ 离开群聊失败: $occupantJid - $e', tag: 'MUC');
      // 离开群聊失败不抛出异常
    }
  }

  /// 邀请成员加入群聊
  ///
  /// XEP-0045: MUC Mediated Invitation
  Future<void> invite(
    String roomJid,
    String inviteeJid, {
    String? reason,
  }) async {
    try {
      final stanza = _serializer.serializeInviteToRoom(roomJid, inviteeJid, reason: reason);
      await _send(stanza);
      imLog('邀请成员: $inviteeJid → $roomJid', tag: 'MUC');
    } catch (e, stack) {
      imLogError('邀请成员失败: $inviteeJid', tag: 'MUC', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.invite',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }

  /// 踢出群聊成员
  ///
  /// XEP-0045: MUC Kicking (role=none)
  Future<void> kick(
    String roomJid,
    String nickname, {
    String? reason,
  }) async {
    try {
      final stanza = _serializer.serializeKickFromRoom(roomJid, nickname, reason: reason);
      await _send(stanza);
      imLog('踢出成员: $nickname from $roomJid', tag: 'MUC');
    } catch (e, stack) {
      imLogError('踢出成员失败: $nickname', tag: 'MUC', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.kick',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }

  /// 销毁群聊（解散群）
  ///
  /// XEP-0045: MUC Destroying a Room
  /// 仅群主可执行此操作
  Future<void> destroy(String roomJid, {String? reason}) async {
    final watch = _metrics?.startOperation('outbound_destroy_room');

    try {
      final stanza = _serializer.serializeDestroyRoom(roomJid, reason: reason);
      await _send(stanza);

      if (watch != null) {
        _metrics!.endOperation('outbound_destroy_room', watch);
      }
      imLogSuccess('销毁群聊: $roomJid', tag: 'MUC');
    } catch (e, stack) {
      if (watch != null) {
        _metrics!.endOperation(
          'outbound_destroy_room',
          watch,
          success: false,
          errorType: e.runtimeType.toString(),
        );
      }
      imLogError('销毁群聊失败: $roomJid', tag: 'MUC', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.destroy',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }

  /// 设置群主题/公告
  ///
  /// XEP-0045: MUC Changing Subject
  /// 仅管理员及以上可执行此操作
  Future<void> setSubject(String roomJid, String subject) async {
    try {
      final stanza = _serializer.serializeSetSubject(roomJid, subject);
      await _send(stanza);
      imLog('设置群主题: $roomJid', tag: 'MUC');
    } catch (e, stack) {
      imLogError('设置群主题失败: $roomJid', tag: 'MUC', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.setSubject',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }

  /// 查询群成员 affiliations
  ///
  /// XEP-0045: MUC Admin Query
  /// 仅管理员及以上可执行此操作
  ///
  /// [affiliation]: 要查询的 affiliation 类型（owner, admin, member, outcast）
  Future<void> queryAffiliations(
    String roomJid,
    MucAffiliation affiliation,
  ) async {
    try {
      final stanza = _serializer.serializeQueryAffiliations(roomJid, affiliation);
      await _send(stanza);
      imLog('查询 affiliations: $roomJid (${affiliation.value})', tag: 'MUC');
    } catch (e, stack) {
      imLogError('查询 affiliations 失败: $roomJid', tag: 'MUC', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.queryAffiliations',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }

  /// 设置成员 affiliation
  ///
  /// XEP-0045: MUC Admin - Modifying Affiliation
  /// - owner 可以设置任何 affiliation
  /// - admin 只能设置 member/none/outcast，且不能操作 owner/admin
  ///
  /// [roomJid]: 群聊 JID
  /// [memberJid]: 成员的 bare JID
  /// [affiliation]: 新的 affiliation
  /// [reason]: 可选的原因说明
  Future<void> setAffiliation(
    String roomJid,
    String memberJid,
    MucAffiliation affiliation, {
    String? reason,
  }) async {
    try {
      final stanza = _serializer.serializeSetAffiliation(
        roomJid,
        memberJid,
        affiliation,
        reason: reason,
      );
      await _send(stanza);
      imLog('设置 affiliation: $memberJid → ${affiliation.value} in $roomJid', tag: 'MUC');
    } catch (e, stack) {
      imLogError('设置 affiliation 失败: $memberJid', tag: 'MUC', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.setAffiliation',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }

  /// 查询 disco#info
  ///
  /// XEP-0030: Service Discovery - Info Query
  /// 用于获取实体的详细信息，如群聊房间名称
  ///
  /// [targetJid]: 要查询的目标 JID（如群聊房间 JID）
  Future<void> queryDiscoInfo(String targetJid) async {
    try {
      final stanza = _serializer.serializeDiscoInfo(targetJid);
      await _send(stanza);
      imLog('查询 disco#info: $targetJid', tag: 'Disco');
    } catch (e, stack) {
      imLogError('查询 disco#info 失败: $targetJid', tag: 'Disco', error: e, stackTrace: stack);
      _eventBus.emit(SystemError(
        source: 'RoomSender.queryDiscoInfo',
        error: e,
        stackTrace: stack,
        severity: ErrorSeverity.warning,
        recoverable: true,
      ));
      rethrow;
    }
  }
}
