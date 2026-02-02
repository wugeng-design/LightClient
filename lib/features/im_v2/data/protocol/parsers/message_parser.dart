/// Message Stanza 解析器
///
/// 负责解析 whixp Message 对象，包括各种 XEP 扩展
/// 直接使用 `message.get<T>()` 获取 payload，无需重复 XML 解析
library;

// whixp - Message 和 XEP Stanza 类型
import '../../../core/logging/im_logger.dart';
import 'package:whixp/whixp.dart' show
  Message,
  DelayStanza,
  StanzaID,
  OriginID,
  // XEP-0085 Chat States
  ChatStateStanza, ChatStateType,
  // XEP-0184 Receipts
  ReceiptRequestStanza, ReceiptReceivedStanza,
  // XEP-0308 Corrections
  CorrectionStanza,
  // XEP-0333 Markers
  MarkerStanza, MarkerType,
  // XEP-0334 Hints
  HintStanza, HintType,
  // XEP-0424 Retraction
  RetractionStanza,
  // XEP-0461 Replies
  ReplyStanza,
  // XEP-0066 OOB
  OobStanza,
  // XEP-0385 SIMS
  SimsStanza,
  // MAM
  MAMResult,
  // XEP-0280 Carbons
  CarbonsSent, CarbonsReceived, Forwarded,
  // XEP-0045 MUC
  MucUserX;
import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'stanza_parser.dart';

/// 扩展 List 添加 firstOrNull
extension _ListExtension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

/// Message Stanza 解析器
///
/// 支持的扩展:
/// - XEP-0203: Delayed Delivery
/// - XEP-0085: Chat State Notifications
/// - XEP-0184: Message Delivery Receipts
/// - XEP-0308: Last Message Correction
/// - XEP-0461: Message Replies
/// - XEP-0333: Chat Markers
/// - XEP-0425: Message Moderation
/// - XEP-0363: HTTP File Upload
/// - XEP-0334: Message Processing Hints
/// - XEP-0313: Message Archive Management (MAM forwarded messages)
class MessageParser extends StanzaParser<Message, ParsedMessage> {
  @override
  ParsedMessage parse(Message message) {
    // 检查是否是 MAM 转发消息 - 使用 message.get<MAMResult>().firstOrNull
    final mamResult = message.get<MAMResult>().firstOrNull;
    if (mamResult != null) {
      imLog('🎯 检测到 MAM 消息: archiveId=${mamResult.id}, queryId=${mamResult.queryID}', tag: 'MessageParser');
      final innerMsg = mamResult.forwarded?.actual;
      if (innerMsg != null) {
        imLog('   内部消息: from=${innerMsg.from}, body=${innerMsg.body?.substring(0, innerMsg.body!.length > 50 ? 50 : innerMsg.body!.length) ?? "(无body)"}...', tag: 'MessageParser');
      }
      return _parseMamForwardedMessage(mamResult);
    }

    // 检查是否是 Carbons 转发消息 (XEP-0280)
    // Carbons <sent> - 自己在其他设备发送的消息
    final carbonsSent = message.get<CarbonsSent>().firstOrNull;
    if (carbonsSent != null) {
      imLog('检测到 Carbons <sent> 转发消息', tag: 'MessageParser');
      return _parseCarbonsForwardedMessage(carbonsSent.forwarded, isSent: true);
    }

    // Carbons <received> - 自己在其他设备收到的消息
    final carbonsReceived = message.get<CarbonsReceived>().firstOrNull;
    if (carbonsReceived != null) {
      imLog('检测到 Carbons <received> 转发消息', tag: 'MessageParser');
      return _parseCarbonsForwardedMessage(carbonsReceived.forwarded, isSent: false);
    }

    // 普通消息解析 - 直接使用 message.get<T>() 获取 payload
    return _parseMessageFromWhixp(message);
  }

  /// 从 whixp Message 解析普通消息
  ///
  /// 直接使用 Message 属性和 `get<T>()`，无需 toXML()
  ParsedMessage _parseMessageFromWhixp(Message message) {
    // ❌ 删除：'解析消息' - 冗余日志（已在处理完成时打印）
    // ❌ 删除：'body' - 详细日志
    // ❌ 删除：'OobStanza 数量' / 'SimsStanza 数量' - 详细日志

    // 直接使用 whixp Message 属性
    final type = message.type ?? 'normal';
    final from = message.from?.toString() ?? '';
    final to = message.to?.toString() ?? '';
    final body = message.body;
    final subject = message.subject;
    final thread = message.thread;

    // 获取消息 ID，按优先级尝试多个来源
    String? id = message.id;

    // XEP-0359: 始终提取 stanzaId 和 stanzaIdBy（用于 MAM 增量同步）
    // stanzaId 是服务器分配的唯一标识符，独立于消息 ID
    // Phase 6: 提取 'by' 属性，符合 XEP-0359 规范
    final stanzaIdStanza = message.get<StanzaID>().firstOrNull;
    final extractedStanzaId = stanzaIdStanza?.id;
    final extractedStanzaIdBy = stanzaIdStanza?.by;
    // ❌ 删除：'stanzaId=... (在线消息)' - 冗余日志

    // 如果没有 message.id，使用 stanza-id 作为备选
    if (id == null && extractedStanzaId != null) {
      id = extractedStanzaId;
    }

    // 尝试从 origin-id 获取 - 使用 message.get<OriginID>().firstOrNull
    if (id == null) {
      final originId = message.get<OriginID>().firstOrNull;
      if (originId != null) {
        id = originId.id;
      }
    }

    // 错误消息生成占位符
    if (id == null && type == 'error') {
      id = 'error_${DateTime.now().millisecondsSinceEpoch}';
    }

    // ChatState-only 消息（如 <composing/>）可以没有 id
    // 这类消息只包含输入状态，不需要持久化
    if (id == null) {
      final chatStateStanza = message.get<ChatStateStanza>().firstOrNull;
      if (chatStateStanza != null) {
        // 为 ChatState 消息生成临时 ID，使其可以被处理
        id = 'chatstate_${DateTime.now().millisecondsSinceEpoch}';
        // ❌ 删除：'ChatState-only 消息' - 详细日志
      }
    }

    // MUC 邀请消息可以没有 id（XEP-0249 Direct MUC Invitations）
    // 提前检查 extensions 中是否有邀请元素
    if (id == null) {
      for (final ext in message.extensions) {
        if (ext.name == 'x' && ext.attributes['xmlns'] == XmppNamespaces.mucDirectInvite) {
          // 为 MUC 邀请消息生成临时 ID
          id = 'muc_invite_${DateTime.now().millisecondsSinceEpoch}';
          // ❌ 删除：'MUC 邀请消息' - 详细日志
          break;
        }
      }
    }

    // MUC 主题消息（进入群组时服务器发送，通常没有 id）
    // 这类消息只包含 <subject/>，不需要持久化为聊天消息
    // Phase R19: 跳过主题消息，避免解析错误
    if (id == null && subject != null && (body == null || body.isEmpty)) {
      // 生成临时 ID，后续 Processor 会根据 isSubjectOnly 跳过持久化
      id = 'muc_subject_${DateTime.now().millisecondsSinceEpoch}';
    }

    if (id == null) {
      throw FormatException('Required attribute "id" not found in message');
    }

    if (from.isEmpty) {
      throw FormatException('Required attribute "from" not found in message');
    }

    if (to.isEmpty) {
      throw FormatException('Required attribute "to" not found in message');
    }

    // 提取群聊发送者昵称（从 from 的 resource 部分）
    String? senderNickname;
    if (type == 'groupchat' && from.contains('/')) {
      senderNickname = from.split('/').last;
    }

    // 使用 message.get<T>() 提取 XEP 扩展
    return _parseXepExtensionsFromMessage(
      message,
      id: id,
      from: from,
      to: to,
      type: type,
      body: body,
      subject: subject,
      thread: thread,
      senderNickname: senderNickname,
      stanzaId: extractedStanzaId,
      stanzaIdBy: extractedStanzaIdBy?.toString(),
    );
  }

  /// 解析 MAM 转发的消息
  ///
  /// 使用 whixp 的 MAMResult 和 Forwarded payload
  ParsedMessage _parseMamForwardedMessage(MAMResult mamResult) {
    final archiveId = mamResult.id;
    final forwarded = mamResult.forwarded;
    if (forwarded == null) {
      throw FormatException('MAM result missing forwarded element');
    }

    final innerMessage = forwarded.actual;
    if (innerMessage == null) {
      throw FormatException('MAM forwarded missing inner message');
    }

    // 提取 delay timestamp
    DateTime? timestamp;
    final delay = forwarded.delay;
    if (delay?.stamp != null) {
      timestamp = DateTime.tryParse(delay!.stamp!);
    }

    // 解析内部消息 - 使用 get<T>().firstOrNull
    final type = innerMessage.type ?? 'normal';
    final from = innerMessage.from?.toString() ?? '';
    final to = innerMessage.to?.toString() ?? '';
    final body = innerMessage.body;
    final subject = innerMessage.subject;
    final thread = innerMessage.thread;

    // 🔍 DEBUG: 打印 MAM 原始消息的 from 字段
    imLog(
      '🔍 MAM 原始消息:\n'
      '   from: $from\n'
      '   to: $to\n'
      '   type: $type\n'
      '   body: ${body?.substring(0, (body.length > 30 ? 30 : body.length)) ?? "(空)"}...\n'
      '   archiveId: $archiveId',
      tag: 'MAM-Debug',
    );

    // 获取消息 ID
    String? id = innerMessage.id;

    // XEP-0359: 始终提取 stanzaId 和 stanzaIdBy（用于 MAM 增量同步）
    // 对于 MAM 消息，stanzaId 通常就是 archiveId
    // Phase 6: 提取 'by' 属性，符合 XEP-0359 规范
    final stanzaIdStanza = innerMessage.get<StanzaID>().firstOrNull;
    final extractedStanzaId = stanzaIdStanza?.id ?? archiveId;
    final extractedStanzaIdBy = stanzaIdStanza?.by;

    if (id == null && extractedStanzaId != null) {
      id = extractedStanzaId;
    }

    if (id == null) {
      final originId = innerMessage.get<OriginID>().firstOrNull;
      if (originId != null) {
        id = originId.id;
      }
    }

    if (id == null && archiveId != null) {
      id = 'mam_$archiveId';
    }

    if (id == null) {
      throw FormatException('Required attribute "id" not found in MAM message');
    }

    // 提取群聊发送者昵称
    String? senderNickname;
    if (type == 'groupchat' && from.contains('/')) {
      senderNickname = from.split('/').last;
    }

    // 使用 get<T>() 解析内部消息的 XEP 扩展
    return _parseXepExtensionsFromMessage(
      innerMessage,
      id: id,
      from: from,
      to: to,
      type: type,
      body: body,
      subject: subject,
      thread: thread,
      senderNickname: senderNickname,
      mamArchiveId: archiveId,
      mamTimestamp: timestamp,
      stanzaId: extractedStanzaId,
      stanzaIdBy: extractedStanzaIdBy?.toString(),
    );
  }

  /// 解析 Carbons 转发的消息 (XEP-0280)
  ///
  /// [forwarded] whixp 已解析的 Forwarded 对象，包含 delay 和内部 Message
  /// [isSent] true 表示是自己发送的消息，false 表示收到的
  ParsedMessage _parseCarbonsForwardedMessage(Forwarded? forwarded, {required bool isSent}) {
    if (forwarded == null) {
      throw FormatException('Carbons forwarded is null');
    }

    final innerMessage = forwarded.actual;
    if (innerMessage == null) {
      throw FormatException('Carbons forwarded missing inner message');
    }

    // 提取 delay timestamp
    DateTime? timestamp;
    final delay = forwarded.delay;
    if (delay?.stamp != null) {
      timestamp = DateTime.tryParse(delay!.stamp!);
    }

    // 解析内部消息
    final type = innerMessage.type ?? 'normal';
    final from = innerMessage.from?.toString() ?? '';
    final to = innerMessage.to?.toString() ?? '';
    final body = innerMessage.body;
    final subject = innerMessage.subject;
    final thread = innerMessage.thread;

    // 获取消息 ID
    String? id = innerMessage.id;

    // XEP-0359: 提取 stanzaId 和 stanzaIdBy
    // Phase 6: 提取 'by' 属性，符合 XEP-0359 规范
    final stanzaIdStanza = innerMessage.get<StanzaID>().firstOrNull;
    final extractedStanzaId = stanzaIdStanza?.id;
    final extractedStanzaIdBy = stanzaIdStanza?.by;

    if (id == null && extractedStanzaId != null) {
      id = extractedStanzaId;
    }

    if (id == null) {
      final originId = innerMessage.get<OriginID>().firstOrNull;
      if (originId != null) {
        id = originId.id;
      }
    }

    if (id == null) {
      throw FormatException('Required attribute "id" not found in Carbons message');
    }

    // 提取群聊发送者昵称
    String? senderNickname;
    if (type == 'groupchat' && from.contains('/')) {
      senderNickname = from.split('/').last;
    }

    imLog('Carbons 内部消息 id=$id, from=$from, to=$to, isSent=$isSent', tag: 'MessageParser');

    // 使用 get<T>() 解析内部消息的 XEP 扩展
    return _parseXepExtensionsFromMessage(
      innerMessage,
      id: id,
      from: from,
      to: to,
      type: type,
      body: body,
      subject: subject,
      thread: thread,
      senderNickname: senderNickname,
      mamTimestamp: timestamp,
      stanzaId: extractedStanzaId,
      stanzaIdBy: extractedStanzaIdBy?.toString(),
    );
  }

  /// 解析 XEP 扩展
  ///
  /// 使用 `message.get<T>()` 直接获取 payload，无需 toXML()
  ParsedMessage _parseXepExtensionsFromMessage(
    Message message, {
    required String id,
    required String from,
    required String to,
    required String type,
    String? body,
    String? subject,
    String? thread,
    String? senderNickname,
    String? mamArchiveId,
    DateTime? mamTimestamp,
    String? stanzaId,
    String? stanzaIdBy,
  }) {
    // XEP-0203: Delayed Delivery - 使用 message.get<DelayStanza>().firstOrNull
    DateTime? delayedTimestamp;
    String? delayReason;
    final delay = message.get<DelayStanza>().firstOrNull;
    if (delay != null) {
      if (delay.stamp != null) {
        delayedTimestamp = DateTime.tryParse(delay.stamp!);
      }
      delayReason = delay.text;
    }

    // XEP-0085: Chat State Notifications - 使用 message.get<ChatStateStanza>().firstOrNull
    ChatState? chatState;
    final chatStateStanza = message.get<ChatStateStanza>().firstOrNull;
    if (chatStateStanza != null) {
      chatState = _mapChatStateType(chatStateStanza.state);
    }

    // XEP-0184: Message Delivery Receipts - 使用 message.get<ReceiptReceivedStanza>().firstOrNull
    String? receiptId;
    bool requestReceipt = false;
    final receiptReceived = message.get<ReceiptReceivedStanza>().firstOrNull;
    if (receiptReceived != null) {
      receiptId = receiptReceived.messageId;
    }
    final receiptRequest = message.get<ReceiptRequestStanza>().firstOrNull;
    if (receiptRequest != null) {
      requestReceipt = true;
    }

    // XEP-0308: Last Message Correction - 使用 message.get<CorrectionStanza>().firstOrNull
    String? replaceId;
    final correction = message.get<CorrectionStanza>().firstOrNull;
    if (correction != null) {
      replaceId = correction.originalId;
    }

    // XEP-0461: Message Replies - 使用 message.get<ReplyStanza>().firstOrNull
    String? replyToId;
    final reply = message.get<ReplyStanza>().firstOrNull;
    if (reply != null) {
      replyToId = reply.toMessageId;
    }

    // XEP-0333: Chat Markers - 使用 message.get<MarkerStanza>().firstOrNull
    String? markerId;
    String? markerType;
    final marker = message.get<MarkerStanza>().firstOrNull;
    if (marker != null && marker.type != MarkerType.markable) {
      markerId = marker.messageId;
      markerType = marker.type.name;
    }

    // XEP-0424: Message Retraction - 使用 message.get<RetractionStanza>().firstOrNull
    String? retractedId;
    final retraction = message.get<RetractionStanza>().firstOrNull;
    if (retraction != null) {
      retractedId = retraction.messageId;
    }
    // retractReason 需要 XEP-0425 moderation，暂不支持
    String? retractReason;

    // XEP-0066: OOB 和 XEP-0385: SIMS - 使用 message.get<T>().firstOrNull
    String? fileUrl;
    String? fileName;
    int? fileSize;
    String? mimeType;
    String? thumbnailUrl;
    int? mediaWidth;
    int? mediaHeight;
    int? mediaDuration;

    // 优先从 SIMS 获取详细文件信息
    final sims = message.get<SimsStanza>().firstOrNull;
    if (sims != null) {
      final media = sims.media;
      fileUrl = media.url.isNotEmpty ? media.url : null;
      fileName = media.fileName;
      fileSize = media.fileSize;
      mimeType = media.mimeType;
      thumbnailUrl = media.thumbnailUrl;
      mediaWidth = media.width;
      mediaHeight = media.height;
      mediaDuration = media.duration;

      // 添加详细日志以追踪视频消息
      if (mimeType?.startsWith('video/') == true) {
        imLog('📥 收到 SIMS 视频消息: id=${message.id}', tag: 'MessageParser');
        imLog('   MIME: $mimeType', tag: 'MessageParser');
        imLog('   文件URL: $fileUrl', tag: 'MessageParser');
        imLog('   缩略图URL: ${thumbnailUrl ?? "无"}', tag: 'MessageParser');
        imLog('   尺寸: ${mediaWidth}x$mediaHeight', tag: 'MessageParser');
        imLog('   时长: ${mediaDuration}ms', tag: 'MessageParser');
      }
    }

    // 如果没有 SIMS，尝试从 OOB 获取基本文件信息
    if (fileUrl == null) {
      final oob = message.get<OobStanza>().firstOrNull;
      if (oob != null && oob.url.isNotEmpty) {
        fileUrl = oob.url;
        fileName ??= oob.desc;
        // ❌ 删除：'OOB 解析' - 详细日志
      }
      // ❌ 删除：'未检测到 OOB stanza' - 冗余日志
    }

    // XEP-0334: Message Processing Hints - 使用 message.get<HintStanza>() (返回 List)
    List<String>? hints;
    final hintStanzas = message.get<HintStanza>();
    if (hintStanzas.isNotEmpty) {
      hints = hintStanzas.map((h) => _mapHintType(h.hint)).toList();
    }

    // 错误处理
    // TODO: 在 whixp 添加 ErrorStanza 后重构此处
    // 目前通过 message type == 'error' 判断，详细错误信息暂不解析
    String? errorType;
    String? errorCondition;
    String? errorText;

    // MUC Invitations - 支持两种格式
    String? mucInviteRoomJid;
    String? mucInviteFromJid;
    String? mucInviteReason;
    String? mucInvitePassword;

    // XEP-0045: Mediated Invitation (通过房间转发)
    // <message from="room@conference.example.com">
    //   <x xmlns="http://jabber.org/protocol/muc#user">
    //     <invite from="inviter@example.com"><reason>...</reason></invite>
    //   </x>
    // </message>
    final mucUserX = message.get<MucUserX>().firstOrNull;
    if (mucUserX != null && mucUserX.invite != null) {
      final invite = mucUserX.invite!;
      // 邀请消息的 from 是房间 JID
      mucInviteRoomJid = from.split('/').first; // 提取 bare JID
      mucInviteFromJid = invite.from;
      mucInviteReason = invite.reason;
      mucInvitePassword = mucUserX.password;

      imLog('检测到 Mediated MUC 邀请 (XEP-0045) - 房间: $mucInviteRoomJid, 邀请者: $mucInviteFromJid', tag: 'MessageParser');
    }

    // XEP-0249: Direct Invitation (直接发送给用户)
    // <message from="inviter@example.com" to="user@example.com">
    //   <x xmlns="jabber:x:conference"
    //      jid="room@conference.example.com"
    //      reason="欢迎加入"
    //      password="optional"/>
    // </message>
    if (mucInviteRoomJid == null) {
      // 只有在没有检测到 Mediated Invitation 时才检查 Direct Invitation
      // ❌ 删除：'检查 Direct MUC 邀请, extensions 数量' - 详细日志
      for (final ext in message.extensions) {
        // ❌ 删除：'检查 extension: name=...' - 详细日志
        if (ext.name == 'x' && ext.attributes['xmlns'] == XmppNamespaces.mucDirectInvite) {
          final roomJid = ext.attributes['jid'];
          if (roomJid != null && roomJid.isNotEmpty) {
            mucInviteRoomJid = roomJid.split('/').first; // 提取 bare JID
            mucInviteFromJid = from.split('/').first; // 邀请者是消息发送者
            mucInviteReason = ext.attributes['reason'];
            mucInvitePassword = ext.attributes['password'];

            imLog('检测到 Direct MUC 邀请 (XEP-0249) - 房间: $mucInviteRoomJid, 邀请者: $mucInviteFromJid', tag: 'MessageParser');
            break;
          }
        }
      }
    }

    // MAM 消息优先使用 MAM 时间戳
    final effectiveTimestamp = mamTimestamp ?? delayedTimestamp;

    return ParsedMessage(
      id: id,
      from: from,
      to: to,
      type: type,
      body: body,
      subject: subject,
      thread: thread,
      delayedTimestamp: effectiveTimestamp,
      delayReason: delayReason,
      senderNickname: senderNickname,
      chatState: chatState,
      receiptId: receiptId,
      requestReceipt: requestReceipt,
      replaceId: replaceId,
      replyToId: replyToId,
      markerId: markerId,
      markerType: markerType,
      retractedId: retractedId,
      retractReason: retractReason,
      fileUrl: fileUrl,
      fileName: fileName,
      fileSize: fileSize,
      mimeType: mimeType,
      thumbnailUrl: thumbnailUrl,
      mediaWidth: mediaWidth,
      mediaHeight: mediaHeight,
      mediaDuration: mediaDuration,
      hints: hints,
      errorType: errorType,
      errorCondition: errorCondition,
      errorText: errorText,
      mamArchiveId: mamArchiveId,
      stanzaId: stanzaId,
      stanzaIdBy: stanzaIdBy,
      mucInviteRoomJid: mucInviteRoomJid,
      mucInviteFromJid: mucInviteFromJid,
      mucInviteReason: mucInviteReason,
      mucInvitePassword: mucInvitePassword,
    );
  }

  /// 映射 whixp ChatStateType 到 ariseEdx ChatState
  ChatState? _mapChatStateType(ChatStateType type) {
    return switch (type) {
      ChatStateType.active => ChatState.active,
      ChatStateType.composing => ChatState.composing,
      ChatStateType.paused => ChatState.paused,
      ChatStateType.inactive => ChatState.inactive,
      ChatStateType.gone => ChatState.gone,
    };
  }

  /// 映射 whixp HintType 到字符串
  String _mapHintType(HintType type) {
    return switch (type) {
      HintType.noStore => 'no-store',
      HintType.noPermanentStore => 'no-permanent-store',
      HintType.noCopy => 'no-copy',
      HintType.store => 'store',
    };
  }
}
