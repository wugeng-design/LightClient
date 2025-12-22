# IM 页面交互设计与技术架构

> **序号**: DOC-IM-008
> **创建日期**: 2025-11-19
> **最后更新**: 2025-11-20
> **状态**: 🔄 探索中 (实现 Pipeline 后的 UI 层设计)
> **前置文档**: DOC-IM-006
> **后续文档**: DOC-IM-005
>
> **创建原因**: 定义 UI 层设计规范，包括页面结构、交互模式和组件复用策略（先思考 UI 需要什么，再设计状态连接）

---

## 0. 核心概念

### 0.1 Conversation（会话）

会话是 IM 的核心抽象，聚合了人和消息：

```dart
/// 会话 - 核心聚合概念
class Conversation {
  final String id;              // 会话 ID (JID)
  final ConversationType type;  // single | group

  // === 显示信息 ===
  final String displayName;     // 显示名称
  final String? avatarUrl;      // 头像
  final String? draft;          // 草稿

  // === 聚合关系 ===
  final Contact? contact;       // 单聊 → 联系人
  final Group? group;           // 群聊 → 群组

  // === 状态 ===
  final int unreadCount;        // 未读数
  final ImMessage? lastMessage; // 最后一条消息
  final DateTime? lastActiveAt; // 最后活跃时间

  // === 设置 ===
  final bool isPinned;          // 置顶
  final bool isMuted;           // 免打扰
  final bool isArchived;        // 归档
}

enum ConversationType { single, group }
```

### 0.2 关系图

```
                    ┌─────────────┐
                    │ Conversation │
                    └──────┬──────┘
                           │
              ┌────────────┼────────────┐
              ▼            ▼            ▼
        ┌─────────┐  ┌──────────┐  ┌─────────┐
        │ Contact │  │ Messages │  │  Group  │
        └─────────┘  └──────────┘  └────┬────┘
                                        │
                                   ┌────┴────┐
                                   │ Members │
                                   └─────────┘
```

- **单聊**: Conversation → Contact + Messages
- **群聊**: Conversation → Group + Members + Messages

### 0.3 抽象状态逻辑（与 UI 无关）

#### Visibility-based Read Marking Pattern

基于消息可见性的已读标记，比"当前会话"判断更精确。

```dart
/// 消息气泡 Widget - 可见时标记已读
class MessageBubble extends ConsumerWidget {
  final ImMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return VisibilityDetector(
      key: Key('msg_${message.id}'),
      onVisibilityChanged: (info) {
        // 当消息进入可视区域超过 50%
        if (info.visibleFraction > 0.5 && !message.isRead && !message.isFromMe) {
          ref.read(markMessageAsReadProvider)(message.id);
        }
      },
      child: _buildBubble(),
    );
  }
}

/// 已读标记逻辑
final markMessageAsReadProvider = Provider((ref) {
  return (String messageId) async {
    // 1. 更新数据库
    await ref.read(messagesRepositoryProvider).markAsRead(messageId);
    // 2. Drift watch 自动触发 unreadCount 重新计算
    // 3. UI 自动更新
  };
});

/// 批量优化：收集一段时间内的可见消息，批量更新
class ReadMarkingBatcher {
  final Set<String> _pendingIds = {};
  Timer? _timer;

  void markVisible(String messageId) {
    _pendingIds.add(messageId);
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: 300), _flush);
  }

  void _flush() {
    if (_pendingIds.isNotEmpty) {
      messagesDao.markAsReadBatch(_pendingIds.toList());
      _pendingIds.clear();
    }
  }
}
```

#### 通知判断逻辑

```dart
/// 新消息处理 - 仅用于通知判断
class MessageNotificationLogic {
  void onMessageReceived(ImMessage message) {
    // 消息入库（未读状态）
    persistMessage(message);

    // 判断是否显示通知
    if (_shouldShowNotification(message)) {
      _showNotification(message);
    }
  }

  bool _shouldShowNotification(ImMessage message) {
    // 不是自己发的 && 应用在后台/会话不可见
    return !message.isFromMe &&
           (AppLifecycle.isBackground || !_isConversationVisible(message.conversationId));
  }
}
```

#### 状态变化矩阵

| 事件 | 消息可见 | 消息不可见 |
|------|----------|-----------|
| 消息渲染到可视区 | 标记已读，更新未读数 | - |
| 收到新消息 | 入库未读，不通知 | 入库未读，可能通知 |
| 消息状态更新 | 更新状态图标 | 无 UI 变化 |
| 对方正在输入 | 显示输入指示 | 无 |
| 消息撤回 | 更新消息显示 | 更新最后消息预览 |

**优点**：
- 精确：只有真正看到才标记已读
- 处理滚动：用户停在中间不会误标记底部消息
- 符合用户预期：未读数准确反映未阅读消息

---

## 1. 页面结构总览

### 1.1 核心页面（参考微信）

```
┌─────────────────────────────────────────────┐
│           IM 模块页面架构                    │
├─────────────────────────────────────────────┤
│                                             │
│  ┌─────────────┐    ┌─────────────┐         │
│  │  会话列表    │    │  通讯录     │         │
│  │ (主入口)    │    │ (联系人)    │         │
│  └──────┬──────┘    └──────┬──────┘         │
│         │                  │                │
│         ▼                  ▼                │
│  ┌─────────────┐    ┌─────────────┐         │
│  │  聊天详情    │    │  联系人详情  │         │
│  │ (消息交互)  │    │ (个人信息)  │         │
│  └──────┬──────┘    └─────────────┘         │
│         │                                   │
│    ┌────┴────┬────────┬────────┐            │
│    ▼         ▼        ▼        ▼            │
│ ┌─────┐ ┌─────┐ ┌─────┐ ┌─────┐            │
│ │群详情│ │转发 │ │搜索 │ │媒体 │            │
│ └─────┘ └─────┘ └─────┘ │预览 │            │
│                         └─────┘            │
└─────────────────────────────────────────────┘
```

### 1.2 页面清单

| 页面 | 路由 | 功能 | 对应 V1 |
|------|------|------|---------|
| 会话列表 | `/im` | 主入口，显示所有会话 | `im_chat_list_page.dart` |
| 聊天详情 | `/im/chat/:jid` | 消息收发交互 | `im_chat_detail_page.dart` |
| 联系人详情 | `/im/contact/:jid` | 联系人信息 | `im_contact_detail_page.dart` |
| 群组详情 | `/im/group/:jid` | 群组信息和管理 | `im_group_detail_page.dart` |
| 群成员 | `/im/group/:jid/members` | 群成员管理 | `im_group_members_page.dart` |
| 创建群聊 | `/im/group/create` | 新建群组 | `im_create_group_page.dart` |
| 消息搜索 | `/im/search` | 搜索消息 | `im_search_page.dart` |
| 转发选择 | `/im/forward` | 选择转发目标 | `im_forward_target_page.dart` |
| 好友请求 | `/im/requests` | 处理订阅请求 | `im_subscription_requests_page.dart` |
| 群邀请 | `/im/invitations` | 处理群邀请 | `im_group_invitations_page.dart` |
| 连接设置 | `/im/connect` | XMPP 连接配置 | `im_connect_page.dart` |
| 调试页面 | `/im/debug` | 开发调试 | `im_debug_page.dart` |

### 1.3 页面-组件对照表（对比微信）

#### 会话列表页 (`ImChatListPage`)

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `ConversationListItem` | 会话项（头像、名称、最后消息、未读数） | ✅ 相同 |
| `SearchBar` | 顶部搜索框 | ✅ 相同 |
| `ConnectionStatusBar` | 连接状态（未连接/连接中） | ❌ 无（微信始终在线） |
| `SwipeActionCell` | 左滑操作（删除、置顶、免打扰） | ✅ 相同 |
| `PullToRefresh` | 下拉刷新 | ✅ 相同 |
| `FloatingActionButton` | 右下角 [+] 按钮 | ❌ 微信在右上角 |

#### 聊天详情页 (`ImChatDetailPage`)

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `ChatAppBar` | 顶部栏（名称、在线状态、更多） | ✅ 相同 |
| `MessageListView` | 消息列表 | ✅ 相同 |
| `DateSeparatorWidget` | 日期分隔（"昨天"、"今天"） | ✅ 相同 |
| `TextMessageBubble` | 文本消息气泡 | ✅ 相同 |
| `ImageMessageWidget` | 图片消息（缩略图+点击放大） | ✅ 相同 |
| `VideoMessageWidget` | 视频消息（封面+播放按钮） | ✅ 相同 |
| `AudioMessageWidget` | 语音消息（波形+时长） | ✅ 相同 |
| `FileMessageWidget` | 文件消息（图标+文件名+大小） | ✅ 相同 |
| `ReplyPreviewWidget` | 引用回复（引用内容+回复） | ✅ 相同 |
| `RecalledMessageWidget` | 撤回消息（"消息已撤回"） | ✅ 相同 |
| `SystemMessageWidget` | 系统消息（居中灰色） | ✅ 相同 |
| `MessageStatusIcon` | 消息状态（发送中/已发送/已读） | ✅ 相同 |
| `TypingIndicator` | "对方正在输入..." | ✅ 相同 |
| `MessageInputWidget` | 输入框+表情+附件 | ✅ 相同 |
| `EmojiPicker` | 表情选择面板 | ✅ 相同 |
| `AttachmentPicker` | 附件选择（相册/拍摄/文件） | ✅ 相同 |
| `MentionContactPicker` | @人选择器 | ✅ 相同 |
| `MessageActionMenu` | 长按操作菜单 | ✅ 相同 |
| `ScrollToBottomButton` | 回到底部按钮 | ✅ 相同 |
| `UnreadCountBadge` | 未读消息提示（向上滑动时显示） | ✅ 相同 |

#### 联系人详情页 (`ImContactDetailPage`)

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `AvatarWidget` | 大头像 | ✅ 相同 |
| `ContactInfoCard` | 信息卡片（昵称、备注、JID） | ✅ 相同 |
| `PresenceIndicator` | 在线状态指示 | ✅ 相同 |
| `ActionButton` | 操作按钮（发消息、语音、视频） | ✅ 相同（无语音视频） |
| `SettingsSection` | 设置区域（免打扰、置顶） | ✅ 相同 |

#### 群组详情页 (`ImGroupDetailPage`)

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `GroupAvatarWidget` | 群头像（九宫格） | ✅ 相同 |
| `GroupInfoCard` | 群信息（名称、人数） | ✅ 相同 |
| `MemberGridView` | 成员网格（头像+添加按钮） | ✅ 相同 |
| `GroupSettingsSection` | 群设置（免打扰、置顶、保存） | ✅ 相同 |
| `GroupAnnouncementCard` | 群公告 | ✅ 相同 |
| `MyNicknameEditor` | 我的群昵称 | ✅ 相同 |
| `DangerButton` | 危险操作（退出群聊） | ✅ 相同 |

#### 个人信息页 (`ImProfilePage`) ⚠️ 需新增

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `ProfileAvatarWidget` | 我的头像（可编辑） | ✅ 相同 |
| `ProfileInfoEditor` | 信息编辑（昵称、签名） | ✅ 相同 |
| `QRCodeCard` | 我的二维码 | ✅ 相同（暂不实现） |
| `PresenceSelector` | 在线状态选择 | ❌ 微信无 |

#### 转发选择页 (`ImForwardTargetPage`)

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `SearchBar` | 搜索框 | ✅ 相同 |
| `ConversationSelectList` | 可选会话列表 | ✅ 相同 |
| `MultiSelectBar` | 多选操作栏 | ✅ 相同 |
| `SelectedPreview` | 已选预览 | ✅ 相同 |

#### 消息搜索页 (`ImSearchPage`)

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `SearchInput` | 搜索输入框 | ✅ 相同 |
| `SearchResultList` | 搜索结果列表 | ✅ 相同 |
| `HighlightedText` | 关键词高亮 | ✅ 相同 |
| `SearchHistory` | 搜索历史 | ✅ 相同 |

#### 媒体预览页

| 组件 | 功能 | 微信对应 |
|------|------|----------|
| `ImagePreviewPage` | 图片全屏预览（缩放、保存） | ✅ 相同 |
| `VideoPlayerPage` | 视频播放器 | ✅ 相同 |
| `ImageGallery` | 图片画廊（左右滑动） | ✅ 相同 |

---

## 2. 交互设计（参考微信）

### 2.1 会话列表页

#### 布局结构

```
┌─────────────────────────────────────┐
│ [搜索]              [+] [设置]      │ ← AppBar
├─────────────────────────────────────┤
│ ┌─────┐ 张三              昨天 14:30│
│ │头像 │ 好的，明天见                │ ← 会话项
│ └─────┘                    🔴 3     │
├─────────────────────────────────────┤
│ ┌─────┐ 工作群            下午 3:20 │
│ │头像 │ [图片]                      │
│ └─────┘                    🔴 12    │
├─────────────────────────────────────┤
│ ┌─────┐ 李四              上午 10:00│
│ │头像 │ 你发送了一条消息            │
│ └─────┘                             │
└─────────────────────────────────────┘
```

#### 交互行为

| 操作 | 行为 | 微信参考 |
|------|------|----------|
| 点击会话 | 进入聊天详情 | ✅ 相同 |
| 左滑会话 | 显示操作菜单（删除、置顶、免打扰） | ✅ 相同 |
| 长按会话 | 同上，或弹出菜单 | ✅ 相同 |
| 下拉刷新 | 同步服务器最新消息 | ✅ 相同 |
| 点击搜索 | 进入搜索页 | ✅ 相同 |
| 点击 [+] | 弹出菜单（发起群聊、添加好友、扫一扫） | ✅ 相同 |

#### 会话项状态

```dart
enum ConversationItemState {
  normal,        // 普通状态
  pinned,        // 置顶（背景色加深）
  muted,         // 免打扰（未读数变灰色圆点）
  unread,        // 有未读（显示红色未读数）
  mentionedMe,   // @我（显示 "[有人@我]"）
  draft,         // 有草稿（显示 "[草稿]"）
  failed,        // 发送失败（显示红色感叹号）
}
```

### 2.2 聊天详情页

#### 布局结构

```
┌─────────────────────────────────────┐
│ [←] 张三 (在线)           [⋮]      │ ← AppBar
├─────────────────────────────────────┤
│                                     │
│         ── 昨天 ──                  │ ← 时间分隔
│                                     │
│     ┌─────────────────┐             │
│     │ 明天有空吗？     │  ← 对方消息 │
│     └─────────────────┘             │
│                                     │
│              ┌─────────────────┐    │
│   我的消息 → │ 有的，什么事？  │    │
│              └─────────────────┘    │
│                            ✓✓ 14:30│ ← 已读状态
│                                     │
│         [正在输入...]               │ ← 聊天状态
│                                     │
├─────────────────────────────────────┤
│ [+] [消息输入框...]        [表情] [发送]│
└─────────────────────────────────────┘
```

#### 消息类型

| 类型 | 气泡内容 | 组件 |
|------|----------|------|
| 文本 | 文字内容，支持链接识别 | `RichTextMessage` |
| 图片 | 缩略图，点击放大 | `ImageMessageWidget` |
| 视频 | 封面 + 播放按钮 | `VideoMessageWidget` |
| 语音 | 波形 + 时长 | `AudioMessageWidget` |
| 文件 | 图标 + 文件名 + 大小 | `FileMessageWidget` |
| 回复 | 引用消息 + 回复内容 | `ReplyPreviewWidget` |
| 撤回 | "消息已撤回" | 系统消息样式 |
| 系统 | 居中灰色文字 | 如"张三加入群聊" |

#### 消息操作菜单（长按）

```
┌─────────────────────────────┐
│ 复制 │ 回复 │ 转发 │ 删除 │
├──────┴──────┴──────┴───────┤
│ 引用 │ 多选 │ 撤回 │ 编辑 │
└─────────────────────────────┘
```

| 操作 | 条件 | 行为 |
|------|------|------|
| 复制 | 文本消息 | 复制到剪贴板 |
| 回复 | 任意消息 | 引用此消息回复 |
| 转发 | 任意消息 | 进入转发选择页 |
| 删除 | 任意消息 | 删除本地消息 |
| 引用 | 任意消息 | 在输入框显示引用 |
| 多选 | 任意消息 | 进入多选模式 |
| 撤回 | 自己消息，2分钟内 | 撤回消息 |
| 编辑 | 自己文本消息，2分钟内 | 编辑消息内容 |

#### 输入框功能

```
┌─────────────────────────────────────┐
│ [+]  │ 输入框（草稿自动保存）│ [😀] │
└──────┴──────────────────────┴──────┘
        │
        ▼
┌─────────────────────────────────────┐
│ 相册 │ 拍摄 │ 文件 │ 名片         │
└─────────────────────────────────────┘
```

> **注**: 暂不支持位置分享功能


### 2.3 群组详情页

#### 布局结构

```
┌─────────────────────────────────────┐
│ [←] 群聊信息                        │
├─────────────────────────────────────┤
│ ┌─────┐  工作群                     │
│ │群头像│  25人                       │
│ └─────┘                             │
├─────────────────────────────────────┤
│ 群成员 (25)                    [>]  │
│ ┌───┐ ┌───┐ ┌───┐ ┌───┐ ┌───┐      │
│ │头像│ │头像│ │头像│ │头像│ │ + │      │
│ └───┘ └───┘ └───┘ └───┘ └───┘      │
├─────────────────────────────────────┤
│ 群聊名称          工作群       [>]  │
│ 群公告            暂无公告     [>]  │
│ 我在群里的昵称    张三         [>]  │
├─────────────────────────────────────┤
│ 消息免打扰                    [○]  │
│ 置顶聊天                      [○]  │
│ 保存到通讯录                  [●]  │
├─────────────────────────────────────┤
│ 查找聊天记录                   [>]  │
│ 清空聊天记录                   [>]  │
├─────────────────────────────────────┤
│         [ 退出群聊 ]                │
└─────────────────────────────────────┘
```

---

## 3. 技术架构

> 详细的状态管理和数据架构设计请参考 **STATE_DATA_ARCHITECTURE.md**

### 3.1 架构概要

本文档专注于 UI 层设计，技术架构采用：

- **状态层**: AsyncNotifier（状态 + 业务逻辑）
- **数据层**: Pipeline（数据网关）
- **缓存策略**: keepAlive + LRU

### 3.2 UI 与 Provider 交互模式

```dart
// UI 统一通过 AsyncNotifier 交互
class ChatPage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 数据订阅（Stream 自动更新）
    final messagesAsync = ref.watch(conversationMessagesProvider(convId));

    return messagesAsync.when(
      data: (messages) => MessageListView(
        messages: messages,
        // 操作执行
        onSend: (text) => ref.read(
          conversationMessagesProvider(convId).notifier
        ).send(text),
      ),
      loading: () => LoadingIndicator(),
      error: (e, _) => ErrorView(e),
    );
  }
}
```

### 3.3 页面与 Provider 对应

| 页面 | Provider | 功能 |
|------|----------|------|
| 会话列表 | `conversationListProvider` | 会话列表 + 增删置顶 |
| 聊天详情 | `conversationMessagesProvider(id)` | 消息列表 + 发送撤回 |
| 联系人详情 | `contactDetailProvider(jid)` | 联系人信息 + 操作 |
| 群组详情 | `groupDetailProvider(jid)` | 群组信息 + 管理 |
| 连接状态 | `connectionStateProvider` | 连接状态 + 重连 |

> 详细的 Provider 实现和缓存策略请参考 **STATE_DATA_ARCHITECTURE.md**

### 3.4 数据流响应

| 数据变化 | UI 响应 |
|----------|---------|
| 消息入库 | 消息列表自动刷新（Drift watch） |
| 未读数变化 | 会话列表徽章更新 |
| 连接状态变化 | AppBar 状态图标更新 |
| 对方正在输入 | 显示 TypingIndicator |
| 在线状态变化 | 头像状态点更新 |

---

## 4. 组件复用策略

### 4.1 可直接复用的 V1 组件

| 组件 | 路径 | 说明 |
|------|------|------|
| `ImageMessageWidget` | `widgets/media/` | 图片消息显示 |
| `VideoMessageWidget` | `widgets/media/` | 视频消息显示 |
| `AudioMessageWidget` | `widgets/media/` | 音频消息显示 |
| `FileMessageWidget` | `widgets/media/` | 文件消息显示 |
| `ImagePreviewPage` | `widgets/media/` | 图片全屏预览 |
| `VideoPlayerPage` | `widgets/media/` | 视频播放器 |
| `EmojiPicker` | `widgets/` | 表情选择器 |
| `RichTextMessage` | `widgets/` | 富文本渲染 |
| `ReplyPreviewWidget` | `widgets/` | 回复预览 |
| `MessageStatusIcon` | `widgets/` | 消息状态图标 |
| `DateSeparatorWidget` | `widgets/` | 日期分隔符 |

### 4.2 需要修改的 V1 组件

| 组件 | 修改内容 |
|------|----------|
| `MessageInputWidget` | 改用 ImNotifierV2 发送消息 |
| `ContactListItem` | 改用 StreamProvider 获取数据 |
| `MessageActionMenu` | 适配新的消息操作 API |
| `ConnectionFormWidget` | 适配新的连接 API |

### 4.3 需要新建的组件

| 组件 | 功能 |
|------|------|
| `ConversationListItem` | 会话列表项（带未读数、最后消息） |
| `TypingIndicator` | 对方正在输入指示器 |
| `ConnectionStatusBar` | 连接状态栏 |
| `ErrorToast` | 错误提示 Toast |
| `ImMetricsPanel` | 统计面板（调试用） |

---

## 5. 实现计划

### 5.1 Phase 1: 核心页面（优先）

| 任务 | 工作量 | 依赖 |
|------|--------|------|
| 创建 Provider 骨架 | 2h | 稳定性优化 Phase A |
| 会话列表页 V2 | 4h | Provider |
| 聊天详情页 V2 | 6h | 会话列表页 |
| 消息输入组件适配 | 2h | 聊天详情页 |

**小计**: 14h

### 5.2 Phase 2: 辅助页面

| 任务 | 工作量 | 依赖 |
|------|--------|------|
| 联系人详情页 V2 | 2h | Phase 1 |
| 群组详情页 V2 | 3h | Phase 1 |
| 好友请求页 V2 | 1h | Phase 1 |
| 群邀请页 V2 | 1h | Phase 1 |
| 转发选择页 V2 | 2h | Phase 1 |

**小计**: 9h

### 5.3 Phase 3: 高级功能

| 任务 | 工作量 | 依赖 |
|------|--------|------|
| 消息搜索页 V2 | 3h | Phase 2 |
| 群成员管理页 V2 | 2h | Phase 2 |
| 创建群聊页 V2 | 2h | Phase 2 |

**小计**: 7h

### 5.4 总工作量

| Phase | 工作量 |
|-------|--------|
| Phase 1 核心页面 | 14h |
| Phase 2 辅助页面 | 9h |
| Phase 3 高级功能 | 7h |
| **总计** | **30h** |

---

## 6. 注意事项

### 6.1 性能优化

1. **消息分页**: 使用 `limit` 参数，避免一次加载全部消息
2. **图片缓存**: 使用 `cached_network_image`
3. **列表优化**: 使用 `ListView.builder` + `itemExtent`
4. **状态精准订阅**: 使用 `ref.watch(...select(...))`

### 6.2 用户体验

1. **乐观更新**: 发送消息立即显示（status=sending）
2. **离线提示**: 断网时显示提示栏
3. **草稿保存**: 输入框内容自动保存
4. **滚动位置**: 记住列表滚动位置

### 6.3 错误处理

1. **统一错误展示**: SystemError → Toast/Dialog
2. **重试机制**: 发送失败提供重试按钮
3. **降级处理**: 图片加载失败显示占位图

---

**文档版本**: 1.2
**创建时间**: 2025-11-19
**最后更新**: 2025-11-20
**作者**: Claude
**状态**: 已整理，清理注释，与 STATE_DATA_ARCHITECTURE.md 同步
