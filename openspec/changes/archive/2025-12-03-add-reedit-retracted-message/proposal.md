# Re-edit Retracted Message (重新编辑已撤回消息)

## Status
- **Stage**: implemented ✅
- **Created**: 2025-12-03
- **Completed**: 2025-12-03
- **Priority**: low

## Why

### Problem Statement
当前消息撤回后，用户无法恢复原内容进行重新编辑。类似微信的"重新编辑"功能可以提升用户体验。

### Current Behavior
1. 用户撤回消息
2. 消息显示为 "[消息已撤回]"
3. 原内容 `body` 被清空，无法恢复
4. 长按已撤回消息无任何操作

### Desired Behavior
1. 用户撤回消息
2. 显示为**居中的系统消息样式**（不是气泡样式）
3. **时限内**：显示 "[你撤回了一条消息] **重新编辑**"
4. **超过时限**：仅显示 "[你撤回了一条消息]"（无重新编辑按钮）
5. 点击"重新编辑" → 原内容填入输入框
6. 用户可修改后发送（作为新消息）

### UI Style
```
┌─────────────────────────────────────┐
│                                     │
│     你撤回了一条消息 重新编辑         │  ← 居中显示，类似时间分隔线
│                                     │
└─────────────────────────────────────┘
```
- 文字颜色：灰色
- "重新编辑"：可点击，蓝色/主题色

### Time Limit
- 时限：**5 分钟**
- 超时后：自动清理原文记录，释放存储空间

## What Changes (Final Implementation)

### 设计决策：独立表 vs 消息字段

| 方案 | 优点 | 缺点 |
|------|------|------|
| ~~消息表加字段~~ | 简单 | 所有消息都占空间，冗余 |
| **独立表（采用）** | 仅存撤回消息，按需查询 | 需要新表 |

**最终采用独立表方案**：
- `RetractedOriginals` 表仅存储撤回消息的原文
- 点击"重新编辑"时懒加载查询
- 5分钟后自动清理

### 1. Database Schema (新增表)

```dart
/// RetractedOriginals 表 - 撤回消息原文临时存储
class RetractedOriginals extends Table {
  TextColumn get messageId => text()();      // 主键
  TextColumn get originalBody => text()();   // 原始内容
  IntColumn get retractedAt => integer()();  // 撤回时间戳

  @override
  Set<Column> get primaryKey => {messageId};
}
```

### 2. Data Flow

```
撤回消息时:
PersistenceQueue.RetractMessage
    → MessagesDao.getById()      // 获取原文
    → RetractedOriginalsDao.saveOriginal()  // 保存到新表
    → MessagesDao.markMessageAsRetracted()  // 标记撤回

点击"重新编辑"时:
RetractedMessageBubble.onReEdit(messageId)
    → ChatDraftMixin.handleReEdit(messageId)
        → RetractedOriginalsDao.getOriginal()
        → 检查 5 分钟时限
        → MessageInputArea.setText()

清理过期数据:
DataSyncCoordinator.startSync()
    → RetractedOriginalsDao.cleanupExpired()
```

### 3. UI Changes

- `RetractedMessageBubble` 改为 StatelessWidget
- 居中显示系统消息样式
- 自己撤回的消息显示"重新编辑"链接
- 点击时传递 `messageId`，异步查询原内容
- **撤回消息不参与多选模式**（因为显示为系统消息样式）

## Impact Analysis

### Affected Files

| 文件 | 变更类型 | 说明 |
|------|---------|------|
| `tables.dart` | 新增 | `RetractedOriginals` 表定义 |
| `app_database.dart` | 修改 | 添加新表，schema v7 |
| `retracted_originals_dao.dart` | 新增 | 新 DAO |
| `persistence_queue.dart` | 修改 | 撤回时保存原文到新表 |
| `retracted_message_bubble.dart` | 重写 | StatelessWidget，传递 messageId |
| `chat_draft_mixin.dart` | 修改 | handleReEdit 异步查询 |
| `chat_message_list_mixin.dart` | 修改 | onReEdit 签名变更 |
| `data_sync_coordinator.dart` | 修改 | 连接时清理过期记录 |
| `coordinator_providers.dart` | 修改 | 注入 DAO |
| `conversation_provider.dart` | 修改 | 新增 DAO Provider |

### Dependencies
- 无外部依赖

### Risks
- ✅ 已解决：存储优化（独立表 + 自动清理）

## Resolved Questions

1. ✅ "重新编辑"是否有时间限制？**是，5 分钟**
2. ✅ 是否只对文本消息支持？**是，仅文本**
3. ✅ 超时后是否自动清除？**是，IM 连接时清理**
4. ✅ 存储方案？**独立表 `RetractedOriginals`**

## Tasks

See [tasks.md](./tasks.md)

## References
- 微信"重新编辑"功能
- Phase 24 实现
