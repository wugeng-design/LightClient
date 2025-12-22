# 媒体消息乐观更新方案

> 创建时间: 2025-12-02
> 完成时间: 2025-12-04
> 状态: Completed

## 背景

### 当前问题

1. **发送体验差**：用户选择图片/视频后，需要等待压缩、元数据提取、上传完成后才能看到消息气泡
2. **视频特别慢**：`VideoCompress.getMediaInfo()` 需要 10-20+ 秒解析大视频
3. **无进度反馈**：用户不知道发送进度，体验焦虑
4. **失败无法重试**：上传失败后，本地文件路径丢失，无法重试

### 目标

- 用户选择文件后**立即**显示消息气泡（<500ms）
- 后台处理（压缩/上传）不阻塞 UI
- **多图并行处理**：谁快谁先完成，互不阻塞
- 支持失败重试
- 预留断点续传能力（Phase 2）

## 方案设计

### 架构概览

```
┌─────────────────────────────────────────────────────────────────┐
│                         UI 层                                    │
│  ┌─────────────────┐    ┌─────────────────┐                    │
│  │  消息列表        │    │  媒体消息气泡     │                    │
│  │  (Stream)       │    │  (检查上传任务)   │                    │
│  └────────┬────────┘    └────────┬────────┘                    │
│           │                      │                              │
│           │         ┌────────────┴────────────┐                │
│           │         │  uploadTasksProvider    │ ← 单一 Provider │
│           │         │  Map<stanzaId, Task>    │   管理所有任务  │
│           │         └────────────┬────────────┘                │
└───────────┼──────────────────────┼──────────────────────────────┘
            │                      │
┌───────────┼──────────────────────┼──────────────────────────────┐
│           │        后台处理层     │                              │
│  ┌────────┴────────┐   ┌────────┴────────┐                     │
│  │  MessagesDao    │   │ MediaUploadQueue │ ← 并行队列         │
│  │  (消息持久化)    │   │ (最大并发=9)     │                     │
│  └─────────────────┘   └────────┬────────┘                     │
│                                 │                              │
│           ┌─────────────────────┼─────────────────────┐        │
│           │                     │                     │        │
│     ┌─────▼─────┐         ┌─────▼─────┐        ┌─────▼─────┐  │
│     │  Task 1   │         │  Task 2   │        │  Task N   │  │
│     │ 压缩→上传  │         │ 压缩→上传  │        │ 压缩→上传  │  │
│     └───────────┘         └───────────┘        └───────────┘  │
│           各任务独立执行，谁快谁先完成                            │
└─────────────────────────────────────────────────────────────────┘
            │
┌───────────┼─────────────────────────────────────────────────────┐
│           │            数据层                                    │
│  ┌────────┴────────────────────────────────────────────┐       │
│  │              Database (Single Source of Truth)       │       │
│  │  ┌─────────────┐              ┌─────────────┐       │       │
│  │  │  Messages   │    1───1     │ UploadTasks │       │       │
│  │  │ (stanzaId)  │──────────────│ (上传状态)   │       │       │
│  │  └─────────────┘              └─────────────┘       │       │
│  └──────────────────────────────────────────────────────┘       │
└─────────────────────────────────────────────────────────────────┘
```

### 核心设计决策

#### 1. 单一 Provider 管理所有上传任务

```dart
// ❌ 错误设计：每个气泡一个 Provider
final uploadTaskProvider = StreamProvider.family<UploadTask?, String>((ref, stanzaId) => ...);
// 问题：N 条消息 = N 个 Stream 订阅

// ✅ 正确设计：单一 Provider 管理所有任务
final uploadTasksProvider = StateNotifierProvider<UploadTasksNotifier, Map<String, UploadTask>>(...)
// 优点：1 个 Provider，气泡通过 select 过滤
```

#### 2. 并行上传队列（最大并发 9）

```
用户同时发送 5 张图片：

时间线 →
图片A: [占位] → [压缩███] → [上传██████████] → [完成✓]
图片B: [占位] → [压缩███████████] → [上传████] → [完成✓]
图片C: [占位] → [压缩███] → [上传████████████████] → [完成✓]
图片D: [占位] → [压缩███████] → [上传██████] → [完成✓]
图片E: [占位] → [压缩███] → [上传████] → [完成✓]
        ↑
   <500ms 全部显示气泡

   各自独立处理，谁快谁先完成，互不阻塞
```

#### 3. 只有媒体气泡检查上传任务

```dart
// 普通文本气泡：不受影响
// 媒体气泡：检查是否有上传任务
final uploadTask = ref.watch(
  uploadTasksProvider.select((tasks) => tasks[message.stanzaId]),
);
```

### 数据库设计

#### Messages 表（保持现有 + stanzaId）

已完成：添加 `stanzaId` 字段用于 MAM 分页。

#### UploadTasks 表（新增）

```dart
/// 上传任务表
///
/// 生命周期：用户选择文件 → 上传完成/失败
/// 成功后删除，失败后保留供重试
@TableIndex(name: 'idx_upload_tasks_status', columns: {#status})
class UploadTasks extends Table {
  // === Phase 1 使用 ===
  TextColumn get messageId => text()();        // 主键，关联 Messages.id
  TextColumn get localFilePath => text()();    // 本地文件路径
  TextColumn get contentType => text()();      // image/video/file
  IntColumn get totalBytes => integer()();     // 文件总大小（字节）
  TextColumn get status => text()();           // pending/processing/uploading/failed/completed
  TextColumn get errorMessage => text().nullable()();  // 失败原因
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  // === Phase 2 预留（断点续传）===
  IntColumn get uploadedBytes => integer().withDefault(const Constant(0))();
  TextColumn get uploadId => text().nullable()();     // 服务端上传会话ID
  TextColumn get remoteUrl => text().nullable()();    // 上传完成后的URL（临时存储）

  @override
  Set<Column> get primaryKey => {messageId};
}
```

### 状态流转

```
UploadTask.status:
  pending     → 任务已创建，等待处理
  processing  → 压缩/转码中
  uploading   → 上传中
  completed   → 完成（即将删除）
  failed      → 失败（等待重试）

Message.status:
  sending     → 发送中（对应 UploadTask 存在）
  sent        → 已发送（UploadTask 已删除）
  failed      → 失败（UploadTask.status = failed）
```

### 核心流程

#### 1. 发送媒体消息

```
1. 用户选择文件
   ↓
2. 立即创建 Message（status=sending, media=null）
   立即创建 UploadTask（localFilePath, status=pending）
   ↓
   UI 立即显示消息气泡（用 localFilePath 显示本地预览）
   ↓
3. 后台处理（不阻塞）
   ├─ processing: 压缩/提取元数据
   ├─ uploading: 上传文件
   └─ 完成: 更新 Message.media，发送 XMPP，删除 UploadTask
   ↓
4. UI 自动更新（Drift Stream）
   └─ 显示远程 URL
```

#### 2. 失败重试

```
1. 查询 UploadTask（status=failed）
2. 检查 localFilePath 文件是否存在
   ├─ 存在 → 重置状态，重新处理
   └─ 不存在 → 提示用户重新选择
```

#### 3. 应用启动恢复

```
1. 查询未完成的 UploadTask
2. 检查本地文件是否存在
   ├─ 存在 → 继续处理（Phase 1 重传 / Phase 2 断点续传）
   └─ 不存在 → 标记失败
```

### UI 显示逻辑

```dart
// 消息气泡判断逻辑
if (uploadTask != null) {
  // 有上传任务 → 显示本地预览 + 状态遮罩
  显示: Image.file(uploadTask.localFilePath)
  遮罩:
    - processing → "处理中..."
    - uploading → 进度环（Phase 1 转圈 / Phase 2 百分比）
    - failed → 重试按钮
} else {
  // 无上传任务 → 显示远程 URL
  显示: CachedNetworkImage(message.media.fileUrl)
}
```

## Phase 对比

| 功能 | Phase 1（本次） | Phase 2（后期） |
|------|----------------|----------------|
| 本地预览 | ✅ | ✅ |
| 失败重试 | ✅ 重传整个文件 | ✅ 断点续传 |
| 进度显示 | 🔄 转圈/假进度 | ✅ 真实百分比 |
| 应用重启 | ✅ 重新上传 | ✅ 继续上传 |
| 后台上传 | ❌ 应用切后台中断 | ✅ WorkManager |
| 使用字段 | messageId, localFilePath, totalBytes, status | + uploadedBytes, uploadId |

## 影响范围

### 新增文件

| 文件 | 职责 |
|------|------|
| `data/database/tables/upload_tasks_table.dart` | UploadTasks 表定义 |
| `data/database/daos/upload_tasks_dao.dart` | 上传任务 DAO |
| `data/services/media_upload_queue.dart` | 并行上传队列（最大并发 9） |
| `presentation/providers/upload_tasks_provider.dart` | 单一 Provider 管理所有任务 |
| `presentation/widgets/business/media_upload_overlay.dart` | 上传状态遮罩组件 |

### 修改文件

| 文件 | 改动 |
|------|------|
| `data/coordinators/senders/image_message_sender.dart` | 立即创建占位 → 加入队列 |
| `data/coordinators/senders/video_message_sender.dart` | 立即创建占位 → 加入队列 |
| `data/coordinators/senders/file_message_sender.dart` | 立即创建占位 → 加入队列 |
| `presentation/widgets/business/media_message_bubble.dart` | 检查上传任务，显示本地预览 |

### 不需要修改

- ✅ 文本消息发送（已经是乐观更新）
- ✅ 普通消息气泡（不检查上传任务）
- ✅ flutter_chat_ui 核心（不改动）
- ✅ 消息列表刷新机制（不改动）

### 已完成

- `data/database/tables.dart` - 已添加 stanzaId 字段
- `domain/entities/im_message.dart` - 已添加 stanzaId 字段
- `data/mappers/message_mapper.dart` - 已更新映射

## 风险与缓解

| 风险 | 缓解措施 |
|------|---------|
| 本地文件被删除 | 检测文件存在性，不存在则标记失败 |
| 上传任务表膨胀 | 成功后立即删除，定期清理过期失败任务 |
| 压缩失败 | 捕获异常，标记失败，提供重试 |

## 验收标准

- [x] 选择图片后立即显示消息气泡（<500ms）
- [x] 选择视频后立即显示消息气泡（<500ms）
- [x] 上传失败后可点击重试
- [ ] 应用重启后未完成的上传能恢复/标记失败（待后续优化）
- [x] 页面切换不丢失上传状态
