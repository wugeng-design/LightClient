# Tasks: 视频元数据缓存清理

## Status: Backlog

## 1. 删除会话时清理缓存（优先）

- [ ] 1.1 在 `ConversationsDao.delete()` 或相关删除逻辑中添加缓存清理调用
- [ ] 1.2 实现 `VideoMetadataCache.deleteByConversation(conversationId)` 方法
  - 删除 `video_metadata/<convHash>.json` 文件
  - 可选：删除 `video_cache/` 中该会话的视频文件

## 2. 定期清理过期条目

- [ ] 2.1 实现 `VideoMetadataCache.cleanupExpired(Duration maxAge)` 方法
  - 遍历 `video_metadata/` 目录下所有 JSON 文件
  - 删除 `cachedAt` 超过 3 个月的条目
  - 如果文件变空，删除整个文件
- [ ] 2.2 在 App 启动时调用（低优先级后台任务）

## 3. 服务类封装（可选）

- [ ] 3.1 创建 `VideoMetadataCache` 单例服务类
  - `read(conversationId, urlHash)` - 读取
  - `write(conversationId, urlHash, durationMs)` - 写入
  - `deleteByConversation(conversationId)` - 按会话删除
  - `cleanupExpired(maxAge)` - 清理过期

## Notes

### 当前缓存位置

```
临时目录/
├── video_cache/               # 视频文件缓存
│   └── video_<urlHash>.mp4
└── video_metadata/            # 元数据缓存
    └── <convHash>.json        # 按会话聚合
```

### 会话 ID → 文件名映射

```dart
final fileKey = md5.convert(utf8.encode(conversationId)).toString().substring(0, 8);
// conversationId: "user@server.com" → fileKey: "a1b2c3d4"
// 文件路径: video_metadata/a1b2c3d4.json
```

### 触发升级条件

- 用户删除会话后存储空间未释放
- 缓存文件过大影响性能
