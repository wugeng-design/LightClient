# Design: unify-video-player

## Architecture Overview

```
┌────────────────────────────────────────────────────────────────┐
│                      使用层 (Consumers)                        │
│  LessonDetailPage  │  VideoMessageBubble  │  VideoPreview      │
└────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌────────────────────────────────────────────────────────────────┐
│                    VideoPlayer (Widget)                        │
│  ┌──────────────┐  ┌───────────────────┐  ┌─────────────────┐ │
│  │ VideoView    │  │ VideoOverlay      │  │ LoadingOverlay  │ │
│  │ (渲染层)     │  │ (控制栏)          │  │ (加载/错误)     │ │
│  └──────────────┘  └───────────────────┘  └─────────────────┘ │
└────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌────────────────────────────────────────────────────────────────┐
│              VideoPlayerController (状态管理)                   │
│  ┌─────────────────────────────────────────────────────────┐  │
│  │ State: position, duration, isPlaying, isBuffering, error │  │
│  │ Actions: play, pause, seek, setVolume, setSpeed         │  │
│  └─────────────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌────────────────────────────────────────────────────────────────┐
│                   VideoPlayerEngine (引擎层)                    │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────────┐   │
│  │ WebView  │  │ Native   │  │ Fast     │  │ MediaKit     │   │
│  │ (HLS快)  │  │ (稳定)   │  │ (Apple)  │  │ (桌面)       │   │
│  └──────────┘  └──────────┘  └──────────┘  └──────────────┘   │
└────────────────────────────────────────────────────────────────┘
```

## Core Abstractions

### 1. VideoSource (视频源)

```dart
/// 视频源抽象 - 支持多种输入方式
sealed class VideoSource {
  /// 直接 URL（MP4, WebM 等）
  const factory VideoSource.url(String url, {String? coverUrl}) = UrlVideoSource;

  /// HLS 流（m3u8）
  const factory VideoSource.hls(String m3u8Url, {String? coverUrl}) = HlsVideoSource;

  /// 本地文件（离线播放）
  const factory VideoSource.file(String filePath, {String? coverUrl}) = FileVideoSource;

  /// 从 Lesson 解析（兼容现有场景）
  /// 需要异步获取视频 URL，由 Controller 处理
  const factory VideoSource.lesson(Lesson lesson) = LessonVideoSource;

  /// 从 IM 视频消息解析（支持在线/离线）
  const factory VideoSource.message(VideoMessage message) = MessageVideoSource;
}

class UrlVideoSource implements VideoSource {
  final String url;
  final String? coverUrl;
  const UrlVideoSource(this.url, {this.coverUrl});
}

class HlsVideoSource implements VideoSource {
  final String m3u8Url;
  final String? coverUrl;
  const HlsVideoSource(this.m3u8Url, {this.coverUrl});
}

class LessonVideoSource implements VideoSource {
  final Lesson lesson;
  const LessonVideoSource(this.lesson);

  String? get coverUrl => lesson.videoFile?.coverUrl;
  String? get md5 => lesson.videoFile?.md5;
}
```

### 2. VideoPlayerState (播放状态)

```dart
/// 视频播放器状态（不可变）
@freezed
class VideoPlayerState with _$VideoPlayerState {
  const factory VideoPlayerState({
    @Default(VideoPlayerStatus.idle) VideoPlayerStatus status,
    @Default(Duration.zero) Duration position,
    @Default(Duration.zero) Duration duration,
    @Default(false) bool isPlaying,
    @Default(false) bool isBuffering,
    @Default(1.0) double volume,
    @Default(1.0) double speed,
    String? errorMessage,
    String? coverUrl,
  }) = _VideoPlayerState;
}

enum VideoPlayerStatus {
  idle,       // 未初始化
  loading,    // 加载中
  ready,      // 就绪
  playing,    // 播放中
  paused,     // 暂停
  buffering,  // 缓冲中
  completed,  // 播放完成
  error,      // 错误
}
```

### 3. VideoPlayerController (控制器接口)

```dart
/// 视频播放器控制器接口
abstract class VideoPlayerController {
  /// 当前状态流
  Stream<VideoPlayerState> get stateStream;

  /// 当前状态快照
  VideoPlayerState get state;

  /// 初始化播放器
  Future<void> initialize(VideoSource source);

  /// 播放控制
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setSpeed(double speed);

  /// 释放资源
  Future<void> dispose();

  /// 获取引擎特定的 Widget（如需要）
  Widget? get engineWidget;
}
```

### 4. Engine Implementations

```dart
/// WebView 引擎实现
class WebViewVideoPlayerController implements VideoPlayerController {
  // 使用 InAppWebView 嵌入 HTML5 video
  // 优点: HLS 启动快（~3s），利用浏览器优化
  // 缺点: 内存占用较高，需要网络加载
}

/// Native 引擎实现
class NativeVideoPlayerController implements VideoPlayerController {
  // 使用 video_player 包
  // 优点: 稳定，官方支持
  // 缺点: HLS 启动慢（~10s）
}

/// Fast 引擎实现（仅 Apple 平台）
class FastVideoPlayerController implements VideoPlayerController {
  // 使用 Platform View 直接嵌入 AVPlayer
  // 优点: 原生控制，可优化缓冲策略
  // 缺点: 仅支持 iOS/macOS
}

/// MediaKit 引擎实现
class MediaKitVideoPlayerController implements VideoPlayerController {
  // 使用 media_kit (libmpv)
  // 优点: 格式支持广，桌面端稳定
  // 缺点: 包体积大，HLS 启动慢
}
```

### 5. VideoPlayer Widget

```dart
/// 统一视频播放器组件
class VideoPlayer extends ConsumerStatefulWidget {
  const VideoPlayer({
    super.key,
    required this.source,
    this.controller,
    this.engine = VideoPlayerEngine.auto,
    this.overlay = const VideoPlayerOverlay.full(),
    this.aspectRatio = 16 / 9,
    this.autoPlay = false,
    this.initialPosition,
    this.onProgress,
    this.onStateChanged,
  });

  /// 视频源
  final VideoSource source;

  /// 外部控制器（可选，用于外部控制播放）
  final VideoPlayerController? controller;

  /// 引擎选择
  final VideoPlayerEngine engine;

  /// 控制栏样式
  final VideoPlayerOverlay overlay;

  /// 宽高比
  final double aspectRatio;

  /// 自动播放
  final bool autoPlay;

  /// 初始位置
  final Duration? initialPosition;

  /// 进度回调
  final void Function(Duration position)? onProgress;

  /// 状态变化回调
  final void Function(VideoPlayerState state)? onStateChanged;
}
```

### 6. VideoPlayerOverlay (控制栏)

```dart
/// 视频控制栏配置
sealed class VideoPlayerOverlay {
  const VideoPlayerOverlay();

  /// 完整控制栏（进度条、播放按钮、清晰度、倍速、全屏）
  const factory VideoPlayerOverlay.full({
    bool showQualitySelector,
    bool showSpeedSelector,
    bool showFullscreenButton,
  }) = FullVideoPlayerOverlay;

  /// 简约控制栏（仅播放按钮和进度条）
  const factory VideoPlayerOverlay.minimal() = MinimalVideoPlayerOverlay;

  /// 无控制栏（点击显示播放按钮）
  const factory VideoPlayerOverlay.none() = NoVideoPlayerOverlay;

  /// 自定义控制栏
  const factory VideoPlayerOverlay.custom(
    Widget Function(BuildContext, VideoPlayerController) builder,
  ) = CustomVideoPlayerOverlay;
}
```

## File Structure

```
lib/shared/widgets/video_player/
├── video_player.dart                 # 主入口，导出所有公共 API
├── src/
│   ├── core/
│   │   ├── video_source.dart         # VideoSource 定义
│   │   ├── video_player_state.dart   # 状态定义
│   │   └── video_player_controller.dart  # 控制器接口
│   ├── engines/
│   │   ├── webview_engine.dart       # WebView 实现
│   │   ├── native_engine.dart        # video_player 实现
│   │   ├── fast_engine.dart          # Platform View 实现
│   │   └── media_kit_engine.dart     # media_kit 实现
│   ├── widgets/
│   │   ├── video_player_widget.dart  # 主组件
│   │   ├── video_view.dart           # 纯渲染层
│   │   └── video_loading_overlay.dart # 加载/错误状态
│   └── overlays/
│       ├── full_overlay.dart         # 完整控制栏
│       ├── minimal_overlay.dart      # 简约控制栏
│       └── overlay_controls.dart     # 共享控制组件
```

## Migration Strategy

### Phase 1: 新建统一组件（不影响现有代码）
1. 在 `lib/shared/widgets/video_player/` 创建新结构
2. 实现 WebView 引擎（当前最快）
3. 提供 `VideoSource.lesson()` 兼容现有数据

### Phase 2: 并行运行
1. 在 LessonDetailPage 中可选使用新组件
2. 通过 Feature Flag 或 Debug 设置切换
3. 收集对比数据

### Phase 3: 迁移替换
1. 确认新组件稳定后，替换 LessonDetailPage
2. 删除旧的 `lesson_video_player*.dart` 文件
3. 更新文档

## Trade-offs

### 选择 1: 内置 Controller vs 外部 Controller

**方案 A: 内置 Controller（当前选择）**
```dart
VideoPlayer(source: VideoSource.url(...))  // 自动管理
```
- 优点: 使用简单，不需要手动管理生命周期
- 缺点: 无法外部控制播放

**方案 B: 必须外部 Controller**
```dart
final controller = useVideoPlayerController();
VideoPlayer(controller: controller)
```
- 优点: 完全控制，可跨组件共享
- 缺点: 使用繁琐，需要手动 dispose

**决定**: 同时支持两种模式
- 简单场景: 内置 Controller，自动管理
- 高级场景: 传入外部 Controller，手动管理

### 选择 2: Riverpod vs 原生 State

**方案 A: 使用 Riverpod Provider（当前选择）**
- 优点: 与项目风格一致，易于测试
- 缺点: 强依赖 Riverpod

**方案 B: 使用 ChangeNotifier**
- 优点: 无依赖，更通用
- 缺点: 与项目风格不一致

**决定**: 使用 Riverpod，保持项目一致性

## Multi-Platform Support

### 平台引擎支持矩阵（简化版：WebView + MediaKit）

| 平台 | WebView | MediaKit | 推荐 |
|------|---------|----------|------|
| iOS | ✅ WKWebView | ✅ libmpv | WebView（在线）/ MediaKit（离线）|
| macOS | ✅ WKWebView | ✅ libmpv | WebView（在线）/ MediaKit（离线）|
| Android | ✅ WebView + hls.js | ✅ libmpv | WebView（在线）/ MediaKit（离线）|
| Windows | ❌ | ✅ libmpv | MediaKit |
| Linux | ❌ | ✅ libmpv | MediaKit |
| Web | ❌ | ❌ | 暂不支持（未来用 video_player）|

### 引擎特性对比（简化版）

| 特性 | WebView | MediaKit |
|------|---------|----------|
| HLS 启动速度 | ⚡ ~3s | 🐌 ~15s |
| 内存占用 | 中 | 高 |
| 格式支持 | HLS/DASH | 几乎所有 |
| 离线播放 | ❌ | ✅ |
| 控制栏 | 浏览器原生 | 完全自定义 |
| 包体积影响 | 无 | +15MB |

### 为什么只用两个引擎？

**删除 Native (video_player)**：
- HLS 启动慢 (~10s)，不如 WebView
- 功能被 MediaKit 覆盖

**删除 Fast (Platform View)**：
- 仅 Apple 平台，维护成本高
- WebView 在 Apple 平台更快

### 平台自动选择策略（简化版）

```dart
/// 引擎枚举（简化为 2 个）
enum VideoPlayerEngine {
  webview,   // 在线流媒体（iOS/macOS/Android）
  mediaKit,  // 离线播放 + 桌面端
  auto,      // 自动选择
}

/// 根据平台和视频源自动选择引擎
static VideoPlayerEngine selectEngine({
  required TargetPlatform platform,
  required VideoSource source,
}) {
  // 本地文件 → 只能用 MediaKit
  if (source is FileVideoSource) {
    return VideoPlayerEngine.mediaKit;
  }

  // 桌面端 → 只能用 MediaKit（WebView 不支持）
  if (platform == TargetPlatform.windows ||
      platform == TargetPlatform.linux) {
    return VideoPlayerEngine.mediaKit;
  }

  // 移动端/macOS + 在线流 → WebView（启动快）
  return VideoPlayerEngine.webview;
}
```

### 平台特定实现（简化版）

#### iOS/macOS (Apple 平台)
```dart
// WebView 引擎：WKWebView 原生 HLS 支持
// - 不需要 hls.js，系统直接解析 m3u8
// - 启动快（~3s）

// MediaKit 引擎：libmpv
// - 用于离线视频播放
// - 格式支持广
```

#### Android
```dart
// WebView 引擎：Android WebView + hls.js（动态加载）
// - 启动快（~3s）

// MediaKit 引擎：libmpv
// - 用于离线视频播放
```

#### Windows/Linux (桌面端)
```dart
// MediaKit 引擎：libmpv (FFmpeg)
// - 唯一选择（WebView 不支持）
// - 格式支持最广
```

#### Web（暂不支持）
```dart
// 未来可添加 video_player (HTML5 <video>)
// 当前优先级低
```

### 场景推荐

| 场景 | 推荐引擎 | 原因 |
|------|----------|------|
| 录播课（在线 HLS）| WebView | 启动快，用户体验好 |
| IM 视频消息（在线）| WebView | 全屏播放，启动快 |
| IM 视频消息（离线）| Native | 本地文件支持 |
| 视频缩略图 | 无（静态图片）| 仅显示首帧，不需要播放器 |
| 离线视频 | Native/MediaKit | 需要本地文件支持 |
| 直播流 | WebView | 低延迟启动 |
| 桌面端 | MediaKit | 格式支持广，稳定 |

### IM 视频消息交互设计

```
┌─────────────────────────────┐
│  聊天气泡（缩略图模式）      │
│  ┌───────────────────────┐  │
│  │                       │  │
│  │    ▶️ 首帧图片         │  │  ← 显示视频首帧 + 播放图标
│  │       + 时长           │  │  ← 右下角显示视频时长
│  │                       │  │
│  └───────────────────────┘  │
└─────────────────────────────┘
           │
           │ 点击
           ▼
┌─────────────────────────────┐
│     全屏播放器页面          │
│  ┌───────────────────────┐  │
│  │                       │  │
│  │      VideoPlayer      │  │  ← 全屏 WebView/Native 播放
│  │   (overlay: minimal)  │  │
│  │                       │  │
│  └───────────────────────┘  │
│  [返回] [分享] [更多]       │
└─────────────────────────────┘
```

**组件拆分：**
1. `VideoThumbnail` - 视频缩略图组件（不含播放器）
   - 显示首帧图片
   - 播放图标覆盖
   - 时长标签
   - 点击回调

2. `VideoPlayerFullScreen` - 全屏播放页面
   - 接收 VideoSource
   - 自动播放
   - 简约控制栏
   - 支持手势退出

## Performance Considerations

1. **引擎选择优先级**（按启动速度）
   - iOS/macOS: WebView (~3s) > Fast (~5s) > Native (~10s) > MediaKit (~15s)
   - Android: WebView (~3s) > Native (~8s) > MediaKit (~12s)
   - Windows/Linux: MediaKit (~10s) > Native (不稳定)

2. **内存管理**
   - WebView 退出时必须 dispose
   - 避免同时创建多个 WebView 实例
   - 考虑添加 WebView 池化（未来优化）
   - MediaKit 占用较高，桌面端可接受

3. **预加载策略**
   - 支持 `VideoPlayer.preload(source)` 预加载
   - 列表场景可提前初始化 Controller
   - WebView 预加载需要隐藏 WebView 实例

4. **平台检测**
   - 使用 `defaultTargetPlatform` 检测平台
   - 使用 `kIsWeb` 检测 Web 环境
   - 考虑用户手动覆盖（调试用）
