/// 聊天详情页 - Phase 12: 聊天核心功能
///
/// 使用 flutter_chat_ui + ChatController + Drift watch 响应式更新
///
/// 架构设计：使用 Mixin 模式分离功能
/// - ChatPaginationMixin: 历史消息分页 (12.1.6)
/// - ChatTypingStateMixin: 输入状态同步 (12.1.3.4)
/// - ChatDraftMixin: 草稿保存 (12.1.3.5)
/// - ChatMessageActionsMixin: 消息操作 (Phase 14)
/// - ChatMultiSelectMixin: 多选模式 (Phase 21)
/// - ChatMessageListMixin: 消息列表构建
/// - ChatEventHandlersMixin: 事件处理
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart' show Chat;
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core
    show InMemoryChatController, UserCache;

import '../../../../../core/config/dist_config.dart';
import '../../../core/logging/im_logger.dart';
import '../../../domain/entities/conversation.dart';
import '../../../domain/entities/im_message.dart';
import '../../../domain/events/im_event.dart' show UserInfoUpdated;
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/chat_app_bar.dart';
import '../../widgets/business/message_input_area.dart';
import '../../widgets/business/message_input_models.dart';
import '../../widgets/business/multi_select_bottom_bar.dart';
import '../../widgets/business/message_bubbles/image_message_bubble.dart';
import '../../providers/conversation/transient_state_provider.dart';
import '../../providers/message/messages_provider.dart'
    show currentConversationProvider, messageActionsProvider;
import '../../providers/conversation/conversation_provider.dart'
    show conversationUnreadCountProvider;
import '../../providers/conversation/conversation_usecase_providers.dart'
    show refreshConversationLastMessageUseCaseProvider;
import '../../../domain/usecases/conversation/refresh_last_message_use_case.dart'
    show RefreshLastMessageParams;
import '../../providers/user/im_user_info_provider.dart' show ensureGroupMembersInfoProvider;
import '../../providers/connection/im_module_provider.dart' show imEventBusProvider;
import '../../providers/media/upload_providers.dart' show uploadTasksProvider;
import '../mixins/mixins.dart';

/// 聊天详情页
///
/// 使用 [Conversation] 作为入参，包含会话基本信息
class ChatDetailPage extends ConsumerStatefulWidget {
  const ChatDetailPage({
    super.key,
    required this.conversation,
    this.scrollToMessageId,
  });

  /// 会话信息
  final Conversation conversation;

  /// 跳转到指定消息（可选）
  ///
  /// 用于搜索结果跳转场景：
  /// - 非空时：使用 jumpToMessagesProvider 加载目标消息及上下文
  /// - 空时：使用 conversationMessagesProvider 正常加载最新消息
  final String? scrollToMessageId;

  @override
  ConsumerState<ChatDetailPage> createState() => _ChatDetailPageState();
}

class _ChatDetailPageState extends ChatDetailStateBase<ChatDetailPage>
    with
        ChatPaginationMixin<ChatDetailPage>,
        ChatTypingStateMixin<ChatDetailPage>,
        ChatDraftMixin<ChatDetailPage>,
        ChatMessageActionsMixin<ChatDetailPage>,
        ChatMultiSelectMixin<ChatDetailPage>,
        ChatScrollModeMixin<ChatDetailPage>,
        ChatMessageListMixin<ChatDetailPage>,
        ChatEventHandlersMixin<ChatDetailPage>
    implements ChatPaginationUpdater, SelectionModeProvider {
  // ===========================================================================
  // v25.3: 用户信息更新事件订阅
  // ===========================================================================

  /// 用户信息更新事件订阅
  ///
  /// 当 batch-jid API 返回后，会发送 UserInfoUpdated 事件
  /// 聊天页面监听此事件，刷新消息列表以显示最新的昵称/头像
  StreamSubscription<UserInfoUpdated>? _userInfoUpdatedSubscription;

  /// 用户信息刷新计数器
  ///
  /// 用于强制 Chat widget 重建，确保 resolveUser 重新执行
  /// 每次收到 UserInfoUpdated 事件时递增
  int _userInfoRefreshCount = 0;

  /// 🔧 修复头像闪烁：持久化 UserCache
  ///
  /// 原问题：Chat widget 重建时内部 UserCache 会被重置，导致头像闪烁
  /// 解决方案：在 State 中创建 UserCache 实例，跨 widget 重建保持数据
  ///
  /// maxSize: 500 - 支持更多用户缓存（默认 100 太小）
  late final chat_core.UserCache _userCache;

  // ===========================================================================
  // ChatDetailStateBase 抽象属性实现
  // ===========================================================================

  @override
  String get conversationId => widget.conversation.id;

  @override
  bool get isGroupChat => widget.conversation.isGroup;

  @override
  bool get isAnnouncementGroup => widget.conversation.isAnnouncementGroup;

  // ===========================================================================
  // ChatMessageListMixin 抽象属性实现
  // ===========================================================================

  @override
  String? get scrollToMessageId => widget.scrollToMessageId;

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void initState() {
    super.initState();
    // 🔧 初始化持久化 UserCache（修复头像闪烁）
    _userCache = chat_core.UserCache(maxSize: 500);
    // 🔍 调试：打印输入框显示条件
    print('🔍 [ChatDetailPage] conversation.showInputBar: ${widget.conversation.showInputBar}');
    print('🔍 [ChatDetailPage] conversation.isSystemChat: ${widget.conversation.isSystemChat}');
    print('🔍 [ChatDetailPage] conversation.isAnnouncementGroup: ${widget.conversation.isAnnouncementGroup}');
    print('🔍 [ChatDetailPage] conversation.id: ${widget.conversation.id}');
    print('🔍 [ChatDetailPage] conversation.name: ${widget.conversation.name}');
    // 初始化滚动模式（跳转/正常）
    initScrollMode();
    // v25.3: 订阅用户信息更新事件
    _subscribeUserInfoUpdatedEvent();
    // 设置当前会话（用于消息已读标记等）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(currentConversationProvider.notifier).state = conversationId;
      // 进入聊天页面时，如果有未读消息，自动标记已读
      // 🔧 修复：使用传入的 conversation.unreadCount，而不是从 provider 读取
      // 因为 provider 可能还没有加载完成，导致未读数判断不准确
      final unreadCount = widget.conversation.unreadCount;
      if (unreadCount > 0) {
        imLog('进入聊天页，检测到未读消息: $unreadCount 条，自动标记已读', tag: 'ChatDetail');
        _markConversationAsRead();
      }
      // 群聊：主动同步群成员信息，确保昵称/头像可用
      if (isGroupChat) {
        _ensureGroupMembersInfo();
      }
      // 🔧 进入聊天页面时自动触发 MAM 同步（带去重）
      _triggerMamSync();
    });
    // 加载草稿
    loadDraft();
  }

  /// 订阅用户信息更新事件
  ///
  /// 当 batch-jid API 返回并保存用户信息后，会发送 UserInfoUpdated 事件
  /// 聊天页面收到事件后，强制刷新消息列表以显示最新的昵称/头像
  void _subscribeUserInfoUpdatedEvent() {
    final eventBus = ref.read(imEventBusProvider);
    if (eventBus == null) return;

    _userInfoUpdatedSubscription = eventBus.on<UserInfoUpdated>().listen((event) {
      if (!mounted) return;

      imLog(
        '收到 UserInfoUpdated 事件，刷新消息列表 (${event.updatedBareJids.length} 个用户)',
        tag: 'ChatDetail',
      );

      // 强制刷新消息列表：清除 sessionCache 的 cacheKey，触发重建
      sessionCache.invalidateCacheKey();

      // 增加刷新计数器，强制 Chat widget 重建
      _userInfoRefreshCount++;

      // 触发 setState 使 widget 重建
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant ChatDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 检查 scrollToMessageId 是否变化（二次跳转场景）
    checkScrollToMessageIdChanged();
  }

  /// 处理可见消息变化
  ///
  /// 当消息进入可视区域时自动标记已读
  /// - scrollview_observer 已内置去重，只在可见项变化时回调
  /// - 快速过滤：无未读消息时直接返回
  void _handleVisibleMessagesChanged(List<String> visibleMessageIds) {
    if (visibleMessageIds.isEmpty) return;

    // 快速过滤：没有未读消息则跳过
    final unreadCount = ref.read(conversationUnreadCountProvider(conversationId));
    if (unreadCount <= 0) return;

    _markConversationAsRead();
  }

  /// 标记会话已读，清零未读角标
  ///
  /// 🔧 性能优化：使用 sessionCache.runGuarded 防止并发调用
  Future<void> _markConversationAsRead() async {
    await sessionCache.runGuarded('markAsRead', () async {
      imLog('开始标记会话已读: $conversationId', tag: 'ChatDetail');
      final actions = ref.read(messageActionsProvider);
      final result = await actions.markConversationAsRead(conversationId);
      if (result.success) {
        imLogSuccess('会话已读标记成功: $conversationId', tag: 'ChatDetail');
      } else {
        imLogError('会话已读标记失败: $conversationId', tag: 'ChatDetail', error: result.errorMessage);
      }
    });
  }

  /// 确保群成员信息可用
  ///
  /// 进入群聊时异步同步群成员的用户信息（昵称、头像）
  /// - 班级群：从业务 API 批量获取
  /// - 普通群：从 ImUserCache 获取已有数据
  ///
  /// 同步完成后会触发消息列表重建，使头像正确显示
  Future<void> _ensureGroupMembersInfo() async {
    try {
      final syncedCount = await ref.read(ensureGroupMembersInfoProvider(conversationId).future);
      if (syncedCount > 0) {
        imLogInfo('群成员信息同步完成: $syncedCount 人', tag: 'ChatDetail');
        // 🔧 优化：不再销毁 chatController，避免可见刷新
        //
        // 原方案问题：
        // - 销毁 chatController 会导致 UI 先显示 loading，再显示消息列表
        // - 用户可见明显的"闪烁"
        //
        // 新方案：
        // - 群成员数据已通过 groupMemberMapProvider 响应式更新
        // - buildMessageList() 中已 watch groupMemberMapProvider
        // - 数据变化会自动触发 widget 重建，无需手动重置 controller
        //
        // 注意：头像缓存更新可能需要下次进入页面才生效，
        // 但这比每次进入都闪烁更好的用户体验
        imLogInfo('群成员数据已更新，下次渲染将使用新数据', tag: 'ChatDetail');
      }
    } catch (e) {
      // 同步失败不影响聊天功能，仅记录日志
      imLogWarn('群成员信息同步失败: $e', tag: 'ChatDetail');
    }
  }

  @override
  void deactivate() {
    // 清除当前会话标记（用于判断是否是活跃会话，避免新消息增加未读数）
    // 在 deactivate 中清除而不是 dispose，因为：
    // 1. deactivate 在 dispose 之前调用，此时 ref 仍然可用
    // 2. dispose 时 widget 可能已经从 widget tree 中移除，ref.read 可能失败
    try {
      ref.read(currentConversationProvider.notifier).state = null;
      // 🔧 暂停当前会话的待上传任务（退出会话时）
      _pausePendingUploadTasks();
    } catch (_) {
      // 静默处理，避免崩溃
    }
    super.deactivate();
  }

  @override
  void dispose() {
    // v25.3: 取消用户信息更新事件订阅
    _userInfoUpdatedSubscription?.cancel();
    _userInfoUpdatedSubscription = null;
    // 保存草稿（fire-and-forget，但捕获错误避免崩溃）
    // 注意：saveDraft 使用缓存的文本，不依赖 inputKey.currentState
    saveDraft().catchError((e, stackTrace) {
      imLogWarn('保存草稿失败: $e', tag: 'ChatDetail');
    });
    // 释放滚动定时器
    disposeScrollTimers();
    // 清除会话级缓存
    sessionCache.dispose();
    // 清除图片尺寸缓存（静态缓存，暂未整合到 sessionCache）
    ImageMessageBubble.clearCache();
    chatController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 监听对方输入状态
    final isRemoteTyping = ref.watch(isUserTypingProvider(conversationId));

    return PopScope(
      canPop: !isSelectionMode,
      onPopInvokedWithResult: (didPop, result) async {
        if (isSelectionMode) {
          // 多选模式下，先退出多选
          exitSelectionMode();
          return;
        }
        if (didPop) {
          // 页面即将返回，同步保存草稿
          // 这比 dispose 中的 fire-and-forget 更可靠
          await saveDraft();
        }
      },
      child: Scaffold(
      backgroundColor: colors.background,
      appBar: ChatAppBar(
        conversation: widget.conversation,
        onBackPressed: isSelectionMode ? exitSelectionMode : null,
        onMorePressed: () => handleMorePressed(widget.conversation),
        isTyping: isRemoteTyping,
        // Phase 21: 多选模式（操作按钮移到底部）
        isSelectionMode: isSelectionMode,
        selectedCount: selectedCount,
        onMultiSelectToggle: toggleSelectionMode,
      ),
      body: Column(
        children: [
          // 消息列表区域
          Expanded(child: buildMessageList(colors)),
          // Phase 21: 多选模式显示底部操作栏
          if (isSelectionMode)
            MultiSelectBottomBar(
              selectedCount: selectedCount,
              onForwardPressed: forwardSelectedMessages,
              onDeletePressed: deleteSelectedMessages,
            )
          // 根据权限决定是否显示输入栏：
          // - 系统单聊（source=4）：不显示
          // - 公告群（type=2）且非管理员：不显示
          else if (draftLoaded && widget.conversation.showInputBar)
            _buildInputArea(),
        ],
      ),
    ),
    );
  }

  // ===========================================================================
  // UI 构建
  // ===========================================================================

  /// 构建消息输入区域
  Widget _buildInputArea() {
    return MessageInputArea(
      key: inputKey,
      onSend: onSendMessage,
      isSending: isSending,
      onTypingStateChanged: onTypingStateChanged,
      onTextChanged: onDraftTextChanged,
      initialText: initialDraft,
      // Phase 13: @提及功能
      isGroupChat: isGroupChat,
      mentionableMembers: getMentionableMembers(),
      hasMembersWithEmptyNickname: hasMembersWithEmptyNickname(),
      // Phase 14: 消息编辑模式
      editingMessage: editingMessageId != null
          ? EditingMessageInfo(
              messageId: editingMessageId!,
              originalText: editingMessageOriginalText ?? '',
            )
          : null,
      onCancelEdit: onCancelEditing,
      // Phase 14.3: 消息回复模式
      replyingMessage: replyingToMessageId != null
          ? ReplyingMessageInfo(
              messageId: replyingToMessageId!,
              senderName: replyingToSenderName ?? '',
              messageBody: replyingToMessageBody ?? '',
            )
          : null,
      onCancelReply: onCancelReplying,
      // Phase 19: 媒体选择
      onImageSelected: handleImageSelected,
      onMultipleImagesSelected: handleMultipleImagesSelected,
      onVideoSelected: handleVideoSelected,
      onFileSelected: handleFileSelected,
    );
  }

  // ===========================================================================
  // ChatMessageListMixin 实现
  // ===========================================================================

  /// 🔧 优化：根据消息 ID 查找原消息
  ///
  /// 用于回复消息实时渲染引用区域（根据原消息类型/状态动态显示）
  /// 🔧 性能优化：使用 sessionCache.getMessage() 实现 O(1) 查找
  ImMessage? _lookupMessage(String messageId) {
    return sessionCache.getMessage(messageId);
  }

  @override
  Widget buildChatWidget(ImColorScheme colors, String currentUserBareJid) {
    if (chatController == null) {
      return const Center(child: CircularProgressIndicator());
    }

    // 使用 ChatBuildersFactory 构建 builders
    // IM Debug 开关: 使用统一的审核模式配置
    const enableImDebug = DistConfig.shouldShowDebugFeatures;

    // 🔍 调试日志：检查公告群/系统单聊标识
    debugPrint('[ChatDetailPage] isAnnouncementGroup: $isAnnouncementGroup');
    debugPrint('[ChatDetailPage] isSystemChat: ${widget.conversation.isSystemChat}');
    debugPrint('[ChatDetailPage] conversation.name: ${widget.conversation.name}');

    final buildersFactory = ChatBuildersFactory(
      scrollController: chatScrollController,
      selectionProvider: this,
      isGroupChat: isGroupChat,
      isAnnouncementGroup: isAnnouncementGroup, // 公告群不显示头像，两边边距 20px
      isSystemChat: widget.conversation.isSystemChat, // 系统单聊不显示头像，两边边距 20px
      onAvatarTap: isGroupChat ? handleAvatarTap : null,
      onAvatarLongPress: (isGroupChat && enableImDebug) ? handleAvatarLongPress : null,
      messageLookup: _lookupMessage,
      senderNameResolver: resolveSenderName, // 🔧 修复：传递发送者名称解析器
      onRetryMediaUpload: onRetryMediaUpload, // 媒体上传重试
      onResumeMediaUpload: onResumeMediaUpload, // 媒体上传继续（暂停后）
    );

    return Chat(
      // v25.3: 加入 _userInfoRefreshCount，用户信息更新时强制重建 Chat widget
      key: ValueKey('${chatController.hashCode}_$_userInfoRefreshCount'),
      chatController: chatController!,
      currentUserId: currentUserBareJid,
      // 🔧 修复头像闪烁：使用持久化 UserCache
      // 避免 Chat widget 重建时 UserCache 被重置
      userCache: _userCache,
      resolveUser: (String id) => resolveUser(
        id,
        currentUserBareJid,
        widget.conversation.name,
      ),
      onMessageSend: (String text) async {},
      theme: ChatBuildersFactory.buildTheme(colors),
      builders: buildersFactory.build(
        colors,
        loadMoreHistory: loadMoreHistory,
        onMentionTap: handleMentionTap,
        onVisibleMessagesChanged: _handleVisibleMessagesChanged,
        onReEdit: handleReEdit,
        onRetry: onRetryMessage,
        onReplyTap: _handleReplyTap,
      ),
      onMessageTap: isSelectionMode
          ? (context, message, {int index = 0, TapUpDetails? details}) {
              toggleMessageSelection(message.id);
            }
          : null,
      onMessageLongPress: isSelectionMode
          ? null
          : (context, message, {int index = 0, LongPressStartDetails? details}) {
              handleMessageLongPress(
                message,
                details,
                currentUserBareJid,
                widget.conversation,
              );
            },
    );
  }

  // ===========================================================================
  // Mixin 回调覆盖
  // ===========================================================================

  @override
  void onPaginationError(dynamic error) {
    if (mounted) {
      showSnackBar('加载历史消息失败');
    }
  }

  // ===========================================================================
  // 上传任务暂停/恢复（退出/进入会话时）
  // ===========================================================================

  /// 暂停当前会话的待上传任务
  ///
  /// 退出会话时调用，将 pending 状态的任务标记为 paused
  /// 已经在 uploading 的任务会继续在后台上传
  /// 用户需要手动点击播放按钮恢复上传
  void _pausePendingUploadTasks() {
    try {
      final notifier = ref.read(uploadTasksProvider.notifier);
      notifier.pauseTasksByConversation(conversationId);
      imLog('暂停会话上传任务: $conversationId', tag: 'ChatDetail');
    } catch (e) {
      imLogWarn('暂停上传任务失败: $e', tag: 'ChatDetail');
    }
  }

  // ===========================================================================
  // MAM 同步
  // ===========================================================================

  /// 上次 MAM 同步触发时间（静态，跨页面实例共享）
  ///
  /// key: conversationId, value: 上次触发时间
  static final Map<String, DateTime> _lastMamSyncTime = {};

  /// MAM 同步最小间隔（秒）
  ///
  /// 同一会话在此时间内不重复触发 MAM 同步
  static const int _mamSyncIntervalSeconds = 30;

  /// 触发 MAM 同步（进入页面时自动调用）
  ///
  /// 作为一种"健康检查"机制：
  /// - 每次进入聊天页面都尝试触发
  /// - 但同一会话有最小间隔限制（30秒），避免频繁请求
  /// - 防止用户长时间不操作导致底层假掉线而不自知
  Future<void> _triggerMamSync() async {
    final now = DateTime.now();
    final lastTime = _lastMamSyncTime[conversationId];

    // 检查时间间隔
    if (lastTime != null) {
      final elapsed = now.difference(lastTime).inSeconds;
      if (elapsed < _mamSyncIntervalSeconds) {
        imLog(
          '🔄 MAM 同步跳过（${elapsed}s < ${_mamSyncIntervalSeconds}s）',
          tag: 'ChatDetail',
        );
        // 🔧 修复：即使跳过 MAM 同步，也要确保 lastMessage 正确
        await _ensureLastMessageUpdated();
        return;
      }
    }

    // 更新触发时间
    _lastMamSyncTime[conversationId] = now;

    imLog('🔄 进入聊天页面，触发 MAM 同步: $conversationId', tag: 'ChatDetail');
    final taskId = await refreshFromServer();
    if (taskId > 0) {
      imLog('🔄 MAM 同步任务已创建: $taskId', tag: 'ChatDetail');
    }

    // 🔧 修复：确保 lastMessage 正确（防止 MAM 处理过程中 lastMessage 未更新）
    await _ensureLastMessageUpdated();
  }

  /// 🔧 修复：确保会话的 lastMessage 正确
  ///
  /// 场景：新建群组后，MAM 拉取可能因为房间未加入而延迟，
  /// 导致 lastMessage 在会话列表显示为空。
  /// 进入聊天页面时，通过此方法确保 lastMessage 被正确更新。
  Future<void> _ensureLastMessageUpdated() async {
    // 只有当 lastMessage 为空时才需要刷新
    final lastMessage = widget.conversation.lastMessage;
    if (lastMessage != null && lastMessage.isNotEmpty) {
      return;
    }

    imLog('🔧 检测到 lastMessage 为空，尝试刷新...', tag: 'ChatDetail');

    try {
      final useCase = ref.read(refreshConversationLastMessageUseCaseProvider);
      final result = await useCase.execute(
        RefreshLastMessageParams(conversationBareJid: conversationId),
      );

      if (result.isSuccess) {
        imLogSuccess('🔧 lastMessage 已刷新', tag: 'ChatDetail');
      } else {
        imLogWarn('🔧 lastMessage 刷新失败: ${result.failureOrNull?.message}', tag: 'ChatDetail');
      }
    } catch (e) {
      imLogWarn('🔧 lastMessage 刷新异常: $e', tag: 'ChatDetail');
    }
  }

  // ===========================================================================
  // 🔧 P1 修复：引用跳转
  // ===========================================================================

  /// 处理点击引用区域，跳转到原消息
  ///
  /// 策略：
  /// 1. 先尝试在当前已加载的消息列表中查找并滚动
  /// 2. 如果消息不在当前视图中，需要重新加载消息列表（TODO: 未来优化）
  void _handleReplyTap(String replyToId) {
    imLog('点击引用，目标消息: $replyToId', tag: 'ChatDetail');

    final controller = chatController;
    if (controller is chat_core.InMemoryChatController) {
      // 尝试滚动到目标消息
      controller.scrollToMessage(
        replyToId,
        alignment: 0.3, // 目标消息显示在屏幕 30% 位置
      ).catchError((e) {
        // 消息不在当前加载的列表中，显示提示
        // TODO: 未来可以实现加载上下文并跳转
        imLogWarn('无法跳转到引用消息（可能不在当前视图）', tag: 'ChatDetail');
        if (mounted) {
          showSnackBar('消息不在当前视图中');
        }
      });
    }
  }
}
