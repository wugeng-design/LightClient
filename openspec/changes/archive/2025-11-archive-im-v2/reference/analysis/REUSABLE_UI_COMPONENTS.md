# IM V1 可复用 UI 组件

> 创建日期: 2025-11-20
> 目的: 记录可从 im_v1 复用到 im_v2 的 UI 组件

---

## 1. 复用优先级说明

- **高**: 纯 UI 组件，无数据依赖，可直接复用
- **中**: 需要适配新消息格式，但逻辑可复用
- **低**: 依赖旧架构，需要重构

---

## 2. 高优先级组件 (直接复用)

### 2.1 纯工具类

| 文件 | 功能 | 复用方式 |
|------|------|---------|
| `presentation/utils/time_formatter.dart` | 时间格式化 | 直接复制 |
| `presentation/utils/date_separator_helper.dart` | 日期分隔逻辑 | 直接复制 |

### 2.2 通用 Widget

| 文件 | 功能 | 复用方式 |
|------|------|---------|
| `widgets/emoji_picker.dart` | 表情选择器 | 直接复制 |
| `widgets/scroll_to_bottom_button.dart` | 滚动到底部按钮 | 直接复制 |
| `widgets/date_separator_widget.dart` | 日期分隔显示 | 直接复制 |
| `widgets/message_status_icon.dart` | 消息状态图标 | 直接复制 |
| `widgets/upload_progress_indicator.dart` | 上传进度显示 | 直接复制 |

---

## 3. 中优先级组件 (适配后复用)

### 3.1 媒体消息 Widget

这些组件需要适配 `ImMessage` 的新格式，但核心渲染逻辑可复用。

| 文件 | 功能 | 需要修改 |
|------|------|---------|
| `widgets/media/image_message_widget.dart` | 图片消息显示 | 适配 MediaInfo |
| `widgets/media/video_message_widget.dart` | 视频消息显示 | 适配 MediaInfo |
| `widgets/media/audio_message_widget.dart` | 音频消息显示 | 适配 MediaInfo |
| `widgets/media/file_message_widget.dart` | 文件消息显示 | 适配 MediaInfo |
| `widgets/media/image_preview_page.dart` | 图片预览页面 | 适配路由参数 |
| `widgets/media/video_player_page.dart` | 视频播放页面 | 适配路由参数 |
| `widgets/media/media_utils.dart` | 媒体工具函数 | 可能不需要改 |

### 3.2 消息输入相关

| 文件 | 功能 | 需要修改 |
|------|------|---------|
| `widgets/message/message_input_widget.dart` | 消息输入框 | 适配新 Provider |
| `widgets/mention_contact_picker.dart` | @提及选择器 | 适配联系人数据 |
| `widgets/reply_preview_widget.dart` | 回复预览 | 适配 ReplyInfo |

---

## 4. 低优先级组件 (需重构)

这些组件与旧架构耦合较深，可能需要重新设计：

| 文件 | 功能 | 问题 |
|------|------|------|
| `widgets/message_text_renderer.dart` | 富文本渲染 | 依赖旧消息格式 |
| `widgets/rich_text_message.dart` | 富文本消息 | 复杂依赖 |
| `widgets/message_action_menu.dart` | 消息操作菜单 | 依赖旧回调 |
| `widgets/clickable_time_and_status.dart` | 可点击时间 | 依赖旧状态 |
| `widgets/contact/contact_list_item.dart` | 联系人列表项 | 依赖旧 Contact 实体 |
| `widgets/connection/connection_form_widget.dart` | 连接表单 | 依赖旧连接逻辑 |
| `widgets/cache_management_card.dart` | 缓存管理 | 依赖旧服务 |
| `widgets/active_uploads_widget.dart` | 活动上传显示 | 依赖旧上传队列 |

---

## 5. 复用步骤

### 5.1 直接复用

```bash
# 1. 复制工具类
cp lib/features/im_v1/presentation/utils/*.dart \
   lib/features/im_v2/presentation/utils/

# 2. 复制通用 widget
mkdir -p lib/features/im_v2/presentation/widgets/
cp lib/features/im_v1/presentation/widgets/emoji_picker.dart \
   lib/features/im_v1/presentation/widgets/scroll_to_bottom_button.dart \
   lib/features/im_v1/presentation/widgets/date_separator_widget.dart \
   lib/features/im_v1/presentation/widgets/message_status_icon.dart \
   lib/features/im_v1/presentation/widgets/upload_progress_indicator.dart \
   lib/features/im_v2/presentation/widgets/

# 3. 更新导入路径
sed -i '' 's/im_v1/im_v2/g' lib/features/im_v2/presentation/**/*.dart
```

### 5.2 适配媒体组件

1. 复制到 `im_v2/presentation/widgets/media/`
2. 修改消息参数类型：
   - 旧: `ImMessage` from im_v1
   - 新: `ImMessage` from im_v2 (含 `MediaInfo`)
3. 更新媒体信息访问方式
4. 编写单元测试

### 5.3 重构消息输入

1. 保留 UI 布局
2. 替换状态管理为新 Provider
3. 使用 `ref.watch()` 替代旧回调
4. 测试输入/发送流程

---

## 6. 复用统计

| 优先级 | 数量 | 占比 |
|--------|------|------|
| 高 (直接复用) | 7 | 30% |
| 中 (适配复用) | 10 | 44% |
| 低 (需重构) | 8 | 26% |
| **总计** | **25** | 100% |

---

## 7. 建议实施顺序

1. **第一批**: 工具类 + 通用 Widget (0.5h)
   - time_formatter, date_separator_helper
   - emoji_picker, scroll_to_bottom_button 等

2. **第二批**: 媒体显示 Widget (2h)
   - image/video/audio/file message widgets
   - preview pages

3. **第三批**: 消息输入组件 (3h)
   - message_input_widget
   - mention_contact_picker
   - reply_preview_widget

4. **第四批**: 按需重构 (按功能需要)
   - rich_text 相关
   - action menu 等

---

## 8. 注意事项

### 8.1 导入路径
所有复用的组件需要更新导入路径：
```dart
// 旧
import 'package:arise_edx/features/im_v1/...';

// 新
import 'package:arise_edx/features/im_v2/...';
```

### 8.2 消息实体
im_v2 的 `ImMessage` 结构不同：
- 使用 `MessageMediaInfo` 替代直接字段
- 使用 `MessageReplyInfo` 替代嵌套对象
- 枚举定义在独立文件中

### 8.3 状态管理
- 旧: Riverpod StateNotifier
- 新: Database-driven StreamProvider

---

## 9. 文件清单 (完整路径)

```
lib/features/im_v1/presentation/
├── utils/
│   ├── time_formatter.dart          [高]
│   └── date_separator_helper.dart   [高]
├── widgets/
│   ├── emoji_picker.dart            [高]
│   ├── scroll_to_bottom_button.dart [高]
│   ├── date_separator_widget.dart   [高]
│   ├── message_status_icon.dart     [高]
│   ├── upload_progress_indicator.dart [高]
│   ├── message_text_renderer.dart   [低]
│   ├── rich_text_message.dart       [低]
│   ├── message_action_menu.dart     [低]
│   ├── clickable_time_and_status.dart [低]
│   ├── reply_preview_widget.dart    [中]
│   ├── mention_contact_picker.dart  [中]
│   ├── cache_management_card.dart   [低]
│   ├── active_uploads_widget.dart   [低]
│   ├── contact/
│   │   └── contact_list_item.dart   [低]
│   ├── connection/
│   │   └── connection_form_widget.dart [低]
│   ├── media/
│   │   ├── image_message_widget.dart  [中]
│   │   ├── video_message_widget.dart  [中]
│   │   ├── audio_message_widget.dart  [中]
│   │   ├── file_message_widget.dart   [中]
│   │   ├── image_preview_page.dart    [中]
│   │   ├── video_player_page.dart     [中]
│   │   └── media_utils.dart           [中]
│   └── message/
│       └── message_input_widget.dart  [中]
```

---

**总结**: 超过 70% 的 UI 组件可以复用，直接复用或适配即可。建议在实现具体功能时按需引入，避免一次性全部迁移。
