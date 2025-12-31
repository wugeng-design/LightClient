/// 消息气泡构建器
///
/// Phase 优化: 从 ChatBuildersFactory 拆分 (2025-12-07)
///
/// 职责：
/// - 构建各种类型的消息气泡
/// - 消息 key 生成
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../core/im_logger.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/message_bubbles/message_bubbles.dart';
import '../../widgets/business/message_selection_wrapper.dart';
import '../../widgets/message_widgets/message_widgets.dart';
import 'chat_builders_factory.dart' show SelectionModeProvider;

/// 消息气泡构建器
///
/// 负责构建各种类型的消息气泡 Widget
class MessageBubbleBuilders {
  MessageBubbleBuilders({
    required this.selectionProvider,
  });

  /// 多选模式提供者
  final SelectionModeProvider selectionProvider;

  // ===========================================================================
  // 媒体消息构建
  // ===========================================================================

  /// 图片消息
  Widget buildImageMessage(
    BuildContext context,
    chat_core.ImageMessage message,
    int index, {
    required bool isSentByMe,
    chat_core.MessageGroupStatus? groupStatus,
  }) {
    // 检查是否已撤回
    final isRetracted = message.metadata?['isRetracted'] == true;
    if (isRetracted) {
      return KeyedSubtree(
        key: ValueKey(buildImageMessageKey(message, null)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
          // 图片消息不支持重新编辑
        ),
      );
    }

    final uploadTaskId = message.metadata?['uploadTaskId'] as String?;
    imLog(
      '渲染图片消息: id=${message.id}, source=${message.source}, uploadTaskId=$uploadTaskId',
      tag: 'ChatBuilders',
    );

    final bubble = ImageMessageBubble(
      message: message,
      isSentByMe: isSentByMe,
      uploadTaskId: uploadTaskId,
    );
    // Phase R19 Bugfix: 未发送成功的消息不可选中
    final canSelect = !isSentByMe || _canSelectMessage(message.status?.name);
    final wrapped = _wrapWithSelection(message.id, isSentByMe, bubble, canSelect: canSelect);
    return KeyedSubtree(
      key: ValueKey(buildImageMessageKey(message, uploadTaskId)),
      child: wrapped,
    );
  }

  /// 视频消息
  Widget buildVideoMessage(
    BuildContext context,
    chat_core.VideoMessage message,
    int index, {
    required bool isSentByMe,
    chat_core.MessageGroupStatus? groupStatus,
  }) {
    // 检查是否已撤回
    final isRetracted = message.metadata?['isRetracted'] == true;
    if (isRetracted) {
      return KeyedSubtree(
        key: ValueKey(buildMessageKey(message)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
        ),
      );
    }

    imLog(
      '渲染视频消息: id=${message.id}, source=${message.source}',
      tag: 'ChatBuilders',
    );
    final bubble = ImVideoMessageWidget(
      message: message,
      isSentByMe: isSentByMe,
    );
    // Phase R19 Bugfix: 未发送成功的消息不可选中
    final canSelect = !isSentByMe || _canSelectMessage(message.status?.name);
    final wrapped = _wrapWithSelection(message.id, isSentByMe, bubble, canSelect: canSelect);
    return KeyedSubtree(
      key: ValueKey(buildMessageKey(message)),
      child: wrapped,
    );
  }

  /// 音频消息
  Widget buildAudioMessage(
    BuildContext context,
    chat_core.AudioMessage message,
    int index, {
    required bool isSentByMe,
    chat_core.MessageGroupStatus? groupStatus,
  }) {
    // 检查是否已撤回
    final isRetracted = message.metadata?['isRetracted'] == true;
    if (isRetracted) {
      return KeyedSubtree(
        key: ValueKey(buildMessageKey(message)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
        ),
      );
    }

    imLog(
      '渲染音频消息: id=${message.id}, source=${message.source}',
      tag: 'ChatBuilders',
    );
    final bubble = ImAudioMessageWidget(
      message: message,
      isSentByMe: isSentByMe,
    );
    // Phase R19 Bugfix: 未发送成功的消息不可选中
    final canSelect = !isSentByMe || _canSelectMessage(message.status?.name);
    final wrapped = _wrapWithSelection(message.id, isSentByMe, bubble, canSelect: canSelect);
    return KeyedSubtree(
      key: ValueKey(buildMessageKey(message)),
      child: wrapped,
    );
  }

  /// 文件消息
  Widget buildFileMessage(
    BuildContext context,
    chat_core.FileMessage message,
    int index, {
    required bool isSentByMe,
    chat_core.MessageGroupStatus? groupStatus,
  }) {
    // 检查是否已撤回
    final isRetracted = message.metadata?['isRetracted'] == true;
    if (isRetracted) {
      return KeyedSubtree(
        key: ValueKey(buildMessageKey(message)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
        ),
      );
    }

    imLog(
      '渲染文件消息: id=${message.id}, name=${message.name}',
      tag: 'ChatBuilders',
    );
    final bubble = ImFileMessageWidget(
      message: message,
      isSentByMe: isSentByMe,
    );
    // Phase R19 Bugfix: 未发送成功的消息不可选中
    final canSelect = !isSentByMe || _canSelectMessage(message.status?.name);
    final wrapped = _wrapWithSelection(message.id, isSentByMe, bubble, canSelect: canSelect);
    return KeyedSubtree(
      key: ValueKey(buildMessageKey(message)),
      child: wrapped,
    );
  }

  // ===========================================================================
  // 文本消息构建
  // ===========================================================================

  /// 文本消息
  Widget buildTextMessage(
    BuildContext context,
    chat_core.TextMessage message,
    bool isSentByMe,
    void Function(String mentionedBareJid, String displayName) onMentionTap,
    void Function(String messageId)? onReEdit,
    void Function(String messageId)? onRetry,
  ) {
    Widget bubble = _buildTextMessageBubble(message, isSentByMe, onMentionTap, onReEdit, onRetry);

    // 撤回消息显示为系统消息样式，不参与多选
    final isRetracted = message.metadata?['isRetracted'] == true;
    // Phase R19 Bugfix: 未发送成功的消息不可选中
    final canSelect = !isSentByMe || _canSelectMessage(message.status?.name);
    final wrapped = isRetracted
        ? bubble
        : _wrapWithSelection(message.id, isSentByMe, bubble, canSelect: canSelect);

    return KeyedSubtree(
      key: ValueKey(buildTextMessageKey(message)),
      child: wrapped,
    );
  }

  /// 构建文本消息气泡
  Widget _buildTextMessageBubble(
    chat_core.TextMessage message,
    bool isSentByMe,
    void Function(String mentionedBareJid, String displayName) onMentionTap,
    void Function(String messageId)? onReEdit,
    void Function(String messageId)? onRetry,
  ) {
    // 将 onRetry(messageId) 转换为 VoidCallback 供气泡组件使用
    final retryCallback = onRetry != null ? () => onRetry(message.id) : null;

    // 检查是否是撤回消息
    final isRetracted = message.metadata?['isRetracted'] == true;
    imLog(
      'TextBubble: id=${message.id.substring(0, 8)}..., isRetracted=$isRetracted',
      tag: 'ChatBuilders',
    );
    if (isRetracted) {
      return RetractedMessageBubble(
        message: message,
        isSentByMe: isSentByMe,
        onReEdit: onReEdit,
      );
    }

    // Phase 14.3: 检查是否是回复消息
    final isReply = message.metadata?['replyToBody'] != null;
    if (isReply) {
      return ReplyMessageBubble(
        message: message,
        isSentByMe: isSentByMe,
        onRetry: retryCallback,
      );
    }

    // Phase 14: 检查是否是编辑过的消息
    final isEdited = message.metadata?['isEdited'] == true;
    if (isEdited) {
      return EditedMessageBubble(
        message: message,
        isSentByMe: isSentByMe,
        onRetry: retryCallback,
      );
    }

    // 默认消息样式 - 使用 RichTextMessageBubble 支持 @提及和链接
    return RichTextMessageBubble(
      message: message,
      isSentByMe: isSentByMe,
      onMentionTap: onMentionTap,
      onRetry: retryCallback,
    );
  }

  // ===========================================================================
  // 系统消息构建
  // ===========================================================================

  /// 系统消息
  Widget buildSystemMessage(
    BuildContext context,
    chat_core.SystemMessage message,
    int index, {
    required bool isSentByMe,
    chat_core.MessageGroupStatus? groupStatus,
  }) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      alignment: Alignment.center,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surfaceVariant.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            fontSize: 12,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }

  /// 未支持的消息类型
  Widget buildUnsupportedMessage(
    BuildContext context,
    chat_core.UnsupportedMessage message,
    int index, {
    required bool isSentByMe,
    chat_core.MessageGroupStatus? groupStatus,
  }) {
    imLogWarn(
      '未支持的消息类型: ${message.runtimeType}, id=${message.id}',
      tag: 'ChatBuilders',
    );
    final colors = ImDesignTokens.colorSchemeOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      margin: EdgeInsets.only(
        left: isSentByMe ? 48 : 12,
        right: isSentByMe ? 12 : 48,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.help_outline, size: 20, color: colors.textTertiary),
          const SizedBox(width: 8),
          Text(
            '暂不支持此消息类型',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 包装消息气泡用于多选模式
  ///
  /// [canSelect] Phase R19 Bugfix: 消息是否可以被选中（未发送成功的消息不可选）
  Widget _wrapWithSelection(
    String messageId,
    bool isSentByMe,
    Widget bubble, {
    bool canSelect = true,
  }) {
    return MessageSelectionWrapper(
      messageId: messageId,
      isSelectionMode: selectionProvider.isSelectionMode,
      isSelected: selectionProvider.selectedMessageIds.contains(messageId),
      isSentByMe: isSentByMe,
      onToggleSelection: () => selectionProvider.toggleMessageSelection(messageId),
      canSelect: canSelect,
      child: bubble,
    );
  }

  /// 检查消息状态是否可以被选中转发
  ///
  /// Phase R19 Bugfix: 只有发送成功的消息才能被选中转发
  bool _canSelectMessage(String? statusName) {
    const selectableStatuses = {'sent', 'delivered', 'read'};
    return statusName != null && selectableStatuses.contains(statusName);
  }

  /// 构建通用消息的 key
  static String buildMessageKey(chat_core.Message message) {
    final isRetracted = message.metadata?['isRetracted'] ?? false;
    final status = message.metadata?['status'] ?? '';
    return '${message.id}_${isRetracted}_$status';
  }

  /// 构建图片消息的 key
  static String buildImageMessageKey(chat_core.ImageMessage message, String? uploadTaskId) {
    final isRetracted = message.metadata?['isRetracted'] ?? false;
    final status = message.status?.name ?? '';
    return '${message.id}_${isRetracted}_${status}_${uploadTaskId ?? 'none'}';
  }

  /// 构建文本消息的 key
  static String buildTextMessageKey(chat_core.TextMessage message) {
    final isRetracted = message.metadata?['isRetracted'] ?? false;
    final isEdited = message.metadata?['isEdited'] ?? false;
    final status = message.metadata?['status'] ?? '';
    return '${message.id}_${message.text.hashCode}_${isRetracted}_${isEdited}_$status';
  }
}
