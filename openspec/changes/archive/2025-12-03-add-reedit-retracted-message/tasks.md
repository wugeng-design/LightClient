# Tasks: Re-edit Retracted Message

> **Status**: ✅ All Completed
> **Completed**: 2025-12-03

## Phase 1: Database Layer ✅

- [x] 创建 `RetractedOriginals` 表
  - [x] `messageId` (主键)
  - [x] `originalBody` (原文)
  - [x] `retractedAt` (撤回时间戳)
  - [x] Schema v7 migration

- [x] 创建 `RetractedOriginalsDao`
  - [x] `saveOriginal(messageId, body)` - 保存原文
  - [x] `getOriginal(messageId)` - 获取原文
  - [x] `getRetractedAt(messageId)` - 获取撤回时间
  - [x] `deleteOriginal(messageId)` - 删除单条
  - [x] `cleanupExpired()` - 清理过期记录

## Phase 2: Data Flow ✅

- [x] 修改 `PersistenceQueue.RetractMessage` 处理
  - [x] 撤回前查询原消息内容
  - [x] 保存到 `RetractedOriginals` 表
  - [x] 标记消息为已撤回

- [x] 注册 Provider
  - [x] `retractedOriginalsDaoProvider`
  - [x] 注入到 `PersistenceQueue`
  - [x] 注入到 `DataSyncCoordinator`

## Phase 3: UI Layer ✅

- [x] 重写 `RetractedMessageBubble`
  - [x] 改为 `StatelessWidget`（移除 Timer 复杂性）
  - [x] 居中显示系统消息样式
  - [x] `onReEdit` 回调签名改为 `(String messageId)`
  - [x] 自己撤回的消息显示"重新编辑"链接

- [x] 修改 `ChatDraftMixin.handleReEdit`
  - [x] 接受 `messageId` 参数
  - [x] 异步查询 `RetractedOriginalsDao`
  - [x] 检查 5 分钟时限
  - [x] 超时显示 SnackBar 提示
  - [x] 有效则填入输入框

- [x] 修改 `chat_message_list_mixin.dart`
  - [x] `buildChatBuilders` 的 `onReEdit` 签名变更
  - [x] 撤回消息不参与多选模式（跳过 `wrapWithSelection`）

## Phase 4: Auto Cleanup ✅

- [x] 修改 `DataSyncCoordinator`
  - [x] 添加 `RetractedOriginalsDao` 依赖
  - [x] `startSync()` 时调用 `cleanupExpired()`
  - [x] 清理超过 5 分钟的记录

## Design Notes

### 最终方案：独立表 + 懒加载

```
之前（冗余）:
Messages 表: + originalBody + retractedAt (所有消息都有这两列)

之后（优化）:
Messages 表: 保持精简
RetractedOriginals 表: 仅存储撤回消息的原文（按需查询，5分钟后自动清理）
```

### 为什么改用独立表？

1. **存储效率**：只有撤回的消息才有记录
2. **数据隔离**：副属功能不污染主数据
3. **懒加载**：仅点击时才查询
4. **自动清理**：5分钟后释放空间

### 清理时机

1. IM 连接时（`DataSyncCoordinator.startSync()`）
2. 点击超时消息时（`handleReEdit` 中删除单条）

### 文件变更清单

| 文件 | 操作 |
|------|------|
| `tables.dart` | 新增 `RetractedOriginals` 表 |
| `app_database.dart` | 添加表，schema v7 |
| `retracted_originals_dao.dart` | **新文件** |
| `persistence_queue.dart` | 修改 `RetractMessage` 处理 |
| `retracted_message_bubble.dart` | 重写为 StatelessWidget |
| `chat_draft_mixin.dart` | 修改 `handleReEdit` |
| `chat_message_list_mixin.dart` | 修改 `onReEdit` 签名 |
| `data_sync_coordinator.dart` | 添加清理逻辑 |
| `coordinator_providers.dart` | 注入 DAO |
| `conversation_provider.dart` | 新增 Provider |
