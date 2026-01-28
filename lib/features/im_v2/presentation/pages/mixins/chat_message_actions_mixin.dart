/// 消息操作 Mixin
///
/// Phase 14: 消息增强功能
///
/// 职责：
/// - 消息发送（含编辑模式）
/// - 消息撤回
/// - 消息重试
/// - 消息编辑状态管理
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../domain/usecases/message/retract_message_usecase.dart';
import '../../../domain/usecases/message/edit_message_usecase.dart';
import '../../../domain/utils/message_format_parser.dart';
import '../../providers/message/messages_provider.dart';
import '../../providers/media/upload_providers.dart';
import '../../../core/logging/im_logger.dart';
import 'chat_detail_base.dart';
import 'chat_draft_mixin.dart';

/// 消息操作 Mixin
///
/// 需要与 [ChatDetailStateBase] 和 [ChatDraftMixin] 配合使用
mixin ChatMessageActionsMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T>, ChatDraftMixin<T> {
  // ===========================================================================
  // 消息发送
  // ===========================================================================

  /// 发送消息（支持编辑模式和回复模式）
  Future<void> onSendMessage(String text) async {
    if (text.isEmpty || isSending) return;

    setState(() => isSending = true);

    try {
      final actions = ref.read(messageActionsProvider);

      // Phase 14: 编辑模式
      if (editingMessageId != null) {
        final result = await actions.editMessage(editingMessageId!, text);
        if (mounted) {
          final l10n = AppLocalizations.of(context);
          switch (result) {
            case EditSuccess():
              showSnackBar(l10n.messageEdited);
              // 清除编辑状态和草稿
              setState(() {
                editingMessageId = null;
                editingMessageOriginalText = null;
              });
              // 编辑成功后也需要清除草稿，避免下次进入加载旧草稿
              await clearDraft();
              break;
            case EditFailure(:final reason, :final message):
              _showEditFailureSnackBar(reason, message);
          }
        }
      } else {
        // 正常发送模式（可能带回复）
        await actions.sendMessage(
          toBareJid: conversationId,
          body: text,
          isGroupChat: isGroupChat,
          replyToId: replyingToMessageId,
          replyToBody: replyingToMessageBody,
          replyToSenderName: replyingToSenderName,
        );

        // 发送成功后清除草稿和回复状态
        await clearDraft();
        _clearReplyState();

        // 注意：不再手动调用 scrollToBottom()
        // flutter_chat_ui 的 shouldScrollToEndWhenSendingMessage 参数会自动处理
        // 手动调用会导致滚动到错误位置（index 0 是最老消息，不是最新消息）
      }
    } finally {
      if (mounted) {
        setState(() => isSending = false);
      }
    }
  }

  /// 显示编辑失败提示
  void _showEditFailureSnackBar(EditFailureReason reason, String? message) {
    final l10n = AppLocalizations.of(context);
    switch (reason) {
      case EditFailureReason.messageNotFound:
        showSnackBar(l10n.messageNotFound);
        break;
      case EditFailureReason.notSentByMe:
        showSnackBar(l10n.canOnlyEditOwnMessage);
        break;
      case EditFailureReason.alreadyRetracted:
        showSnackBar(l10n.cannotEditRetractedMessage);
        break;
      case EditFailureReason.sameContent:
        showSnackBar(l10n.messageContentUnchanged);
        break;
      case EditFailureReason.emptyContent:
        showSnackBar(l10n.messageCannotBeEmpty);
        break;
      case EditFailureReason.sendFailed:
        showSnackBar('${l10n.editFailed}: ${message ?? l10n.unknownError}');
        break;
    }
  }

  // ===========================================================================
  // 消息撤回
  // ===========================================================================

  /// 撤回消息
  Future<void> onRetractMessage(String messageId) async {
    final actions = ref.read(messageActionsProvider);
    final result = await actions.retractMessage(messageId);

    if (!mounted) return;

    final l10n = AppLocalizations.of(context);
    switch (result) {
      case RetractSuccess():
        showSnackBar(l10n.messageRetracted);
        break;
      case RetractFailure(:final reason, :final message):
        _showRetractFailureSnackBar(reason, message);
    }
  }

  /// 显示撤回失败提示
  void _showRetractFailureSnackBar(
    RetractFailureReason reason,
    String? message,
  ) {
    final l10n = AppLocalizations.of(context);
    switch (reason) {
      case RetractFailureReason.messageNotFound:
        showSnackBar(l10n.messageNotFound);
        break;
      case RetractFailureReason.notSentByMe:
        showSnackBar(l10n.canOnlyRetractOwnMessage);
        break;
      case RetractFailureReason.timeLimitExceeded:
        showSnackBar(message ?? l10n.retractTimeLimitExceeded);
        break;
      case RetractFailureReason.alreadyRetracted:
        showSnackBar(l10n.messageAlreadyRetracted);
        break;
      case RetractFailureReason.sendFailed:
        showSnackBar('${l10n.retractFailed}: ${message ?? l10n.unknownError}');
        break;
    }
  }

  // ===========================================================================
  // 消息删除（本地删除）
  // ===========================================================================

  /// 删除消息（仅本地删除，不通知服务器）
  ///
  /// 🔧 修复：传入 conversationId 以便删除后更新会话的 lastMessage
  Future<void> onDeleteMessage(String messageId) async {
    final l10n = AppLocalizations.of(context);
    final actions = ref.read(messageActionsProvider);
    try {
      await actions.deleteMessage(messageId, conversationBareJid: conversationId);
      if (mounted) {
        showSnackBar(l10n.messageDeleted);
      }
    } catch (e) {
      if (mounted) {
        showSnackBar('${l10n.deleteFailed}: $e');
      }
    }
  }

  // ===========================================================================
  // 消息重试
  // ===========================================================================

  /// 重试发送失败的消息
  Future<void> onRetryMessage(String messageId) async {
    final l10n = AppLocalizations.of(context);
    showSnackBar(l10n.retrying);

    final actions = ref.read(messageActionsProvider);
    final result = await actions.resendMessage(messageId);

    if (!mounted) return;

    if (result.success) {
      showSnackBar(l10n.sendSuccess);
    } else {
      showSnackBar('${l10n.sendFailed}: ${result.errorMessage ?? l10n.unknownError}');
    }
  }

  /// 重试媒体上传
  ///
  /// [messageId] 消息 ID
  /// [localFilePath] 本地文件路径
  /// [contentType] 内容类型 ('image', 'video', 'file')
  /// [mimeType] MIME 类型（仅 file 类型需要）
  void onRetryMediaUpload(
    String messageId,
    String localFilePath,
    String contentType,
    String? mimeType,
  ) {
    final l10n = AppLocalizations.of(context);
    showSnackBar(l10n.retrying);

    final uploadQueue = ref.read(mediaUploadQueueProvider);
    uploadQueue.retry(
      messageId: messageId,
      localFilePath: localFilePath,
      contentType: contentType,
      mimeType: mimeType,
    ).then((result) {
      if (!mounted) return;
      if (result.isSuccess) {
        showSnackBar(l10n.sendSuccess);
      } else {
        showSnackBar('${l10n.sendFailed}: ${result.errorMessage ?? l10n.unknownError}');
      }
    });
  }

  /// 继续媒体上传（暂停后继续）
  ///
  /// [messageId] 消息 ID
  ///
  /// 🔧 修复：不只是改变状态，还要将任务重新加入上传队列
  /// 注意：HTTP 上传不支持断点续传，会从头开始上传
  void onResumeMediaUpload(String messageId) {
    final uploadTasksNotifier = ref.read(uploadTasksProvider.notifier);
    final task = uploadTasksNotifier.getTask(messageId);

    if (task == null) {
      imLogWarn('上传任务不存在: $messageId', tag: 'ChatMessageActions');
      return;
    }

    final l10n = AppLocalizations.of(context);
    showSnackBar(l10n.retrying);

    final uploadQueue = ref.read(mediaUploadQueueProvider);
    uploadQueue.retry(
      messageId: messageId,
      localFilePath: task.localFilePath,
      contentType: task.contentType,
    ).then((result) {
      if (!mounted) return;
      if (result.isSuccess) {
        showSnackBar(l10n.sendSuccess);
      } else {
        showSnackBar('${l10n.sendFailed}: ${result.errorMessage ?? l10n.unknownError}');
      }
    });
  }

  // ===========================================================================
  // 消息编辑状态
  // ===========================================================================

  /// 开始编辑消息
  void onStartEditing(chat_core.Message message) {
    if (message is! chat_core.TextMessage) return;

    // 取消回复状态（编辑和回复互斥）
    _clearReplyState();

    setState(() {
      editingMessageId = message.id;
      editingMessageOriginalText = message.text;
    });

    // 设置输入框文本并聚焦
    WidgetsBinding.instance.addPostFrameCallback((_) {
      inputKey.currentState?.setEditingText(message.text);
    });
  }

  /// 取消编辑
  void onCancelEditing() {
    setState(() {
      editingMessageId = null;
      editingMessageOriginalText = null;
    });

    // 清空输入框
    WidgetsBinding.instance.addPostFrameCallback((_) {
      inputKey.currentState?.setEditingText('');
    });
  }

  // ===========================================================================
  // Phase 14.3: 消息回复状态
  // ===========================================================================

  /// 开始回复消息
  void onStartReplying(chat_core.Message message, {required String senderName}) {
    // 取消编辑状态（编辑和回复互斥）
    if (editingMessageId != null) {
      onCancelEditing();
    }

    final l10n = AppLocalizations.of(context);
    String? messageBody;
    if (message is chat_core.TextMessage) {
      // 🔧 修复：转换为纯文本，避免暴露 @提及中的 bareJid
      messageBody = ImMessageFormatParser.getPlainText(message.text);
    } else if (message is chat_core.ImageMessage) {
      messageBody = l10n.imageMessage;
    } else if (message is chat_core.FileMessage) {
      messageBody = l10n.fileMessage;
    } else {
      messageBody = l10n.messageText;
    }

    setState(() {
      replyingToMessageId = message.id;
      replyingToMessageBody = messageBody;
      replyingToSenderName = senderName;
    });

    // 聚焦输入框
    WidgetsBinding.instance.addPostFrameCallback((_) {
      inputKey.currentState?.requestFocus();
    });
  }

  /// 取消回复
  void onCancelReplying() {
    _clearReplyState();
  }

  /// 清除回复状态
  void _clearReplyState() {
    if (replyingToMessageId != null) {
      setState(() {
        replyingToMessageId = null;
        replyingToMessageBody = null;
        replyingToSenderName = null;
      });
    }
  }

  // ===========================================================================
  // 工具方法
  // ===========================================================================

  /// 显示提示
  void showSnackBar(String message) {
    AppToast.info(context, message);
  }
}
