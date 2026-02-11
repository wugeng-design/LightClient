/// 聊天事件处理 Mixin
///
/// Phase 12: 聊天核心功能
///
/// 职责：
/// - 消息长按菜单处理
/// - 消息转发
/// - @提及点击
/// - 更多按钮导航
/// - 图片发送
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../../../core/config/dist_config.dart';
import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../core/logging/im_logger.dart';
import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/mappers/message_mapper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../../domain/entities/conversation.dart';
import '../../../domain/entities/im_message.dart';
import '../../../domain/entities/group_member.dart';
import '../../../domain/utils/message_format_parser.dart';
import '../../widgets/business/message_long_press_menu.dart';
import '../../widgets/business/forward_message_sheet.dart';
import '../../widgets/business/message_input_models.dart' show MentionableMember;
import '../../providers/message/messages_provider.dart';
import '../../../domain/usecases/message/send_message_usecase.dart' show SendMessageResult;
import '../../providers/user/im_session_provider.dart' show imUserBareJidProvider;
import '../../providers/group/group_members_provider.dart';
import '../../providers/media/upload_providers.dart';
import '../../../data/features/media/upload/upload_types.dart' show MediaValidationException;
import '../chat/chat_detail_page.dart';
import '../contact/contact_detail_page.dart';
import '../group/detail/group_detail_page.dart';
import '../chat/chat_settings_page.dart';
import 'chat_detail_base.dart';

/// 聊天事件处理 Mixin
///
/// 提供聊天页面的事件处理逻辑，包括：
/// - 消息长按菜单
/// - 消息转发
/// - @提及点击
/// - 更多按钮导航
/// - 图片发送
mixin ChatEventHandlersMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {
  /// 消息长按处理
  Future<void> handleMessageLongPress(
    chat_core.Message message,
    LongPressStartDetails? details,
    String currentUserBareJid,
    Conversation conversation,
  ) async {
    // 公告群和系统通知完全不显示长按菜单
    if (conversation.isAnnouncementGroup || conversation.isSystemChat) return;

    // 系统消息（时间分隔线等）不显示菜单
    if (message is chat_core.SystemMessage) return;

    // 已撤回的消息不显示菜单
    if (message.metadata?['isRetracted'] == true) return;

    final position = details?.globalPosition ?? Offset.zero;
    if (position == Offset.zero) return;

    // 不收起键盘，让菜单直接显示在键盘上方
    // 菜单的位置计算会考虑键盘高度 (viewInsets)

    final isSentByMe = message.authorId == currentUserBareJid;
    // 公告群或系统通知隐藏回复按钮
    final hideReply = conversation.isAnnouncementGroup || conversation.isSystemChat;
    final action = await MessageLongPressMenu.show(
      context: context,
      message: message,
      isSentByMe: isSentByMe,
      position: position,
      hideReply: hideReply,
    );

    if (action == null || !mounted) return;

    switch (action) {
      case MessageMenuAction.copy:
        showSnackBar('已复制');
        break;
      case MessageMenuAction.edit:
        onStartEditing(message);
        break;
      case MessageMenuAction.reply:
        // 获取发送者名称
        final l10n = AppLocalizations.of(context);
        final senderName = isSentByMe
            ? l10n.me
            : (isGroupChat
                ? ref.read(groupMemberNicknameProvider((
                    groupBareJid: conversationId,
                    memberJid: message.authorId,
                  )))
                : conversation.name);
        onStartReplying(message, senderName: senderName);
        break;
      case MessageMenuAction.forward:
        await handleForwardMessage(message);
        break;
      case MessageMenuAction.retract:
        await onRetractMessage(message.id);
        break;
      case MessageMenuAction.delete:
        await onDeleteMessage(message.id);
        break;
      case MessageMenuAction.retry:
        await onRetryMessage(message.id);
        break;
      case MessageMenuAction.multiSelect:
        // Phase 21: 进入多选模式并选中当前消息
        toggleSelectionMode();
        toggleMessageSelection(message.id);
        break;
      case MessageMenuAction.debug:
        await _handleDebugCopyMessage(message.id);
        break;
    }
  }

  /// Debug: 复制消息 JSON 到剪贴板
  Future<void> _handleDebugCopyMessage(String messageId) async {
    try {
      final messagesDao = ref.read(messagesDaoProvider);
      final dbMessage = await messagesDao.getById(messageId);

      if (dbMessage == null) {
        showSnackBar('消息未找到: $messageId');
        return;
      }

      // 转换为 ImMessage 并获取 JSON
      final imMessage = MessageMapper.toDomain(dbMessage);
      final json = imMessage.toJson();

      // 格式化 JSON（便于阅读）
      const encoder = JsonEncoder.withIndent('  ');
      final formattedJson = encoder.convert(json);

      // 复制到剪贴板
      await Clipboard.setData(ClipboardData(text: formattedJson));
      showSnackBar('已复制消息 JSON');

      // 同时打印到控制台（方便开发调试）
      imLog('Debug Message JSON:\n$formattedJson', tag: 'Debug');
    } catch (e) {
      showSnackBar('获取消息失败: $e');
      imLogError('Debug error', tag: 'Debug', error: e);
    }
  }

  /// 转发消息处理
  Future<void> handleForwardMessage(chat_core.Message message) async {
    final l10n = AppLocalizations.of(context);

    imLog('===== 单条转发开始 =====', tag: '转发诊断');
    imLog('消息类型: ${message.runtimeType}, id=${message.id}', tag: '转发诊断');

    // 获取消息预览文本
    // 🔧 修复：文本消息转换为纯文本，避免暴露 @提及中的 bareJid
    String messagePreview;
    if (message is chat_core.TextMessage) {
      messagePreview = ImMessageFormatParser.getPlainText(message.text);
    } else if (message is chat_core.ImageMessage) {
      messagePreview = l10n.imageMessage;
    } else if (message is chat_core.VideoMessage) {
      messagePreview = l10n.videoMessage;
    } else if (message is chat_core.AudioMessage) {
      messagePreview = l10n.audioMessage;
    } else if (message is chat_core.FileMessage) {
      messagePreview = l10n.fileMessage;
    } else {
      messagePreview = l10n.messageText;
    }

    // 显示转发选择器（排除当前会话）
    final targetConversation = await ForwardMessageSheet.show(
      context: context,
      ref: ref,
      messagePreview: messagePreview,
      excludeConversationId: conversationId,
    );

    if (targetConversation == null || !mounted) {
      imLog('用户取消或组件卸载', tag: '转发诊断');
      return;
    }

    final targetJid = targetConversation.roomBareJid;
    imLog('目标: $targetJid', tag: '转发诊断');

    // 执行转发：发送相同内容到目标会话
    final isTargetGroup = JidHelper.isGroupJid(targetJid);

    try {
      // 查找原始 ImMessage 获取完整信息
      final imMessage = await _findImMessageById(message.id);

      if (imMessage == null) {
        imLogWarn('未找到原始消息: ${message.id}', tag: '转发诊断');
        if (mounted) {
          showSnackBar(l10n.forwardFailed);
        }
        return;
      }

      imLog(
        '原始消息: contentType=${imMessage.contentType}, hasMedia=${imMessage.media != null}, body长度=${imMessage.body.length}',
        tag: '转发诊断',
      );

      // 统一使用与多选相同的逻辑判断
      final media = imMessage.media;
      final hasRemoteMedia = media != null &&
          media.fileUrl.isNotEmpty &&
          (media.fileUrl.startsWith('http://') || media.fileUrl.startsWith('https://'));
      final hasLocalMedia = media != null &&
          media.fileUrl.isNotEmpty &&
          !media.fileUrl.startsWith('http://') &&
          !media.fileUrl.startsWith('https://');

      imLog(
        '转发分支判断: hasRemoteMedia=$hasRemoteMedia, hasLocalMedia=$hasLocalMedia',
        tag: '转发诊断',
      );

      // 判断是否是媒体类型消息
      final isMediaType = imMessage.contentType != MessageContentType.text &&
          imMessage.contentType != MessageContentType.system;

      SendMessageResult? result;

      if (hasRemoteMedia) {
        // 媒体消息：使用 forwardMessage 转发完整消息（含媒体）
        imLog('走 forwardMessage 分支（媒体消息）', tag: '转发诊断');
        result = await ref.read(messageActionsProvider).forwardMessage(
          message: imMessage,
          toBareJid: targetJid,
          isGroupChat: isTargetGroup,
        );
      } else if (hasLocalMedia) {
        // 本地媒体消息（未上传完成），无法转发
        imLogWarn('本地媒体消息未上传完成，无法转发', tag: '转发诊断');
        if (mounted) {
          showSnackBar(l10n.forwardFailedMediaNotReady);
        }
        return;
      } else if (isMediaType) {
        // 媒体类型但无有效媒体 URL，无法转发
        imLogWarn('媒体消息无有效 URL，无法转发', tag: '转发诊断');
        if (mounted) {
          showSnackBar(l10n.forwardFailed);
        }
        return;
      } else if (imMessage.body.isNotEmpty) {
        // 文本消息：只转发文本
        imLog('走 sendMessage 分支（文本消息）', tag: '转发诊断');
        result = await ref.read(messageActionsProvider).sendMessage(
          toBareJid: targetJid,
          body: imMessage.body,
          isGroupChat: isTargetGroup,
        );
      } else {
        // 空消息，无法转发
        imLogWarn('空消息，无法转发', tag: '转发诊断');
        if (mounted) {
          showSnackBar(l10n.forwardFailed);
        }
        return;
      }

      imLog('转发结果: ${result.success}, error=${result.errorMessage}', tag: '转发诊断');

      // 显示带 "查看" 按钮的 SnackBar
      if (mounted && result.success) {
        _showForwardSuccessSnackBar(targetConversation);
      } else if (mounted) {
        showSnackBar('${l10n.forwardFailed}: ${result.errorMessage}');
      }
    } catch (e) {
      imLogError('转发异常: $e', tag: '转发诊断');
      showSnackBar('${l10n.forwardFailed}: $e');
    }
  }

  /// 根据消息 ID 查找原始 ImMessage
  Future<ImMessage?> _findImMessageById(String messageId) async {
    final messagesAsync = ref.read(conversationMessagesProvider(conversationId));
    final messages = messagesAsync.valueOrNull;
    if (messages == null) return null;
    return messages.where((m) => m.id == messageId).firstOrNull;
  }

  /// 显示转发成功的 SnackBar（带 "查看" 按钮）
  void _showForwardSuccessSnackBar(ConversationDto targetConversation) {
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.forwarded),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: l10n.view,
          onPressed: () => _navigateToTargetConversation(targetConversation),
        ),
      ),
    );
  }

  /// 跳转到目标会话
  ///
  /// 直接使用选中的 ConversationDto，避免从数据库查询
  /// （apiIncremental 模式下 conversations 表可能没有完整数据）
  void _navigateToTargetConversation(ConversationDto targetConversation) {
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(conversation: targetConversation.toDomain()),
      ),
    );
  }

  /// @提及点击处理
  ///
  /// 跳转到联系人详情页
  void handleMentionTap(String mentionedBareJid, String displayName) {
    // 🔧 修复：检查空值，避免 ArgumentError
    if (mentionedBareJid.isEmpty) {
      imLogWarn('handleMentionTap: mentionedBareJid 为空，跳过', tag: 'ChatEvents');
      return;
    }

    // 规范化确保格式正确
    final bareJid = JidHelper.normalizeBareJid(mentionedBareJid);

    // v2.7.1: 直接构造 ContactInfo（uid 默认 0，详情页会查询）
    final contact = ContactInfo(
      uid: 0, // 默认值，详情页会通过 bareJid 查询真实 uid
      userBareJid: bareJid,
      nickname: displayName, // 为空时不显示，避免暴露技术 ID
      avatar: null,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student, // 默认值，详情页会更新
    );

    // 跳转到联系人详情页
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ContactDetailPage(contact: contact),
      ),
    );
  }

  /// 头像点击处理
  ///
  /// 群聊中 authorId 是 occupant JID，需要转换为 bare JID
  void handleAvatarTap(String authorId) {
    // 🔧 修复：检查空值，避免 ArgumentError
    if (authorId.isEmpty) {
      imLogWarn('handleAvatarTap: authorId 为空，跳过', tag: 'ChatEvents');
      return;
    }

    String bareJid;
    String? displayName;
    ImGroupMember? member; // v2.7.1: 保存 member 引用以获取 uid

    // 检查是否是 occupant JID（群聊格式：room@conference/nickname）
    if (isGroupChat && JidHelper.isOccupantFullJid(authorId)) {
      // 从 occupant JID 提取昵称
      displayName = JidHelper.getJidResource(authorId);

      // 尝试通过昵称查找群成员的真实 bare JID
      final membersMapAsync = ref.read(groupMemberMapProvider(conversationId));
      member = membersMapAsync.whenOrNull(
        data: (membersMap) {
          for (final m in membersMap.values) {
            if (m.nickname == displayName) {
              return m;
            }
          }
          return null;
        },
      );

      if (member != null && !member.isAnonymous && member.memberXmppJid.isNotEmpty) {
        // 找到成员且非匿名且 JID 非空，使用其真实 bare JID
        bareJid = JidHelper.normalizeBareJid(member.memberXmppJid);
      } else {
        // 未找到或匿名成员或 JID 为空，无法打开详情页
        imLog('无法打开联系人详情: 未找到成员或匿名成员或 JID 为空', tag: 'ChatEvents');
        return;
      }
    } else {
      // 单聊或已经是 bare JID
      bareJid = JidHelper.normalizeBareJid(authorId);
    }

    // v2.7.1: 直接构造 ContactInfo（从 member 获取 uid）
    final contact = ContactInfo(
      uid: member?.uid ?? 0, // 群聊从 member 获取，单聊默认 0（详情页会查询）
      userBareJid: bareJid,
      nickname: displayName ?? '', // 为空时不显示，避免暴露技术 ID
      avatar: member?.avatar,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student, // 默认值，详情页会更新
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ContactDetailPage(contact: contact),
      ),
    );
  }

  /// 头像长按处理 - 显示 Debug 信息
  ///
  /// 群聊中 authorId 是 occupant JID，展示原始信息和匹配结果
  /// 仅在非审核非 Release 模式下显示
  void handleAvatarLongPress(String authorId) {
    if (DistConfig.shouldHideDebugFeatures) return;

    String? resolvedBareJid;
    String? nickname;
    ImGroupMember? matchedMember;
    String matchStatus = '未匹配';

    // 检查是否是 occupant JID（群聊格式：room@conference/nickname）
    if (isGroupChat && JidHelper.isOccupantFullJid(authorId)) {
      // 从 occupant JID 提取昵称
      nickname = JidHelper.getJidResource(authorId);

      // 尝试通过昵称查找群成员的真实 bare JID
      final membersMapAsync = ref.read(groupMemberMapProvider(conversationId));
      matchedMember = membersMapAsync.whenOrNull(
        data: (membersMap) {
          for (final m in membersMap.values) {
            if (m.nickname == nickname) {
              return m;
            }
          }
          return null;
        },
      );

      if (matchedMember != null && matchedMember.memberXmppJid.isNotEmpty) {
        resolvedBareJid = JidHelper.normalizeBareJid(matchedMember.memberXmppJid);
        matchStatus = matchedMember.isAnonymous ? '匿名成员' : '已匹配';
      } else {
        matchStatus = matchedMember != null ? 'JID为空' : '未找到成员';
      }
    } else if (authorId.isNotEmpty) {
      // 单聊或已经是 bare JID
      resolvedBareJid = JidHelper.normalizeBareJid(authorId);
      matchStatus = '直接解析';
    }

    // 显示 Debug 对话框
    _showAvatarDebugDialog(
      authorId: authorId,
      nickname: nickname,
      resolvedBareJid: resolvedBareJid,
      matchedMember: matchedMember,
      matchStatus: matchStatus,
    );
  }

  /// 显示头像 Debug 信息对话框
  void _showAvatarDebugDialog({
    required String authorId,
    String? nickname,
    String? resolvedBareJid,
    ImGroupMember? matchedMember,
    required String matchStatus,
  }) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.bug_report, size: 24),
            SizedBox(width: 8),
            Text('Avatar Debug Info', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDebugSection('原始信息', [
                'authorId: $authorId',
                'isOccupantJid: ${JidHelper.isOccupantFullJid(authorId)}',
                'extractedNickname: ${nickname ?? "N/A"}',
              ]),
              const SizedBox(height: 12),
              _buildDebugSection('匹配结果', [
                'status: $matchStatus',
                'resolvedBareJid: ${resolvedBareJid ?? "N/A"}',
              ]),
              if (matchedMember != null) ...[
                const SizedBox(height: 12),
                _buildDebugSection('匹配到的成员', [
                  'memberXmppJid: ${matchedMember.memberXmppJid}',
                  'nickname: ${matchedMember.nickname}',
                  'role: ${matchedMember.role.name}',
                  'isOwner: ${matchedMember.isOwner}',
                  'isAdmin: ${matchedMember.isAdmin}',
                  'isAnonymous: ${matchedMember.isAnonymous}',
                  'userId: ${matchedMember.userId}',
                ]),
              ],
              const SizedBox(height: 12),
              _buildDebugSection('会话信息', [
                'conversationId: $conversationId',
                'isGroupChat: $isGroupChat',
              ]),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              // 复制所有信息到剪贴板
              final info = '''
authorId: $authorId
isOccupantJid: ${JidHelper.isOccupantFullJid(authorId)}
extractedNickname: ${nickname ?? "N/A"}
matchStatus: $matchStatus
resolvedBareJid: ${resolvedBareJid ?? "N/A"}
${matchedMember != null ? '''
memberXmppJid: ${matchedMember.memberXmppJid}
memberNickname: ${matchedMember.nickname}
role: ${matchedMember.role.name}
isOwner: ${matchedMember.isOwner}
isAdmin: ${matchedMember.isAdmin}
isAnonymous: ${matchedMember.isAnonymous}
userId: ${matchedMember.userId}
''' : ''}
conversationId: $conversationId
isGroupChat: $isGroupChat
''';
              Clipboard.setData(ClipboardData(text: info));
              Navigator.of(dialogContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Debug info copied to clipboard')),
              );
            },
            child: const Text('Copy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// 构建 Debug 信息区域
  Widget _buildDebugSection(String title, List<String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: Colors.blue,
          ),
        ),
        const SizedBox(height: 4),
        ...items.map((item) => Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 2),
          child: SelectableText(
            item,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
        )),
      ],
    );
  }

  /// 更多按钮点击
  void handleMorePressed(Conversation conversation) {
    if (conversation.isGroup) {
      // 群聊：跳转群详情页
      // ⭐ 阶段3优化：只传 groupBareJid，群名通过 Provider 获取
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GroupDetailPage(
            groupBareJid: conversation.id,
          ),
        ),
      );
    } else {
      // 单聊：跳转会话设置页
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatSettingsPage(conversation: conversation),
        ),
      );
    }
  }

  /// Phase 19: 单图选择处理（拍照）
  /// Phase 20: 乐观发送 - 立即显示占位消息，后台处理上传
  ///
  /// 图片发送是后台任务，成功/失败通过消息状态和上传进度遮罩显示
  ///
  /// Phase R17-fix: 移除连接检查，使用 imUserBareJidProvider
  /// - 上传完成后，MediaMessageSender 会检查连接状态
  /// - 如果连接不可用，消息标记为 pendingSend，等待重连后自动发送
  Future<void> handleImageSelected(File imageFile) async {
    imLog('📷 图片选择，开始发送', tag: 'UI');

    // Phase R17-fix: 使用业务用户 JID（始终可用），移除连接检查
    // 连接状态由 MediaMessageSender 在上传成功后处理
    final currentUserBareJid = ref.read(imUserBareJidProvider);

    final messageType = isGroupChat ? 'groupchat' : 'chat';

    final sender = ref.read(mediaMessageSenderProvider);

    try {
      // Phase 20: 使用乐观发送，立即返回（<500ms）
      // 消息气泡立即显示本地图片，上传进度通过 MediaUploadOverlay 显示
      await sender.sendImageOptimistic(
        file: imageFile,
        toJid: conversationId,
        fromJid: currentUserBareJid,
        type: messageType,
      );

      imLog('📷 乐观发送已返回', tag: 'UI');

      // 发送成功后滚动到底部，确保新消息可见
      scrollToBottom();
    } on MediaValidationException catch (e) {
      // 校验失败（格式、大小、Magic Bytes）- 使用灰色 Toast 显示
      AppToast.globalValidationError(e.message);
    } catch (e) {
      // 其他错误
      AppToast.globalError(e.toString());
    }
  }

  /// Phase 19: 多图选择处理（相册多选，最多9张）
  /// Phase 20: 乐观发送 - 每张图片立即显示占位消息，后台处理上传
  ///
  /// 图片发送是后台任务，成功/失败通过消息状态和上传进度遮罩显示
  ///
  /// **优化**：并发处理（最多 3 张同时），避免顺序 await 导致的累积卡顿
  ///
  /// Phase R17-fix: 移除连接检查，使用 imUserBareJidProvider
  Future<void> handleMultipleImagesSelected(List<File> imageFiles) async {
    if (imageFiles.isEmpty) return;

    imLog('📷 多图选择，开始发送 ${imageFiles.length} 张图片（并发模式）', tag: 'UI');

    // Phase R17-fix: 使用业务用户 JID（始终可用），移除连接检查
    final currentUserBareJid = ref.read(imUserBareJidProvider);

    final messageType = isGroupChat ? 'groupchat' : 'chat';
    final sender = ref.read(mediaMessageSenderProvider);

    // 并发限制：最多 3 张同时处理
    const maxConcurrent = 3;
    final errors = <String>[];

    // 分批并发处理
    for (var i = 0; i < imageFiles.length; i += maxConcurrent) {
      final batch = imageFiles.skip(i).take(maxConcurrent).toList();

      // 并发发送这一批
      final results = await Future.wait(
        batch.map((imageFile) async {
          try {
            await sender.sendImageOptimistic(
              file: imageFile,
              toJid: conversationId,
              fromJid: currentUserBareJid,
              type: messageType,
            );
            return null; // 成功返回 null
          } on MediaValidationException catch (e) {
            return e.message; // 校验失败返回错误消息
          } catch (e) {
            return e.toString(); // 其他错误
          }
        }),
        eagerError: false, // 不要因为一个失败就中断其他
      );

      // 收集错误
      errors.addAll(results.whereType<String>());
    }

    // 显示错误（如果有）
    // 使用全局 Toast，避免第三方选择器返回后 context 失效
    if (errors.isNotEmpty) {
      AppToast.globalValidationError(errors.first);
    }

    imLog('📷 多图乐观发送已完成，失败: ${errors.length}/${imageFiles.length}', tag: 'UI');

    // 发送成功后滚动到底部，确保新消息可见
    scrollToBottom();
  }

  /// Phase 19: 视频选择处理
  /// Phase 20: 乐观发送 - 立即显示占位消息，后台处理上传
  ///
  /// 视频发送是后台任务，成功/失败通过消息状态和上传进度遮罩显示
  ///
  /// Phase R17-fix: 使用 imUserBareJidProvider，移除连接依赖
  Future<void> handleVideoSelected(File videoFile) async {
    imLog('🎬 视频选择，开始发送', tag: 'UI');

    // Phase R17-fix: 使用业务用户 JID（始终可用）
    final currentUserBareJid = ref.read(imUserBareJidProvider);
    final messageType = isGroupChat ? 'groupchat' : 'chat';

    final sender = ref.read(mediaMessageSenderProvider);

    try {
      // Phase 20: 使用乐观发送，立即返回
      // 消息气泡立即显示本地视频缩略图，上传进度通过 MediaUploadOverlay 显示
      await sender.sendVideoOptimistic(
        file: videoFile,
        toJid: conversationId,
        fromJid: currentUserBareJid,
        type: messageType,
      );

      imLog('🎬 乐观发送已返回', tag: 'UI');

      // 发送成功后滚动到底部，确保新消息可见
      scrollToBottom();
    } on MediaValidationException catch (e) {
      // 校验失败（格式、大小、Magic Bytes）- 使用灰色 Toast 显示
      AppToast.globalValidationError(e.message);
    } catch (e) {
      // 其他错误
      AppToast.globalError(e.toString());
    }
  }

  /// Phase 19: 文件选择处理
  /// Phase 20: 乐观发送 - 立即显示占位消息，后台处理上传
  ///
  /// 文件发送是后台任务，成功/失败通过消息状态和上传进度遮罩显示
  ///
  /// Phase R17-fix: 使用 imUserBareJidProvider，移除连接依赖
  Future<void> handleFileSelected(File file) async {
    imLog('📁 文件选择，开始发送', tag: 'UI');

    // Phase R17-fix: 使用业务用户 JID（始终可用）
    final currentUserBareJid = ref.read(imUserBareJidProvider);
    final messageType = isGroupChat ? 'groupchat' : 'chat';

    final sender = ref.read(mediaMessageSenderProvider);

    try {
      // Phase 20: 使用乐观发送，立即返回
      // 消息气泡立即显示文件信息，上传进度通过 MediaUploadOverlay 显示
      await sender.sendFileOptimistic(
        file: file,
        toJid: conversationId,
        fromJid: currentUserBareJid,
        type: messageType,
      );

      imLog('📁 乐观发送已返回', tag: 'UI');

      // 发送成功后滚动到底部，确保新消息可见
      scrollToBottom();
    } on MediaValidationException catch (e) {
      // 校验失败（格式、大小）- 使用灰色 Toast 显示
      AppToast.globalValidationError(e.message);
    } catch (e) {
      // 其他错误
      AppToast.globalError(e.toString());
    }
  }

  /// Phase 13: 检查是否有成员因昵称为空被过滤
  ///
  /// 用于在 @ 面板激活时显示 toast 提示
  bool hasMembersWithEmptyNickname() {
    if (!isGroupChat) return false;

    final membersAsync = ref.read(groupMembersProvider(conversationId));
    return membersAsync.whenOrNull(
          data: (members) => members.any((m) => m.nickname.isEmpty),
        ) ??
        false;
  }

  /// Phase 13: 获取可提及的群成员列表
  ///
  /// Fix: 添加去重和过滤逻辑
  /// - 根据 JID 去重（避免重复数据）
  /// - 过滤群聊 JID（只保留个人用户）
  /// - 过滤昵称为空的成员
  List<MentionableMember> getMentionableMembers() {
    if (!isGroupChat) return const [];

    final membersAsync = ref.watch(groupMembersProvider(conversationId));
    return membersAsync.when(
      data: (members) {
        // 使用 Set 去重
        final seenJids = <String>{};
        final result = <MentionableMember>[];

        for (final m in members) {
          // 🔧 修复：跳过空 JID，避免 ArgumentError
          if (m.memberXmppJid.isEmpty) {
            continue;
          }

          // 使用 bareJid，不需要 resource 部分
          final memberBareJid = JidHelper.normalizeBareJid(m.memberXmppJid);

          // 过滤：跳过群聊 JID（只保留个人用户）
          if (JidHelper.isGroupJid(memberBareJid)) {
            continue;
          }

          // 去重：跳过已添加的 JID
          if (seenJids.contains(memberBareJid)) {
            continue;
          }
          seenJids.add(memberBareJid);

          // 🔧 过滤：跳过昵称为空的成员（后端数据问题，显示 toast 提示）
          if (m.nickname.isEmpty) {
            continue;
          }

          result.add(MentionableMember(
            userBareJid: memberBareJid,
            nickname: m.nickname,
            avatarUrl: null, // TODO: 添加成员头像
          ));
        }

        return result;
      },
      loading: () => const [],
      error: (e, s) => const [],
    );
  }

  // ===========================================================================
  // 需要子类或其他 Mixin 提供的方法
  // ===========================================================================

  /// 显示 SnackBar
  void showSnackBar(String message);

  /// 开始编辑消息（由 ChatMessageActionsMixin 提供）
  void onStartEditing(chat_core.Message message);

  /// 开始回复消息（由 ChatMessageActionsMixin 提供）
  void onStartReplying(chat_core.Message message, {required String senderName});

  /// 撤回消息（由 ChatMessageActionsMixin 提供）
  Future<void> onRetractMessage(String messageId);

  /// 删除消息（由 ChatMessageActionsMixin 提供）
  Future<void> onDeleteMessage(String messageId);

  /// 重试发送消息（由 ChatMessageActionsMixin 提供）
  Future<void> onRetryMessage(String messageId);

  /// 切换多选模式（由 ChatMultiSelectMixin 提供）
  void toggleSelectionMode();

  /// 切换消息选中状态（由 ChatMultiSelectMixin 提供）
  void toggleMessageSelection(String messageId);

  /// 更新状态
  @override
  void setState(VoidCallback fn);
}
