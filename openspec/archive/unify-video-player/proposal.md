# Proposal: unify-video-player

## Summary

抽取统一视频播放器组件，支持录播课、视频消息等多场景复用。

## Problem Statement

当前视频播放器存在以下问题：

1. **紧耦合 Lesson 类型** - 5 个播放器实现都依赖 `Lesson` 对象，无法用于视频消息等其他场景
2. **数据获取逻辑内置** - 每个播放器都通过 `lessonRemoteDatasourceProvider` 获取视频 URL，不够灵活
3. **UI 不可定制** - 加载状态、错误状态、控制栏都内置在组件中
4. **代码重复** - 每个引擎实现都重复相似的状态管理和 UI 逻辑（约 300 行/文件）
5. **缺少统一控制接口** - 没有标准的 play/pause/seek/dispose API

## Proposed Solution

采用 **分层架构** 设计统一视频播放器：

```
┌─────────────────────────────────────────────┐
│           VideoPlayerWidget                 │  ← UI 层（可换皮）
├─────────────────────────────────────────────┤
│         VideoPlayerController               │  ← 控制层（统一 API）
├─────────────────────────────────────────────┤
│  WebView │ Native │ Fast │ MediaKit         │  ← 引擎层（可切换）
└─────────────────────────────────────────────┘
```

### 核心设计

1. **VideoSource** - 视频源抽象
   - `VideoSource.url(String url)` - 直接 URL
   - `VideoSource.hls(String m3u8Url)` - HLS 流
   - `VideoSource.lesson(Lesson lesson)` - 从 Lesson 解析（兼容现有）

2. **VideoPlayerController** - 统一控制接口
   - 状态: `isPlaying`, `isBuffering`, `position`, `duration`
   - 控制: `play()`, `pause()`, `seek(Duration)`, `setVolume(double)`
   - 生命周期: `initialize(VideoSource)`, `dispose()`

3. **VideoPlayerEngine** - 引擎枚举（已有）
   - `webview` - WebView 引擎（HLS 最快，iOS/macOS/Android）
   - `native` - 原生 video_player（全平台，功能完整）
   - `fast` - Platform View 优化版（仅 Apple 平台）
   - `mediaKit` - libmpv（桌面端首选）
   - `auto` - 根据平台和场景自动选择最佳引擎

4. **多平台支持策略**
   | 平台 | 推荐引擎 | 备选 |
   |------|----------|------|
   | iOS/macOS | WebView | Fast, Native |
   | Android | WebView | Native |
   | Windows/Linux | MediaKit | Native |
   | Web | Native (HTML5) | - |

5. **VideoPlayerView** - 纯视频渲染（不含控制栏）

6. **VideoPlayerOverlay** - 可定制控制栏
   - `VideoPlayerOverlay.full()` - 完整控制栏（录播课）
   - `VideoPlayerOverlay.minimal()` - 简约控制栏（视频消息）
   - `VideoPlayerOverlay.none()` - 无控制栏（缩略图预览）

## Use Cases

### UC1: 录播课视频
```dart
VideoPlayer(
  source: VideoSource.lesson(lesson),
  engine: VideoPlayerEngine.webview,
  overlay: VideoPlayerOverlay.full(),
  autoPlay: true,
  onProgress: (pos) => saveProgress(pos),
)
```

### UC2: IM 视频消息
```dart
VideoPlayer(
  source: VideoSource.url(message.videoUrl),
  engine: VideoPlayerEngine.auto,
  overlay: VideoPlayerOverlay.minimal(),
  aspectRatio: message.aspectRatio,
)
```

### UC3: 视频缩略图预览
```dart
VideoPlayer(
  source: VideoSource.url(videoUrl),
  overlay: VideoPlayerOverlay.none(),
  autoPlay: false,
  thumbnail: thumbnailUrl,
)
```

## Scope

### In Scope
- 统一 VideoPlayerController 接口
- 抽取 VideoSource 视频源抽象
- 重构现有 4 个引擎实现
- 提供可定制的 Overlay 组件
- 迁移录播课场景

### Out of Scope
- IM 视频消息实现（由 im-media 负责）
- 视频下载/缓存
- 视频录制
- 直播流播放

## Success Metrics

1. 代码复用率提升 - 引擎层代码减少 50%+
2. 新场景接入时间 < 30 分钟
3. 播放启动时间保持或优化（WebView ~3s）
4. 单文件行数 < 300 行

## Risks & Mitigations

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| 引擎差异导致 API 不一致 | 中 | 定义最小公共接口，引擎特性通过 extension 暴露 |
| 迁移影响现有功能 | 高 | 分阶段迁移，先新建后替换，保持向后兼容 |
| WebView 内存占用 | 低 | 提供 dispose 机制，退出时释放 |

## Timeline

- Phase 1: 核心抽象 (VideoSource, Controller, View) - 3 tasks
- Phase 2: 引擎适配 (WebView, Native) - 2 tasks
- Phase 3: Overlay 组件 - 2 tasks
- Phase 4: 迁移录播课 - 2 tasks

## Dependencies

- 无外部依赖
- 内部依赖: `flutter_inappwebview`, `video_player`, `media_kit`

## Approval

- [ ] 架构设计确认
- [ ] API 设计确认
- [ ] 任务拆分确认
