# MAM 完整性同步系统 - 任务清单

> 预计总工时: 9-10 小时

---

## Phase 1: 数据库迁移 (1h) ✅

- [x] **P1.1** 创建 `MamSyncTasks` 表定义
  - 文件: `tables.dart`
  - 添加表定义和索引

- [x] **P1.2** 创建 `ConversationSyncMeta` 表定义
  - 文件: `tables.dart`
  - 添加表定义

- [x] **P1.3** 创建 DAO 类
  - 文件: `mam_sync_tasks_dao.dart`
  - 文件: `conversation_sync_meta_dao.dart`
  - 实现基础 CRUD 方法

- [x] **P1.4** 数据迁移
  - 文件: `app_database.dart`
  - 迁移 `Conversations.lastSyncedStanzaId` → `ConversationSyncMeta.lastSyncedUntil`
  - 版本升级 v9 → v10

---

## Phase 2: 核心同步管理器 (3h) ✅

- [x] **P2.1** 创建 `MamSyncManager` 类骨架
  - 文件: `mam_sync_manager.dart`
  - 定义接口和依赖

- [x] **P2.2** 实现 `startSync` (onSessionStart)
  - 查询所有会话的同步元数据
  - 创建新的时间片任务
  - 恢复未完成的任务

- [x] **P2.3** 实现 `_executeTask`
  - 反向分页逻辑
  - 进度更新（pagingBeforeId, syncedCount）
  - 完成判断（complete=true 或消息数为0）

- [x] **P2.4** 实现任务队列
  - 并发控制（限制同时执行 3 个任务）
  - 后台执行

- [x] **P2.5** 集成到 `DataSyncCoordinator`
  - 注入 MamSyncManager（可选依赖）
  - 替换现有 MAM 同步逻辑
  - 保持向后兼容（无 MamSyncManager 时使用旧逻辑）

- [x] **P2.6** IQProcessor 处理 MAM Fin 响应
  - 添加 `_processMAMFin` 方法
  - 发射 `MamPageCompleted` 事件
  - 提取 complete, lastStanzaId, messageCount

---

## Phase 3: 群聊重入处理 (1h) ✅

- [x] **P3.1** 创建 `MucRejoinHandler`
  - 文件: `muc_rejoin_handler.dart`
  - 监听 `GroupEventReceived(memberJoined)` 事件
  - 检测 `isSelfPresence` 标记

- [x] **P3.2** 更新 `PresenceProcessor`
  - 在 memberJoined 事件中添加 `isSelfPresence` 数据
  - 传递 stanza.isSelfPresence 到事件数据

- [x] **P3.3** 实现 `onRejoinedRoom`
  - 取消未完成任务
  - 重置同步元数据
  - 设置新的同步起点为当前时间

- [x] **P3.4** Provider 集成
  - 添加 `mucRejoinHandlerProvider`
  - 在 `xmppStreamBridgeProvider` 初始化时启动

---

## Phase 4: Gap Detection (2h) ✅

- [x] **P4.1** 实现在线 stanzaId 记录
  - 在 `MessageProcessor` 中添加 RecordOnlineStanzaId action
  - 只记录非 MAM 消息（在线收到的消息）
  - PersistenceQueue 处理 action 更新 ConversationSyncMeta

- [x] **P4.2** 实现 MAM Metadata 查询
  - whixp 已有 `MAM.retrieveMetadata()` 支持 ✅
  - SyncSerializer + MessageSerializer + SyncSender + SendCoordinator
  - 支持单聊和群聊 MAM Metadata 查询

- [x] **P4.3** 实现 `checkForGaps`
  - 定期检查（前台时每 5 分钟）
  - 应用切到前台时触发 `onAppResumed()`
  - 检测到空洞后创建补全任务

---

## Phase 4.5: 补充场景 (1h) ✅

- [x] **P4.5.1** 失败任务重试（指数退避）
  - 文件: `mam_sync_manager.dart`
  - 内存计数避免数据库迁移
  - 延迟: 1s → 2s → 4s (最大 10s)
  - 最多重试 3 次

- [x] **P4.5.2** 网络状态感知（断网暂停）
  - 文件: `mam_sync_manager.dart`
  - 监听 NetworkInfo.networkStatusStream
  - 断网自动暂停，恢复后继续
  - 可选依赖（无 NetworkInfo 时优雅降级）

- [x] **P4.5.3** 会话删除清理
  - 文件: `persistence_queue.dart`、`mam_sync_tasks_dao.dart`
  - DeleteConversation 时清理 MAM 同步数据
  - 取消未完成任务 + 删除历史任务 + 重置同步元数据

---

## Phase 5: 测试和优化 (2h) - 已抽取到独立任务

> 详见 `test-mam-sync-quality`

---

## 依赖关系

```
P1.1, P1.2, P1.3 → P1.4 → P2.1 → P2.2, P2.3 → P2.4 → P2.5
                                    ↓
                                  P3.1 → P3.2
                                    ↓
                                  P4.1 → P4.2 → P4.3
                                    ↓
                                  P5.1 → P5.2 → P5.3
```

---

## 完成标记

- [x] Phase 1 完成 (2025-12-05)
- [x] Phase 2 完成 (2025-12-05)
- [x] Phase 3 完成 (2025-12-05)
- [x] Phase 4 完成 (2025-12-05)
- [x] Phase 4.5 完成 (2025-12-05) - 补充场景

---

## 归档信息

- **归档日期**: 2025-12-05
- **完成状态**: 核心功能 Phase 1-4.5 全部完成
- **遗留任务**: 测试和性能优化（已抽取到 `test-mam-sync-quality`）
