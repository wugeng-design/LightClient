/// 消息气泡构建器
///
/// Phase 优化: 从 ChatBuildersFactory 拆分 (2025-12-07)
/// 🔧 优化: 支持查找原消息用于回复预览 (2026-01-02)
///
/// 职责：
/// - 构建各种类型的消息气泡
/// - 消息 key 生成
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../core/logging/im_logger.dart';
import '../../../domain/entities/im_message.dart';
import '../../theme/im_design_tokens.dart';
import '../../theme/message_styles.dart';
import '../../widgets/business/message_bubbles/message_bubbles.dart';
import '../../widgets/business/message_selection_wrapper.dart';
import '../../widgets/message_widgets/message_widgets.dart';
import 'chat_builders_factory.dart' show SelectionModeProvider;

/// 消息查找回调类型
///
/// 用于根据消息 ID 查找 ImMessage 实体
typedef MessageLookup = ImMessage? Function(String messageId);

/// 发送者名称解析回调类型
///
/// 用于将 JID（bareJid 或 occupantJid）解析为业务用户名
/// 用于回复消息引用区域显示发送者名称
typedef SenderNameResolver = String? Function(String jid);

/// 媒体上传重试回调类型
///
/// [messageId] 消息 ID
/// [localFilePath] 本地文件路径
/// [contentType] 内容类型 ('image', 'video', 'file')
/// [mimeType] MIME 类型（仅 file 类型需要）
typedef MediaUploadRetryCallback = void Function(
  String messageId,
  String localFilePath,
  String contentType,
  String? mimeType,
);

/// 媒体上传继续回调类型
///
/// [messageId] 消息 ID（暂停的任务）
typedef MediaUploadResumeCallback = void Function(String messageId);

/// 消息气泡构建器
///
/// 负责构建各种类型的消息气泡 Widget
class MessageBubbleBuilders {
  MessageBubbleBuilders({
    required this.selectionProvider,
    this.messageLookup,
    this.senderNameResolver,
    this.onRetryMediaUpload,
    this.onResumeMediaUpload,
  });

  /// 多选模式提供者
  final SelectionModeProvider selectionProvider;

  /// 消息查找回调（用于查找回复消息的原消息）
  final MessageLookup? messageLookup;

  /// 发送者名称解析回调
  ///
  /// 🔧 修复：用于将 JID 解析为业务用户昵称
  /// 解决回复消息引用区域显示 XMPP 内部 JID（如 user3）而非业务昵称的问题
  final SenderNameResolver? senderNameResolver;

  /// 媒体上传重试回调
  final MediaUploadRetryCallback? onRetryMediaUpload;

  /// 媒体上传继续回调（暂停后继续）
  final MediaUploadResumeCallback? onResumeMediaUpload;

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
      // 优先使用 senderNameResolver 解析真实显示名称
      // 回退到 metadata 中的 senderDisplayName（可能是 XMPP 内部昵称）
      final senderDisplayName = senderNameResolver?.call(message.authorId)
          ?? message.metadata?['senderDisplayName'] as String?;
      return KeyedSubtree(
        key: ValueKey(buildImageMessageKey(message, null)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
          senderDisplayName: senderDisplayName,
          // 图片消息不支持重新编辑
        ),
      );
    }

    final uploadTaskId = message.metadata?['uploadTaskId'] as String?;
    final localFilePath = message.metadata?['localFilePath'] as String?;

    // 构建重试回调
    VoidCallback? retryCallback;
    if (onRetryMediaUpload != null && localFilePath != null) {
      retryCallback = () => onRetryMediaUpload!(
        message.id,
        localFilePath,
        'image',
        null,
      );
    }

    // 构建继续回调（暂停后继续上传）
    VoidCallback? resumeCallback;
    if (onResumeMediaUpload != null) {
      resumeCallback = () => onResumeMediaUpload!(message.id);
    }

    final bubble = ImageMessageBubble(
      message: message,
      isSentByMe: isSentByMe,
      uploadTaskId: uploadTaskId,
      onRetryUpload: retryCallback,
      onResumeUpload: resumeCallback,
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
      // 优先使用 senderNameResolver 解析真实显示名称
      final senderDisplayName = senderNameResolver?.call(message.authorId)
          ?? message.metadata?['senderDisplayName'] as String?;
      return KeyedSubtree(
        key: ValueKey(buildMessageKey(message)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
          senderDisplayName: senderDisplayName,
        ),
      );
    }

    final uploadTaskId = message.metadata?['uploadTaskId'] as String?;
    final localFilePath = message.metadata?['localFilePath'] as String?;

    // 构建重试回调
    VoidCallback? retryCallback;
    if (onRetryMediaUpload != null && localFilePath != null) {
      retryCallback = () => onRetryMediaUpload!(
        message.id,
        localFilePath,
        'video',
        null,
      );
    }

    // 构建继续回调（暂停后继续上传）
    VoidCallback? resumeCallback;
    if (onResumeMediaUpload != null) {
      resumeCallback = () => onResumeMediaUpload!(message.id);
    }

    final bubble = ImVideoMessageWidget(
      message: message,
      isSentByMe: isSentByMe,
      uploadTaskId: uploadTaskId,
      onRetryUpload: retryCallback,
      onResumeUpload: resumeCallback,
    );
    // Phase R19 Bugfix: 未发送成功的消息不可选中
    final canSelect = !isSentByMe || _canSelectMessage(message.status?.name);
    final wrapped = _wrapWithSelection(message.id, isSentByMe, bubble, canSelect: canSelect);
    return KeyedSubtree(
      key: ValueKey(buildVideoMessageKey(message, uploadTaskId)),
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
      // 优先使用 senderNameResolver 解析真实显示名称
      final senderDisplayName = senderNameResolver?.call(message.authorId)
          ?? message.metadata?['senderDisplayName'] as String?;
      return KeyedSubtree(
        key: ValueKey(buildMessageKey(message)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
          senderDisplayName: senderDisplayName,
        ),
      );
    }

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
      // 优先使用 senderNameResolver 解析真实显示名称
      final senderDisplayName = senderNameResolver?.call(message.authorId)
          ?? message.metadata?['senderDisplayName'] as String?;
      return KeyedSubtree(
        key: ValueKey(buildMessageKey(message)),
        child: RetractedMessageBubble(
          message: message,
          isSentByMe: isSentByMe,
          senderDisplayName: senderDisplayName,
        ),
      );
    }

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
  ///
  /// [onReplyTap] 🔧 P1 修复：点击引用区域的回调，用于跳转到原消息
  Widget buildTextMessage(
    BuildContext context,
    chat_core.TextMessage message,
    bool isSentByMe,
    void Function(String mentionedBareJid, String displayName) onMentionTap,
    void Function(String messageId)? onReEdit,
    void Function(String messageId)? onRetry, {
    void Function(String replyToId)? onReplyTap,
  }) {
    Widget bubble = _buildTextMessageBubble(message, isSentByMe, onMentionTap, onReEdit, onRetry, onReplyTap: onReplyTap);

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
    void Function(String messageId)? onRetry, {
    void Function(String replyToId)? onReplyTap,
  }) {
    // 将 onRetry(messageId) 转换为 VoidCallback 供气泡组件使用
    final retryCallback = onRetry != null ? () => onRetry(message.id) : null;

    // 检查是否是撤回消息
    final isRetracted = message.metadata?['isRetracted'] == true;
    if (isRetracted) {
      // 优先使用 senderNameResolver 解析真实显示名称
      final senderDisplayName = senderNameResolver?.call(message.authorId)
          ?? message.metadata?['senderDisplayName'] as String?;
      return RetractedMessageBubble(
        message: message,
        isSentByMe: isSentByMe,
        senderDisplayName: senderDisplayName,
        onReEdit: onReEdit,
      );
    }

    // Phase 14.3: 检查是否是回复消息
    // 🔧 修复：使用 message.replyToMessageId（flutter_chat_core 原生字段）
    final replyToId = message.replyToMessageId;
    if (replyToId != null) {
      // 🔧 P1 修复：传递 onReplyTap 回调，允许用户点击引用跳转到原消息
      // 🔧 优化：查找原消息，根据原消息类型渲染不同样式
      final originalMessage = messageLookup != null
          ? messageLookup!(replyToId)
          : null;

      // 🔧 修复：解析原消息发送者的业务昵称
      // 原消息的 senderNickname 是 XMPP 内部 ID（如 user3），需要从 ImUserCache 获取真实昵称
      String? resolvedSenderName;
      if (originalMessage != null && senderNameResolver != null) {
        resolvedSenderName = senderNameResolver!(originalMessage.fromJid);
      }

      return ReplyMessageBubble(
        message: message,
        isSentByMe: isSentByMe,
        originalMessage: originalMessage,
        resolvedSenderName: resolvedSenderName,
        onRetry: retryCallback,
        onReplyTap: onReplyTap != null
            ? () => onReplyTap(replyToId)
            : null,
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

    // 检查是否是媒体 fallback 消息（对方客户端发送的纯文本格式媒体消息）
    final mediaFallback = MediaFallbackBubble.parseMediaFallback(message.text);
    if (mediaFallback != null) {
      final (mediaType, fileName) = mediaFallback;
      return MediaFallbackBubble(
        message: message,
        isSentByMe: isSentByMe,
        mediaType: mediaType,
        fileName: fileName,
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
      padding: MessageStyles.systemMessagePadding,
      alignment: Alignment.center,
      child: Text(
        message.text,
        style: MessageStyles.systemText(colors.textSecondary),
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
      padding: MessageStyles.bubblePadding,
      margin: EdgeInsets.only(
        left: isSentByMe ? 48 : 12,
        right: isSentByMe ? 12 : 48,
      ),
      decoration: MessageStyles.bubble(colors.surfaceVariant),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.help_outline, size: 20, color: colors.textTertiary),
          const SizedBox(width: 8),
          Text(
            '暂不支持此消息类型',
            style: MessageStyles.bodyText(colors.textSecondary),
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

  /// 构建视频消息的 key
  static String buildVideoMessageKey(chat_core.VideoMessage message, String? uploadTaskId) {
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
