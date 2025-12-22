# IM 组件详细规划

> **目的**: 在编码前细化所有复杂组件、页面、辅助类
> **创建时间**: 2025-11-21
> **基于**: 用户反馈的复杂场景

---

## ✅ 实现状态总览 (2025-11-25更新)

| 类别 | 计划 | 已实现 | 完成度 | 说明 |
|------|------|--------|--------|------|
| **主页面** | 6 | 2 | 33% | ConversationListPage, DebugPage |
| **子页面** | 8 | 0 | 0% | 待实现 |
| **消息输入组件** | 10 | 0 | 0% | Phase 12 重点 |
| **表情系统组件** | 5 | 0 | 0% | P1 |
| **图片流程组件** | 8 | 0 | 0% | P1 |
| **消息展示组件** | 14 | 4 | 29% | ImAvatar, ImBadge, ImTimeLabel, ConversationTile |
| **辅助类** | 10 | 2 | 20% | TimeFormatter等 |
| **总计** | **61** | **~8** | **13%** | |

### 已实现的组件

```
presentation/
├── widgets/
│   ├── base/
│   │   ├── im_avatar.dart          ✅
│   │   ├── im_badge.dart           ✅
│   │   └── im_time_label.dart      ✅
│   └── business/
│       └── conversation_tile.dart  ✅
├── pages/
│   ├── conversation_list_page.dart ✅
│   └── _dev/debug_page.dart        ✅
└── theme/
    └── im_design_tokens.dart       ✅
```

---

## 1. 复杂度分析

### 1.1 高复杂度区域

| 区域 | 复杂点 | 涉及组件数 |
|------|-------|-----------|
| **消息输入键盘** | 多面板切换、富文本、@提及 | ~15 |
| **表情系统** | 输入+表态共用、分类、最近使用 | ~5 |
| **图片流程** | 相机→裁剪、相册多选→压缩→上传 | ~8 |
| **消息展示** | 多类型、状态、时间、引用、表态 | ~12 |
| **富文本处理** | @/链接解析、UTF-16编码、渲染 | ~4 |

---

## 2. 消息输入系统 (MessageInput)

### 2.1 架构总览

```
MessageInputWidget
├── InputToolbar (工具栏)
│   ├── VoiceButton → VoiceRecordPanel
│   ├── EmojiButton → EmojiPanel (共享组件)
│   ├── ImageButton → ImageSourceSheet
│   │   ├── CameraOption → CameraPage → CropPage
│   │   └── GalleryOption → GalleryPickerPage (多选)
│   ├── FileButton → FilePicker
│   └── MoreButton → MoreActionsPanel
│
├── RichTextInput (富文本输入框)
│   ├── MentionTrigger (@检测)
│   ├── LinkDetector (链接检测)
│   ├── DraftManager (草稿管理)
│   └── ReplyPreviewBar (引用预览)
│
├── MentionPanel (@选人面板)
│   └── MemberList (群成员列表)
│
└── SendButton
    ├── TextSendButton (发送文本)
    └── VoiceSendButton (发送语音)
```

### 2.2 组件清单

| 组件 | 文件 | 行数预估 | 优先级 | 说明 |
|------|------|---------|--------|------|
| MessageInputWidget | `message_input_widget.dart` | 200 | P0 | 主容器，协调各子组件 |
| InputToolbar | `input_toolbar.dart` | 100 | P0 | 工具栏按钮行 |
| RichTextInput | `rich_text_input.dart` | 250 | P0 | 核心输入框 |
| EmojiButton | `emoji_button.dart` | 30 | P0 | Emoji按钮 |
| ImageButton | `image_button.dart` | 30 | P0 | 图片按钮 |
| SendButton | `send_button.dart` | 80 | P0 | 发送按钮（状态切换） |
| MentionPanel | `mention_panel.dart` | 150 | P1 | @选人面板 |
| ReplyPreviewBar | `reply_preview_bar.dart` | 80 | P1 | 引用预览条 |
| VoiceRecordPanel | `voice_record_panel.dart` | 200 | P3 | 语音录制面板 |
| MoreActionsPanel | `more_actions_panel.dart` | 100 | P1 | 更多操作面板 |

### 2.3 键盘面板切换逻辑

```dart
enum InputPanelType {
  none,       // 无面板（系统键盘）
  emoji,      // 表情面板
  voice,      // 语音面板
  more,       // 更多操作
  mention,    // @选人面板
}

class InputPanelController {
  // 状态
  InputPanelType currentPanel = InputPanelType.none;
  bool isKeyboardVisible = false;
  double keyboardHeight = 0;  // 记录键盘高度，用于面板高度

  // 切换逻辑
  void togglePanel(InputPanelType type) {
    if (currentPanel == type) {
      // 相同面板 → 关闭面板，显示键盘
      showKeyboard();
    } else {
      // 不同面板 → 切换到新面板
      hideKeyboard();
      showPanel(type);
    }
  }

  // 键盘高度监听（首次打开时记录）
  void onKeyboardHeightChanged(double height) {
    if (height > 0) {
      keyboardHeight = height;  // 保存用于面板高度
    }
  }
}
```

### 2.4 富文本输入规则

```dart
/// 富文本元素类型
enum RichTextElementType {
  text,     // 普通文本
  mention,  // @提及 - 显示蓝色，不可部分删除
  link,     // 链接 - 显示蓝色下划线
  emoji,    // Emoji - 使用系统渲染
}

/// 编码说明
/// - Dart String 使用 UTF-16 编码
/// - Emoji 可能占用 2 个 UTF-16 code units (surrogate pairs)
/// - 光标位置需要按 grapheme cluster 计算，而非 code unit
/// - 使用 characters 包处理光标和删除

/// @提及数据结构
class MentionSpan {
  final String userId;      // 用户ID
  final String displayName; // 显示名 "@张三"
  final int startIndex;     // 在文本中的起始位置
  final int endIndex;       // 结束位置
}

/// 发送时转换
/// 输入: "你好 @张三 明天开会"
/// 发送: "你好 @[user:123] 明天开会"  // 服务端格式
/// 或使用 XMPP XEP-0372 References

/// 删除规则
/// - 普通文本: 按字符删除
/// - @提及: 整体删除（不可部分删除）
/// - Emoji: 按 grapheme 删除（处理 surrogate pairs）
```

---

## 3. 表情系统 (EmojiSystem)

### 3.1 共享架构

```
EmojiSystem (共享)
├── EmojiPicker (选择器面板)
│   ├── EmojiCategoryTabs (分类标签)
│   ├── EmojiGrid (表情网格)
│   ├── RecentEmojis (最近使用)
│   └── SearchBar (搜索) - P2
│
├── EmojiRenderer (渲染器)
│   └── 统一渲染逻辑
│
└── 使用场景
    ├── MessageInput → EmojiPicker (插入文本)
    └── ReactionPicker → EmojiPicker (添加表态)
```

### 3.2 组件清单

| 组件 | 文件 | 行数预估 | 优先级 | 说明 |
|------|------|---------|--------|------|
| EmojiPicker | `emoji_picker.dart` | 200 | P0 | 表情选择面板 |
| EmojiCategoryTabs | `emoji_category_tabs.dart` | 80 | P0 | 分类标签 |
| EmojiGrid | `emoji_grid.dart` | 100 | P0 | 表情网格 |
| RecentEmojisProvider | `recent_emojis_provider.dart` | 50 | P0 | 最近使用管理 |
| ReactionPicker | `reaction_picker.dart` | 100 | P3 | 快速表态选择器 |

### 3.3 表情数据结构

```dart
/// 表情分类
enum EmojiCategory {
  recent,    // 最近使用
  smileys,   // 笑脸
  gestures,  // 手势
  animals,   // 动物
  food,      // 食物
  activities,// 活动
  travel,    // 旅行
  objects,   // 物品
  symbols,   // 符号
  flags,     // 旗帜
}

/// 最近使用存储
/// - 使用 SharedPreferences
/// - 最多存储 30 个
/// - 按使用时间排序
class RecentEmojisStorage {
  static const maxRecent = 30;

  Future<List<String>> getRecent();
  Future<void> addRecent(String emoji);
}
```

---

## 4. 图片流程 (ImageFlow)

### 4.1 完整流程

```
用户点击图片按钮
       │
       ▼
┌─────────────────┐
│ ImageSourceSheet │ (来源选择)
├─────────────────┤
│ 📷 拍照          │ → CameraPage
│ 🖼️ 从相册选择    │ → GalleryPickerPage
└─────────────────┘
       │
       ├─── 拍照路径 ───┐
       │               ▼
       │        ┌─────────────┐
       │        │ CameraPage  │
       │        └──────┬──────┘
       │               │ 拍摄完成
       │               ▼
       │        ┌─────────────┐
       │        │ CropPage    │ (可选裁剪)
       │        └──────┬──────┘
       │               │
       └─── 相册路径 ───┤
                       │
                       ▼
              ┌─────────────────┐
              │ GalleryPickerPage│ (多选，最多9张)
              └────────┬────────┘
                       │
                       ▼
              ┌─────────────────┐
              │ ImageProcessor  │ (压缩、EXIF处理)
              └────────┬────────┘
                       │
                       ▼
              ┌─────────────────┐
              │ UploadQueue     │ (上传队列)
              └────────┬────────┘
                       │
                       ▼
              ┌─────────────────┐
              │ 发送消息         │
              └─────────────────┘
```

### 4.2 组件清单

| 组件 | 文件 | 行数预估 | 优先级 | 说明 |
|------|------|---------|--------|------|
| ImageSourceSheet | `image_source_sheet.dart` | 80 | P0 | 来源选择底部弹窗 |
| CameraPage | `camera_page.dart` | 200 | P0 | 相机拍摄页 |
| CropPage | `crop_page.dart` | 150 | P1 | 图片裁剪页 |
| GalleryPickerPage | `gallery_picker_page.dart` | 250 | P0 | 相册多选页 |
| ImageProcessor | `image_processor.dart` | 150 | P0 | 图片处理（压缩/EXIF） |
| UploadQueueManager | `upload_queue_manager.dart` | 200 | P0 | 上传队列管理 |
| UploadProgressWidget | `upload_progress_widget.dart` | 100 | P0 | 上传进度显示 |
| ImagePreviewPage | `image_preview_page.dart` | 200 | P0 | 图片预览大图 |

### 4.3 图片处理规则

```dart
class ImageProcessConfig {
  // 压缩配置
  static const maxWidth = 1920;
  static const maxHeight = 1920;
  static const quality = 85;  // JPEG 质量

  // 缩略图配置
  static const thumbnailSize = 200;
  static const thumbnailQuality = 70;

  // EXIF 处理
  // - 读取方向信息，正确旋转
  // - 移除敏感信息（GPS、设备信息）
  // - 保留拍摄时间
}

class UploadQueueManager {
  // 并发控制
  static const maxConcurrent = 3;

  // 重试策略
  static const maxRetries = 3;
  static const retryDelay = Duration(seconds: 2);

  // 缓存
  // - 压缩后图片缓存到临时目录
  // - 上传成功后删除
  // - App 重启后清理未完成的缓存
}
```

---

## 5. 消息展示系统 (MessageDisplay)

### 5.1 架构总览

```
MessageList
├── DateSeparator (日期分隔)
├── SystemMessage (系统消息)
└── MessageBubble
    ├── MessageHeader (群聊显示发送者)
    ├── ReplyPreview (引用预览)
    ├── MessageContent (内容)
    │   ├── TextMessageContent
    │   ├── ImageMessageContent
    │   ├── VideoMessageContent
    │   ├── FileMessageContent
    │   ├── VoiceMessageContent
    │   └── RichTextMessageContent
    ├── ReactionBar (表态栏)
    ├── MessageFooter
    │   ├── MessageTime
    │   └── MessageStatus
    └── FailedOverlay (发送失败遮罩)
```

### 5.2 组件清单

| 组件 | 文件 | 行数预估 | 优先级 | 说明 |
|------|------|---------|--------|------|
| MessageList | `message_list.dart` | 200 | P0 | 消息列表容器 |
| MessageBubble | `message_bubble.dart` | 150 | P0 | 消息气泡基类 |
| DateSeparator | `date_separator.dart` | 50 | P0 | 日期分隔线 |
| SystemMessage | `system_message.dart` | 80 | P0 | 系统消息 |
| TextMessageContent | `text_message_content.dart` | 80 | P0 | 文本消息 |
| ImageMessageContent | `image_message_content.dart` | 150 | P0 | 图片消息 |
| VideoMessageContent | `video_message_content.dart` | 150 | P1 | 视频消息 |
| FileMessageContent | `file_message_content.dart` | 120 | P1 | 文件消息 |
| VoiceMessageContent | `voice_message_content.dart` | 150 | P3 | 语音消息 |
| MessageStatus | `message_status.dart` | 80 | P0 | 消息状态图标 |
| MessageTime | `message_time.dart` | 50 | P0 | 消息时间 |
| ReplyPreview | `reply_preview.dart` | 100 | P1 | 引用预览 |
| ReactionBar | `reaction_bar.dart` | 120 | P3 | 表态栏 |
| LongPressMenu | `long_press_menu.dart` | 150 | P0 | 长按菜单 |

### 5.3 消息对齐规则

```dart
/// 消息对齐
enum MessageAlignment {
  left,   // 接收的消息 - 左对齐
  right,  // 发送的消息 - 右对齐
  center, // 系统消息 - 居中
}

/// 气泡样式
class BubbleStyle {
  // 发送消息 (右侧)
  static const sent = BubbleStyle(
    alignment: MessageAlignment.right,
    backgroundColor: Color(0xFF95EC69),  // 微信绿
    textColor: Colors.black,
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(12),
      topRight: Radius.circular(4),  // 小圆角指向发送者
      bottomLeft: Radius.circular(12),
      bottomRight: Radius.circular(12),
    ),
  );

  // 接收消息 (左侧)
  static const received = BubbleStyle(
    alignment: MessageAlignment.left,
    backgroundColor: Colors.white,
    textColor: Colors.black,
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(4),  // 小圆角指向发送者
      topRight: Radius.circular(12),
      bottomLeft: Radius.circular(12),
      bottomRight: Radius.circular(12),
    ),
  );
}
```

### 5.4 消息状态机

```dart
enum MessageSendStatus {
  pending,    // 待发送（队列中）
  sending,    // 发送中
  sent,       // 已发送（服务器确认）
  delivered,  // 已送达（对方设备）
  read,       // 已读
  failed,     // 发送失败
}

/// 状态图标映射
/// pending  → 无图标（或淡色时钟）
/// sending  → 转圈动画
/// sent     → 单勾 ✓
/// delivered→ 双勾 ✓✓
/// read     → 蓝色双勾 ✓✓
/// failed   → 红色感叹号 ⚠️ + 重试按钮
```

---

## 6. 辅助类 (Helpers & Utils)

### 6.1 清单

| 类 | 文件 | 行数预估 | 优先级 | 说明 |
|----|------|---------|--------|------|
| TimeFormatter | `time_formatter.dart` | 150 | P0 | 时间格式化（复用im_v1） |
| DateSeparatorHelper | `date_separator_helper.dart` | 50 | P0 | 日期分隔判断 |
| RichTextParser | `rich_text_parser.dart` | 200 | P0 | 富文本解析 |
| MentionParser | `mention_parser.dart` | 100 | P1 | @提及解析 |
| LinkParser | `link_parser.dart` | 80 | P0 | 链接检测 |
| EmojiUtils | `emoji_utils.dart` | 80 | P0 | Emoji处理工具 |
| GraphemeHelper | `grapheme_helper.dart` | 50 | P0 | UTF-16/Grapheme处理 |
| ImageCacheManager | `image_cache_manager.dart` | 100 | P0 | 图片缓存 |
| MessageOrderHelper | `message_order_helper.dart` | 80 | P0 | 消息排序 |
| DraftManager | `draft_manager.dart` | 100 | P1 | 草稿管理 |

### 6.2 编码处理

```dart
/// Dart 字符串编码说明
///
/// Dart String 使用 UTF-16 编码
/// - 大部分字符: 1 个 code unit
/// - Emoji/特殊字符: 2 个 code units (surrogate pairs)
/// - 组合Emoji: 多个 code units (如 👨‍👩‍👧‍👦)
///
/// 问题场景:
/// - string.length 返回 code units 数量，不是字符数
/// - 光标位置如果按 code unit 计算，可能切断 emoji
/// - 删除操作需要按 grapheme cluster 处理

import 'package:characters/characters.dart';

class GraphemeHelper {
  /// 获取实际字符数
  static int getCharacterCount(String text) {
    return text.characters.length;
  }

  /// 按 grapheme 删除最后一个字符
  static String deleteLastCharacter(String text) {
    if (text.isEmpty) return text;
    return text.characters.skipLast(1).toString();
  }

  /// 安全截取
  static String safeSubstring(String text, int start, int end) {
    final chars = text.characters;
    return chars.skip(start).take(end - start).toString();
  }
}
```

---

## 7. 页面清单汇总

### 7.1 主页面 (6个)

| 页面 | 文件 | 行数预估 | 优先级 |
|------|------|---------|--------|
| ConversationListPage | `conversation_list_page.dart` | 200 | P0 |
| ChatDetailPage | `chat_detail_page.dart` | 250 | P0 |
| ContactListPage | `contact_list_page.dart` | 150 | P0 |
| GroupDetailPage | `group_detail_page.dart` | 200 | P0 |
| SettingsPage | `settings_page.dart` | 150 | P0 |
| DebugPage | `debug_page.dart` | 150 | P0 |

### 7.2 子页面 (8个)

| 页面 | 文件 | 行数预估 | 优先级 |
|------|------|---------|--------|
| ImagePreviewPage | `image_preview_page.dart` | 200 | P0 |
| VideoPlayerPage | `video_player_page.dart` | 200 | P1 |
| CameraPage | `camera_page.dart` | 200 | P0 |
| CropPage | `crop_page.dart` | 150 | P1 |
| GalleryPickerPage | `gallery_picker_page.dart` | 250 | P0 |
| GroupMembersPage | `group_members_page.dart` | 150 | P0 |
| CreateGroupPage | `create_group_page.dart` | 200 | P0 |
| SearchPage | `search_page.dart` | 200 | P1 |

---

## 8. 组件数量统计

| 类别 | 数量 |
|------|------|
| **主页面** | 6 |
| **子页面** | 8 |
| **消息输入组件** | 10 |
| **表情系统组件** | 5 |
| **图片流程组件** | 8 |
| **消息展示组件** | 14 |
| **辅助类** | 10 |
| **总计** | **61** |

### P0 组件 (MVP必须)

约 **40** 个组件/页面/辅助类

### 预估代码行数

- 组件层: ~5000 行
- 页面层: ~2000 行
- 辅助类: ~1000 行
- **总计: ~8000 行** (不含测试)

---

## 9. 开发顺序建议

```
Phase 1: 基础设施
├── TimeFormatter (复用im_v1)
├── DesignTokens
├── GraphemeHelper
└── ImageCacheManager

Phase 2: 消息展示 (只读)
├── MessageBubble
├── TextMessageContent
├── ImageMessageContent
├── MessageStatus
├── DateSeparator
└── SystemMessage

Phase 3: 消息输入 (基础)
├── RichTextInput
├── SendButton
├── InputToolbar
└── EmojiPicker

Phase 4: 图片流程
├── ImageSourceSheet
├── GalleryPickerPage
├── CameraPage
├── ImageProcessor
└── UploadQueueManager

Phase 5: 高级功能
├── MentionPanel
├── ReplyPreviewBar
├── LongPressMenu
└── ReactionBar
```

---

## 10. 已确认问题

| # | 问题 | 结论 | 备注 |
|---|------|------|------|
| 1 | 裁剪功能优先级？ | **P3** | 可选功能，后期实现 |
| 2 | 语音消息优先级？ | **P4** | 暂不需要 |
| 3 | 表态功能优先级？ | **P3** | 确认 |
| 4 | 多图最大数量？ | **9张** | 微信标准 |
| 5 | 图片压缩？ | **P2 必须** | 85%质量，可配置 |

---

**下一步**: 按 Phase 顺序实现，优先P0功能
