# IM v2 UI/Presentation层设计文档

> **版本**: v1.0
> **创建时间**: 2025-11-21
> **基于**: IM_FEATURE_CHECKLIST.md（用户确认版）
> **范围**: Phase 11 MVP (P0功能，~57个)

---

## 1. 设计原则

### 1.1 核心原则

1. **仿微信风格**：用户熟悉的交互模式
2. **响应式设计**：Mobile/Tablet/Desktop适配
3. **Dark Theme支持**：从设计开始支持双主题
4. **i18n Ready**：所有文本支持国际化
5. **组件复用**：最大化Widget复用
6. **假数据先行**：UI可独立于Provider测试

### 1.2 开发策略（用户确认）

```
Phase 11 开发顺序：
1. Repository层（接口定义）
2. UI层（假数据测试）⭐ UI优先
3. UseCase层
4. Provider层（串接UI和Repository）
5. 集成测试

优势：
✅ UI和Provider并行开发
✅ UI可独立测试交互和视觉
✅ Provider专注业务逻辑
✅ 接口契约提前定义
```

---

## 2. 页面架构（Page Structure）

### 2.1 导航结构

> **重要**: IM模块是完整App的一个Tab，不是独立App。
> 联系人和设置不是底部Tab，而是通过AppBar入口访问。

```
完整App (AriseEdx)
├── 课程 Tab
├── 主页 Tab
├── IM Tab (会话列表) ⭐ ← 只有一个IM入口
│   └── ConversationListPage
│       └── AppBar入口:
│           ├── ContactsButton (联系人) ← ⚠️ 权限控制
│           ├── SearchButton (搜索)
│           └── SettingsButton (设置)
├── ... 其他Tab

IM模块页面层级:
├── ConversationListPage ⭐ P0 (IM Tab的根页面)
│   ├── → ChatDetailPage (Push)
│   ├── → ContactListPage (Push) ← ⚠️ 权限控制
│   ├── → SearchPage (Push) - P1
│   └── → SettingsPage (Push)
│
├── ChatDetailPage ⭐ P0
│   └── → GroupDetailPage (Push, 如果是群聊)
│
├── GroupDetailPage ⭐ P0
│   ├── → GroupMembersPage (Push)
│   └── → GroupSettingsPage (Push)
│
├── ContactListPage ⭐ P0
│   └── → ContactDetailPage (Push)
│
└── DebugPage ⭐ P0 (从设置页进入)
```

### 2.2 权限控制矩阵 ⭐

| 角色 | 联系人入口 | 联系人列表内容 | 发起聊天按钮 | 创建群聊 |
|------|-----------|---------------|-------------|---------|
| **学生** | ❌ 隐藏 | - | ❌ 隐藏 | ❌ |
| **教师** | ✅ 显示 | 只显示管理员 | ✅ (仅对管理员) | ❌ |
| **管理员** | ✅ 显示 | 显示所有人 | ✅ (对所有人) | ✅ |

### 2.3 响应式布局

#### Mobile（< 600dp）
```
┌────────────────────┐
│    AppBar          │
├────────────────────┤
│                    │
│   Single Page      │
│   (Full Screen)    │
│                    │
├────────────────────┤
│  BottomNavBar      │
└────────────────────┘
```

#### Tablet（600-1200dp）
```
┌──────────┬─────────────────┐
│  AppBar  │    AppBar       │
├──────────┼─────────────────┤
│          │                 │
│  List    │    Detail       │
│  Panel   │    Panel        │
│  (300dp) │   (Flex)        │
│          │                 │
├──────────┴─────────────────┤
│        BottomNavBar        │
└────────────────────────────┘
```

#### Desktop（> 1200dp）
```
┌──────────┬────────────────┬──────────┐
│ AppBar   │    AppBar      │ AppBar   │
├──────────┼────────────────┼──────────┤
│          │                │          │
│ List     │    Chat        │  Info    │
│ Panel    │    Panel       │  Panel   │
│ (280dp)  │    (Flex)      │ (300dp)  │
│          │                │          │
└──────────┴────────────────┴──────────┘
```

---

## 3. Widget组件树

### 3.1 会话列表页 (ConversationListPage) ⭐

> **注意**: 这是IM模块的根页面，作为完整App的一个Tab存在。
> 联系人和设置通过AppBar入口访问，而非底部Tab。

```dart
ConversationListPage
├── AppBar ⭐ 重要：包含联系人/设置入口
│   ├── Title ("消息")
│   ├── ContactsButton → ContactListPage  // ⚠️ 权限控制
│   │   └── Visibility:
│   │       └── 学生: 隐藏
│   │       └── 教师/管理员: 显示
│   ├── SearchButton → SearchPage
│   └── SettingsButton → SettingsPage (或PopupMenu)
│
├── ConversationList (虚拟滚动)
│   └── ConversationListItem (复用)
│       ├── Avatar (头像)
│       │   └── OnlineIndicator (在线状态点) - P3
│       ├── ConversationInfo
│       │   ├── TitleRow
│       │   │   ├── ConversationName (会话名称)
│       │   │   ├── PinnedIcon (置顶图标)
│       │   │   ├── MuteIcon (静音图标)
│       │   │   └── LastMessageTime (最后消息时间)
│       │   └── SubtitleRow
│       │       ├── DraftPrefix ("[草稿]") - P1
│       │       ├── AtMeIndicator ("[@]") - P1
│       │       ├── MessageTypeIcon ("[图片]") - P1
│       │       ├── LastMessagePreview (消息预览)
│       │       └── FailedIcon (发送失败图标)
│       └── UnreadBadge (未读数角标)
│           └── OR RedDot (小红点)
│
├── SwipeActions (滑动操作)
│   ├── PinAction (置顶)
│   ├── MuteAction (静音) - P1
│   ├── MarkReadAction (标记已读)
│   └── DeleteAction (删除) - P3
│
└── FloatingActionButton (新建会话) - ⚠️ 权限控制
    └── 学生: 隐藏（不能主动发起）
```

### 3.2 聊天详情页 (ChatDetailPage) ⭐

```dart
ChatDetailPage
├── ChatAppBar
│   ├── BackButton
│   ├── Avatar (对方头像/群头像)
│   ├── TitleColumn
│   │   ├── ConversationName
│   │   └── TypingIndicator ("正在输入...") - P3
│   └── MoreButton → ChatSettingsSheet/GroupDetailPage
│
├── MessageList (虚拟滚动) ⭐ 核心
│   ├── DateSeparator (日期分隔线)
│   ├── SystemMessage (系统消息)
│   │   └── CenteredText (灰色居中)
│   └── MessageBubble (消息气泡)
│       ├── SenderAvatar (群聊显示)
│       ├── SenderName (群聊显示)
│       ├── BubbleContent
│       │   ├── TextMessageContent (文本消息)
│       │   ├── EmojiMessageContent (表情消息)
│       │   ├── ImageMessageContent (图片消息)
│       │   │   ├── ThumbnailImage (缩略图)
│       │   │   ├── LoadingIndicator
│       │   │   └── TapToPreview → ImagePreviewPage
│       │   ├── FileMessageContent (文件消息) - P1
│       │   ├── VideoMessageContent (视频消息) - P1
│       │   ├── VoiceMessageContent (语音消息) - P3
│       │   └── ReplyPreview (引用消息) - P1
│       │       └── TapToJump → 跳转到原消息
│       ├── MessageStatus (消息状态)
│       │   ├── SendingIcon (转圈)
│       │   ├── SentIcon (单勾)
│       │   ├── DeliveredIcon (双勾)
│       │   ├── ReadIcon (蓝色双勾)
│       │   └── FailedIcon (红色感叹号) + RetryButton
│       ├── MessageTime (消息时间)
│       └── ReactionBar (表态) - P3
│
├── ScrollToBottomButton (滚动到底部)
│   └── UnreadCountBadge (未读数)
│
├── UnreadDivider ("以下是未读消息") - P1
│
├── LongPressMenu (长按菜单)
│   ├── CopyAction (复制)
│   ├── DeleteAction (删除)
│   ├── RetractAction (撤回) - 2分钟内可见
│   ├── ReplyAction (引用) - P1
│   ├── ForwardAction (转发) - P1
│   └── MultiSelectAction (多选) - P1
│
└── MessageInput (输入区域) ⭐ 核心
    ├── InputToolbar
    │   ├── VoiceButton (语音) - P3
    │   ├── EmojiButton → EmojiPicker
    │   ├── ImageButton → ImagePicker
    │   ├── FileButton → FilePicker - P1
    │   └── MoreButton → MoreActionsSheet
    ├── TextInputField
    │   ├── ReplyPreviewBar (引用预览) - P1
    │   └── MentionSuggestions (@提及) - P1
    └── SendButton (发送按钮)
```

### 3.3 联系人列表页 (ContactListPage)

> **权限控制**:
> - 学生：无法访问此页面（入口隐藏）
> - 教师：只显示管理员
> - 管理员：显示所有人

```dart
ContactListPage
├── AppBar
│   ├── BackButton (返回会话列表)
│   ├── Title ("联系人")
│   └── AddButton → AddContactPage - P1
│
├── SearchBar (搜索框)
│
├── ContactList  // ⚠️ 数据根据角色过滤
│   │   └── 教师: contactsProvider.where(isAdmin)
│   │   └── 管理员: contactsProvider.all
│   ├── FriendRequestEntry (好友请求入口) - P3
│   │   └── RedDotBadge
│   └── ContactSection (分组)
│       ├── SectionHeader (A, B, C...)
│       └── ContactListItem
│           ├── Avatar
│           ├── Nickname
│           ├── RoleTag (显示角色：管理员/教师/学生) - 可选
│           └── OnlineIndicator - P3
│
├── EmptyState  // 空状态提示
│   └── 教师且无管理员: "暂无可联系的管理员"
│   └── 管理员且无联系人: "暂无联系人"
│
└── AlphabetIndex (字母索引) - P1
```

### 3.4 群聊详情页 (GroupDetailPage)

```dart
GroupDetailPage
├── AppBar
│   ├── BackButton
│   └── Title ("群聊详情" / "群聊详情 (已解散)")
│
├── DisbandedBanner (已解散提示) - 条件显示
│   └── if (group.isDisbanded): "该群聊已解散"
│
├── GroupInfoSection
│   ├── GroupAvatar (九宫格头像, 已解散时灰色)
│   ├── GroupName
│   └── MemberCount ("100人")
│
├── MemberPreviewGrid (成员预览)
│   ├── MemberAvatar x N
│   ├── AddMemberButton (邀请) - P1
│   │   └── ⚠️ 权限: 仅管理员/群主可见
│   │   └── 已解散: 隐藏
│   └── ViewAllButton → GroupMembersPage
│
├── GroupSettingsSection
│   ├── GroupNoticeEntry (群公告) - P1
│   ├── GroupNameSetting (群名称) - P1
│   │   └── ⚠️ 权限: 仅管理员/群主可编辑
│   ├── MyNicknameEntry (我的群昵称) - P3
│   ├── MuteToggle (消息免打扰) - P1
│   └── PinToggle (置顶聊天)
│
└── ActionSection
    ├── ClearHistoryButton (清空聊天记录)
    ├── LeaveGroupButton (退出群聊) - P1
    │   └── 群主: 需先转让群主
    │   └── 已解散: 隐藏
    └── DisbandGroupButton (解散群聊) - P1 ⭐
        └── ⚠️ 权限: 仅群主可见
        └── 已解散: 隐藏
        └── 点击 → ConfirmDialog → 解散
```

### 3.4.1 群聊已解散状态处理 ⭐

**会话列表中的已解散群**:
```dart
ConversationListItem (isDisbanded: true)
├── Avatar (opacity: 0.5, 灰度)
├── ConversationName
│   └── "群名称" + Badge("[已解散]")
├── LastMessage: "群聊已解散"
└── 点击 → ChatDetailPage (只读模式)
```

**聊天详情页 (已解散群)**:
```dart
ChatDetailPage (group.isDisbanded: true)
├── ChatAppBar
│   └── Title: "群名称 (已解散)"
│
├── DisbandedBanner (顶部横幅)
│   └── "该群聊已解散，无法发送消息"
│   └── 背景色: 浅灰色
│
├── MessageList (只读)
│   └── ... 历史消息 ...
│   └── SystemMessage: "群主已解散该群聊" (最后)
│
└── MessageInput
    └── 状态: disabled
    └── placeholder: "群聊已解散"
```

**系统消息类型**:
```dart
enum SystemMessageType {
  memberJoined,       // "xxx 加入了群聊"
  memberLeft,         // "xxx 退出了群聊"
  memberRemoved,      // "xxx 被移出群聊"
  messageRetracted,   // "xxx 撤回了一条消息"
  groupCreated,       // "xxx 创建了群聊"
  groupRenamed,       // "群名称已更新为 xxx"
  groupDisbanded,     // "群主已解散该群聊" ⭐
  adminPromoted,      // "xxx 成为管理员"
  adminDemoted,       // "xxx 被取消管理员"
  ownerTransferred,   // "群主已转让给 xxx"
}
```

**系统消息可见性规则（业内标准）**:

> 参考微信/Telegram设计，所有群管理系统消息均为**全员可见**，无私密系统消息设计。

| 事件 | 消息文本 | 可见范围 | 优先级 |
|------|---------|---------|--------|
| 成员加入 | "xxx 加入了群聊" | 全员可见 | P0 |
| 成员退出 | "xxx 退出了群聊" | 全员可见 | P0 |
| 成员被移除 | "xxx 被移出群聊" | 全员可见 | P0 |
| 消息撤回 | "xxx 撤回了一条消息" | 全员可见 | P0 |
| 群聊创建 | "xxx 创建了群聊" | 全员可见 | P0 |
| 群名修改 | "群名称已更新为 xxx" | 全员可见 | P1 |
| 群聊解散 | "群主已解散该群聊" | 全员可见 | P1 |
| 设置管理员 | "xxx 成为管理员" | 全员可见 | P2 |
| 取消管理员 | "xxx 被取消管理员" | 全员可见 | P2 |
| 群主转让 | "群主已转让给 xxx" | 全员可见 | P2 |

**设计说明**:
- **透明性原则**: 群成员有权知道群内发生的管理变更
- **私密通知**: 如需私密通知（如被踢出后的提醒），通过系统推送实现，而非聊天消息
- **被移除者**: 被移除成员在被踢前能看到移除消息，之后无法访问群聊

### 3.5 设置页 (SettingsPage)

```dart
SettingsPage
├── AppBar
│   └── Title ("设置")
│
├── ThemeSection
│   ├── ThemeToggle (亮色/暗色/跟随系统)
│   └── LanguageSelector (中文/English)
│
├── NotificationSection - P1
│   ├── NotificationToggle
│   ├── SoundToggle
│   └── VibrationToggle
│
├── StorageSection
│   ├── CacheUsage
│   └── ClearCacheButton
│
├── DebugSection (开发模式可见)
│   └── DebugPageEntry → DebugPage
│
└── AboutSection
    └── VersionInfo
```

### 3.6 Debug页面 (DebugPage)

```dart
DebugPage
├── AppBar
│   └── Title ("Debug")
│
├── ConnectionSection
│   ├── ConnectionStatus (连接状态)
│   ├── ConnectButton
│   └── DisconnectButton
│
├── ManualActionsSection
│   ├── JoinGroupField (输入群JID)
│   └── JoinGroupButton
│
├── MetricsSection
│   ├── MessageCount
│   ├── QueueDepth
│   ├── ErrorCount
│   └── Latency
│
└── LogSection - P2
    └── StanzaLogViewer
```

---

## 4. 核心Widget组件清单

### 4.1 基础组件（需新建）

| 组件名 | 职责 | 优先级 |
|--------|------|--------|
| `ImAvatar` | 头像组件（支持单人/群组/在线状态） | P0 |
| `ImBadge` | 角标组件（数字/小红点） | P0 |
| `ImButton` | 按钮组件（主要/次要/文字/图标） | P0 |
| `ImListTile` | 列表项组件 | P0 |
| `ImDivider` | 分隔线组件 | P0 |
| `ImDialog` | 对话框组件 | P0 |
| `ImBottomSheet` | 底部弹窗组件 | P0 |
| `ImToast` | Toast提示组件 | P0 |
| `ImLoading` | 加载状态组件 | P0 |
| `ImEmpty` | 空状态组件 | P0 |
| `ImError` | 错误状态组件 | P0 |

### 4.2 业务组件（需新建）

| 组件名 | 职责 | 优先级 |
|--------|------|--------|
| `ConversationListItem` | 会话列表项 | P0 |
| `MessageBubble` | 消息气泡 | P0 |
| `TextMessageContent` | 文本消息内容 | P0 |
| `ImageMessageContent` | 图片消息内容 | P0 |
| `SystemMessageWidget` | 系统消息 | P0 |
| `MessageStatusIcon` | 消息状态图标 | P0 |
| `MessageInput` | 消息输入框 | P0 |
| `EmojiPicker` | Emoji选择器 | P0 |
| `DateSeparator` | 日期分隔线 | P0 |
| `ScrollToBottomFab` | 滚动到底部按钮 | P0 |
| `ContactListItem` | 联系人列表项 | P0 |
| `GroupMemberGrid` | 群成员网格 | P0 |

### 4.3 可复用组件（v1已有，可迁移）

| v1组件 | 位置 | 是否迁移 |
|--------|------|----------|
| `message_status_icon.dart` | widgets/ | ✅ 迁移并优化 |
| `date_separator_widget.dart` | widgets/ | ✅ 迁移 |
| `emoji_picker.dart` | widgets/ | ✅ 迁移并优化 |
| `message_input_widget.dart` | widgets/message/ | ✅ 重构 |
| `image_message_widget.dart` | widgets/media/ | ✅ 迁移 |
| `time_formatter.dart` | utils/ | ✅ 迁移 |

---

## 5. Theme设计

### 5.1 Design Tokens

```dart
// lib/features/im_v2/presentation/theme/im_theme.dart

abstract class ImTheme {
  // === Colors ===

  // Primary
  Color get primaryColor;        // 主色调 (微信绿)
  Color get primaryVariant;      // 主色变体

  // Background
  Color get backgroundColor;     // 页面背景
  Color get surfaceColor;        // 卡片背景
  Color get scaffoldBackground;  // Scaffold背景

  // Bubble
  Color get sentBubbleColor;     // 发送气泡颜色
  Color get receivedBubbleColor; // 接收气泡颜色
  Color get sentTextColor;       // 发送文字颜色
  Color get receivedTextColor;   // 接收文字颜色

  // Status
  Color get onlineColor;         // 在线状态
  Color get offlineColor;        // 离线状态
  Color get errorColor;          // 错误颜色
  Color get warningColor;        // 警告颜色
  Color get successColor;        // 成功颜色

  // Text
  Color get primaryTextColor;    // 主要文字
  Color get secondaryTextColor;  // 次要文字
  Color get hintTextColor;       // 提示文字
  Color get linkTextColor;       // 链接文字

  // Divider
  Color get dividerColor;        // 分隔线

  // Badge
  Color get badgeColor;          // 角标背景
  Color get badgeTextColor;      // 角标文字

  // === Typography ===

  TextStyle get titleLarge;      // 大标题
  TextStyle get titleMedium;     // 中标题
  TextStyle get titleSmall;      // 小标题
  TextStyle get bodyLarge;       // 大正文
  TextStyle get bodyMedium;      // 中正文（默认）
  TextStyle get bodySmall;       // 小正文
  TextStyle get labelLarge;      // 大标签
  TextStyle get labelMedium;     // 中标签
  TextStyle get labelSmall;      // 小标签

  // === Dimensions ===

  double get avatarSizeSmall;    // 32
  double get avatarSizeMedium;   // 48
  double get avatarSizeLarge;    // 64

  double get bubbleRadius;       // 12
  double get bubbleMaxWidth;     // 0.7 * screenWidth
  double get bubblePadding;      // 12

  double get listItemHeight;     // 72
  double get inputHeight;        // 48

  double get spacingXS;          // 4
  double get spacingS;           // 8
  double get spacingM;           // 16
  double get spacingL;           // 24
  double get spacingXL;          // 32

  // === Durations ===

  Duration get animationFast;    // 150ms
  Duration get animationNormal;  // 300ms
  Duration get animationSlow;    // 500ms
}
```

### 5.2 Light Theme

```dart
class ImLightTheme implements ImTheme {
  @override
  Color get primaryColor => const Color(0xFF07C160);  // 微信绿

  @override
  Color get backgroundColor => const Color(0xFFEDEDED);

  @override
  Color get surfaceColor => Colors.white;

  @override
  Color get sentBubbleColor => const Color(0xFF95EC69);  // 绿色气泡

  @override
  Color get receivedBubbleColor => Colors.white;

  @override
  Color get sentTextColor => Colors.black87;

  @override
  Color get receivedTextColor => Colors.black87;

  // ... 其他属性
}
```

### 5.3 Dark Theme

```dart
class ImDarkTheme implements ImTheme {
  @override
  Color get primaryColor => const Color(0xFF07C160);  // 保持绿色

  @override
  Color get backgroundColor => const Color(0xFF111111);

  @override
  Color get surfaceColor => const Color(0xFF1E1E1E);

  @override
  Color get sentBubbleColor => const Color(0xFF3EB575);  // 深绿气泡

  @override
  Color get receivedBubbleColor => const Color(0xFF262626);

  @override
  Color get sentTextColor => Colors.white;

  @override
  Color get receivedTextColor => Colors.white;

  // ... 其他属性
}
```

### 5.4 Theme Provider

```dart
@riverpod
class ImThemeMode extends _$ImThemeMode {
  @override
  ThemeMode build() => ThemeMode.system;  // 默认跟随系统

  void setThemeMode(ThemeMode mode) {
    state = mode;
    // 保存到本地存储
  }
}

@riverpod
ImTheme imTheme(ImThemeRef ref) {
  final mode = ref.watch(imThemeModeProvider);
  final brightness = ref.watch(platformBrightnessProvider);

  if (mode == ThemeMode.dark ||
      (mode == ThemeMode.system && brightness == Brightness.dark)) {
    return ImDarkTheme();
  }
  return ImLightTheme();
}
```

---

## 6. 国际化设计（i18n）

### 6.1 目录结构

```
lib/features/im_v2/
└── l10n/
    ├── im_localizations.dart       # 生成的类
    ├── im_en.arb                   # 英文
    └── im_zh.arb                   # 中文
```

### 6.2 ARB文件示例

```json
// im_zh.arb
{
  "@@locale": "zh",

  "conversationListTitle": "消息",
  "contactListTitle": "联系人",
  "settingsTitle": "设置",

  "searchHint": "搜索",
  "noConversations": "暂无消息",
  "noContacts": "暂无联系人",

  "messageSending": "发送中...",
  "messageSent": "已发送",
  "messageDelivered": "已送达",
  "messageRead": "已读",
  "messageFailed": "发送失败，点击重试",

  "retractMessage": "撤回",
  "deleteMessage": "删除",
  "copyMessage": "复制",

  "today": "今天",
  "yesterday": "昨天",

  "unreadMessages": "{count}条未读消息",
  "@unreadMessages": {
    "placeholders": {
      "count": {"type": "int"}
    }
  },

  "draft": "[草稿]",
  "photo": "[图片]",
  "file": "[文件]",

  "pinConversation": "置顶",
  "unpinConversation": "取消置顶",
  "markAsRead": "标记已读",

  "lightTheme": "浅色模式",
  "darkTheme": "深色模式",
  "systemTheme": "跟随系统",

  "connectionConnecting": "连接中...",
  "connectionConnected": "已连接",
  "connectionDisconnected": "已断开"
}
```

---

## 7. 文件目录结构

```
lib/features/im_v2/presentation/
├── l10n/                          # 国际化
│   ├── im_localizations.dart
│   ├── im_en.arb
│   └── im_zh.arb
│
├── theme/                         # 主题
│   ├── im_theme.dart              # Theme接口
│   ├── im_light_theme.dart        # 亮色主题
│   ├── im_dark_theme.dart         # 暗色主题
│   └── im_theme_extensions.dart   # 扩展方法
│
├── providers/                     # Provider
│   ├── theme_provider.dart
│   ├── locale_provider.dart
│   ├── mock_providers.dart        # 假数据
│   ├── ui_state_provider.dart     # UI状态
│   ├── messages_provider.dart     # ← 已有
│   ├── conversations_provider.dart # ← 已有
│   └── connection_provider.dart   # ← 已有
│
├── pages/                         # 页面
│   ├── conversation_list_page.dart
│   ├── chat_detail_page.dart
│   ├── contact_list_page.dart
│   ├── contact_detail_page.dart
│   ├── group_detail_page.dart
│   ├── group_members_page.dart
│   ├── settings_page.dart
│   ├── debug_page.dart
│   └── image_preview_page.dart
│
├── widgets/                       # Widget组件
│   ├── common/                    # 通用组件
│   │   ├── im_avatar.dart
│   │   ├── im_badge.dart
│   │   ├── im_button.dart
│   │   └── ...
│   │
│   ├── conversation/              # 会话相关
│   │   ├── conversation_list_item.dart
│   │   └── conversation_swipe_actions.dart
│   │
│   ├── message/                   # 消息相关
│   │   ├── message_bubble.dart
│   │   ├── text_message_content.dart
│   │   ├── image_message_content.dart
│   │   ├── system_message_widget.dart
│   │   ├── message_status_icon.dart
│   │   ├── date_separator.dart
│   │   └── long_press_menu.dart
│   │
│   ├── input/                     # 输入相关
│   │   ├── message_input.dart
│   │   └── emoji_picker.dart
│   │
│   ├── contact/                   # 联系人相关
│   │   └── contact_list_item.dart
│   │
│   └── group/                     # 群聊相关
│       └── group_member_grid.dart
│
└── utils/                         # 工具类
    ├── time_formatter.dart
    ├── responsive_helper.dart
    └── permission_helper.dart
```

---

## 8. 假数据Provider（用于UI独立测试）

```dart
// lib/features/im_v2/presentation/providers/mock_providers.dart

/// 假数据会话列表
@riverpod
List<Conversation> mockConversations(MockConversationsRef ref) {
  return [
    Conversation(
      jid: 'admin@example.com',
      name: '管理员小王',
      avatar: 'https://example.com/avatar1.png',
      lastMessage: '好的，我知道了',
      lastMessageTime: DateTime.now().subtract(Duration(minutes: 5)),
      unreadCount: 2,
      isPinned: true,
      isMuted: false,
      messageStatus: MessageStatus.delivered,
    ),
    Conversation(
      jid: 'group1@conference.example.com',
      name: '项目讨论组',
      avatar: null,  // 九宫格头像
      lastMessage: '[图片]',
      lastMessageTime: DateTime.now().subtract(Duration(hours: 1)),
      unreadCount: 10,
      isPinned: false,
      isMuted: true,
      isGroup: true,
    ),
    // ... 更多假数据
  ];
}

/// 假数据消息列表
@riverpod
List<Message> mockMessages(MockMessagesRef ref, String conversationJid) {
  return [
    Message(
      id: '1',
      conversationJid: conversationJid,
      senderJid: 'admin@example.com',
      senderName: '管理员小王',
      body: '你好，请问有什么可以帮助你的吗？',
      timestamp: DateTime.now().subtract(Duration(hours: 2)),
      status: MessageStatus.read,
      isOutgoing: false,
      type: MessageType.text,
    ),
    Message(
      id: '2',
      conversationJid: conversationJid,
      senderJid: 'me@example.com',
      senderName: '我',
      body: '我想咨询一下课程安排',
      timestamp: DateTime.now().subtract(Duration(hours: 1, minutes: 55)),
      status: MessageStatus.delivered,
      isOutgoing: true,
      type: MessageType.text,
    ),
    // 系统消息
    Message(
      id: 'sys1',
      conversationJid: conversationJid,
      body: '你已撤回一条消息',
      timestamp: DateTime.now().subtract(Duration(minutes: 30)),
      type: MessageType.system,
    ),
    // 图片消息
    Message(
      id: '3',
      conversationJid: conversationJid,
      senderJid: 'admin@example.com',
      senderName: '管理员小王',
      body: '',
      imageUrl: 'https://example.com/image.png',
      thumbnailUrl: 'https://example.com/thumb.png',
      timestamp: DateTime.now().subtract(Duration(minutes: 10)),
      status: MessageStatus.read,
      isOutgoing: false,
      type: MessageType.image,
    ),
    // ... 更多假数据
  ];
}
```

---

## 9. 实施计划

### Phase 11 UI任务拆分

| 阶段 | 任务 | 工时 | 输出 |
|------|------|------|------|
| **基础设施** | 创建Theme系统 | 1h | im_theme.dart, light/dark |
| | 创建i18n框架 | 1h | ARB文件, localizations |
| | 创建通用Widget | 1h | im_avatar, im_badge等 |
| **会话列表** | ConversationListItem | 1h | 会话列表项组件 |
| | ConversationListPage | 1h | 会话列表页面 |
| | 滑动操作 | 0.5h | 置顶/静音/删除 |
| | 假数据测试 | 0.5h | Mock Provider |
| **聊天详情** | MessageBubble基础 | 1h | 气泡组件 |
| | TextMessageContent | 0.5h | 文本消息 |
| | ImageMessageContent | 1h | 图片消息（缩略图） |
| | SystemMessage | 0.5h | 系统消息 |
| | MessageStatusIcon | 0.5h | 状态图标 |
| | DateSeparator | 0.5h | 日期分隔线 |
| | ChatDetailPage | 1h | 聊天页面整合 |
| **消息输入** | MessageInput | 1h | 输入框组件 |
| | EmojiPicker | 0.5h | Emoji选择器 |
| | ImagePicker | 0.5h | 图片选择 |
| **联系人/群聊** | ContactListPage | 1h | 联系人列表 |
| | GroupDetailPage | 1h | 群详情页 |
| **设置/Debug** | SettingsPage | 0.5h | 设置页 |
| | DebugPage | 0.5h | Debug页 |
| **测试优化** | Widget测试 | 1h | 核心组件测试 |
| | 响应式适配 | 0.5h | Tablet/Desktop布局 |
| | 性能优化 | 0.5h | 虚拟滚动验证 |

### 总工时预估：15-18h

---

## 10. 验收标准

### 功能验收
- [ ] 会话列表正确显示（头像/名称/时间/未读数）
- [ ] 会话可置顶/取消置顶
- [ ] 会话可标记已读
- [ ] 聊天页消息正确显示（气泡/时间/状态）
- [ ] 可发送文本消息（假数据模式）
- [ ] 可发送图片消息（假数据模式）
- [ ] 消息状态正确显示
- [ ] 长按菜单正确显示
- [ ] 系统消息正确显示
- [ ] 日期分隔线正确显示
- [ ] 滚动到底部按钮正常工作

### Theme验收
- [ ] 亮色主题正确应用
- [ ] 暗色主题正确应用
- [ ] 主题切换即时生效

### i18n验收
- [ ] 中文显示正确
- [ ] 英文显示正确

### 响应式验收
- [ ] Mobile布局正确
- [ ] Tablet分栏布局正确
- [ ] Desktop三栏布局正确

### 性能验收
- [ ] 消息列表滚动流畅
- [ ] 图片懒加载正常

---

**版本**: v1.0
**最后更新**: 2025-11-21
**下一步**: 开始实现Theme和基础Widget
