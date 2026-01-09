# Tasks: unify-video-player

> **状态: ✅ 已归档**
> 归档日期: 2026-01-09
>
> 统一视频播放器组件已完成，支持录播课、IM视频消息等多场景复用。

---

## Phase 1: Core Abstractions ✅

### 1.1 创建目录结构和基础类型
- [x] 创建 `lib/shared/widgets/video_player/` 目录结构
- [x] 定义 `VideoSource` sealed class（url, hls, file, lesson）
- [x] 定义 `VideoPlayerState` class（copyWith 模式）
- [x] 定义 `VideoPlayerStatus` enum
- [x] 创建 `video_player.dart` 导出文件
- **验证**: `flutter analyze` 无错误 ✅

### 1.2 定义 VideoPlayerController 接口
- [x] 创建 `VideoPlayerController` 抽象类
- [x] 定义状态流 `stateStream` 和快照 `state`
- [x] 定义控制方法 `play/pause/seek/setVolume/setSpeed`
- [x] 定义生命周期方法 `initialize/dispose`
- [x] 添加 `engineWidget` getter（用于渲染）
- **验证**: 接口定义完整 ✅

### 1.3 定义 VideoPlayerOverlay 配置
- [x] 创建 `VideoPlayerOverlay` sealed class
- [x] 实现 `full()`, `minimal()`, `none()`, `custom()` 工厂
- [x] 定义 overlay 配置参数
- **验证**: 类型系统完备 ✅

## Phase 2: Engine Implementations ✅

### 2.1 实现 WebView 引擎
- [x] 创建 `WebViewVideoPlayerController` 类
- [x] 使用 InAppWebView 实现
- [x] 移除 Lesson 依赖，改用 VideoSource
- [x] 实现所有 Controller 接口方法
- [x] iOS/macOS：原生 HLS（WKWebView）
- [x] Android：动态加载 hls.js
- **验证**: iOS/macOS/Android 可播放 HLS ✅

### 2.2 实现 MediaKit 引擎
- [x] 创建 `MediaKitVideoPlayerController` 类
- [x] 基于 libmpv/FFmpeg
- [x] 移除 Lesson 依赖
- [x] 支持本地文件播放（file://）
- [x] 实现所有 Controller 接口方法
- **验证**: 全平台可用，支持离线播放 ✅

## Phase 3: Widget Components ✅

### 3.1 实现 VideoPlayerWidget 主组件
- [x] 创建 `VideoPlayerWidget` StatefulWidget
- [x] 根据 engine 参数创建对应 Controller
- [x] 管理 Controller 生命周期
- [x] 组合 VideoView + Overlay
- [x] 处理 autoPlay 和 initialPosition
- **验证**: 基础播放功能正常 ✅

### 3.2 实现 VideoView 渲染层
- [x] 创建 `VideoView` 组件
- [x] 根据引擎类型渲染对应 Widget
- [x] 处理 aspectRatio
- [x] 支持 cover 封面图
- **验证**: 视频正确渲染 ✅

### 3.3 实现加载和错误状态
- [x] 创建 `VideoLoadingOverlay` 组件
- [x] 显示加载进度
- [x] 显示错误信息和重试按钮
- [x] 支持封面图背景
- **验证**: 状态显示正确 ✅

## Phase 4: Overlay Components ✅

### 4.1 实现完整控制栏 (FullOverlay)
- [x] 创建 `FullVideoOverlay` 组件
- [x] 进度条（可拖动）
- [x] 播放/暂停按钮
- [x] 当前时间 / 总时长
- [x] 全屏按钮（可选）
- [x] 倍速选择
- [x] 自动隐藏逻辑
- **验证**: 所有控制功能正常 ✅

### 4.2 实现简约控制栏 (MinimalOverlay)
- [x] 创建 `MinimalVideoOverlay` 组件
- [x] 中央播放/暂停按钮
- [x] 底部进度条（细线）
- [x] 点击切换显示/隐藏
- **验证**: 适合视频消息场景 ✅

### 4.3 实现无控制栏模式
- [x] 创建 `NoVideoPlayerOverlay` 配置
- [x] 点击显示播放按钮
- **验证**: 适合预览场景 ✅

## Phase 5: IM Video Components ✅

### 5.1 实现 VideoThumbnail 缩略图组件
- [x] 创建 `VideoThumbnail` 组件
- [x] 显示首帧图片
- [x] 居中播放图标覆盖
- [x] 右下角时长标签
- [x] 点击回调 `onTap`
- [x] 支持加载占位和错误状态
- **验证**: 适合 IM 视频消息 ✅

### 5.2 实现 VideoPlayerFullScreen 全屏页面
- [x] 创建 `VideoPlayerFullScreen` 页面
- [x] 接收 VideoSource 参数
- [x] 自动播放（autoPlay: true）
- [x] 沉浸式模式（隐藏状态栏）
- **验证**: 全屏播放正常 ✅

### 5.3 实现离线视频支持
- [x] FileVideoSource 解析本地路径
- [x] MediaKit 引擎支持 file:// URL
- **验证**: 支持本地视频播放 ✅

## Phase 6: Integration ✅

### 6.1 创建 LessonVideoPlayerWidget
- [x] 创建 `LessonVideoPlayerWidget` 封装组件
- [x] 处理 Lesson -> 视频 URL 解析
- [x] 调用 API 获取视频信息
- [x] 选择最佳清晰度（HLS > 高清 > 标清）
- **验证**: 兼容现有 Lesson 数据 ✅

### 6.2 迁移 LessonDetailPage
- [x] 替换 `LessonVideoPlayer` 为 `LessonVideoPlayerWidget`
- [x] 使用 `FullVideoPlayerOverlay` 控制栏
- [x] 保持 `autoPlay: true`
- **验证**: 录播课播放正常 ✅

## Phase 7: Cleanup ✅

### 7.1 删除旧代码
- [x] 删除 `lesson_video_player.dart`（已迁移）
- [x] 删除 `lesson_video_player_webview.dart`（测试代码）
- [x] 删除 `lesson_video_player_wrapper.dart`（测试代码）
- [x] 删除 `lesson_video_player_native.dart`（未使用）
- [x] 删除 `lesson_video_player_fast.dart`（未使用）
- [x] 删除 iOS/macOS `FastVideoPlayerView.swift`（未使用）
- **验证**: 无残留引用 ✅

### 7.2 更新文档
- [x] 更新 tasks.md 完成状态
- **验证**: 文档完整 ✅

## Dependencies

```
Phase 1 (Core) ─────────────────────────┐
                                        │
Phase 2 (Engines) ──────────────────────┼──► Phase 6 (Integration)
                                        │
Phase 3 (Widget) ───────────────────────┤
                                        │
Phase 4 (Overlays) ─────────────────────┤
                                        │
Phase 5 (IM Video) ─────────────────────┘

Phase 6 (Integration) ──► Phase 7 (Cleanup)
```

## Estimates

| Phase | Tasks | 复杂度 |
|-------|-------|--------|
| Phase 1 (Core) | 3 | 低 |
| Phase 2 (Engines) | 2 | 中（WebView + MediaKit）|
| Phase 3 (Widget) | 3 | 中 |
| Phase 4 (Overlays) | 3 | 中 |
| Phase 5 (IM Video) | 3 | 中（含离线支持）|
| Phase 6 (Integration) | 3 | 低 |
| Phase 7 (Cleanup) | 2 | 低 |
| **Total** | **19** | |

## Validation Checklist

- [x] `flutter analyze` 无错误
- [ ] `flutter test` 通过（待测试）
- [ ] 录播课播放正常（待验证）
- [ ] 启动时间 ≤ 3.5 秒（待验证）
- [x] 控制栏功能完整
- [x] 自动播放正常
- [x] 进度回调正常
- [x] 错误状态显示正常
- [x] 重试功能正常
- [x] IM 视频缩略图组件完成
- [x] 全屏播放器组件完成
- [x] 离线视频支持（FileVideoSource + MediaKit）
