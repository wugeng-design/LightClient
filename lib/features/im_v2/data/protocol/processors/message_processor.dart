/// Message Processor - 消息处理器
///
/// 负责处理所有消息相关的业务逻辑
library;

import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'stanza_processor.dart';
import 'message_processor_helpers.dart';

/// Message Processor
///
/// 处理逻辑:
/// 1. 判断消息类型（普通消息、回执、标记、撤回等）
/// 2. 生成对应的 IMEvent
/// 3. 生成对应的 PersistenceAction
/// 4. 处理附加逻辑（未读数、聊天状态等）
class MessageProcessor extends StanzaProcessor<ParsedMessage>
    with MessageProcessorHelpers {
  /// 当前用户 JID（用于判断是否是自己发送的消息）
  @override
  final String currentUserBareJid;

  /// 检查指定会话是否是当前活跃会话（用户正在查看）
  ///
  /// 如果用户正在查看该会话，则不增加未读数
  final bool Function(String conversationBareJid)? isActiveConversation;

  MessageProcessor(this.currentUserBareJid, {this.isActiveConversation});

  @override
  ProcessResult process(ParsedMessage stanza) {
    // 如果是错误消息，生成错误事件
    if (stanza.isError) {
      return _processError(stanza);
    }

    // 如果是回执消息，生成回执事件
    if (stanza.isReceipt) {
      return _processReceipt(stanza);
    }

    // 如果是标记消息（已读等），生成标记事件
    if (stanza.isMarker) {
      return _processMarker(stanza);
    }

    // 如果是撤回通知，生成撤回事件
    if (stanza.isRetraction) {
      return _processRetraction(stanza);
    }

    // 如果只是聊天状态（没有实际内容），生成聊天状态事件
    if (stanza.isChatStateOnly) {
      return _processChatState(stanza);
    }

    // 如果是 MUC 邀请消息，生成群邀请事件
    if (stanza.isMucInvitation) {
      return _processMucInvitation(stanza);
    }

    // 如果是群主题变更消息（只有 subject，没有 body）
    if (stanza.isSubjectOnly) {
      return _processSubjectChange(stanza);
    }

    // 如果是编辑消息，生成编辑事件
    if (stanza.isCorrection) {
      return _processCorrection(stanza);
    }

    // 普通消息（可能是单聊、群聊、文件等）
    return _processNormalMessage(stanza);
  }

  /// 处理错误消息
  ProcessResult _processError(ParsedMessage stanza) {
    final event = MessageProcessingError(
      stanza.errorCondition ?? 'unknown-error',
      stanza.errorText ?? 'Message error',
      messageId: stanza.id,
    );

    return ProcessResult.single(event: event);
  }

  /// 处理回执消息
  ProcessResult _processReceipt(ParsedMessage stanza) {
    if (stanza.receiptId == null) {
      return const ProcessResult.empty();
    }

    // 回执消息不需要保存，只需要更新原消息的状态
    final event = MessageStatusUpdated(
      stanza.receiptId!,
      'delivered',
    );

    final action = UpdateMessageStatus(
      messageId: stanza.receiptId!,
      newStatus: MessageStatus.delivered,
    );

    return ProcessResult.singlePair(event: event, action: action);
  }

  /// 处理标记消息（已读等）
  ProcessResult _processMarker(ParsedMessage stanza) {
    if (stanza.markerId == null || stanza.markerType == null) {
      return const ProcessResult.empty();
    }

    // 转换 markerType 字符串为枚举
    ChatMarkerType? markerType;
    switch (stanza.markerType) {
      case 'received':
        markerType = ChatMarkerType.received;
        break;
      case 'displayed':
        markerType = ChatMarkerType.displayed;
        break;
      case 'acknowledged':
        markerType = ChatMarkerType.acknowledged;
        break;
    }

    if (markerType == null) {
      return const ProcessResult.empty();
    }

    final event = ChatMarkerReceived(
      stanza.markerId!,
      stanza.from,
      markerType,
    );

    // 如果是 displayed 标记，更新消息状态为已读
    PersistenceAction? action;
    if (stanza.markerType == 'displayed') {
      action = UpdateMessageStatus(
        messageId: stanza.markerId!,
        newStatus: MessageStatus.read,
      );
    }

    return ProcessResult.single(event: event, action: action);
  }

  /// 处理撤回消息
  ProcessResult _processRetraction(ParsedMessage stanza) {
    if (stanza.retractedId == null) {
      return const ProcessResult.empty();
    }

    final event = MessageRetracted(stanza.retractedId!);
    final action = RetractMessage(stanza.retractedId!);

    return ProcessResult.singlePair(event: event, action: action);
  }

  /// 处理聊天状态（输入中、暂停等）
  ProcessResult _processChatState(ParsedMessage stanza) {
    if (stanza.chatState == null) {
      return const ProcessResult.empty();
    }

    // stanza.from 是 fullJid，需要转换为 bareJid 以便正确匹配会话
    final conversationBareJid = JidHelper.toBareJid(stanza.from);
    final event = ChatStateChanged(conversationBareJid, stanza.chatState!);

    return ProcessResult.single(event: event);
  }

  /// 处理 MUC 邀请消息
  ///
  /// 同时生成事件（通知 UI）和持久化操作（防止重连丢失）
  ProcessResult _processMucInvitation(ParsedMessage stanza) {
    if (stanza.mucInviteRoomJid == null) {
      return const ProcessResult.empty();
    }

    final roomBareJid = JidHelper.normalizeBareJid(stanza.mucInviteRoomJid!);
    final inviterJid = stanza.mucInviteFromJid ?? stanza.from;

    // 1. 生成事件通知 UI
    final event = GroupInvitationReceived(
      roomBareJid,
      inviterJid,
      reason: stanza.mucInviteReason,
      password: stanza.mucInvitePassword,
    );

    // 2. 持久化邀请，防止重连后丢失
    final invitation = MucInvitation(
      roomBareJid: roomBareJid,
      inviterJid: inviterJid,
      reason: stanza.mucInviteReason,
      password: stanza.mucInvitePassword,
    );
    final action = SaveMucInvitation(invitation);

    return ProcessResult.singlePair(event: event, action: action);
  }

  /// 处理群主题变更消息
  ///
  /// 当群主或管理员修改群主题时，服务器会发送一条只有 subject 的 groupchat 消息
  ProcessResult _processSubjectChange(ParsedMessage stanza) {
    if (stanza.subject == null) {
      return const ProcessResult.empty();
    }

    // 提取房间 JID
    final roomBareJid = JidHelper.toBareJid(stanza.from);

    imLog('收到群主题变更: room=$roomBareJid, subject=${stanza.subject}',
        tag: 'MessageProcessor');

    // 生成更新群主题的 action
    final action = UpdateGroupSubject(roomBareJid, stanza.subject!);

    // 生成群事件通知 UI
    final event = GroupEventReceived(
      roomBareJid,
      GroupEventType.subjectChanged,
      {'subject': stanza.subject},
    );

    return ProcessResult.singlePair(event: event, action: action);
  }

  /// 处理消息编辑
  ProcessResult _processCorrection(ParsedMessage stanza) {
    if (stanza.replaceId == null || stanza.body == null) {
      return const ProcessResult.empty();
    }

    final event = MessageEdited(
      stanza.replaceId!,
      stanza.body!,
      editedAt: stanza.effectiveTimestamp,
    );

    final action = UpdateMessageContent(
      messageId: stanza.replaceId!,
      newBody: stanza.body!,
      editedAt: stanza.effectiveTimestamp,
    );

    return ProcessResult.singlePair(event: event, action: action);
  }

  /// 处理普通消息（单聊、群聊、文件等）
  ProcessResult _processNormalMessage(ParsedMessage stanza) {
    // 过滤不应存储/计入未读的消息类型
    // 1. headline: 通知类消息，不期望回复
    // 2. error: 错误消息，已在 _processError 中处理
    if (stanza.type == 'headline' || stanza.type == 'error') {
      imLog('跳过消息: type=${stanza.type}, 不存储/不计入未读', tag: 'MessageProcessor');
      return const ProcessResult.empty();
    }

    // 防御性检查：回执和标记消息不应该走到这里
    // 但如果因为解析问题漏过了前面的检查，在这里再拦截一次
    if (stanza.isReceipt || stanza.isMarker) {
      imLog('跳过回执/标记消息: id=${stanza.id}, isReceipt=${stanza.isReceipt}, isMarker=${stanza.isMarker}', tag: 'MessageProcessor');
      return const ProcessResult.empty();
    }

    // 过滤空消息（body 为空且不是文件消息）
    final hasBody = stanza.body != null && stanza.body!.trim().isNotEmpty;
    final isFileMessage = stanza.isFileTransfer;
    if (!hasBody && !isFileMessage) {
      imLog('跳过空消息: id=${stanza.id}, body为空且非文件消息', tag: 'MessageProcessor');
      return const ProcessResult.empty();
    }

    // 判断是否是自己发送的消息
    final sentByMe = isSentByMe(
      stanza.from,
      messageType: stanza.type,
      senderNickname: stanza.senderNickname,
    );

    // 确定消息内容类型
    final contentType = determineContentType(stanza);

    // 提取媒体信息（如果是文件消息）
    final mediaInfo = extractMediaInfo(stanza);

    // 调试日志：打印消息处理详情
    imLog('处理消息: id=${stanza.id}, type=${stanza.type}, fileUrl=${stanza.fileUrl}, mimeType=${stanza.mimeType}, isFileTransfer=${stanza.isFileTransfer}, contentType=$contentType, mediaInfo=$mediaInfo', tag: 'MessageProcessor');

    // 提取回复信息（如果是回复消息）
    final replyInfo = extractReplyInfo(stanza);

    // 创建 ImMessage 实体
    final message = ImMessage(
      id: stanza.id,
      fromJid: stanza.from,
      toJid: stanza.to,
      body: stanza.body ?? '',
      timestamp: stanza.effectiveTimestamp,
      type: stanza.type,
      isRead: false,
      isSentByMe: sentByMe,
      status: sentByMe ? MessageStatus.sent : MessageStatus.delivered,
      senderNickname: stanza.senderNickname,
      contentType: contentType,
      media: mediaInfo,
      reply: replyInfo,
      // XEP-0359: 服务器分配的 stanzaId 和 stanzaIdBy（用于 MAM 增量同步）
      stanzaId: stanza.stanzaId,
      stanzaIdBy: stanza.stanzaIdBy,
    );

    // 创建事件和操作
    final events = <IMEvent>[];
    final actions = <PersistenceAction>[];

    // 1. 主事件：消息接收（无论是否保存，UI 都需要显示）
    events.add(MessageReceived(message));

    // 2. 检查 hints 决定是否持久化
    final shouldStore = !shouldSkipStorage(stanza.hints);

    // 获取会话 JID（在 shouldStore 判断之前，因为后面也需要用）
    final conversationBareJid = getConversationJid(stanza);

    if (shouldStore) {
      // 2a. 主操作：保存消息
      // 检查是否是当前活跃会话（用户正在查看）
      final isActive = isActiveConversation?.call(conversationBareJid) ?? false;

      // 如果不是自己发的消息，且不是当前活跃会话，使用 SaveMessageWithUnread 原子操作
      // 这样可以避免 MAM 同步时对已存在消息重复增加未读数
      if (!sentByMe && !isActive) {
        actions.add(SaveMessageWithUnread(
          message: message,
          conversationBareJid: conversationBareJid,
        ));

        events.add(ConversationUpdated(
          conversationBareJid,
          lastMessagePreview: getMessagePreview(message),
          unreadDelta: 1,
        ));
      } else {
        // 自己发的消息 或 当前活跃会话，不增加未读数
        actions.add(SaveMessage(message));

        if (!sentByMe && isActive) {
          // 当前活跃会话收到新消息，更新会话但不增加未读数
          events.add(ConversationUpdated(
            conversationBareJid,
            lastMessagePreview: getMessagePreview(message),
            unreadDelta: 0,
          ));
        }
      }

      // 3. 更新会话（最后消息预览、时间）
      actions.add(UpdateConversationMetadata(
        conversationBareJid: conversationBareJid,
        lastMessagePreview: getMessagePreview(message),
        lastMessageTime: message.timestamp,
      ));
    }

    // 5. 如果有聊天状态，也生成聊天状态事件
    if (stanza.chatState != null) {
      // stanza.from 是 fullJid，转换为 bareJid
      final chatStateBareJid = JidHelper.toBareJid(stanza.from);
      events.add(ChatStateChanged(chatStateBareJid, stanza.chatState!));
    }

    // 6. 如果对方请求回执，且不是自己发的消息，生成回执请求事件
    if (stanza.requestReceipt && !sentByMe) {
      events.add(ReceiptRequested(stanza.id, stanza.from));
    }

    // 7. 记录在线消息的 stanzaId（用于 Gap Detection）
    //    只记录：有 stanzaId、不是 MAM 消息、需要存储的消息
    if (shouldStore && stanza.stanzaId != null && !stanza.isMamMessage) {
      actions.add(RecordOnlineStanzaId(
        conversationBareJid: conversationBareJid,
        stanzaId: stanza.stanzaId!,
      ));
    }

    return ProcessResult(events: events, actions: actions);
  }
}
