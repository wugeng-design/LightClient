# IM 第三方库分析报告

> **目的**: 评估现有库的可替代性，发现可简化开发的新库
> **创建时间**: 2025-11-21

---

## 1. 现有库评估

### 1.1 flutter_chat_ui 分析

| 指标 | 值 | 评价 |
|------|-----|------|
| 版本 | 2.9.1 | ✅ 活跃 |
| Likes | 1,570 | ✅ 高 |
| Pub Points | 160 | ✅ 高质量 |
| 最后更新 | 2025-10-09 | ✅ 活跃维护 |
| 许可证 | Apache 2.0 | ✅ 商用友好 |

**当前使用范围** (im_v1):
```dart
// 13个文件引用了 flutter_chat_ui
import 'package:flutter_chat_ui/flutter_chat_ui.dart' show Chat, SimpleTextMessage;
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;
import 'package:flutter_chat_types/flutter_chat_types.dart';
```

**提供的核心组件**:
- `Chat` Widget - 消息列表容器
- `ChatController` - 消息控制器
- `SimpleTextMessage` - 文本消息组件
- 消息类型定义 (TextMessage, ImageMessage, etc.)

**优点**:
- ✅ 开箱即用的聊天UI
- ✅ 后端无关设计
- ✅ 跨平台支持
- ✅ 活跃维护

**缺点**:
- ❌ 样式定制有限（不完全微信风格）
- ❌ 引入 Provider 依赖（与 Riverpod 冲突）
- ❌ 消息类型扩展复杂
- ❌ 键盘/面板切换不支持

**可替代性评估**: ⭐⭐⭐ (中等)

### Builders 定制能力深入分析

**im_v1 当前使用的 Builders**:
```dart
Chat(
  chatController: _chatController,
  theme: ChatTheme.light().copyWith(...),  // ✅ 主题可定制
  builders: Builders(
    composerBuilder: (...) => SizedBox.shrink(),     // ✅ 隐藏默认输入框
    systemMessageBuilder: (...) => DateSeparatorWidget(),  // ✅ 日期分隔
    scrollToBottomBuilder: (...) => ScrollToBottomButton(), // ✅ 滚动按钮
    imageMessageBuilder: (...) => ImageMessageWidget(),     // ✅ 图片消息
    fileMessageBuilder: (...) => FileMessageWidget(),       // ✅ 文件消息
    audioMessageBuilder: (...) => AudioMessageWidget(),     // ✅ 音频消息
    videoMessageBuilder: (...) => VideoMessageWidget(),     // ✅ 视频消息
    textMessageBuilder: (...) => RichTextMessage(),         // ✅ 富文本消息
  ),
)
```

**✅ 可定制项**:
| Builder | 用途 | im_v1 状态 |
|---------|------|-----------|
| composerBuilder | 输入框 | 已隐藏，使用自定义 |
| textMessageBuilder | 文本消息 | 已自定义 RichTextMessage |
| imageMessageBuilder | 图片消息 | 已自定义 |
| fileMessageBuilder | 文件消息 | 已自定义 |
| audioMessageBuilder | 音频消息 | 已自定义 |
| videoMessageBuilder | 视频消息 | 已自定义 |
| systemMessageBuilder | 系统消息 | 已自定义日期分隔 |
| scrollToBottomBuilder | 滚动按钮 | 已自定义 |
| theme.colors | 主题颜色 | 已配置微信绿 |

**❌ 不可定制/限制**:
| 限制 | 影响 | 解决方案 |
|------|------|---------|
| 消息列表滚动 | 使用 scrollview_observer | 可接受 |
| 气泡形状 | 圆角固定 | 自定义 builder 覆盖 |
| 长按菜单 | 不支持 | 自己实现 GestureDetector |
| 键盘/面板切换 | 完全不支持 | 自己实现 |
| 头像布局 | 固定位置 | 可接受 |

**结论**: flutter_chat_ui 的核心价值是**消息列表虚拟滚动**和**消息类型分发**。
UI组件已基本全部通过 Builders 自定义，与库的耦合度较低。

---

| 方案 | 工作量 | 风险 | 收益 |
|------|--------|------|------|
| **暂时保留** | 0 | 低 | 快速启动，已有经验 |
| **后续替换** | 中 | 低 | 功能稳定后再评估 |
| **完全自研** | 高 | 高 | 暂不需要 |

**建议**: **暂时保留，最简实现，后续可换**
- 当前: 继续使用 flutter_chat_ui 的消息列表容器
- 已自定义: 所有消息 Widget（文本/图片/文件/音视频）
- 已自定义: 输入框（MessageInputWidget）
- 策略: 功能稳定后可评估替换为纯 ListView.builder

---

## 2. 推荐新增库

### 2.1 表情选择器

#### emoji_picker_flutter ⭐⭐⭐⭐⭐ 强烈推荐

| 指标 | 值 |
|------|-----|
| 版本 | 3.1.0+ |
| 功能 | 1500+ 表情，8分类，肤色支持，搜索 |
| 许可证 | MIT |

**优点**:
- ✅ 开箱即用
- ✅ 最近使用记录
- ✅ 肤色选择
- ✅ 多语言支持（含中文）
- ✅ Material/Cupertino 风格

**安装**:
```yaml
dependencies:
  emoji_picker_flutter: ^3.1.0
```

**基本用法**:
```dart
EmojiPicker(
  onEmojiSelected: (category, emoji) {
    _controller.text += emoji.emoji;
  },
  config: Config(
    height: 256,
    emojiViewConfig: EmojiViewConfig(
      columns: 7,
      emojiSizeMax: 32.0,
    ),
    categoryViewConfig: CategoryViewConfig(
      initCategory: Category.RECENT,
    ),
    skinToneConfig: SkinToneConfig(enabled: true),
    searchViewConfig: SearchViewConfig(),
  ),
)
```

**替代我们的**: `EmojiPicker` 组件（节省 ~200 行代码）

---

### 2.2 图片/相册选择器

#### wechat_assets_picker ⭐⭐⭐⭐⭐ 强烈推荐

| 指标 | 值 |
|------|-----|
| 版本 | 9.5.1 |
| 功能 | 微信风格多选、视频、自定义 |
| 许可证 | Apache 2.0 |

**优点**:
- ✅ 微信风格UI（与我们目标一致）
- ✅ 图片/视频多选
- ✅ 自定义主题
- ✅ 活跃维护

**安装**:
```yaml
dependencies:
  wechat_assets_picker: ^9.5.1
```

**基本用法**:
```dart
final List<AssetEntity>? result = await AssetPicker.pickAssets(
  context,
  pickerConfig: AssetPickerConfig(
    maxAssets: 9,
    requestType: RequestType.image,
    themeColor: Colors.green,
  ),
);
```

**替代我们的**: `GalleryPickerPage`（节省 ~250 行代码）

---

#### wechat_camera_picker ⭐⭐⭐⭐ 推荐

| 指标 | 值 |
|------|-----|
| 版本 | 4.3.4 |
| 功能 | 微信风格相机、录像 |

**配合 wechat_assets_picker 使用**:
```dart
final AssetEntity? result = await CameraPicker.pickFromCamera(
  context,
  pickerConfig: CameraPickerConfig(
    enableRecording: true,
    maximumRecordingDuration: const Duration(seconds: 15),
  ),
);
```

**替代我们的**: `CameraPage`（节省 ~200 行代码）

---

### 2.3 图片裁剪

#### image_cropper ⭐⭐⭐⭐ 推荐

| 指标 | 值 |
|------|-----|
| 版本 | 8.0.2 |
| 功能 | 跨平台裁剪、比例锁定 |

**已在项目中**: ❌ 未安装

**安装**:
```yaml
dependencies:
  image_cropper: ^8.0.2
```

**基本用法**:
```dart
CroppedFile? croppedFile = await ImageCropper().cropImage(
  sourcePath: imagePath,
  aspectRatio: CropAspectRatio(ratioX: 1, ratioY: 1),
  uiSettings: [
    AndroidUiSettings(
      toolbarTitle: '裁剪图片',
      toolbarColor: Colors.green,
      initAspectRatio: CropAspectRatioPreset.square,
      lockAspectRatio: false,
    ),
    IOSUiSettings(
      title: '裁剪图片',
    ),
  ],
);
```

**替代我们的**: `CropPage`（节省 ~150 行代码）

---

### 2.4 键盘可见性

#### flutter_keyboard_visibility ⭐⭐⭐⭐ 推荐

| 指标 | 值 |
|------|-----|
| 版本 | 6.0.0 |
| 功能 | 监听键盘显示/隐藏、获取高度 |

**安装**:
```yaml
dependencies:
  flutter_keyboard_visibility: ^6.0.0
```

**基本用法**:
```dart
// 监听键盘状态
KeyboardVisibilityBuilder(
  builder: (context, isKeyboardVisible) {
    return isKeyboardVisible
        ? Text('键盘已打开')
        : Text('键盘已关闭');
  },
)

// 获取键盘高度
final bottomInset = MediaQuery.of(context).viewInsets.bottom;
```

**用于**: 键盘/面板切换逻辑

---

### 2.5 @提及输入

#### flutter_mentions ⭐⭐⭐ 可选

| 指标 | 值 |
|------|-----|
| 版本 | 2.1.1 |
| 功能 | @提及、建议列表 |

**优点**:
- 基础@提及功能

**缺点**:
- 定制能力有限
- 不支持多种触发符（@和#）

**替代方案**: `mention_tag_text_field` 或 `simply_mentions`

**建议**: 评估后选择，或自研（更可控）

---

### 2.6 富文本渲染

#### flutter_linkify ⭐⭐⭐⭐ 推荐

| 指标 | 值 |
|------|-----|
| 版本 | 6.0.0 |
| 功能 | 自动识别URL、邮箱并可点击 |

**安装**:
```yaml
dependencies:
  flutter_linkify: ^6.0.0
```

**基本用法**:
```dart
Linkify(
  onOpen: (link) => launchUrl(Uri.parse(link.url)),
  text: "访问 https://example.com 了解更多",
)
```

**用于**: 消息中链接识别

---

### 2.7 字符处理

#### characters ⭐⭐⭐⭐⭐ 必须

| 指标 | 值 |
|------|-----|
| 版本 | 1.3.0 |
| 功能 | Unicode grapheme cluster 处理 |
| 维护 | Dart 官方 |

**已在项目中**: 检查 pubspec.yaml

**用于**: Emoji UTF-16 处理、光标位置计算

```dart
import 'package:characters/characters.dart';

// 正确获取字符数（包括emoji）
'Hi 👋🏽'.characters.length; // 4 (正确)
'Hi 👋🏽'.length; // 6 (错误，UTF-16 code units)

// 安全删除最后一个字符
text.characters.skipLast(1).toString();
```

---

## 3. 库依赖汇总

### 3.1 当前依赖 (pubspec.yaml)

```yaml
# IM相关
flutter_chat_ui: ^2.9.0       # ⚠️ 建议部分替换
flutter_chat_core: ^2.8.0     # ⚠️ 可移除
flutter_chat_types: ^3.6.2    # ✅ 保留
whixp: path: ../../whixp      # ✅ XMPP

# 图片相关
image_picker: ^1.1.2          # ✅ 保留
flutter_image_compress: ^2.3.0 # ✅ 保留
extended_image: ^8.3.0        # ✅ 保留（预览/手势）
cached_network_image: ^3.4.1  # ✅ 保留
photo_view: ^0.15.0           # ⚠️ 与 extended_image 功能重叠

# 视频相关
video_player: ^2.9.2          # ✅ 保留
chewie: ^1.8.5               # ✅ 保留
video_compress: ^3.1.3       # ✅ 保留

# 音频相关
just_audio: ^0.9.40          # ✅ 保留
audio_waveforms: ^1.2.0      # ✅ 保留
```

### 3.2 建议新增

```yaml
# 表情选择
emoji_picker_flutter: ^3.1.0   # 🆕 表情面板

# 微信风格选择器
wechat_assets_picker: ^9.5.1   # 🆕 相册多选
wechat_camera_picker: ^4.3.4   # 🆕 相机

# 图片裁剪
image_cropper: ^8.0.2          # 🆕 裁剪

# 键盘处理
flutter_keyboard_visibility: ^6.0.0  # 🆕 键盘状态

# 富文本
flutter_linkify: ^6.0.0        # 🆕 链接识别

# 字符处理
characters: ^1.3.0             # 🆕 grapheme处理
```

### 3.3 可移除

```yaml
# 移除候选
flutter_chat_core: ^2.8.0      # ❌ 不再使用其 ChatController
photo_view: ^0.15.0            # ❌ extended_image 已覆盖
```

---

## 4. 代码节省估算

| 功能 | 自研行数 | 用库行数 | 节省 |
|------|---------|---------|------|
| 表情选择器 | ~200 | ~30 | **170行** |
| 相册多选 | ~250 | ~50 | **200行** |
| 相机页面 | ~200 | ~30 | **170行** |
| 图片裁剪 | ~150 | ~20 | **130行** |
| 链接识别 | ~100 | ~10 | **90行** |
| **总计** | ~900 | ~140 | **~760行** |

---

## 5. 风险与注意事项

### 5.1 wechat_assets_picker

- **Android 13+**: 需要 `targetSdkVersion 33`
- **权限**: 需要正确配置相册权限
- **依赖**: 使用 photo_manager，可能与其他图片库冲突

### 5.2 flutter_chat_ui 迁移

- **渐进式**: 先保留，逐步替换
- **数据模型**: 保留 `flutter_chat_types` 避免重新定义
- **测试**: 每替换一个组件都要测试

### 5.3 Provider 依赖

- `flutter_chat_ui` 依赖 Provider
- 如果完全移除 flutter_chat_ui，可以移除 Provider
- 当前项目同时有 Riverpod 和 Provider

---

## 6. 开发策略：最简实现，后续可换

> **原则**: 独立功能模块，耦合度低，先最简实现，后续可换更专业的库

### 6.1 库使用分层

| 层级 | 策略 | 说明 |
|------|------|------|
| **核心功能** | 用成熟库 | emoji、相册选择、键盘监听 |
| **UI组件** | 最简自研 | 便于定制，后续可换 |
| **复杂功能** | 先自研 | @提及、富文本，可控性优先 |

### 6.2 Phase 11 立即执行

| 库 | 用途 | 必要性 |
|----|------|--------|
| emoji_picker_flutter | 表情面板 | ✅ 必须 |
| flutter_keyboard_visibility | 键盘状态 | ✅ 必须 |
| characters | UTF-16处理 | ✅ 必须 |

### 6.3 可选评估

| 库 | 用途 | 策略 |
|----|------|------|
| wechat_assets_picker | 相册多选 | 评估后决定，或先用 image_picker |
| wechat_camera_picker | 相机 | 评估后决定，或先用系统相机 |
| image_cropper | 裁剪 | P3功能，暂不需要 |

### 6.4 自研优先

| 功能 | 原因 |
|------|------|
| @提及输入 | 库定制能力有限，自研更可控 |
| 富文本渲染 | im_v1已有实现，复用改进 |
| 消息组件 | 已全部自定义，继续自研 |

---

## 7. 确认结论

| # | 问题 | 结论 |
|---|------|------|
| 1 | flutter_chat_ui | ✅ 暂时保留，已通过Builders自定义所有组件 |
| 2 | wechat_assets_picker | ⏸️ 评估，可先用 image_picker 最简实现 |
| 3 | @提及 | ✅ 自研（更可控） |
| 4 | photo_view | ⏸️ 待评估移除 |

---

**下一步**: 开始 Phase 11 开发，优先P0功能
