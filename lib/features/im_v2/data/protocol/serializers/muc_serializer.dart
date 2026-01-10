/// MUC 序列化器
///
/// 职责：序列化 Multi-User Chat (群聊) 相关的 XMPP Stanza
///
/// 使用 whixp MUC API:
/// - Presence + MucX: 加入/离开群聊
/// - Message + MucUserX: 邀请成员
/// - MucAdminQuery: 踢出成员
/// - MucOwnerQuery: 销毁群聊
///
/// XEP-0045: Multi-User Chat
library;

import 'package:whixp/whixp.dart' as whixp;

import 'serializer_utils.dart';

/// MUC 序列化器
class MucSerializer {
  /// 序列化群聊加入
  ///
  /// XEP-0045: Multi-User Chat
  whixp.Presence serializeJoinRoom(
    String roomJid,
    String nickname, {
    int? maxHistoryStanzas,
    String? password,
  }) {
    final presence = whixp.Presence()
      ..to = whixp.JabberID('$roomJid/$nickname');

    // 添加 MUC 扩展
    final mucX = whixp.MucX(
      history: maxHistoryStanzas != null
          ? whixp.MucHistory(maxStanzas: maxHistoryStanzas)
          : null,
      password: password,
    );
    presence.payloads.add(mucX);

    return presence;
  }

  /// 序列化群聊离开
  whixp.Presence serializeLeaveRoom(String roomJid, String nickname) {
    return whixp.Presence()
      ..to = whixp.JabberID('$roomJid/$nickname')
      ..type = 'unavailable';
  }

  /// 序列化群聊邀请
  ///
  /// XEP-0045: Multi-User Chat - Mediated Invitation
  whixp.Message serializeInviteToRoom(
    String roomJid,
    String inviteeJid, {
    String? reason,
  }) {
    final msg = whixp.Message()
      ..to = whixp.JabberID(roomJid)
      ..id = SerializerUtils.generateId();

    // 添加 MUC User 扩展（包含邀请）
    final mucUserX = whixp.MucUserX(
      invite: whixp.MucInvite(to: inviteeJid, reason: reason),
    );
    msg.addPayload(mucUserX);

    return msg;
  }

  /// 序列化踢出成员
  ///
  /// XEP-0045: Multi-User Chat - Kicking
  whixp.IQ serializeKickFromRoom(
    String roomJid,
    String nickname, {
    String? reason,
  }) {
    return whixp.MucAdminQuery.createKickIQ(
      roomJid: roomJid,
      nick: nickname,
      reason: reason,
    );
  }

  /// 序列化销毁群聊
  ///
  /// XEP-0045: Multi-User Chat - Destroying a Room
  whixp.IQ serializeDestroyRoom(
    String roomJid, {
    String? reason,
  }) {
    return whixp.MucOwnerQuery.createDestroyRoomIQ(
      roomJid: roomJid,
      reason: reason,
    );
  }

  /// 序列化设置群主题/公告
  ///
  /// XEP-0045: Multi-User Chat - Changing Subject
  /// 通过发送带有 `subject` 的 groupchat 消息来设置主题
  whixp.Message serializeSetSubject(
    String roomJid,
    String subject,
  ) {
    // subject 是构造函数的 final 参数，to/type/id 通过 Attributes mixin 设置
    final msg = whixp.Message(subject: subject)
      ..to = whixp.JabberID(roomJid)
      ..type = 'groupchat'
      ..id = SerializerUtils.generateId();
    return msg;
  }

  /// 序列化查询群成员 affiliations
  ///
  /// XEP-0045: Multi-User Chat - Querying Affiliations
  /// 只有 admin/owner 才能查询 affiliations 列表
  ///
  /// [affiliation]: 要查询的 affiliation 类型 (member, admin, owner, outcast)
  whixp.IQ serializeQueryAffiliations(
    String roomJid,
    whixp.MucAffiliation affiliation,
  ) {
    return whixp.MucAdminQuery.createQueryAffiliationsIQ(
      roomJid: roomJid,
      affiliation: affiliation,
    );
  }

  /// 序列化修改成员 affiliation
  ///
  /// XEP-0045: Multi-User Chat - Modifying Affiliation
  /// - owner 可以设置任何 affiliation
  /// - admin 只能设置 member/none/outcast，且不能操作 owner/admin
  ///
  /// [roomJid]: 群聊 JID
  /// [memberJid]: 成员的 bare JID
  /// [affiliation]: 新的 affiliation (owner, admin, member, none, outcast)
  /// [reason]: 可选的原因说明
  whixp.IQ serializeSetAffiliation(
    String roomJid,
    String memberJid,
    whixp.MucAffiliation affiliation, {
    String? reason,
  }) {
    return whixp.MucAdminQuery.createChangeAffiliationIQ(
      roomJid: roomJid,
      userJid: memberJid,
      affiliation: affiliation,
      reason: reason,
    );
  }

  /// 序列化 disco#info 查询
  ///
  /// XEP-0030: Service Discovery - Info Query
  /// 用于获取群聊房间的详细信息，包括房间名称
  ///
  /// [targetJid]: 要查询的目标 JID（如群聊房间 JID）
  whixp.IQ serializeDiscoInfo(String targetJid) {
    final iq = whixp.IQ()
      ..type = 'get'
      ..to = whixp.JabberID(targetJid)
      ..id = SerializerUtils.generateId()
      ..payload = whixp.DiscoInformation(); // 设置 disco#info 查询 payload

    return iq;
  }
}
