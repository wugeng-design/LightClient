# Change: 优化视频压缩功能

## Why

当前 IM 视频发送采用跳过压缩 + 50MB 大小限制的临时方案。`video_compress` 库在 macOS 平台存在 native crash 问题（force unwrap nil AVAssetTrack），且维护不活跃（56+ open issues）。需要研究更稳定的视频压缩方案以支持大视频文件发送。

## What Changes

- 研究并选择合适的视频压缩库
- 实现跨平台视频压缩功能
- 优化上传体验（压缩进度显示）
- 可配置压缩参数（质量、分辨率）

## Background

### 当前临时方案 (2025-12-01)

- 跳过视频压缩，直接上传原视频
- 大小限制 50MB（`ImConfig.maxVideoSizeMb`）
- 仅保留 `VideoProcessor.getVideoInfo()` 获取元数据
- 仅保留 `VideoProcessor.generateThumbnail()` 生成缩略图

### 发现的问题

1. **`video_compress` macOS crash**:
   ```swift
   // SwiftVideoCompressPlugin.swift
   let sourceVideoTrack = avController.getTrack(sourceVideoAsset)
   let session = getComposition(..., sourceVideoTrack!)  // 💥 force unwrap nil
   ```
   - GitHub Issue #112: `Null check operator used on a null value`
   - 某些视频文件没有 video track 时会 crash

2. **Subscription API 不标准**:
   ```dart
   // video_compress 的 Subscription 类
   // 使用 unsubscribe 属性（VoidCallback）而非 cancel() 方法
   (progressSubscription as Subscription).unsubscribe();  // 不是 cancel()
   ```

3. **库维护状态**:
   - 56+ open issues
   - 最后更新较少
   - 缺乏 macOS/desktop 平台支持

## Candidate Solutions

### Option 1: ffmpeg_kit_flutter
- **优点**: 最成熟稳定，功能最全
- **缺点**: 包体积大 (+15-50MB)
- **平台**: iOS, Android, macOS, Linux, Windows

### Option 2: light_compressor
- **优点**: 轻量，活跃维护
- **缺点**: 仅支持 Android/iOS，无桌面支持
- **适用**: 仅移动端场景

### Option 3: 自定义 FFI 方案
- **优点**: 完全可控
- **缺点**: 开发成本高
- **适用**: 有特殊需求场景

### Option 4: 服务端压缩
- **优点**: 客户端轻量
- **缺点**: 需要后端支持，增加服务器负载
- **适用**: 对包体积敏感场景

## Impact

- Affected code: `lib/features/im_v2/data/services/video_processor.dart`
- Affected code: `lib/features/im_v2/data/coordinators/senders/video_message_sender.dart`
- Affected config: `lib/features/im_v2/core/im_config.dart`
- Dependencies: 可能需要更换/新增视频处理库

## Priority

- **当前**: Low（临时方案可用）
- **触发升级条件**: 用户反馈 50MB 限制过小

## References

- [video_compress Issue #112](https://github.com/jonataslaw/video_compress/issues/112)
- [light_compressor pub.dev](https://pub.dev/packages/light_compressor)
- [ffmpeg_kit_flutter pub.dev](https://pub.dev/packages/ffmpeg_kit_flutter)
