/// 多选模式 Mixin - Phase 21
///
/// 功能:
/// - 切换多选模式
/// - 选择/取消选择消息
/// - 批量转发消息
/// - 批量删除消息
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../domain/entities/im_message.dart';
import '../../../domain/utils/message_format_parser.dart';
import '../../providers/message/messages_provider.dart';
import '../../widgets/business/forward_message_sheet.dart';
import '../chat/chat_detail_page.dart';
import 'chat_detail_base.dart';

/// 多选模式 Mixin
///
/// 提供消息多选、批量转发、批量删除功能
mixin ChatMultiSelectMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {
  // ===========================================================================
  // 多选模式切换
  // ===========================================================================

  /// 进入/退出多选模式
  void toggleSelectionMode() {
    setState(() {
      isSelectionMode = !isSelectionMode;
      if (!isSelectionMode) {
        selectedMessageIds.clear();
      }
    });
    HapticFeedback.selectionClick();
  }

  /// 退出多选模式
  void exitSelectionMode() {
    if (isSelectionMode) {
      setState(() {
        isSelectionMode = false;
        selectedMessageIds.clear();
      });
    }
  }

  // ===========================================================================
  // 消息选择
  // ===========================================================================

  /// 切换消息选中状态
  void toggleMessageSelection(String messageId) {
    setState(() {
      if (selectedMessageIds.contains(messageId)) {
        selectedMessageIds.remove(messageId);
      } else {
        selectedMessageIds.add(messageId);
      }
    });
    HapticFeedback.selectionClick();
  }

  /// 检查消息是否被选中
  bool isMessageSelected(String messageId) {
    return selectedMessageIds.contains(messageId);
  }

  /// 选中数量
  int get selectedCount => selectedMessageIds.length;

  /// 是否有选中的消息
  bool get hasSelection => selectedMessageIds.isNotEmpty;

  // ===========================================================================
  // 批量操作
  // ===========================================================================

  /// 批量转发选中的消息
  Future<void> forwardSelectedMessages() async {
    imLog('===== 开始转发流程 =====', tag: '转发诊断');
    imLog('hasSelection=$hasSelection, selectedCount=$selectedCount', tag: '转发诊断');

    if (!hasSelection) {
      imLog('没有选中消息，退出', tag: '转发诊断');
      return;
    }

    // 提前获取 l10n 引用，避免 async gap 后使用 context
    final l10n = AppLocalizations.of(context);

    // 获取选中的消息内容
    final messages = await _getSelectedMessages();
    imLog('获取到 ${messages.length} 条消息', tag: '转发诊断');
    for (final m in messages) {
      imLog('  - id=${m.id}, contentType=${m.contentType}, hasMedia=${m.media != null}', tag: '转发诊断');
    }

    if (messages.isEmpty) {
      imLog('消息列表为空，退出', tag: '转发诊断');
      return;
    }

    // 构建预览文本
    final preview = messages.length == 1
        ? _getMessagePreview(messages.first)
        : l10n.messagesCount(messages.length);

    if (!mounted) {
      imLog('组件已卸载，退出', tag: '转发诊断');
      return;
    }

    // 显示转发选择器（排除当前会话）
    final targetConversation = await ForwardMessageSheet.show(
      context: context,
      ref: ref,
      messagePreview: preview,
      excludeConversationId: conversationId,
    );

    imLog('用户选择目标: targetJid=${targetConversation?.roomBareJid}', tag: '转发诊断');

    if (targetConversation == null || !mounted) {
      imLog('用户取消或组件卸载，退出', tag: '转发诊断');
      return;
    }

    // 执行批量转发
    final targetJid = targetConversation.roomBareJid;
    final isTargetGroup = JidHelper.isGroupJid(targetJid);

    try {
      int successCount = 0;
      int skippedLocalMedia = 0;   // 本地媒体未上传
      int skippedInvalidMedia = 0; // 媒体类型但无有效 URL
      int skippedEmpty = 0;        // 空消息
      int skippedFailed = 0;       // API 调用失败
      // 🔧 P1 修复：记录最后一条成功发送的消息 ID，用于转发后定位
      String? lastSuccessMessageId;

      for (final message in messages) {
        // Phase R19: 支持媒体消息转发
        // 媒体消息：有远程 fileUrl（非本地路径）
        final media = message.media;
        final hasRemoteMedia = media != null &&
            media.fileUrl.isNotEmpty &&
            (media.fileUrl.startsWith('http://') ||
                media.fileUrl.startsWith('https://'));

        // Phase R19 Bugfix: 检查是否是未上传完成的媒体消息
        final hasLocalMedia = media != null &&
            media.fileUrl.isNotEmpty &&
            !media.fileUrl.startsWith('http://') &&
            !media.fileUrl.startsWith('https://');

        // 🔍 诊断日志：转发分支判断
        final fileUrlPreview = media?.fileUrl.isNotEmpty == true
            ? media!.fileUrl.substring(0, media.fileUrl.length.clamp(0, 60))
            : 'null';
        imLog(
          '转发消息分支: id=${message.id}, contentType=${message.contentType}, '
          'hasMedia=${media != null}, hasRemoteMedia=$hasRemoteMedia, '
          'hasLocalMedia=$hasLocalMedia, body长度=${message.body.length}, '
          'fileUrl=$fileUrlPreview',
          tag: '转发诊断',
        );

        // 判断是否是媒体类型消息
        final isMediaType = message.contentType != MessageContentType.text &&
            message.contentType != MessageContentType.system;

        if (hasRemoteMedia) {
          // 媒体消息：使用 forwardMessage 转发完整消息（含媒体）
          imLog('走 forwardMessage 分支（媒体消息）', tag: '转发诊断');
          final result = await ref.read(messageActionsProvider).forwardMessage(
                message: message,
                toBareJid: targetJid,
                isGroupChat: isTargetGroup,
              );
          imLog('forwardMessage 结果: success=${result.success}, messageId=${result.messageId}, error=${result.errorMessage}', tag: '转发诊断');
          if (result.success) {
            successCount++;
            lastSuccessMessageId = result.messageId;
          } else {
            skippedFailed++;
          }
        } else if (hasLocalMedia) {
          // 本地媒体消息（未上传完成），跳过
          imLog('跳过：本地媒体未上传', tag: '转发诊断');
          skippedLocalMedia++;
        } else if (isMediaType) {
          // 媒体类型但无有效媒体 URL，跳过
          imLog('跳过：媒体消息无有效 URL', tag: '转发诊断');
          skippedInvalidMedia++;
        } else if (message.body.isNotEmpty) {
          // 文本消息：只转发文本
          imLog('走 sendMessage 分支（文本消息）', tag: '转发诊断');
          final result = await ref.read(messageActionsProvider).sendMessage(
                toBareJid: targetJid,
                body: message.body,
                isGroupChat: isTargetGroup,
              );
          if (result.success) {
            successCount++;
            lastSuccessMessageId = result.messageId;
          } else {
            skippedFailed++;
          }
        } else {
          // 空消息，跳过
          imLog('跳过：空消息', tag: '转发诊断');
          skippedEmpty++;
        }
      }

      // 计算总跳过数
      final totalSkipped = skippedLocalMedia + skippedInvalidMedia + skippedEmpty + skippedFailed;

      if (mounted) {
        // 先获取 ScaffoldMessenger 引用，避免 setState 后 context 失效
        final messenger = ScaffoldMessenger.of(context);
        exitSelectionMode();

        // 根据转发结果给出不同提示
        if (successCount > 0) {
          // 有成功转发的消息
          if (totalSkipped > 0) {
            // 部分成功，提示用户有跳过的消息
            AppToast.warning(
              context,
              l10n.forwardPartialSuccess(successCount, totalSkipped),
            );
          }
          // 🔧 P1 修复：显示带 "查看" 按钮的 SnackBar，传递消息 ID 用于定位
          _showForwardSuccessSnackBarSafe(messenger, successCount, targetConversation, lastSuccessMessageId);
        } else if (totalSkipped > 0) {
          // 全部失败，根据失败原因显示不同提示
          if (skippedLocalMedia > 0) {
            // 主要是本地媒体未上传
            AppToast.error(context, l10n.forwardFailedMediaNotReady);
          } else if (skippedInvalidMedia > 0) {
            // 媒体消息无效
            AppToast.error(context, l10n.forwardFailed);
          } else if (skippedFailed > 0) {
            // API 调用失败
            AppToast.error(context, l10n.forwardFailed);
          } else {
            // 空消息
            AppToast.error(context, l10n.forwardFailed);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '${l10n.forwardFailed}: $e');
      }
    }
  }

  /// 批量删除选中的消息
  Future<void> deleteSelectedMessages() async {
    if (!hasSelection) return;

    final l10n = AppLocalizations.of(context);

    // 显示确认对话框
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.deleteMessages),
        content: Text(l10n.deleteMessagesConfirm(selectedCount)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // 执行批量删除
    // 🔧 修复：使用 MessageActions 以便更新会话的 lastMessage
    try {
      final actions = ref.read(messageActionsProvider);
      int successCount = 0;

      for (final messageId in selectedMessageIds.toList()) {
        // 最后一条消息时才更新 lastMessage（优化性能）
        final isLast = messageId == selectedMessageIds.last;
        await actions.deleteMessage(
          messageId,
          conversationBareJid: isLast ? conversationId : null,
        );
        successCount++;
      }

      if (mounted) {
        AppToast.success(context, l10n.deletedMessages(successCount));
        exitSelectionMode();
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '${l10n.deleteFailed}: $e');
      }
    }
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 获取选中的消息列表
  Future<List<ImMessage>> _getSelectedMessages() async {
    final messagesAsync = ref.read(conversationMessagesProvider(conversationId));
    final messages = messagesAsync.valueOrNull ?? <ImMessage>[];

    return messages
        .where((m) => selectedMessageIds.contains(m.id))
        .toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp)); // 按时间排序
  }

  /// 获取消息预览文本
  String _getMessagePreview(ImMessage message) {
    final l10n = AppLocalizations.of(context);
    if (message.contentType == MessageContentType.image) {
      return l10n.imageMessage;
    }
    if (message.contentType == MessageContentType.file) {
      return l10n.fileMessage;
    }
    if (message.contentType == MessageContentType.audio) {
      return l10n.audioMessage;
    }
    if (message.contentType == MessageContentType.video) {
      return l10n.videoMessage;
    }
    // 🔧 修复：文本消息转换为纯文本，避免暴露 @提及中的 bareJid
    final plainBody = ImMessageFormatParser.getPlainText(message.body);
    return plainBody.length > 50
        ? '${plainBody.substring(0, 50)}...'
        : plainBody;
  }

  /// 显示转发成功的 SnackBar（带 "查看" 按钮）
  ///
  /// 接收预先获取的 ScaffoldMessengerState，避免 setState 后 context 失效
  /// [scrollToMessageId] 🔧 P1 修复：转发后定位到目标消息
  void _showForwardSuccessSnackBarSafe(
    ScaffoldMessengerState messenger,
    int count,
    ConversationDto targetConversation,
    String? scrollToMessageId,
  ) {
    final l10n = AppLocalizations.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.forwardedMessages(count)),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: l10n.view,
          onPressed: () => _navigateToTargetConversation(targetConversation, scrollToMessageId),
        ),
      ),
    );
  }

  /// 跳转到目标会话
  ///
  /// 直接使用选中的 ConversationDto，避免从数据库查询
  /// （apiIncremental 模式下 conversations 表可能没有完整数据）
  ///
  /// [scrollToMessageId] 🔧 P1 修复：可选的消息 ID，用于定位到转发后的消息
  void _navigateToTargetConversation(ConversationDto targetConversation, [String? scrollToMessageId]) {
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(
          conversation: targetConversation.toDomain(),
          scrollToMessageId: scrollToMessageId,
        ),
      ),
    );
  }
}
