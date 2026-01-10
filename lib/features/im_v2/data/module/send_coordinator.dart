/// 发送协调器 (Send Coordinator)
///
/// 职责：
/// - 编排出站消息流程
/// - 作为门面委托给专门的 Sender 类
///
/// 架构位置：
/// ```
/// UseCase → MessageRepository → SendCoordinator.sendMessage()
///                                       ↓
///                  ┌─────────────┬──────┼──────┬─────────────┐
///                  ↓             ↓      ↓      ↓             ↓
///            MessageSender  RoomSender SyncSender RosterSender BookmarksSender
///                  ↓             ↓      ↓      ↓             ↓
///               Queue      Serializer  ...   Manager       Manager
/// ```
///
/// 历史说明：
/// - 原名 OutboundPipeline (Phase 11)
/// - 重命名为 SendCoordinator (Phase R1)
/// - 拆分为 Sender 子类 (Phase R2) 降低文件复杂度
/// - Roster/Bookmarks 独立为单独 Sender (Phase R3)
library;

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/protocol/serializers/message_serializer.dart';
import 'package:whixp/whixp.dart' show ConferenceBookmark, MucAffiliation;

import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

import '../features/messaging/senders/message_sender.dart';
import '../features/messaging/senders/room_sender.dart';
import '../features/messaging/senders/sync_sender.dart';
import '../features/messaging/senders/roster_sender.dart';
import '../features/messaging/senders/bookmarks_sender.dart';
import '../features/messaging/senders/sender_types.dart';

// 重新导出类型供外部使用
export '../features/messaging/senders/sender_types.dart'
    show SendStanzaCallback, IsConnectionAvailableCallback, NotifySendFailureCallback;

/// 发送协调器
///
/// 作为门面（Facade）统一对外接口，内部委托给专门的 Sender
class SendCoordinator {
  final MessageSender _messageSender;
  final RoomSender _roomSender;
  final SyncSender _syncSender;
  final RosterSender _rosterSender;
  final BookmarksSender _bookmarksSender;

  /// 构造函数
  ///
  /// 创建内部 Sender 实例
  ///
  /// 连接管理回调（可选，由 ConnectionGuardian 提供）：
  /// - [isConnectionAvailable]: 快速检查连接可用性（不发 ping）
  /// - [notifySendFailure]: 发送失败时通知（触发重连）
  SendCoordinator({
    required PersistenceQueue queue,
    required MessageSerializer serializer,
    required SendStanzaCallback send,
    required EventBus eventBus,
    required ImConfig config,
    ImMetricsCollector? metrics,
    IsConnectionAvailableCallback? isConnectionAvailable,
    NotifySendFailureCallback? notifySendFailure,
  })  : _messageSender = MessageSender(
          queue: queue,
          serializer: serializer,
          send: send,
          eventBus: eventBus,
          config: config,
          metrics: metrics,
          isConnectionAvailable: isConnectionAvailable,
          notifySendFailure: notifySendFailure,
        ),
        _roomSender = RoomSender(
          serializer: serializer,
          send: send,
          eventBus: eventBus,
          metrics: metrics,
        ),
        _syncSender = SyncSender(
          queue: queue,
          serializer: serializer,
          send: send,
          eventBus: eventBus,
          metrics: metrics,
        ),
        _rosterSender = RosterSender(
          eventBus: eventBus,
          metrics: metrics,
        ),
        _bookmarksSender = BookmarksSender(
          eventBus: eventBus,
          metrics: metrics,
        );

  // ===========================================================================
  // Type A: 有状态消息 (需要 DB 追踪) - 委托给 MessageSender
  // ===========================================================================

  /// 发送聊天消息
  Future<void> sendMessage(ImMessage message) => _messageSender.send(message);

  /// 重发失败的消息
  Future<void> resendMessage(ImMessage message) => _messageSender.resend(message);

  /// 编辑消息 (XEP-0308)
  Future<void> editMessage({
    required ImMessage originalMessage,
    required String newBody,
  }) =>
      _messageSender.edit(originalMessage: originalMessage, newBody: newBody);

  /// 撤回消息
  Future<void> retractMessage(String messageId, String to, String type) =>
      _messageSender.retract(messageId, to, type);

  // ===========================================================================
  // Type B: 无状态信号 - 委托给 SyncSender
  // ===========================================================================

  /// 发送已读回执
  Future<void> sendReadReceipt(String messageId, String to, {String type = 'chat'}) =>
      _syncSender.sendReadReceipt(messageId, to, type: type);

  /// 发送送达回执
  Future<void> sendDeliveryReceipt(String messageId, String to) =>
      _syncSender.sendDeliveryReceipt(messageId, to);

  /// 发送输入状态
  Future<void> sendChatState(String to, ChatState state, {String type = 'chat'}) =>
      _syncSender.sendChatState(to, state, type: type);

  /// 发送在线状态
  Future<void> sendPresence(ImPresence presence) => _syncSender.sendPresence(presence);

  // ===========================================================================
  // MUC 操作 - 委托给 RoomSender
  // ===========================================================================

  /// 加入群聊
  Future<void> joinRoom(
    String roomJid,
    String nickname, {
    int? maxHistoryStanzas,
    String? password,
  }) =>
      _roomSender.join(
        roomJid,
        nickname,
        maxHistoryStanzas: maxHistoryStanzas,
        password: password,
      );

  /// 离开群聊
  Future<void> leaveRoom(String roomJid, String nickname) =>
      _roomSender.leave(roomJid, nickname);

  /// 邀请成员加入群聊
  Future<void> inviteToRoom(
    String roomJid,
    String inviteeJid, {
    String? reason,
  }) =>
      _roomSender.invite(roomJid, inviteeJid, reason: reason);

  /// 踢出群聊成员
  Future<void> kickFromRoom(
    String roomJid,
    String nickname, {
    String? reason,
  }) =>
      _roomSender.kick(roomJid, nickname, reason: reason);

  /// 销毁群聊
  Future<void> destroyRoom(String roomJid, {String? reason}) =>
      _roomSender.destroy(roomJid, reason: reason);

  /// 设置群主题/公告
  Future<void> setRoomSubject(String roomJid, String subject) =>
      _roomSender.setSubject(roomJid, subject);

  /// 查询群成员 affiliations
  ///
  /// XEP-0045: 仅 admin/owner 可执行此操作
  /// [affiliation]: 要查询的 affiliation 类型
  Future<void> queryRoomAffiliations(
    String roomJid,
    MucAffiliation affiliation,
  ) =>
      _roomSender.queryAffiliations(roomJid, affiliation);

  /// 查询群聊所有成员 affiliations
  ///
  /// 依次查询 owner, admin, member 三种 affiliation
  /// 结果通过 IQProcessor 处理后保存到数据库
  Future<void> queryAllRoomAffiliations(String roomJid) async {
    // 依次查询不同 affiliation 类型
    await queryRoomAffiliations(roomJid, MucAffiliation.owner);
    await queryRoomAffiliations(roomJid, MucAffiliation.admin);
    await queryRoomAffiliations(roomJid, MucAffiliation.member);
  }

  /// 设置群成员 affiliation
  ///
  /// XEP-0045: MUC Admin - Modifying Affiliation
  /// - owner 可以设置任何 affiliation
  /// - admin 只能设置 member/none/outcast，且不能操作 owner/admin
  ///
  /// [roomJid]: 群聊 JID
  /// [memberJid]: 成员的 bare JID
  /// [affiliation]: 新的 affiliation
  /// [reason]: 可选的原因说明
  Future<void> setRoomAffiliation(
    String roomJid,
    String memberJid,
    MucAffiliation affiliation, {
    String? reason,
  }) =>
      _roomSender.setAffiliation(roomJid, memberJid, affiliation, reason: reason);

  /// 查询 disco#info
  ///
  /// XEP-0030: Service Discovery - Info Query
  /// 用于获取实体的详细信息，如群聊房间名称
  ///
  /// 响应通过 IQProcessor 处理，发出 ServiceDiscovered 事件
  Future<void> queryDiscoInfo(String targetJid) =>
      _roomSender.queryDiscoInfo(targetJid);

  // ===========================================================================
  // Type C: 请求/响应 - 委托给 SyncSender
  // ===========================================================================

  /// 请求单聊 MAM 历史消息
  ///
  /// 查询用户自己的 archive，使用 with 过滤对方 bareJid
  Future<void> requestMamHistory({
    required String with_,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) =>
      _syncSender.requestMamHistory(
        with_: with_,
        before: before,
        after: after,
        max: max,
        beforeId: beforeId,
        afterId: afterId,
        queryId: queryId,
      );

  /// 请求群聊 (MUC) MAM 历史消息
  ///
  /// 查询群聊房间的 archive，IQ 发送到群聊房间的 bareJid
  Future<void> requestMucMamHistory({
    required String mucBareJid,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) =>
      _syncSender.requestMucMamHistory(
        mucBareJid: mucBareJid,
        before: before,
        after: after,
        max: max,
        beforeId: beforeId,
        afterId: afterId,
        queryId: queryId,
      );

  // ===========================================================================
  // MAM Metadata (Gap Detection) - 委托给 SyncSender
  // ===========================================================================

  /// 请求单聊 MAM Metadata
  ///
  /// 用于 Gap Detection：获取服务器 archive 的最新 stanzaId
  Future<void> requestMamMetadata() => _syncSender.requestMamMetadata();

  /// 请求群聊 (MUC) MAM Metadata
  ///
  /// 用于 Gap Detection：获取群聊 archive 的最新 stanzaId
  Future<void> requestMucMamMetadata({required String mucBareJid}) =>
      _syncSender.requestMucMamMetadata(mucBareJid: mucBareJid);

  // ===========================================================================
  // Type D: 数据同步请求 - 委托给专门的 Sender
  // ===========================================================================

  /// 请求 Roster（联系人列表）
  Future<void> requestRoster() => _rosterSender.requestRoster();

  /// 请求 Bookmarks（群聊列表）
  Future<void> requestBookmarks() => _bookmarksSender.requestBookmarks();

  // ===========================================================================
  // Roster 订阅管理 - 委托给 RosterSender
  // ===========================================================================

  /// 发送 Roster 订阅请求（添加好友）
  void sendRosterSubscribe(String to) => _rosterSender.sendSubscribe(to);

  /// 接受 Roster 订阅请求（同意添加）
  void sendRosterSubscribed(String to) => _rosterSender.sendSubscribed(to);

  /// 取消订阅对方状态
  void sendRosterUnsubscribe(String to) => _rosterSender.sendUnsubscribe(to);

  /// 拒绝对方订阅请求
  void sendRosterUnsubscribed(String to) => _rosterSender.sendUnsubscribed(to);

  // ===========================================================================
  // Roster 联系人管理 - 委托给 RosterSender
  // ===========================================================================

  /// 添加联系人到 Roster
  Future<void> addToRoster(
    String contactBareJid, {
    String? name,
    List<String> groups = const [],
  }) =>
      _rosterSender.addToRoster(contactBareJid, name: name, groups: groups);

  /// 从 Roster 删除联系人
  Future<void> removeFromRoster(String contactBareJid) => _rosterSender.removeFromRoster(contactBareJid);

  /// 添加联系人并发送订阅请求
  Future<void> addContactAndSubscribe(
    String contactBareJid, {
    String? name,
    List<String> groups = const [],
  }) =>
      _rosterSender.addContactAndSubscribe(contactBareJid, name: name, groups: groups);

  // ===========================================================================
  // Bookmarks 管理 - 委托给 BookmarksSender
  // ===========================================================================

  /// 获取所有书签
  Future<List<ConferenceBookmark>> getBookmarks() => _bookmarksSender.getBookmarks();

  /// 添加书签
  Future<void> addBookmark(ConferenceBookmark bookmark) =>
      _bookmarksSender.addBookmark(bookmark);

  /// 删除书签
  Future<void> removeBookmark(String roomBareJid) => _bookmarksSender.removeBookmark(roomBareJid);
}
