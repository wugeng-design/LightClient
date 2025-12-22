# Tasks: 优化视频压缩功能

## Status: Backlog

> 当前使用跳过压缩 + 50MB 限制的临时方案，本优化为低优先级后续工作。

## 1. 调研阶段

- [ ] 1.1 评估 ffmpeg_kit_flutter 包体积影响
- [ ] 1.2 测试 light_compressor 在移动端的表现
- [ ] 1.3 调研服务端压缩方案可行性
- [ ] 1.4 收集用户对 50MB 限制的反馈

## 2. 技术决策

- [ ] 2.1 确定目标平台（仅移动 vs 全平台）
- [ ] 2.2 选择压缩库方案
- [ ] 2.3 定义压缩参数配置（质量/分辨率/码率）
- [ ] 2.4 确定回退策略（压缩失败时的处理）

## 3. 实现阶段

- [ ] 3.1 集成选定的视频压缩库
- [ ] 3.2 实现平台检测（支持压缩的平台才启用）
- [ ] 3.3 实现压缩前 video track 检查（避免 crash）
- [ ] 3.4 实现压缩进度 UI 反馈
- [ ] 3.5 更新 VideoProcessor 服务
- [ ] 3.6 更新 VideoMessageSender 流程

## 4. 配置化

- [ ] 4.1 ImConfig 添加压缩配置参数
  - `enableVideoCompression`: 是否启用压缩
  - `videoCompressionQuality`: 压缩质量
  - `maxVideoResolution`: 最大分辨率
- [ ] 4.2 允许用户选择是否压缩（可选）

## 5. 测试验证

- [ ] 5.1 各平台压缩功能测试
- [ ] 5.2 异常视频文件测试（无 video track）
- [ ] 5.3 大视频文件压缩性能测试
- [ ] 5.4 压缩后质量验收

## 6. 文档更新

- [ ] 6.1 更新 IM 开发指南
- [ ] 6.2 记录压缩库选择决策

## Notes

### 临时方案代码位置

```
lib/features/im_v2/
├── core/im_config.dart              # maxVideoSizeMb = 50
├── data/services/video_processor.dart  # 仅 getVideoInfo + generateThumbnail
└── data/coordinators/senders/video_message_sender.dart  # 大小检查，跳过压缩
```

### 历史问题修复记录 (2025-12-01)

1. `Subscription.cancel()` → `Subscription.unsubscribe()`
2. macOS native crash → 跳过压缩
3. 无限 `压缩进度: 0.0%` 打印 → 移除压缩代码

### 已知限制

- **桌面端视频缩略图**: `video_thumbnail` 库仅支持 iOS/Android，macOS/Windows/Linux 桌面平台无法生成视频缩略图，发送视频时 `thumbnailUrl` 为空
  - 位置: `video_processor.dart:76-80`
  - 解决方案: 考虑使用 `ffmpeg_kit_flutter`（与视频压缩方案一并处理）

### 触发升级条件

- 用户明确反馈 50MB 限制过小
- 需要支持长视频发送场景
- 后端支持服务端压缩方案
