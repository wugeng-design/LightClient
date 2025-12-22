# Change: 视频元数据缓存清理

## Why

视频元数据缓存文件按会话聚合存储在 `video_metadata/<conversationHash>.json`。需要定期清理过期数据，避免文件无限增长。

## What Changes

- 实现缓存清理逻辑，保留最近 3 个月内的条目
- 在适当时机触发清理（如 App 启动、删除会话时）
- 删除会话时同时删除对应的缓存文件

## Background

### 当前缓存结构

```
临时目录/
├── video_cache/               # 视频文件缓存
│   └── video_<urlHash>.mp4
└── video_metadata/            # 按会话聚合的元数据缓存
    ├── <convHash1>.json       # 会话1的所有视频元数据
    ├── <convHash2>.json       # 会话2的所有视频元数据
    └── unknown.json           # 无会话 ID 时的默认分组
```

### 单个文件内容示例

```json
{
  "<urlHash1>": {"durationMs": 6500, "cachedAt": "2025-12-01T..."},
  "<urlHash2>": {"durationMs": 12000, "cachedAt": "2025-09-01T..."}
}
```

### 清理策略

1. **按条目清理**（保留 3 个月内）
   - 遍历每个 `<convHash>.json` 文件
   - 删除 `cachedAt` 超过 3 个月的条目
   - 如果文件变空，删除整个文件

2. **按会话清理**（删除会话时）
   - 删除会话时，同时删除对应的 `<convHash>.json` 文件
   - 同时清理 `video_cache/` 中该会话的视频文件（可选）

3. **触发时机**
   - App 启动时（低优先级后台任务）
   - 删除会话时

## Impact

- Affected code: `lib/features/im_v2/presentation/widgets/message_widgets/im_video_message_widget.dart`
- Affected code: `lib/shared/widgets/media/video_player_widget.dart`
- New code: 可能需要在删除会话的逻辑中添加清理调用

## Priority

- **当前**: Low（缓存增长缓慢，短期内不会成问题）
- **触发升级条件**: 用户反馈存储空间问题

## References

- 相关代码：`video_metadata/` 缓存逻辑
- 相关功能：会话删除（需要联动清理）
