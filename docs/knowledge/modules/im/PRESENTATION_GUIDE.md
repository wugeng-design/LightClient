# IM Presentation Layer 指南

> 本文档详细说明 IM 模块的表现层架构，包括 Provider、Page、Widget、Theme 的设计模式和使用方法。

---

## 目录

1. [架构总览](#1-架构总览)
2. [目录结构](#2-目录结构)
3. [Provider 架构](#3-provider-架构)
4. [Page 架构](#4-page-架构)
5. [Widget 系统](#5-widget-系统)
6. [Design Tokens 与主题](#6-design-tokens-与主题)
7. [状态管理模式](#7-状态管理模式)
8. [最佳实践](#8-最佳实践)

---

## 1. 架构总览

### 1.1 分层设计

```
┌─────────────────────────────────────────────────────────────┐
│                     Pages (页面)                             │
│  ChatDetailPage, ConversationListPage, GroupDetailPage...   │
├─────────────────────────────────────────────────────────────┤
│                     Mixins (功能组合)                        │
│  ChatPaginationMixin, ChatDraftMixin, ChatTypingMixin...    │
├─────────────────────────────────────────────────────────────┤
│                   Widgets (组件)                             │
│  Base: ImAvatar, ImBadge, ImTimeLabel                       │
│  Business: ConversationTile, ChatAppBar, MessageBubbles     │
├─────────────────────────────────────────────────────────────┤
│                   Providers (状态)                           │
│  conversation/, message/, group/, user/, connection/...     │
├─────────────────────────────────────────────────────────────┤
│                   Theme (主题)                               │
│  ImDesignTokens, ImColorScheme, typography, spacing         │
└─────────────────────────────────────────────────────────────┘
```

### 1.2 核心原则

| 原则 | 说明 |
|------|------|
| **单一职责** | 每个 Mixin、Widget、Provider 只负责一个功能 |
| **组合优于继承** | Page 通过 Mixin 组合功能，Widget 通过嵌套组合 |
| **响应式数据流** | Provider watch → UI 自动更新 |
| **主题一致性** | 统一使用 ImDesignTokens |
| **用户隔离** | 每用户独立数据库，Provider 按 userId 隔离 |

---

## 2. 目录结构

```
lib/features/im_v2/presentation/
├── providers/                    # 状态管理 (Riverpod)
│   ├── connection/               # 连接状态
│   │   └── connection_provider.dart
│   ├── conversation/             # 会话状态
│   │   ├── conversation_provider.dart
│   │   └── transient_state_provider.dart
│   ├── message/                  # 消息状态
│   │   └── messages_provider.dart
│   ├── group/                    # 群组状态
│   │   └── group_members_provider.dart
│   ├── user/                     # 用户信息
│   │   ├── im_user_info_provider.dart
│   │   └── im_permission_provider.dart
│   ├── media/                    # 媒体处理
│   │   └── media_selection_provider.dart
│   ├── sync/                     # 同步状态
│   │   └── sync_usecase_providers.dart
│   ├── infrastructure/           # 基础设施
│   │   └── eventbus_provider.dart
│   └── contact/                  # 联系人
│       └── contact_search_provider.dart
│
├── pages/                        # 页面
│   ├── chat/                     # 聊天页
│   │   └── chat_detail_page.dart
│   ├── mixins/                   # 功能 Mixin
│   │   ├── chat_detail_base.dart
│   │   ├── chat_pagination_mixin.dart
│   │   ├── chat_typing_state_mixin.dart
│   │   ├── chat_draft_mixin.dart
│   │   ├── chat_message_actions_mixin.dart
│   │   ├── chat_multi_select_mixin.dart
│   │   ├── chat_message_list_mixin.dart
│   │   ├── chat_event_handlers_mixin.dart
│   │   └── mixins.dart           # 统一导出
│   ├── contact/                  # 联系人页
│   ├── group/                    # 群组页
│   ├── media/                    # 媒体预览页
│   ├── community/                # 社区/圈子
│   └── debug/                    # 调试页面
│
├── widgets/                      # 组件
│   ├── base/                     # 基础组件（无业务逻辑）
│   │   ├── im_avatar.dart
│   │   ├── im_badge.dart
│   │   ├── im_time_label.dart
│   │   └── cached_group_avatar.dart
│   ├── business/                 # 业务组件（组合基础组件 + 业务逻辑）
│   │   ├── conversation_tile.dart    # 会话列表项
│   │   ├── chat_app_bar.dart         # 聊天页 AppBar
│   │   ├── message_input_area.dart   # 聊天输入区（组合 input/* 组件）
│   │   └── message_bubbles/          # 消息气泡
│   ├── input/                    # 输入原子组件（被 message_input_area 组合使用）
│   │   ├── emoji_panel.dart          # Emoji 面板
│   │   ├── attachment_panel.dart     # 附件选择面板
│   │   ├── mention_overlay.dart      # @提及浮层
│   │   ├── input_controller.dart     # 输入状态控制器
│   │   └── keyboard_manager.dart     # 键盘/面板互斥管理
│   └── message_widgets/          # 消息展示组件
│
├── theme/                        # 主题
│   └── im_design_tokens.dart
│
├── mappers/                      # 数据映射
│   └── message_mapper.dart
│
└── utils/                        # 工具
    └── date_separator_helper.dart
```

---

## 3. Provider 架构

### 3.1 Provider 类型

| 类型 | 用途 | 示例 |
|------|------|------|
| `Provider` | 同步值/单例 | `appDatabaseProvider` |
| `StreamProvider` | 数据流监听 | `conversationProvider` |
| `FutureProvider` | 异步获取 | `groupMembersProvider` |
| `StateProvider` | 简单状态 | `currentConversationProvider` |
| `NotifierProvider` | 复杂状态 | `connectionProvider` |
| `.family` | 参数化 | `conversationMessagesProvider(jid)` |
| `.autoDispose` | 自动清理 | 大多数 family provider |

### 3.2 数据库隔离模式

```dart
/// 每用户独立数据库
/// 核心 Provider 定义在 conversation_provider.dart

/// 1. 数据库 Provider（按 userId 隔离）
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final currentUserId = ref.watch(currentUserIdProvider);
  if (currentUserId == null) {
    throw StateError('未登录，无法访问数据库');
  }
  return ref.watch(userDatabaseProvider(currentUserId));
}, dependencies: [currentUserIdProvider, userDatabaseProvider]);

/// 2. DAO Provider（依赖数据库）
final conversationDaoProvider = Provider<ConversationDao>((ref) {
  return ref.watch(appDatabaseProvider).conversationDao;
}, dependencies: [appDatabaseProvider]);

/// 3. Repository Provider（依赖 DAO）
final conversationRepositoryProvider = Provider<ConversationRepository>((ref) {
  return ConversationRepositoryImpl(ref.watch(conversationDaoProvider));
}, dependencies: [conversationDaoProvider]);
```

### 3.3 会话列表 Provider

```dart
/// 会话流 Provider
///
/// 使用 StreamProvider 监听数据库变化
/// asyncMap 用于异步丰富数据（如解析群成员昵称）
final conversationProvider = StreamProvider<List<Conversation>>((ref) {
  final repository = ref.watch(conversationRepositoryProvider);

  return repository.watchAll().asyncMap((conversations) async {
    // 异步处理：解析发送者昵称等
    return _enrichConversations(conversations, ref);
  });
}, dependencies: [conversationRepositoryProvider]);

/// 单会话未读数 Provider（用于聊天页监听）
final conversationUnreadCountProvider = Provider.family<int, String>((ref, jid) {
  final conversationsAsync = ref.watch(conversationProvider);
  return conversationsAsync.maybeWhen(
    data: (list) => list.firstWhere((c) => c.id == jid).unreadCount,
    orElse: () => 0,
  );
});
```

### 3.4 消息 Provider

```dart
/// 当前聊天会话 ID（进入聊天页时设置）
final currentConversationProvider = StateProvider<String?>((ref) => null);

/// 消息操作 Provider
final messageActionsProvider = Provider<MessageActions>((ref) {
  return MessageActions(ref);
});

/// MessageActions 类
class MessageActions {
  final Ref _ref;

  Future<void> sendTextMessage(String text) async {
    final usecase = _ref.read(sendMessageUseCaseProvider);
    await usecase.execute(SendMessageRequest(text: text));
  }

  Future<void> retractMessage(String messageId) async {
    final usecase = _ref.read(retractMessageUseCaseProvider);
    await usecase.execute(messageId);
  }

  Future<void> markConversationAsRead(String jid) async {
    final usecase = _ref.read(markAsReadUseCaseProvider);
    await usecase.execute(jid);
  }
}
```

### 3.5 用户信息 Provider

```dart
/// 昵称解析 Provider
///
/// 统一的昵称解析入口，支持单聊/群聊
final resolveNicknameProvider = Provider.family<String, ({
  String conversationBareJid,
  String authorId,
  bool isGroupChat,
})>((ref, params) {
  if (!params.isGroupChat) {
    // 单聊：从用户缓存获取
    return ref.watch(userNicknameProvider(params.authorId));
  }

  // 群聊：从群成员列表获取
  final members = ref.watch(groupMemberMapProvider(params.conversationBareJid));
  return members.maybeWhen(
    data: (map) => map[params.authorId]?.nickname ?? '未知用户',
    orElse: () => '未知用户',
  );
});

/// 在线状态 Provider
final userPresenceProvider = StreamProvider.family<UserPresence, String>((ref, jid) {
  final repository = ref.watch(presenceRepositoryProvider);
  return repository.watchPresence(jid);
});
```

---

## 4. Page 架构

### 4.1 Mixin 组合模式

聊天页采用 Mixin 模式分离功能，每个 Mixin 职责单一：

```dart
/// 聊天详情页
class ChatDetailPage extends ConsumerStatefulWidget {
  const ChatDetailPage({
    required this.conversation,
    this.scrollToMessageId,
  });

  final Conversation conversation;
  final String? scrollToMessageId;
}

/// State 通过 Mixin 组合功能
class _ChatDetailPageState extends ChatDetailStateBase<ChatDetailPage>
    with
        ChatPaginationMixin<ChatDetailPage>,     // 历史消息分页
        ChatTypingStateMixin<ChatDetailPage>,    // 输入状态同步
        ChatDraftMixin<ChatDetailPage>,          // 草稿保存
        ChatMessageActionsMixin<ChatDetailPage>, // 消息操作（编辑、撤回）
        ChatMultiSelectMixin<ChatDetailPage>,    // 多选模式
        ChatScrollModeMixin<ChatDetailPage>,     // 滚动模式
        ChatMessageListMixin<ChatDetailPage>,    // 消息列表构建
        ChatEventHandlersMixin<ChatDetailPage>   // 事件处理
    implements ChatPaginationUpdater, SelectionModeProvider {

  // 只需实现抽象属性
  @override
  String get conversationId => widget.conversation.id;

  @override
  bool get isGroupChat => widget.conversation.isGroup;
}
```

### 4.2 抽象基类

```dart
/// ChatDetailPage State 的抽象基类
abstract class ChatDetailStateBase<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {

  // === 便捷访问属性（子类实现）===
  String get conversationId;
  bool get isGroupChat;

  // === 共享状态 ===
  chat_core.ChatController? chatController;
  bool isSending = false;

  // === 编辑状态（Phase 14）===
  String? editingMessageId;
  String? editingMessageOriginalText;

  // === 回复状态（Phase 14.3）===
  String? replyingToMessageId;
  String? replyingToMessageBody;
  String? replyingToSenderName;

  // === 多选模式（Phase 21）===
  bool isSelectionMode = false;
  Set<String> selectedMessageIds = {};

  // === 会话级缓存 ===
  final ChatSessionCache sessionCache = ChatSessionCache();

  // === 辅助方法 ===
  void scrollToBottom() { ... }
}
```

### 4.3 Mixin 详解

#### ChatPaginationMixin - 历史消息分页

```dart
mixin ChatPaginationMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {

  // === 状态 ===
  bool _hasMoreHistory = true;
  bool _isLoadingHistory = false;
  String? _oldestMessageId;
  static const int _pageSize = 20;

  // === 服务器历史（Phase 3 MAM）===
  bool _hasMoreOnServer = false;
  bool _isLoadingFromServer = false;

  /// 加载更多历史消息
  Future<void> loadMoreHistory() async {
    if (!_hasMoreHistory || _isLoadingHistory) return;

    _isLoadingHistory = true;

    try {
      final messages = await messageRepository.getMessages(
        conversationId,
        limit: _pageSize,
        beforeMessageId: _oldestMessageId,
      );

      if (messages.isEmpty) {
        _hasMoreHistory = false;
        await _checkServerHasMoreHistory(); // 检查服务器
        return;
      }

      // 插入到列表顶部
      await chatController.insertAllMessages(
        messages,
        index: 0,
        animated: false,
      );
    } finally {
      _isLoadingHistory = false;
    }
  }

  /// 从服务器加载更多历史
  Future<int> loadMoreFromServer() async { ... }
}
```

#### ChatDraftMixin - 草稿保存

```dart
mixin ChatDraftMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {

  String? _cachedDraftText;
  String? initialDraft;
  bool draftLoaded = false;

  /// 加载草稿（进入页面时）
  Future<void> loadDraft() async {
    final draft = await conversationRepository.getDraft(conversationId);
    if (mounted) {
      setState(() {
        initialDraft = draft;
        draftLoaded = true;
      });
    }
  }

  /// 保存草稿（离开页面时）
  Future<void> saveDraft() async {
    await conversationRepository.saveDraft(
      conversationId,
      _cachedDraftText,
    );
  }

  /// 文本变化回调
  void onDraftTextChanged(String text) {
    _cachedDraftText = text;
  }
}
```

#### ChatMessageActionsMixin - 消息操作

```dart
mixin ChatMessageActionsMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {

  /// 处理消息长按（显示菜单）
  void handleMessageLongPress(
    Message message,
    LongPressStartDetails? details,
    String currentUserJid,
    Conversation conversation,
  ) {
    // 显示底部菜单：复制、编辑、撤回、删除、转发、回复
    showModalBottomSheet(...);
  }

  /// 开始编辑消息
  void startEditing(String messageId, String originalText) {
    setState(() {
      editingMessageId = messageId;
      editingMessageOriginalText = originalText;
    });
  }

  /// 撤回消息
  Future<void> retractMessage(String messageId) async {
    final actions = ref.read(messageActionsProvider);
    await actions.retractMessage(messageId);
  }
}
```

### 4.4 生命周期管理

```dart
@override
void initState() {
  super.initState();

  // 1. 初始化滚动模式（跳转/正常）
  initScrollMode();

  // 2. 设置当前会话
  WidgetsBinding.instance.addPostFrameCallback((_) {
    ref.read(currentConversationProvider.notifier).state = conversationId;

    // 3. 自动标记已读
    if (ref.read(conversationUnreadCountProvider(conversationId)) > 0) {
      _markConversationAsRead();
    }

    // 4. 群聊：同步群成员信息
    if (isGroupChat) {
      _ensureGroupMembersInfo();
    }
  });

  // 5. 加载草稿
  loadDraft();
}

@override
void dispose() {
  // 保存草稿
  saveDraft().catchError((e) => imLogWarn('保存草稿失败: $e'));

  // 释放资源
  disposeScrollTimers();
  sessionCache.dispose();
  ImageMessageBubble.clearCache();
  chatController?.dispose();

  super.dispose();
}
```

---

## 5. Widget 系统

### 5.1 基础组件 (Base Widgets)

#### ImAvatar - 头像

```dart
/// 支持三种尺寸的头像组件
class ImAvatar extends StatelessWidget {
  const ImAvatar({
    required this.bareJid,
    this.avatarUrl,
    this.name,
    this.size,
    this.showOnlineStatus = false,
    this.isOnline = false,
  });

  // 命名构造函数
  const ImAvatar.small(...) : size = ImDesignTokens.avatarSizeSmall;   // 32px
  const ImAvatar.medium(...) : size = ImDesignTokens.avatarSizeMedium; // 40px
  const ImAvatar.large(...) : size = ImDesignTokens.avatarSizeLarge;   // 60px
}

// 使用
ImAvatar.medium(
  bareJid: 'user@domain.com',
  name: '张三',
  avatarUrl: 'https://...',
  showOnlineStatus: true,
  isOnline: true,
)
```

**功能特性：**
- 网络图片三级缓存（内存 + 磁盘 + 网络）
- 占位符生成（首字母 + 基于 JID 哈希的固定颜色）
- 在线状态指示器

#### ImBadge - 未读角标

```dart
/// 支持数字和小红点两种模式
class ImBadge extends StatelessWidget {
  const ImBadge.count({required this.count});  // 显示数字
  const ImBadge.dot();                          // 小红点
}

// 使用
ImBadge.count(count: 5)      // 显示 "5"
ImBadge.count(count: 100)    // 显示 "99+"
ImBadge.dot()                // 小红点
```

#### ImTimeLabel - 时间标签

```dart
/// 智能时间格式化
class ImTimeLabel extends StatelessWidget {
  const ImTimeLabel({
    required this.utcTime,
    this.format = TimeLabelFormat.conversation,
  });
}

enum TimeLabelFormat {
  conversation,  // 会话列表：今天=时间，昨天=昨天，更早=日期
  message,       // 消息气泡：时:分
  detail,        // 详情页：完整日期时间
}

// 使用
ImTimeLabel(
  utcTime: message.timestamp,
  format: TimeLabelFormat.message,
)
```

### 5.2 业务组件 (Business Widgets)

#### ConversationTile - 会话列表项

```dart
/// 微信风格的会话列表项
class ConversationTile extends ConsumerWidget {
  const ConversationTile({
    required this.conversation,
    this.onTap,
    this.onBadgeLongPress,
  });

  final Conversation conversation;
  final VoidCallback? onTap;
  final VoidCallback? onBadgeLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Material(
      color: conversation.isPinned
          ? colors.surfaceVariant  // 置顶背景色
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 72,  // 固定高度
          padding: EdgeInsets.symmetric(
            horizontal: ImDesignTokens.pagePadding,
            vertical: ImDesignTokens.spacing12,
          ),
          child: Row(
            children: [
              _buildAvatar(ref),     // 头像（单聊/群聊）
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    _buildFirstRow(),   // Name + Time
                    _buildSecondRow(),  // Message + Badge
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

**功能特性：**
- 草稿优先显示（红色"[草稿]"前缀）
- 未读时名称加粗
- 群聊昵称动态解析
- 单聊显示在线状态（仅管理员）
- @提及格式化

#### MessageInputArea - 消息输入区

```dart
class MessageInputArea extends StatefulWidget {
  const MessageInputArea({
    required this.onSend,
    this.isSending = false,
    this.onTypingStateChanged,
    this.onTextChanged,
    this.initialText,
    // 群聊 @提及
    this.isGroupChat = false,
    this.mentionableMembers,
    // 编辑模式
    this.editingMessage,
    this.onCancelEdit,
    // 回复模式
    this.replyingMessage,
    this.onCancelReply,
    // 媒体选择
    this.onImageSelected,
    this.onVideoSelected,
    this.onFileSelected,
  });
}
```

### 5.3 消息气泡 (Message Bubbles)

```dart
/// 消息气泡基类/工厂
class MessageBubbleFactory {
  static Widget build(ImMessage message, ImColorScheme colors) {
    switch (message.contentType) {
      case MessageContentType.text:
        return TextMessageBubble(message: message, colors: colors);
      case MessageContentType.image:
        return ImageMessageBubble(message: message, colors: colors);
      case MessageContentType.file:
        return FileMessageBubble(message: message, colors: colors);
      case MessageContentType.audio:
        return AudioMessageBubble(message: message, colors: colors);
      case MessageContentType.video:
        return VideoMessageBubble(message: message, colors: colors);
      case MessageContentType.system:
        return SystemMessageBubble(message: message, colors: colors);
    }
  }
}
```

---

## 6. Design Tokens 与主题

### 6.1 ImDesignTokens

```dart
/// IM 模块设计令牌
///
/// 文件: lib/features/im_v2/presentation/theme/im_design_tokens.dart
class ImDesignTokens {
  // === 颜色 ===
  static const Color primaryColor = Color(0xFF07C160);  // 微信绿

  // 颜色方案（Light/Dark）
  static const ImColorScheme light = ImColorScheme(...);
  static const ImColorScheme dark = ImColorScheme(...);

  // === 头像尺寸 ===
  static const double avatarSizeSmall = 32.0;   // 群成员列表
  static const double avatarSizeMedium = 40.0;  // 会话列表
  static const double avatarSizeLarge = 60.0;   // 用户详情

  // === 角标尺寸 ===
  static const double badgeSize = 18.0;
  static const double badgeDotSize = 8.0;

  // === 图标尺寸 ===
  static const double iconSizeSmall = 16.0;
  static const double iconSizeMedium = 20.0;
  static const double iconSizeLarge = 24.0;

  // === 间距 ===
  static const double spacing4 = 4.0;
  static const double spacing8 = 8.0;
  static const double spacing12 = 12.0;
  static const double spacing16 = 16.0;
  static const double pagePadding = 16.0;

  // === 圆角 ===
  static const double radiusSmall = 4.0;
  static const double radiusMedium = 6.0;      // 消息气泡
  static const double radiusLarge = 8.0;       // 卡片
  static const double radiusRound = 999.0;     // 圆形

  static const BorderRadius borderRadiusSmall = BorderRadius.all(Radius.circular(4));
  static const BorderRadius borderRadiusMedium = BorderRadius.all(Radius.circular(6));
  static const BorderRadius borderRadiusLarge = BorderRadius.all(Radius.circular(8));
  static const BorderRadius borderRadiusRound = BorderRadius.all(Radius.circular(999));

  // === 字体大小 ===
  static const double fontSizeCaption = 12.0;    // 时间戳
  static const double fontSizeBody = 14.0;       // 消息内容
  static const double fontSizeSubtitle = 15.0;   // 会话摘要
  static const double fontSizeTitle = 16.0;      // 会话名称
  static const double fontSizeHeadline = 18.0;   // 页面标题

  // === 字体粗细 ===
  static const FontWeight fontWeightRegular = FontWeight.w400;
  static const FontWeight fontWeightMedium = FontWeight.w500;
  static const FontWeight fontWeightBold = FontWeight.w600;

  // === 动画时长 ===
  static const Duration durationFast = Duration(milliseconds: 150);
  static const Duration durationNormal = Duration(milliseconds: 250);
  static const Duration durationSlow = Duration(milliseconds: 350);

  // === 消息气泡 ===
  static const double messageBubbleMaxWidthRatio = 0.7;  // 屏幕宽度的 70%

  // === 获取颜色方案 ===
  static ImColorScheme colorSchemeOf(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}
```

### 6.2 ImColorScheme

```dart
/// IM 颜色方案
class ImColorScheme {
  const ImColorScheme({
    required this.primary,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.messageBubbleSent,
    required this.messageBubbleReceived,
    required this.unreadBadge,
    required this.statusOnline,
    required this.statusOffline,
    required this.statusBusy,
    required this.divider,
    required this.inputBackground,
  });

  final Color primary;              // 主色（微信绿）
  final Color background;           // 页面背景
  final Color surface;              // 卡片/聊天背景
  final Color surfaceVariant;       // 置顶背景
  final Color textPrimary;          // 主要文字
  final Color textSecondary;        // 次要文字
  final Color textTertiary;         // 提示文字
  final Color messageBubbleSent;    // 发送消息气泡
  final Color messageBubbleReceived; // 接收消息气泡
  final Color unreadBadge;          // 未读角标
  final Color statusOnline;         // 在线状态
  final Color statusOffline;        // 离线状态
  final Color statusBusy;           // 忙碌状态
  final Color divider;              // 分割线
  final Color inputBackground;      // 输入框背景
}

// Light 主题
static const ImColorScheme light = ImColorScheme(
  primary: Color(0xFF07C160),           // 微信绿
  background: Color(0xFFEDEDED),        // 浅灰
  surface: Colors.white,
  surfaceVariant: Color(0xFFF7F7F7),
  textPrimary: Color(0xFF191919),
  textSecondary: Color(0xFF888888),
  textTertiary: Color(0xFFB3B3B3),
  messageBubbleSent: Color(0xFF95EC69),    // 浅绿
  messageBubbleReceived: Colors.white,
  unreadBadge: Color(0xFFFA5151),          // 红色
  statusOnline: Color(0xFF07C160),
  statusOffline: Color(0xFF888888),
  statusBusy: Color(0xFFFAAD14),
  divider: Color(0xFFE5E5E5),
  inputBackground: Color(0xFFF5F5F5),
);

// Dark 主题
static const ImColorScheme dark = ImColorScheme(
  primary: Color(0xFF07C160),
  background: Color(0xFF111111),
  surface: Color(0xFF1E1E1E),
  surfaceVariant: Color(0xFF2A2A2A),
  textPrimary: Color(0xFFE5E5E5),
  textSecondary: Color(0xFF8C8C8C),
  textTertiary: Color(0xFF595959),
  messageBubbleSent: Color(0xFF3E8E41),
  messageBubbleReceived: Color(0xFF2A2A2A),
  unreadBadge: Color(0xFFFA5151),
  statusOnline: Color(0xFF07C160),
  statusOffline: Color(0xFF595959),
  statusBusy: Color(0xFFFAAD14),
  divider: Color(0xFF2A2A2A),
  inputBackground: Color(0xFF2A2A2A),
);
```

### 6.3 使用模式

```dart
@override
Widget build(BuildContext context) {
  // 获取当前主题的颜色方案
  final colors = ImDesignTokens.colorSchemeOf(context);

  return Container(
    color: colors.background,
    padding: EdgeInsets.all(ImDesignTokens.spacing16),
    child: Text(
      '消息内容',
      style: TextStyle(
        fontSize: ImDesignTokens.fontSizeBody,
        fontWeight: ImDesignTokens.fontWeightRegular,
        color: colors.textPrimary,
      ),
    ),
  );
}
```

---

## 7. 状态管理模式

### 7.1 响应式数据流

```
┌─────────────────────────────────────────────────────────────┐
│                        Database                              │
│                    (Drift watch)                             │
└─────────────────────────┬───────────────────────────────────┘
                          │ Stream<List<T>>
                          ▼
┌─────────────────────────────────────────────────────────────┐
│                   StreamProvider                             │
│               conversationProvider                           │
│                                                              │
│  .asyncMap() → 异步丰富数据（解析昵称等）                      │
└─────────────────────────┬───────────────────────────────────┘
                          │ AsyncValue<List<Conversation>>
                          ▼
┌─────────────────────────────────────────────────────────────┐
│                      Widget                                  │
│                                                              │
│  ref.watch(conversationProvider).when(                      │
│    data: (list) => ListView(...),                           │
│    loading: () => Loading(),                                │
│    error: (e, s) => Error(),                                │
│  )                                                           │
└─────────────────────────────────────────────────────────────┘
```

### 7.2 临时状态管理

```dart
/// 瞬态状态 Provider（不持久化）
///
/// 用于 UI 临时状态：输入状态、在线状态等

/// 输入状态 Provider
final isUserTypingProvider = StateProvider.family<bool, String>((ref, jid) => false);

/// 在线状态 Provider（从内存/XMPP 获取）
final userPresenceProvider = StreamProvider.family<UserPresence, String>((ref, jid) {
  final xmppService = ref.watch(xmppServiceProvider);
  return xmppService.presenceStream(jid);
});

// 使用
final isTyping = ref.watch(isUserTypingProvider(conversationId));
```

### 7.3 结构化变更检测

```dart
/// 优化：只在结构发生变化时触发重建
///
/// 结构变化 = 消息数量变化 或 消息 ID 变化
/// 内容变化 = 消息状态/内容变化（不触发列表重建）

String _computeStructuralKey(List<Conversation> list) {
  // 只使用 ID 和数量计算 key
  final ids = list.map((c) => c.id).join(',');
  return '${list.length}:$ids';
}

final previousKey = ref.watch(_previousKeyProvider);
final currentKey = _computeStructuralKey(conversations);

if (previousKey != currentKey) {
  // 结构变化，需要重建
  ref.read(_previousKeyProvider.notifier).state = currentKey;
}
```

---

## 8. 最佳实践

### 8.1 Provider 使用

```dart
// ✅ 好：使用 family 参数化
final messageProvider = Provider.family<Message, String>((ref, id) => ...);

// ✅ 好：使用 autoDispose 避免内存泄漏
final tempDataProvider = FutureProvider.autoDispose<Data>((ref) => ...);

// ✅ 好：使用 dependencies 声明依赖
final derivedProvider = Provider<Data>((ref) {
  return ref.watch(baseProvider);
}, dependencies: [baseProvider]);

// ❌ 避免：在 build 中 read（应该 watch）
Widget build(context, ref) {
  final data = ref.read(dataProvider);  // ❌ 不响应更新
  final data = ref.watch(dataProvider); // ✅ 响应更新
}

// ❌ 避免：忘记处理 AsyncValue
ref.watch(asyncProvider).when(
  data: (d) => ...,
  loading: () => ...,  // ✅ 处理加载状态
  error: (e, s) => ..., // ✅ 处理错误状态
);
```

### 8.2 Mixin 设计

```dart
// ✅ 好：单一职责
mixin ChatPaginationMixin on ChatDetailStateBase {
  // 只处理分页逻辑
}

// ✅ 好：通过回调扩展
mixin ChatPaginationMixin on ChatDetailStateBase {
  @protected
  void onPaginationError(dynamic error) {
    // 默认空实现，子类可覆盖
  }
}

// ✅ 好：避免 Mixin 间依赖
// 如果需要，使用接口
abstract class SelectionModeProvider {
  bool get isSelectionMode;
}

mixin ChatMultiSelectMixin on ChatDetailStateBase
    implements SelectionModeProvider { ... }

// 其他 Mixin 可以安全使用 SelectionModeProvider 类型
```

### 8.3 Widget 设计

```dart
// ✅ 好：使用命名构造函数
class ImAvatar extends StatelessWidget {
  const ImAvatar.small(...);
  const ImAvatar.medium(...);
  const ImAvatar.large(...);
}

// ✅ 好：使用 Design Tokens
Container(
  padding: EdgeInsets.all(ImDesignTokens.spacing16),
  decoration: BoxDecoration(
    color: colors.surface,
    borderRadius: ImDesignTokens.borderRadiusMedium,
  ),
)

// ❌ 避免：硬编码值
Container(
  padding: EdgeInsets.all(16),  // ❌ 应使用 token
  decoration: BoxDecoration(
    color: Colors.white,         // ❌ 不支持暗色主题
    borderRadius: BorderRadius.circular(6),
  ),
)

// ✅ 好：使用 ValueKey 避免抖动
CachedNetworkImage(
  key: ValueKey(avatarUrl),  // URL 变化时才重建
  imageUrl: avatarUrl,
)
```

### 8.4 性能优化

```dart
// ✅ 好：使用会话级缓存
class ChatDetailStateBase {
  final ChatSessionCache sessionCache = ChatSessionCache();

  // O(1) 消息查找
  ImMessage? lookupMessage(String id) => sessionCache.getMessage(id);

  // 防止并发操作
  Future<void> markAsRead() => sessionCache.runGuarded('markAsRead', () async {
    await actions.markAsRead(conversationId);
  });
}

// ✅ 好：使用 const 构造函数
const ImAvatar.medium(bareJid: 'user@domain');

// ✅ 好：避免不必要的重建
// 将不变的部分提取为 const Widget
Column(
  children: [
    const _HeaderWidget(),  // const 避免重建
    _DynamicContent(),      // 只有这部分重建
  ],
)
```

### 8.5 错误处理

```dart
// ✅ 好：优雅降级
final presenceAsync = ref.watch(userPresenceProvider(jid));
final isOnline = presenceAsync.valueOrNull?.isOnline ?? false;

// ✅ 好：用户友好的错误提示
try {
  await actions.sendMessage(text);
} catch (e) {
  showSnackBar('发送失败，请重试');
  imLogError('发送消息失败', error: e);
}

// ✅ 好：不影响主流程的异步操作
Future<void> _ensureGroupMembersInfo() async {
  try {
    await ref.read(ensureGroupMembersInfoProvider(conversationId).future);
  } catch (e) {
    // 同步失败不影响聊天功能，仅记录日志
    imLogWarn('群成员信息同步失败: $e');
  }
}
```

---

## 附录 A：Provider 依赖图

```
currentUserIdProvider
        │
        ▼
userDatabaseProvider(userId)
        │
        ▼
appDatabaseProvider
        │
        ├──► conversationDaoProvider
        │           │
        │           ▼
        │   conversationRepositoryProvider
        │           │
        │           ▼
        │   conversationProvider (StreamProvider)
        │           │
        │           ▼
        │   conversationUnreadCountProvider(jid)
        │
        ├──► messageDaoProvider
        │           │
        │           ▼
        │   messageRepositoryProvider
        │           │
        │           ▼
        │   conversationMessagesProvider(jid)
        │
        └──► groupMemberDaoProvider
                    │
                    ▼
            groupMemberMapProvider(jid)
```

---

## 附录 B：Mixin 继承图

```
ConsumerState<T>
        │
        ▼
ChatDetailStateBase<T>  (抽象基类)
        │
        ├── 共享状态: chatController, isSending, ...
        ├── 编辑状态: editingMessageId, ...
        ├── 回复状态: replyingToMessageId, ...
        ├── 多选状态: isSelectionMode, selectedMessageIds
        └── 会话缓存: sessionCache

        │ with
        ▼
ChatPaginationMixin     → 历史消息分页 + MAM 服务器同步
ChatTypingStateMixin    → 输入状态发送/接收
ChatDraftMixin          → 草稿加载/保存
ChatMessageActionsMixin → 消息操作菜单（编辑、撤回、转发...）
ChatMultiSelectMixin    → 多选模式
ChatScrollModeMixin     → 滚动模式（正常/跳转）
ChatMessageListMixin    → 消息列表构建 + flutter_chat_ui 集成
ChatEventHandlersMixin  → 事件处理（@点击、头像点击...）
```

---

**文档版本**: 1.0
**最后更新**: 2026-01-11
**相关文档**:
- [ARCHITECTURE_OVERVIEW.md](./ARCHITECTURE_OVERVIEW.md) - 整体架构
- [DATA_SYNC_GUIDE.md](./DATA_SYNC_GUIDE.md) - 数据同步
- [PROTOCOL_GUIDE.md](./PROTOCOL_GUIDE.md) - 协议处理
- [MONITORING_GUIDE.md](./MONITORING_GUIDE.md) - 监控调试
