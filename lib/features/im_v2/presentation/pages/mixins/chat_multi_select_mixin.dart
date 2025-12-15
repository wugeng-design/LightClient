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
import '../../../core/jid_helper.dart';
import '../../../domain/entities/im_message.dart';
import '../../providers/messages_provider.dart';
import '../../providers/conversation_provider.dart' show conversationRepositoryProvider;
import '../../widgets/business/forward_message_sheet.dart';
import '../chat_detail_page.dart';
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
    if (!hasSelection) return;

    // 提前获取 l10n 引用，避免 async gap 后使用 context
    final l10n = AppLocalizations.of(context);

    // 获取选中的消息内容
    final messages = await _getSelectedMessages();
    if (messages.isEmpty) return;

    // 构建预览文本
    final preview = messages.length == 1
        ? _getMessagePreview(messages.first)
        : l10n.messagesCount(messages.length);

    if (!mounted) return;

    // 显示转发选择器
    final targetJid = await ForwardMessageSheet.show(
      context: context,
      ref: ref,
      messagePreview: preview,
    );

    if (targetJid == null || !mounted) return;

    // 执行批量转发
    final isTargetGroup = JidHelper.isGroupJid(targetJid);

    try {
      int successCount = 0;
      for (final message in messages) {
        if (message.body.isNotEmpty) {
          await ref.read(messageActionsProvider).sendMessage(
                toBareJid: targetJid,
                body: message.body,
                isGroupChat: isTargetGroup,
              );
          successCount++;
        }
      }

      if (mounted) {
        // 先获取 ScaffoldMessenger 引用，避免 setState 后 context 失效
        final messenger = ScaffoldMessenger.of(context);
        exitSelectionMode();
        // 只显示带 "查看" 按钮的 SnackBar（不再重复显示 Toast）
        _showForwardSuccessSnackBarSafe(messenger, successCount, targetJid);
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
    try {
      final dao = ref.read(messagesDaoProvider);
      int successCount = 0;

      for (final messageId in selectedMessageIds.toList()) {
        await dao.deleteMessage(messageId);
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
    return message.body.length > 50
        ? '${message.body.substring(0, 50)}...'
        : message.body;
  }

  /// 显示转发成功的 SnackBar（带 "查看" 按钮）
  ///
  /// 接收预先获取的 ScaffoldMessengerState，避免 setState 后 context 失效
  void _showForwardSuccessSnackBarSafe(
    ScaffoldMessengerState messenger,
    int count,
    String targetJid,
  ) {
    final l10n = AppLocalizations.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.forwardedMessages(count)),
        action: SnackBarAction(
          label: l10n.view,
          onPressed: () => _navigateToTargetConversation(targetJid),
        ),
      ),
    );
  }

  /// 跳转到目标会话
  Future<void> _navigateToTargetConversation(String targetJid) async {
    try {
      final repository = ref.read(conversationRepositoryProvider);
      final conversation = await repository.getConversationByJid(targetJid);

      if (conversation != null && mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ChatDetailPage(conversation: conversation),
          ),
        );
      }
    } catch (e) {
      // 获取会话失败，忽略
    }
  }
}
