/// 聊天组件 Builders 工厂
///
/// Phase 优化: 从 ChatMessageListMixin 拆分 (2025-12-07)
/// Phase 优化: 添加 chatMessageBuilder 支持群聊头像昵称 (2025-12-14)
///
/// 职责：
/// - 构建 flutter_chat_ui 所需的各种 Builders
/// - 主题配置
/// - 群聊消息发送人头像和昵称显示
/// - 委托消息气泡构建给 [MessageBubbleBuilders]
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:flutter_chat_ui/flutter_chat_ui.dart'
    show ChatAnimatedList, Avatar, Username, ChatMessage, InitialScrollToEndMode;

import '../../theme/im_design_tokens.dart';
import '../../theme/message_styles.dart';
import '../../widgets/business/chat_state_widgets.dart';
import '../../widgets/business/message_failed_indicator.dart';
import 'message_bubble_builders.dart';

// 导出 MessageLookup、SenderNameResolver、MediaUploadRetryCallback 和 MediaUploadResumeCallback 类型供外部使用
export 'message_bubble_builders.dart' show MessageLookup, SenderNameResolver, MediaUploadRetryCallback, MediaUploadResumeCallback;

/// 多选模式接口
///
/// 用于解耦 Builders 和 MultiSelectMixin
abstract class SelectionModeProvider {
  /// 是否处于多选模式
  bool get isSelectionMode;

  /// 已选中的消息 ID 集合
  Set<String> get selectedMessageIds;

  /// 切换消息选中状态
  void toggleMessageSelection(String messageId);
}

/// 聊天组件 Builders 工厂
///
/// 使用方式：
/// ```dart
/// final factory = ChatBuildersFactory(
///   scrollController: _scrollController,
///   selectionProvider: this, // 实现 SelectionModeProvider
///   isGroupChat: conversation.isGroup,
/// );
/// final builders = factory.build(...);
/// ```
/// 头像点击回调类型
typedef OnAvatarTap = void Function(String authorId);

/// 头像长按回调类型（用于显示 debug 信息）
typedef OnAvatarLongPress = void Function(String authorId);

/// 聊天组件 Builders 工厂
class ChatBuildersFactory {
  ChatBuildersFactory({
    required this.scrollController,
    required this.selectionProvider,
    this.isGroupChat = false,
    this.isAnnouncementGroup = false,
    this.isSystemChat = false,
    this.onAvatarTap,
    this.onAvatarLongPress,
    this.messageLookup,
    this.senderNameResolver,
    this.onRetryMediaUpload,
    this.onResumeMediaUpload,
  }) : _bubbleBuilders = MessageBubbleBuilders(
         selectionProvider: selectionProvider,
         messageLookup: messageLookup,
         senderNameResolver: senderNameResolver,
         onRetryMediaUpload: onRetryMediaUpload,
         onResumeMediaUpload: onResumeMediaUpload,
       );

  /// 滚动控制器
  final ScrollController scrollController;

  /// 多选模式提供者
  final SelectionModeProvider selectionProvider;

  /// 是否是群聊（用于显示发送人头像和昵称）
  final bool isGroupChat;

  /// 是否是公告群（公告群不显示头像，两边边距 20px）
  final bool isAnnouncementGroup;

  /// 是否是系统单聊（系统单聊不显示头像，两边边距 20px）
  final bool isSystemChat;

  /// 头像点击回调
  final OnAvatarTap? onAvatarTap;

  /// 头像长按回调（显示 debug 信息）
  final OnAvatarLongPress? onAvatarLongPress;

  /// 消息查找回调（用于查找回复消息的原消息）
  final MessageLookup? messageLookup;

  /// 🔧 修复：发送者名称解析回调
  ///
  /// 用于将 JID 解析为业务用户昵称（从 ImUserCache 获取）
  /// 解决回复消息引用区域显示 XMPP 内部 ID 的问题
  final SenderNameResolver? senderNameResolver;

  /// 媒体上传重试回调
  final MediaUploadRetryCallback? onRetryMediaUpload;

  /// 媒体上传继续回调（暂停后继续）
  final MediaUploadResumeCallback? onResumeMediaUpload;

  /// 消息气泡构建器
  final MessageBubbleBuilders _bubbleBuilders;

  /// 构建聊天主题
  static chat_core.ChatTheme buildTheme(ImColorScheme colors) {
    return chat_core.ChatTheme.light().copyWith(
      colors: chat_core.ChatTheme.light().colors.copyWith(
            surface: colors.background, // 聊天页背景使用浅灰色
            surfaceContainer: colors.messageBubbleReceived,
            primary: colors.messageBubbleSent,
            onPrimary: Colors.black87,
            onSurface: colors.textPrimary,
          ),
    );
  }

  /// 构建聊天组件 Builders
  ///
  /// [colors] - 颜色主题
  /// [loadMoreHistory] - 加载更多历史消息回调
  /// [onMentionTap] - @提及点击回调
  /// [onVisibleMessagesChanged] - 可见消息变化回调（用于标记已读）
  /// [onReEdit] - Phase 24: 重新编辑撤回消息回调
  /// [onRetry] - 消息发送失败后重试回调
  /// [onReplyTap] - 🔧 P1 修复：点击引用区域跳转到原消息回调
  chat_core.Builders build(
    ImColorScheme colors, {
    required Future<void> Function() loadMoreHistory,
    required void Function(String mentionedBareJid, String displayName) onMentionTap,
    void Function(List<String> visibleMessageIds)? onVisibleMessagesChanged,
    void Function(String messageId)? onReEdit,
    void Function(String messageId)? onRetry,
    void Function(String replyToId)? onReplyTap,
  }) {
    return chat_core.Builders(
      chatAnimatedListBuilder: (context, itemBuilder) {
        return ChatAnimatedList(
          itemBuilder: itemBuilder,
          scrollController: scrollController,
          // 🔧 修复：使用 reversed: false + initialScrollToEndMode 解决消息对齐问题
          //
          // 问题1：reversed: true 时，消息少的时候会显示在底部而不是顶部
          // 问题2：reversed: false 时，列表从顶部渲染，然后跳转到底部有闪烁
          //
          // 解决方案：reversed: false + initialScrollToEndMode: jump
          //         - 消息从顶部开始排列（少量消息时显示在顶部）
          //         - initialScrollToEndMode: jump 在初始化时直接跳转到底部，避免闪烁
          //         - 用户进入时直接看到最新消息，消息少时也能看到顶部
          reversed: false,
          initialScrollToEndMode: InitialScrollToEndMode.jump,
          onEndReached: loadMoreHistory,
          onVisibleMessagesChanged: onVisibleMessagesChanged,
          // 自动滚动行为配置
          shouldScrollToEndWhenSendingMessage: true,  // 发送消息后自动滚动到底部
          shouldScrollToEndWhenAtBottom: true,        // 在底部时接收新消息自动滚动
          scrollToBottomAppearanceThreshold: 300.0,   // 滚动按钮出现阈值
          // 注意：cacheExtent 参数在新版本中已被移除
        );
      },
      composerBuilder: (context) => const SizedBox.shrink(),
      scrollToBottomBuilder: (context, animation, onPressed) {
        return ScrollToBottomButton(
          animation: animation,
          onPressed: onPressed,
          colors: colors,
        );
      },
      // 消息外层包装：群聊显示发送人头像和昵称
      chatMessageBuilder: (
        BuildContext context,
        chat_core.Message message,
        int index,
        Animation<double> animation,
        Widget child, {
        bool? isRemoved,
        required bool isSentByMe,
        chat_core.MessageGroupStatus? groupStatus,
      }) {
        return _buildChatMessage(
          context,
          message,
          index,
          animation,
          child,
          isRemoved: isRemoved,
          isSentByMe: isSentByMe,
          groupStatus: groupStatus,
          onRetry: onRetry,
        );
      },
      imageMessageBuilder: _bubbleBuilders.buildImageMessage,
      videoMessageBuilder: _bubbleBuilders.buildVideoMessage,
      audioMessageBuilder: _bubbleBuilders.buildAudioMessage,
      fileMessageBuilder: _bubbleBuilders.buildFileMessage,
      textMessageBuilder: (context, message, index, {
        required bool isSentByMe,
        chat_core.MessageGroupStatus? groupStatus,
      }) {
        return _bubbleBuilders.buildTextMessage(
          context,
          message,
          isSentByMe,
          onMentionTap,
          onReEdit,
          onRetry,
          onReplyTap: onReplyTap,
        );
      },
      systemMessageBuilder: _bubbleBuilders.buildSystemMessage,
      unsupportedMessageBuilder: _bubbleBuilders.buildUnsupportedMessage,
    );
  }

  /// 构建消息外层包装
  ///
  /// 群聊中显示发送人头像和昵称：
  /// - 每条消息都显示头像和昵称（头像和昵称在同一行）
  /// - 系统消息：不显示头像和昵称
  /// - 撤回消息：不显示头像和昵称（居中显示）
  /// - 公告群/系统单聊：不显示头像，两边边距 20px
  /// - 发送失败：在消息左侧显示红色感叹号（参照微信设计）
  Widget _buildChatMessage(
    BuildContext context,
    chat_core.Message message,
    int index,
    Animation<double> animation,
    Widget child, {
    bool? isRemoved,
    required bool isSentByMe,
    chat_core.MessageGroupStatus? groupStatus,
    void Function(String messageId)? onRetry,
  }) {
    // 系统消息不显示发送者头像和昵称
    final isSystemMessage = message is chat_core.SystemMessage;

    // 撤回消息也不显示头像和昵称（居中显示为系统消息样式）
    final isRetracted = message.metadata?['isRetracted'] == true;

    // 🔍 调试日志：检查公告群/系统单聊判断
    debugPrint('[ChatBuildersFactory] isAnnouncementGroup: $isAnnouncementGroup, isSystemChat: $isSystemChat, isSystemMessage: $isSystemMessage, isRetracted: $isRetracted, msgId: ${message.id}');

    // 公告群或系统单聊：不显示头像，气泡固定宽度居中，两边边距 20px，全圆角
    if ((isAnnouncementGroup || isSystemChat) && !isSystemMessage && !isRetracted) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ChatMessage(
          message: message,
          index: index,
          animation: animation,
          isRemoved: isRemoved,
          groupStatus: groupStatus,
          verticalPadding: 18, // 消息间隔 18px
          // 强制气泡占满可用宽度（屏幕宽度 - 40px），并应用全圆角
          child: ClipRRect(
            borderRadius: MessageStyles.bubbleRadius, // 全圆角 12px
            child: SizedBox(
              width: double.infinity,
              child: child,
            ),
          ),
        ),
      );
    }

    // 系统消息、撤回消息：使用默认包装（不显示头像）
    if (isSystemMessage || isRetracted) {
      return ChatMessage(
        message: message,
        index: index,
        animation: animation,
        isRemoved: isRemoved,
        groupStatus: groupStatus,
        verticalPadding: 18, // 消息间隔 18px (Figma: gap 18px)
        child: child,
      );
    }

    // 显示头像：群聊和单聊都显示
    // 群聊中每条消息都显示头像和昵称，单聊只显示头像不显示昵称
    final showUsername = isGroupChat && !isSentByMe; // 群聊中他人消息显示昵称

    // 自己发送的消息：头像在右侧
    final selfAvatarWidget = isSentByMe
        ? Padding(
            padding: MessageStyles.avatarPaddingLeft,
            child: Avatar(
              userId: message.authorId,
              size: MessageStyles.avatarSize,
              onTap: onAvatarTap != null
                  ? () => onAvatarTap!(message.authorId)
                  : null,
              onLongPress: onAvatarLongPress != null
                  ? () => onAvatarLongPress!(message.authorId)
                  : null,
            ),
          )
        : null;

    // 他人消息：微信风格布局
    // [头像] [昵称]
    //        [气泡]
    // 头像和昵称顶部对齐，昵称和气泡左对齐，昵称底部与气泡顶部间隔2px
    if (!isSentByMe) {
      return ChatMessage(
        message: message,
        index: index,
        animation: animation,
        isRemoved: isRemoved,
        groupStatus: groupStatus,
        verticalPadding: 18, // 消息间隔 18px (Figma: gap 18px)
        receivedMessageRowAlignment: CrossAxisAlignment.start, // 头像和昵称顶部对齐
        // 头像
        leadingWidget: Padding(
          padding: MessageStyles.avatarPaddingRight,
          child: Avatar(
            userId: message.authorId,
            size: MessageStyles.avatarSize,
            onTap: onAvatarTap != null
                ? () => onAvatarTap!(message.authorId)
                : null,
            onLongPress: onAvatarLongPress != null
                ? () => onAvatarLongPress!(message.authorId)
                : null,
          ),
        ),
        // 昵称 + 气泡的组合
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 昵称
            if (showUsername)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Username(
                  userId: message.authorId,
                  style: MessageStyles.senderName(const Color(0xFF999999)),
                ),
              ),
            // 气泡
            child,
          ],
        ),
      );
    }

    // 自己发送的消息
    // 微信风格：发送失败时在消息左侧显示红色感叹号
    final isError = message.status == chat_core.MessageStatus.error;
    final errorIndicator = isError && onRetry != null
        ? Padding(
            padding: const EdgeInsets.only(right: 8),
            child: MessageFailedIndicator(
              onRetry: () => onRetry(message.id),
              size: 20,
            ),
          )
        : null;

    return ChatMessage(
      message: message,
      index: index,
      animation: animation,
      isRemoved: isRemoved,
      groupStatus: groupStatus,
      verticalPadding: 18, // 消息间隔 18px (Figma: gap 18px)
      sentMessageRowAlignment: CrossAxisAlignment.start, // 头像和消息顶部对齐
      leadingWidget: errorIndicator, // 发送失败指示器（左侧）
      trailingWidget: selfAvatarWidget, // 头像（右侧）
      child: child,
    );
  }
}
