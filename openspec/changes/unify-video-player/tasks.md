# Tasks: unify-video-player

## Phase 1: Core Abstractions

### 1.1 创建目录结构和基础类型
- [ ] 创建 `lib/shared/widgets/video_player/` 目录结构
- [ ] 定义 `VideoSource` sealed class（url, hls, file, lesson, message）
- [ ] 定义 `VideoPlayerState` freezed class
- [ ] 定义 `VideoPlayerStatus` enum
- [ ] 创建 `video_player.dart` 导出文件
- **验证**: `flutter analyze` 无错误

### 1.2 定义 VideoPlayerController 接口
- [ ] 创建 `VideoPlayerController` 抽象类
- [ ] 定义状态流 `stateStream` 和快照 `state`
- [ ] 定义控制方法 `play/pause/seek/setVolume/setSpeed`
- [ ] 定义生命周期方法 `initialize/dispose`
- [ ] 添加 `engineWidget` getter（用于渲染）
- **验证**: 接口定义完整，无实现

### 1.3 定义 VideoPlayerOverlay 配置
- [ ] 创建 `VideoPlayerOverlay` sealed class
- [ ] 实现 `full()`, `minimal()`, `none()`, `custom()` 工厂
- [ ] 定义 overlay 配置参数
- **验证**: 类型系统完备

## Phase 2: Engine Implementations（简化为 2 个引擎）

### 2.1 实现 WebView 引擎
- [ ] 创建 `WebViewVideoPlayerController` 类
- [ ] 迁移现有 `lesson_video_player_webview.dart` 逻辑
- [ ] 移除 Lesson 依赖，改用 VideoSource
- [ ] 实现所有 Controller 接口方法
- [ ] iOS/macOS：原生 HLS（不需要 hls.js）
- [ ] Android：动态加载 hls.js
- **验证**: iOS/macOS/Android 可播放 HLS

### 2.2 实现 MediaKit 引擎
- [ ] 创建 `MediaKitVideoPlayerController` 类
- [ ] 迁移现有 `lesson_video_player.dart` 逻辑
- [ ] 移除 Lesson 依赖
- [ ] 支持本地文件播放（file://）
- [ ] 实现所有 Controller 接口方法
- **验证**: 全平台可用，支持离线播放

## Phase 3: Widget Components

### 3.1 实现 VideoPlayerWidget 主组件
- [ ] 创建 `VideoPlayerWidget` StatefulWidget
- [ ] 根据 engine 参数创建对应 Controller
- [ ] 管理 Controller 生命周期
- [ ] 组合 VideoView + Overlay
- [ ] 处理 autoPlay 和 initialPosition
- **验证**: 基础播放功能正常

### 3.2 实现 VideoView 渲染层
- [ ] 创建 `VideoView` 组件
- [ ] 根据引擎类型渲染对应 Widget
- [ ] 处理 aspectRatio
- [ ] 支持 cover 封面图
- **验证**: 视频正确渲染

### 3.3 实现加载和错误状态
- [ ] 创建 `VideoLoadingOverlay` 组件
- [ ] 显示加载进度（可选）
- [ ] 显示错误信息和重试按钮
- [ ] 支持封面图背景
- **验证**: 状态显示正确

## Phase 4: Overlay Components

### 4.1 实现完整控制栏 (FullOverlay)
- [ ] 创建 `FullVideoOverlay` 组件
- [ ] 进度条（可拖动）
- [ ] 播放/暂停按钮
- [ ] 当前时间 / 总时长
- [ ] 全屏按钮（可选）
- [ ] 清晰度选择（可选）
- [ ] 倍速选择（可选）
- [ ] 自动隐藏逻辑
- **验证**: 所有控制功能正常

### 4.2 实现简约控制栏 (MinimalOverlay)
- [ ] 创建 `MinimalVideoOverlay` 组件
- [ ] 中央播放/暂停按钮
- [ ] 底部进度条（细线）
- [ ] 点击切换显示/隐藏
- **验证**: 适合视频消息场景

### 4.3 实现无控制栏模式
- [ ] 创建 `NoVideoOverlay` 组件
- [ ] 点击显示播放按钮
- [ ] 支持静音自动播放
- **验证**: 适合预览场景

## Phase 5: IM Video Components

### 5.1 实现 VideoThumbnail 缩略图组件
- [ ] 创建 `VideoThumbnail` 组件
- [ ] 显示首帧图片（CachedNetworkImage）
- [ ] 居中播放图标覆盖
- [ ] 右下角时长标签
- [ ] 点击回调 `onTap`
- [ ] 支持加载占位和错误状态
- **验证**: 在聊天气泡中正确显示

### 5.2 实现 VideoPlayerFullScreen 全屏页面
- [ ] 创建 `VideoPlayerFullScreenPage` 页面
- [ ] 接收 VideoSource 参数
- [ ] 自动播放（autoPlay: true）
- [ ] 简约控制栏（overlay: minimal）
- [ ] 支持下滑手势退出
- [ ] 支持横屏自动旋转
- **验证**: 从缩略图点击进入全屏播放正常

### 5.3 实现离线视频支持
- [ ] FileVideoSource 解析本地路径
- [ ] Native 引擎支持 file:// URL
- [ ] 检测网络状态自动选择在线/离线源
- **验证**: 无网络时可播放已下载视频

## Phase 6: Integration

### 6.1 创建 Riverpod Provider
- [ ] 创建 `videoPlayerControllerProvider`
- [ ] 支持 family 参数（source, engine）
- [ ] 自动管理 dispose
- **验证**: Provider 正常工作

### 6.2 实现 VideoSource.lesson 解析
- [ ] 在 Controller 中处理 LessonVideoSource
- [ ] 调用 `lessonRemoteDatasourceProvider` 获取 URL
- [ ] 解析清晰度列表
- [ ] 选择最佳清晰度
- **验证**: 兼容现有 Lesson 数据

### 6.3 迁移 LessonDetailPage
- [ ] 替换 `LessonVideoPlayerWrapper` 为新 `VideoPlayer`
- [ ] 传递 `VideoSource.lesson(lesson)`
- [ ] 保持 `onProgress` 回调
- [ ] 保持 `autoPlay: true`
- **验证**: 录播课播放正常，体验一致

## Phase 7: Cleanup

### 7.1 删除旧代码
- [ ] 删除 `lesson_video_player.dart`（已迁移到 MediaKit 引擎）
- [ ] 删除 `lesson_video_player_webview.dart`（已迁移到 WebView 引擎）
- [ ] 删除 `lesson_video_player_native.dart`（不再需要）
- [ ] 删除 `lesson_video_player_fast.dart`（不再需要）
- [ ] 删除 `lesson_video_player_wrapper.dart`（由新 VideoPlayer 替代）
- [ ] 删除 iOS/macOS `FastVideoPlayerView.swift`（不再需要）
- **验证**: 无残留引用

### 7.2 更新文档
- [ ] 添加 VideoPlayer 使用文档
- [ ] 更新 CLAUDE.md 相关引用
- [ ] 记录引擎选择建议
- **验证**: 文档完整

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

- [ ] `flutter analyze` 无错误
- [ ] `flutter test` 通过
- [ ] 录播课播放正常（WebView 引擎）
- [ ] 启动时间 ≤ 3.5 秒
- [ ] 控制栏功能完整
- [ ] 自动播放正常
- [ ] 进度回调正常
- [ ] 错误状态显示正常
- [ ] 重试功能正常
- [ ] IM 视频缩略图显示正常
- [ ] 全屏播放器正常
- [ ] 离线视频可播放
