/// 消息序列化器
///
/// 职责：
/// - 将 Domain 实体转换为 whixp Stanza 对象
/// - 与 MessageParser 对称（Parser: Stanza→Domain，Serializer: Domain→Stanza）
/// - 作为门面委托给专门的序列化器
///
/// 设计原则：
/// - 返回类型化的 Stanza 对象，不返回 XmlElement
/// - XML 序列化由 whixp 内部处理
///
/// 支持的 XEP：
/// - XEP-0184: Message Delivery Receipts
/// - XEP-0333: Chat Markers (displayed)
/// - XEP-0085: Chat State Notifications
/// - XEP-0308: Last Message Correction
/// - XEP-0424: Message Retraction
/// - XEP-0461: Message Replies
/// - XEP-0045: Multi-User Chat
/// - XEP-0313: Message Archive Management
library;

import 'package:whixp/whixp.dart' as whixp;

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';

import 'muc_serializer.dart';
import 'sync_serializer.dart';
import 'media_serializer.dart';
import 'serializer_utils.dart';

/// Presence 显示状态常量
const String _presenceShowAvailable = 'available';

/// 消息序列化器
///
/// 作为门面统一对外接口，内部委托给专门的序列化器
/// 所有方法返回类型化的 Stanza 对象，由 whixp 内部处理 XML 序列化
class MessageSerializer {
  final MucSerializer _mucSerializer = MucSerializer();
  final SyncSerializer _syncSerializer = SyncSerializer();
  final MediaSerializer _mediaSerializer = MediaSerializer();

  // ===========================================================================
  // 消息操作
  // ===========================================================================

  /// 序列化聊天消息（使用 whixp Message API）
  ///
  /// 返回 whixp.Message 对象，可直接传给 XmppConnection.send()
  ///
  /// [config] 用于控制是否请求回执的默认行为
  /// [requestReceipt] 用户明确选择是否请求回执，优先级高于 config
  whixp.Message serializeMessage(
    ImMessage message, {
    ImConfig? config,
    bool? requestReceipt,
  }) {
    // 消息体（对于媒体消息，使用 fallback body）
    final hasMedia = message.media != null;
    final body = hasMedia
        ? _mediaSerializer.generateFallbackBody(message)
        : message.body;

    // 使用 whixp Message 构建消息
    final msg = whixp.Message(body: body.isNotEmpty ? body : null)
      ..type = message.type
      ..id = message.id
      ..to = whixp.JabberID(message.toJid);

    // 媒体消息：同时发送 OOB 和 SIMS 以兼容不同客户端
    // 只有 fileUrl 非空时才添加，避免发送无效的空 URL
    if (hasMedia) {
      final media = message.media!;

      if (media.fileUrl.isNotEmpty) {
        // XEP-0066: OOB (基础兼容性，只有 URL)
        msg.makeOob(url: media.fileUrl, desc: media.fileName);

        // XEP-0385: SIMS (完整元数据：缩略图、尺寸、时长等)
        imLog('📤 序列化 SIMS 媒体消息: id=${message.id}', tag: 'MessageSerializer');
        imLog('   MIME: ${media.mimeType}', tag: 'MessageSerializer');
        imLog('   文件URL: ${media.fileUrl}', tag: 'MessageSerializer');
        imLog('   缩略图URL: ${media.thumbnailUrl ?? "无"}', tag: 'MessageSerializer');
        imLog('   尺寸: ${media.mediaWidth}x${media.mediaHeight}', tag: 'MessageSerializer');
        imLog('   时长: ${media.mediaDuration}ms', tag: 'MessageSerializer');

        msg.makeSims(whixp.SimsMedia(
          url: media.fileUrl,
          mimeType: media.mimeType,
          fileName: media.fileName,
          fileSize: media.fileSize,
          width: media.mediaWidth,
          height: media.mediaHeight,
          thumbnailUrl: media.thumbnailUrl,
          duration: media.mediaDuration,
        ));
      } else {
        imLogWarn(
          '媒体消息 fileUrl 为空，跳过 OOB/SIMS: id=${message.id}',
          tag: 'MessageSerializer',
        );
      }
    }

    // XEP-0461: Message Replies
    if (message.reply != null) {
      msg.makeReply(
        toMessageId: message.reply!.replyToId,
        toJid: message.reply!.replyToJid,
      );
    }

    // XEP-0308: Last Message Correction
    if (message.isEdited && message.originalMessageId != null) {
      msg.makeCorrection(message.originalMessageId!);
    }

    // XEP-0184: Request delivery receipt
    final shouldRequestReceipt = requestReceipt ??
        _shouldRequestReceipt(message.type, config);
    if (shouldRequestReceipt) {
      msg.requestReceipt;
    }

    // XEP-0334: Store hint
    msg.addStore;

    return msg;
  }

  /// 判断是否应该请求回执
  bool _shouldRequestReceipt(String messageType, ImConfig? config) {
    if (config == null) return true;

    switch (messageType) {
      case 'chat':
        return config.requestReceiptForChat;
      case 'groupchat':
        return config.requestReceiptForGroupchat;
      default:
        return false;
    }
  }

  /// 序列化消息撤回 (XEP-0424)
  whixp.Message serializeRetraction(String messageId, String to, String type) {
    final message = whixp.Retraction.createRetraction(
      messageId: messageId,
      to: to,
      type: type,
    )..addStore;

    return message;
  }

  // ===========================================================================
  // 回执与状态
  // ===========================================================================

  /// 序列化已读回执 (XEP-0333: Chat Markers)
  whixp.Message serializeReadReceipt(String messageId, String to, {String type = 'chat'}) {
    return whixp.Message()
      ..type = type
      ..id = SerializerUtils.generateId()
      ..to = whixp.JabberID(to)
      ..makeDisplayed(messageId);
  }

  /// 序列化送达回执 (XEP-0184: Message Delivery Receipts)
  ///
  /// [type]: 消息类型，'chat' 或 'groupchat'
  whixp.Message serializeDeliveryReceipt(String messageId, String to, {String? type}) {
    final msg = whixp.Message()
      ..id = SerializerUtils.generateId()
      ..to = whixp.JabberID(to)
      ..makeReceived(messageId);

    if (type != null) {
      msg.type = type;
    }

    return msg;
  }

  /// 序列化输入状态 (XEP-0085: Chat State Notifications)
  whixp.Message serializeChatState(String to, ChatState state, {String type = 'chat'}) {
    return whixp.Message()
      ..type = type
      ..id = SerializerUtils.generateId()
      ..to = whixp.JabberID(to)
      ..makeChatState(_toWhixpChatState(state))
      ..addNoStore;
  }

  /// 将 Domain ChatState 转换为 whixp ChatStateType
  whixp.ChatStateType _toWhixpChatState(ChatState state) {
    switch (state) {
      case ChatState.active:
        return whixp.ChatStateType.active;
      case ChatState.composing:
        return whixp.ChatStateType.composing;
      case ChatState.paused:
        return whixp.ChatStateType.paused;
      case ChatState.inactive:
        return whixp.ChatStateType.inactive;
      case ChatState.gone:
        return whixp.ChatStateType.gone;
    }
  }

  /// 序列化在线状态
  whixp.Presence serializePresence(ImPresence presence) {
    final isUnavailable = presence.type == 'unavailable' || presence.show == null;

    final showValue = isUnavailable
        ? null
        : (presence.show == _presenceShowAvailable ? null : presence.show);

    final p = whixp.Presence(
      show: showValue,
      status: presence.status,
      priority: presence.priority,
    );

    if (isUnavailable) {
      p.type = 'unavailable';
    }

    return p;
  }

  // ===========================================================================
  // MUC 操作 - 委托给 MucSerializer
  // ===========================================================================

  /// 序列化群聊加入
  whixp.Presence serializeJoinRoom(
    String roomJid,
    String nickname, {
    int? maxHistoryStanzas,
    String? password,
  }) =>
      _mucSerializer.serializeJoinRoom(
        roomJid,
        nickname,
        maxHistoryStanzas: maxHistoryStanzas,
        password: password,
      );

  /// 序列化群聊离开
  whixp.Presence serializeLeaveRoom(String roomJid, String nickname) =>
      _mucSerializer.serializeLeaveRoom(roomJid, nickname);

  /// 序列化群聊邀请
  whixp.Message serializeInviteToRoom(
    String roomJid,
    String inviteeJid, {
    String? reason,
  }) =>
      _mucSerializer.serializeInviteToRoom(roomJid, inviteeJid, reason: reason);

  /// 序列化踢出成员
  whixp.IQ serializeKickFromRoom(
    String roomJid,
    String nickname, {
    String? reason,
  }) =>
      _mucSerializer.serializeKickFromRoom(roomJid, nickname, reason: reason);

  /// 序列化销毁群聊
  whixp.IQ serializeDestroyRoom(String roomJid, {String? reason}) =>
      _mucSerializer.serializeDestroyRoom(roomJid, reason: reason);

  /// 序列化设置群主题/公告
  whixp.Message serializeSetSubject(String roomJid, String subject) =>
      _mucSerializer.serializeSetSubject(roomJid, subject);

  /// 序列化查询群成员 affiliations
  whixp.IQ serializeQueryAffiliations(
    String roomJid,
    whixp.MucAffiliation affiliation,
  ) =>
      _mucSerializer.serializeQueryAffiliations(roomJid, affiliation);

  /// 序列化修改成员 affiliation
  ///
  /// XEP-0045: MUC Admin - Modifying Affiliation
  whixp.IQ serializeSetAffiliation(
    String roomJid,
    String memberJid,
    whixp.MucAffiliation affiliation, {
    String? reason,
  }) =>
      _mucSerializer.serializeSetAffiliation(roomJid, memberJid, affiliation, reason: reason);

  /// 序列化 disco#info 查询
  ///
  /// XEP-0030: Service Discovery - Info Query
  /// 用于获取实体的详细信息，如群聊房间名称
  whixp.IQ serializeDiscoInfo(String targetJid) =>
      _mucSerializer.serializeDiscoInfo(targetJid);

  // ===========================================================================
  // 同步操作 - 委托给 SyncSerializer
  // ===========================================================================

  /// 序列化单聊 MAM 查询
  ///
  /// 查询用户自己的 archive，使用 with 过滤对方 bareJid
  whixp.IQ serializeMamQuery({
    required String with_,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) =>
      _syncSerializer.serializeMamQuery(
        with_: with_,
        before: before,
        after: after,
        max: max,
        beforeId: beforeId,
        afterId: afterId,
        queryId: queryId,
      );

  /// 序列化群聊 (MUC) MAM 查询
  ///
  /// 查询群聊房间的 archive，IQ 发送到群聊房间的 bareJid
  whixp.IQ serializeMucMamQuery({
    required String mucBareJid,
    DateTime? before,
    DateTime? after,
    int max = 50,
    String? beforeId,
    String? afterId,
    String? queryId,
  }) =>
      _syncSerializer.serializeMucMamQuery(
        mucBareJid: mucBareJid,
        before: before,
        after: after,
        max: max,
        beforeId: beforeId,
        afterId: afterId,
        queryId: queryId,
      );

  // ===========================================================================
  // MAM Metadata (Gap Detection)
  // ===========================================================================

  /// 序列化单聊 MAM Metadata 查询
  ///
  /// 用于 Gap Detection：获取服务器 archive 的元数据
  whixp.IQ serializeMamMetadataQuery() =>
      _syncSerializer.serializeMamMetadataQuery();

  /// 序列化群聊 (MUC) MAM Metadata 查询
  ///
  /// 用于 Gap Detection：获取群聊 archive 的元数据
  whixp.IQ serializeMucMamMetadataQuery({required String mucBareJid}) =>
      _syncSerializer.serializeMucMamMetadataQuery(mucBareJid: mucBareJid);
}
