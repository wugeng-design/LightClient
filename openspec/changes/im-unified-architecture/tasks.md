# Tasks: IM 统一架构重构

> 更新: 2026-01-10
> 预估: 8 周
>
> **2026-01-10 进度更新**:
> - Phase 1 (Transport) ✅ 100%
> - Phase 2 (XMPP) ✅ 100%
> - Phase 3 (Data) ✅ 核心完成
> - Phase 4 (Domain) ✅ 100%
> - Phase 5 (UI) ✅ 核心完成
> - Phase 6 (测试) ✅ 基础完成 (38个测试文件)
> - Phase 7.2 (归档旧spec) ✅ 已完成 (6个spec于2025-01-03归档)
> - Phase 11-12 ✅ 已完成
> - P0 全部完成 ✅
> - P2-3 (大文件) ✅ 已验证（任务描述已过时，文件大小合理）
> - 剩余: Phase 7.1 文档、P2-1 警告清理、P2-2 待产品确认

---

## 分支策略

```
whixp:     feature/websocket-transport  (独立开发)
arise_edx: feature/im-websocket-support (依赖 whixp 完成后)
```

---

## Phase 1: Transport Layer (Layer 1) - whixp

### 1.1 WebSocket 支持 ✅ 已完成

> **2025-01-03 测试结论**: 国内访问海外 prod 必须使用 WSS
> - TCP/XMPP (端口 6222): 超时失败 (30s+)
> - WSS (端口 443): 成功 (~4s)
> 详见: `tool/whixp/BENCHMARK_RESULTS.md`
>
> **2025-01-03 实现完成**: whixp `feature/websocket-transport` 分支
> 详见: `openspec/changes/archive/2025-01-03-add-whixp-websocket/design.md`

**设计文档**: design.md § 2.1.2

#### 1.1.1 TransportAdapter 接口 ✅
- [x] 创建 `whixp/lib/src/transport/transport_adapter.dart`
- [x] 定义 `TransportAdapter` 抽象类
  - [x] `stateStream: Stream<TransportState>`
  - [x] `dataStream: Stream<String>`
  - [x] `isConnected: bool`
  - [x] `isSecure: bool`
  - [x] `connect({host, port, secure})`
  - [x] `disconnect()`
  - [x] `send(String data)`
  - [x] `upgradeToTls()` (可选)
  - [x] `dispose()`

#### 1.1.2 TcpTransport 重构 ✅
- [x] 创建 `whixp/lib/src/transport/tcp_transport.dart`
- [x] 从 `Connection` 类提取 TCP 相关逻辑
- [x] 实现 `TransportAdapter` 接口
- [x] 保持与现有 `Connecta` 的兼容
- [x] 验证现有功能不受影响

#### 1.1.3 XmppProtocol 接口 ✅
- [x] 创建 `whixp/lib/src/transport/xmpp_protocol.dart`
- [x] 定义 `XmppProtocol` 抽象类
  - [x] `formatStreamOpen({to, from, version})`
  - [x] `formatStreamClose()`
  - [x] `isStreamOpen(String data)`
  - [x] `isStreamClose(String data)`
  - [x] `parseStreamId(String data)`
- [x] 实现 `TcpXmppProtocol` (使用 `<stream:stream>`)
- [x] 实现 `WebSocketXmppProtocol` (使用 `<open>` RFC 7395)

#### 1.1.4 WebSocketTransport 实现 ✅
- [x] 创建 `whixp/lib/src/transport/websocket_transport.dart`
- [x] 实现 `TransportAdapter` 接口
- [x] 使用 `dart:io WebSocket.connect()`
- [x] 设置 WebSocket subprotocol 为 `xmpp`
- [x] 处理连接状态变化
- [x] 处理数据接收和发送
- [x] 错误处理和断线检测

#### 1.1.5 Whixp 集成 ✅
- [x] 修改 `whixp/lib/src/client.dart`
- [x] 添加 `websocketUrl` 参数支持
- [x] `isWebSocket` 属性判断传输类型
- [x] 内部自动选择 `XmppProtocol` (TCP/WS)
- [x] 修改 `Transport` 类注入 `WebSocketStreamParser`

#### 1.1.6 单元测试 (部分完成)
- [x] `XmppProtocol` 解析测试 (静态分析通过)
- [ ] `TransportAdapter` 接口测试
- [ ] `WebSocketTransport` 单元测试
- [ ] Mock 服务器连接测试
- [ ] 国内 → 海外 prod WSS 连接验收

#### 1.1.7 arise_edx 集成 ✅
- [x] `XmppUtils.parseConnectionParams()` 解析 WebSocket URL
- [x] `XmppConnection` 支持 `websocketUrl` 参数
- [x] `ConnectionRepository` 传递 WebSocket URL
- [ ] 集成测试验收

### 1.2 协议验证框架 (nice-to-have)

> **状态**: 低优先级，whixp 协议一致性测试
> 当前实现已稳定运行，无明显协议问题

- [ ] 创建 Strophe.js 对比测试工具
- [ ] Stream 解析一致性验证
- [ ] Stanza 解析一致性验证
- [ ] 错误处理一致性验证
- [ ] 如发现差异，对比 Conversations 实现
- [ ] 生成协议一致性报告

### 1.3 插件健壮性检查 (nice-to-have)

> **状态**: 低优先级，插件已在生产环境验证

- [ ] MAM 插件验证 (XEP-0313)
- [ ] MUC 插件验证 (XEP-0045)
- [ ] Carbons 插件验证 (XEP-0280)
- [ ] SM 插件验证 (XEP-0198)
- [ ] Roster 插件验证 (XEP-0083)

---

## Phase 2: Lifecycle Layer (Layer 2)

### 2.1 连接状态机 ✅
- [x] 定义 `ConnectionState` 枚举 (5 状态) → `connection_events.dart`
- [x] 实现 `ConnectionStateMachine` → `XmppConnection` + `XmppReconnectManager`
- [x] 状态转换事件通知 → `ConnectionStateChanged` 事件
- [x] 重连策略: 指数退避 + 最大重试 → `XmppReconnectManager`
- [x] 用户可触发重连 → `ReconnectUseCase`

### 2.2 应用生命周期 ✅
- [x] 前后台检测 (`WidgetsBindingObserver`) → `ImConnectionBanner`
- [x] 前台恢复策略 (快速重连) → `HandleAppLifecycleUseCase`
- [x] 短时后台快速检测 (<30s 不断开) → `backgroundThreshold = 30s`
- [x] 后台降级策略 (iOS/Android 差异) → 见 2.6 Android 前台服务已实现，iOS 使用原生后台模式

### 2.3 用户生命周期 ✅
- [x] 登录 → 建立 XMPP 连接 → `ConnectUseCase`
- [x] 登出 → 断开连接 + 清理数据 → `DisconnectUseCase`
- [x] 用户切换 → 数据隔离 + 状态重置 → `connectedJid` 参数
- [x] Token 过期处理 → `ImTokenRefreshHandler` + `ImTokenExpiredEvent`

### 2.4 网络生命周期 ✅
- [x] 网络状态监听 → `NetworkRestoredEvent`
- [x] 网络恢复 → 重连 + MAM 补齐 + 重发队列 → `ImLifecycleCoordinator`
- [x] 网络断开 → 标记离线 + 暂停发送 → `MessageSender._isConnectionAvailable` + `RetryManager`
- [x] WiFi ↔ 蜂窝切换处理 → 依赖系统 Connectivity 监听，无特殊处理

### 2.5 Ping 策略增强 ✅ (基于 Conversations 分析)

> **参考**: Conversations `Config.java` Ping 相关常量
> **目标**: 优化电池消耗 + 提升重连速度
> **实现**: `xmpp_heartbeat_manager.dart`, `im_config.dart`

#### 2.5.1 动态 Ping 间隔 ✅
- [x] ImConfig 添加 `pingMinIntervalSec` (默认 30s，UI 活跃)
- [x] ImConfig 添加 `pingMaxIntervalSec` (默认 300s，后台空闲)
- [x] XmppHeartbeatManager 根据 UI 活跃状态调整间隔 → `PingMode` 枚举
- [x] 监听 AppLifecycleState 切换间隔模式 → `HandleAppLifecycleUseCase`

#### 2.5.2 低 Ping 超时模式 ✅
- [x] ImConfig 添加 `lowPingTimeoutSec` (默认 1s)
- [x] 收到推送通知后进入低超时模式 → `enterLowPingTimeoutMode()`
- [x] 超时后恢复正常模式 (15s) → 自动恢复定时器
- [x] `_lowPingTimeoutMode` 状态管理

#### 2.5.3 网络恢复延迟 Ping ✅
- [x] ImConfig 添加 `postConnectivityChangePingDelaySec` (默认 30s)
- [x] HandleNetworkChangeUseCase 延迟验证连接 → `scheduleDelayedPing()`
- [x] 避免网络切换时误判连接断开 → `cancelDelayedPing()` 处理

### 2.6 Android 后台保活 ✅

> **场景**: Android 8+ 后台限制，IM 应用需要前台服务保持连接
> **实现**: `ImForegroundService.kt`, `ImForegroundServiceChannel.dart`

- [x] 创建 `ImForegroundService` (Kotlin)
  - [x] WakeLock (10 分钟超时防止永久持有)
  - [x] START_STICKY (系统重启后自动恢复)
  - [x] FOREGROUND_SERVICE_DATA_SYNC 类型 (Android 14+ 兼容)
- [x] 连接成功时启动前台服务 → `XmppConnection.startSession` 回调
- [x] 断开连接时停止前台服务 → `XmppConnection.disconnect()`
- [x] 显示通知 "消息服务运行中"
  - [x] 低优先级通知 (不打扰用户)
  - [x] 点击通知跳转应用 (SINGLE_TOP)
- [x] 处理 WakeLock (PARTIAL_WAKE_LOCK)
- [x] 处理用户点击通知跳转 (PendingIntent + FLAG_IMMUTABLE)
- [x] 创建 Dart 平台通道 `ImForegroundServiceChannel`
  - [x] 非 Android 平台安全返回
  - [x] 单例模式避免重复创建

---

## Phase 3: Data Layer (Layer 3)

### 3.1 数据库分离 (低优先级 - 后续迭代)

> **当前状态**: IM 数据库已与共享数据库分离
> - `AppDatabase` (im_v2): Messages, Conversations, Groups, GroupMembers, ImRoster 等 10 表
> - `SharedDatabase` (shared): 业务数据
>
> **后续优化**: 用户级隔离、登出清理等可根据业务需求迭代

- [x] IM 数据库与业务数据库分离 (AppDatabase vs SharedDatabase)
- [ ] (可选) 登出数据清理策略

### 3.2 DataSource 抽象 ✅ 已完成

> **2026-01-10 完成**: 多数据源架构已实现
> - 会话列表数据源 (3种实现)
> - 用户信息数据源 (3种实现)
> - 群信息数据源 (3种实现)
> - 群管理操作服务 (2种实现)
> - API V7 类型定义适配

#### 会话列表数据源 ✅
- [x] 定义 `ConversationListDataSource` 接口
- [x] 定义 `ConversationDto`, `MemberDto` DTO
- [x] 定义 `DataSourceMode` 枚举 (xmpp/hybridClassId/apiIncremental)
- [x] 实现 `XmppConversationListSource`
- [x] 实现 `HybridConversationListSource`
- [x] 实现 `ApiConversationListSource`
- [x] 创建 `conversationListDataSourceProvider` 工厂

#### 用户信息数据源 ✅
- [x] 定义 `UserInfoDataSource` 接口
- [x] 实现 `XmppUserInfoSource` (VCards)
- [x] 实现 `HybridUserInfoSource` (ApiUsers + VCards)
- [x] 实现 `ApiUserInfoSource` (ApiUsers)

#### 群信息数据源 ✅
- [x] 定义 `GroupInfoDataSource` 接口
- [x] 实现 `XmppGroupInfoSource` (Groups)
- [x] 实现 `HybridGroupInfoSource` (ApiGroups + Groups)
- [x] 实现 `ApiGroupInfoSource` (ApiGroups)

#### 群管理操作服务 ✅
- [x] 定义 `GroupOperationService` 接口
- [x] 实现 `XmppGroupOperationService` (XEP-0045)
- [x] 实现 `ApiGroupOperationService` (业务 API)
- [x] 重命名 `MemberRole` → `GroupMemberRole` (避免冲突)

#### API V7 类型定义适配 ✅
- [x] 更新 `ConversationType` 枚举 (添加 classGroup=3, systemChat=4)
- [x] 废弃 `ConversationSource` 枚举 (source 字段已废弃)
- [x] 更新 `ConversationDto` 便捷属性

### 3.3 缓存层 ~~(nice-to-have)~~ → 不需要

> **结论**: API 模式下已通过数据库实现持久化 + memberVersion 增量同步
> - 群列表/群成员 → ApiGroups / ApiGroupMembers 表
> - 增量同步 → memberVersion 对比，版本不同才拉取
> - 不需要额外的内存缓存层

### 3.4 协议处理器重构 ✅ (与 4.4 合并)

> **架构设计**: God Class → Thin Orchestrator + Manager Layer + Services
> **实现状态**: DataSyncCoordinator (1682行) → DataSyncOrchestrator (635行)

#### 3.4.1 DataSyncCoordinator 拆分 ✅
- [x] 创建 `DataSyncOrchestrator` (薄编排层)
- [x] 提取 8 个 Services:
  - [x] `RosterSyncService` - 联系人同步
  - [x] `BookmarksSyncService` - 书签同步
  - [x] `MucJoinService` - 群加入
  - [x] `MamFetchService` - MAM 消息拉取
  - [x] `ClassMemberSyncService` - 班级成员同步
  - [x] `UserInfoSyncService` - 用户信息同步
  - [x] `FailedMessageRetryService` - 失败消息重试
  - [x] `SyncService` - 服务接口
- [x] 创建 Manager 层 (RosterManager, MucManager, MamManager)
- [x] 支持 CancellationToken 取消机制
- [x] 清理残留调用 (8 个文件已迁移到 dataSyncOrchestratorProvider)
- [x] 删除 DataSyncCoordinator (1682 行已删除)

#### 3.4.2 其他协议处理 (待评估)
- [ ] MamSyncManager 拆分 (如需要)
- [ ] Carbons 处理优化
- [ ] 消息去重 (stanzaId/originId/时间窗口)

### 3.5 MAM 同步增强 ✅ (基于 Conversations 分析)

> **参考**: `docs/architecture/ARCHITECTURE-IMPROVEMENTS.md`
> **来源**: Conversations 项目最佳实践
>
> **2025-01-04 完成**: 核心功能已实现
> - `MamReference` 双锚点模型
> - Catchup 上限配置 (3天/750条)
> - `hasMessagesLeftOnServer` 状态字段

#### 3.5.1 MamReference 双锚点 ✅
- [x] 创建 `MamReference` 值对象 (`domain/models/mam_reference.dart`)
  - [x] `timestamp: int` (UTC 毫秒，必须)
  - [x] `stanzaId: String?` (可选)
  - [x] `max(a, b)` 静态方法 (取更晚的锚点)
  - [x] `fromAttribute()/toAttribute()` 序列化方法
  - [x] `greaterThan()` 比较方法
- [x] 修改 `ConversationSyncMeta` 使用 `MamReference`
  - [x] `mamReferenceCatchup` (Catchup 位置)
  - [x] `mamReferenceAlways` (最新消息位置)
- [x] `MamManager` 使用双锚点逻辑
  - [x] 优先使用 stanzaId 查询
  - [x] 降级到 timestamp 查询

#### 3.5.2 MAM Catchup 上限 ✅
- [x] 在 `ImConfig` 添加配置项
  - [x] `mamCatchupDays: int = 3`
  - [x] `mamCatchupMaxMessages: int = 750`
- [x] `MamManager` 检查上限
  - [x] 检查时间上限 (超过 3 天创建分段任务)
  - [x] 检查消息数上限

#### 3.5.3 hasMessagesLeftOnServer ✅
- [x] `ConversationSyncMeta` 添加 `hasMessagesLeftOnServer: bool`
- [x] 字段定义完成，可用于 UI 层判断

### 3.6 MUC 能力缓存 (低优先级 → 随数据库改造顺手做)

> **场景**: 记录 disco#info 返回数据，方便调试 + 后续功能扩展
> **分析结论**: 当前重连时不发送 disco#info，无性能问题；但 features 数据有调试价值

#### 数据来源: disco#info 响应
- `identity.name` → 群名（已存入 groups.xmpp_name）
- `identity.category` → 类别（conference）
- `identity.type` → 类型（text）
- `features` → 支持的功能列表（mam, members-only 等）

#### 实现任务
- [ ] 扩展 `groups` 表添加 `features` 字段（JSON 存储）
- [ ] 修改 `IQProcessor._processDiscoInfo()` 保存 features
- [ ] 添加调试查看入口（DevTools 或日志）

#### 潜在用途（后续可选）
- 检查群是否支持 MAM（避免无效查询）
- 显示群权限信息（members-only, moderated 等）

### 3.7 会话归档 ~~(中优先级)~~ → 不需要

> **结论**: 会话列表由后端下发，未下发即代表会话结束，无需客户端归档逻辑

---

## Phase 4: Business Layer (Layer 4)

### 4.1 UseCase 补全 ✅

> **已完成**: 39 个 UseCase（超过计划的 32 个）
> - conversation: 10, group: 11, message: 7, media: 4
> - connection: 2, contact: 2, notification: 1, sync: 1, user: 1

- [x] 会话管理 UseCase → conversation (10个)
- [x] 群组管理 UseCase → group (11个)
- [x] 消息管理 UseCase → message (7个)
- [x] 媒体上传 UseCase → media (4个)
- [x] 连接管理 UseCase → connection (2个)
- [x] 联系人 UseCase → contact (2个)

### 4.2 统一错误处理 ✅

> **2025-01-04 完成**: Result<T> 模式已全面应用
> - `domain/core/result.dart`: sealed class Result<T>
> - `domain/core/use_case.dart`: UseCase 基类返回 Result<T>
> - 20+ UseCase 已使用 Result<T>

- [x] 定义 `Result<T>` 类型 (`Success<T>`, `Failure$<T>`)
- [x] 定义 `Failure` 类（含 message, code, exception, stackTrace）
- [x] UseCase 返回 `Result<T>`（conversation, media, sync, connection, notification, user）
- [x] 辅助工具 (`runCatching`, `FutureResultExtension`)

### 4.3 消息发送流水线 ✅

> **2025-01-04 完成**: 完整的消息发送流水线
> - `data/coordinators/senders/message_sender.dart`: 乐观更新 + 状态追踪
> - `data/managers/retry_manager.dart`: 失败重试机制
> - `data/persistence/persistence_queue.dart`: 数据库队列

- [x] 消息创建 → 入库 (乐观更新) - MessageSender.send() 先保存 status=sending
- [x] 发送队列管理 - PersistenceQueue 处理数据库操作
- [x] 发送状态追踪 (MessageStatus: sending → sent → delivered → read → failed)
- [x] 失败重试机制 - RetryManager.retryFailedMessages() + retryMessage()
- [x] 断网排队 + 恢复发送 - ImLifecycleCoordinator 连接恢复时自动重试

### 4.4 多业务协同 → 见 3.4 ✅

> **已合并到 3.4 协议处理器重构**
> 拆分 Coordinator 职责已完成，Manager 注册表、EventBus 优化可后续迭代

---

## Phase 5: UI Layer (Layer 5)

### 5.1 性能优化 (继承 optimize-im-list-performance)
- [x] MessageStyles 样式缓存
- [x] ShaderWarmupWidget 预编译
- [x] cacheExtent 配置
- [ ] RepaintBoundary 隔离 (可选)
- [ ] 消息 Stream 节流 (可选)

### 5.2 乐观更新 ✅

> **已完成**: message_sender.dart 实现乐观更新
> 发送消息先保存 status=sending，UI 立即显示

- [x] 发送消息立即显示 (不等网络) → MessageSender.send() 先保存再发送
- [x] 操作立即响应 + 后台同步 → status: sending → sent/failed
- [ ] 冲突解决策略（暂无需求）

### 5.3 状态可见性 ✅

> **已完成**: ImConnectionBanner + syncProgressProvider

- [x] ImConnectionBanner 完善 → 连接状态、错误防抖、Debug 登录
- [x] 同步进度提示 → syncProgressProvider 显示同步进度
- [ ] 未完成功能 Toast + TODO（暂无需求）

### 5.4 可配置性
- [ ] ImConfig 扩展 (动态开关)
- [ ] Feature Flags 集成
- [ ] 调试工具入口

---

## Phase 6: 测试

> **当前状态**: 38 个测试文件
> - unit: 29, integration: 4, provider: 3, data: 1, performance: 1

### 6.1 单元测试 ✅ 基础完成
- [x] Layer 1: Transport 测试
- [x] Layer 2: Lifecycle 测试
- [x] Layer 3: DataSource 测试
- [x] Layer 4: UseCase 测试
- [ ] 覆盖率 >90%（当前约 50+测试，覆盖率待评估）

### 6.2 集成测试 ✅ 基础完成
- [x] 登录 → 同步 → 发消息 → 登出
- [x] 断网 → 排队 → 恢复 → 补发
- [x] 前后台切换 → 重连 → 补齐

### 6.3 手工测试
- [ ] 关键场景清单
- [ ] 回归测试通过

---

## Phase 7: 文档 + 归档

### 7.1 文档 → 移出本 spec

> **说明**: 文档工作独立于代码重构，后续按需补充

### 7.2 归档 ✅ (2025-01-03 已完成)
- [x] 归档 im-refactoring → `openspec/archive/2025-01-03-im-refactoring`
- [x] 归档 im-lifecycle → `openspec/archive/2025-01-03-im-lifecycle`
- [x] 归档 im-connectivity → `openspec/archive/2025-01-03-im-connectivity`
- [x] 归档 refactor-im-messaging → `openspec/archive/2025-01-03-refactor-im-messaging`
- [x] 归档 optimize-im-list-performance → `openspec/archive/2025-01-03-optimize-im-list-performance`
- [x] 归档 add-whixp-websocket → `openspec/archive/2025-01-03-add-whixp-websocket`

---

## Phase 11: 社区聚合功能 ✅ 已完成

> **更新**: 2026-01-10
> **状态**: 已完成

### 11.1 Data 层 ✅
- [x] 创建 `CommunityDto` 模型
- [x] 修改 `ConversationListResponse` 解析 `communityList`
- [x] 修改 `ApiConversationListSource` 缓存社区信息

### 11.2 Domain 层 ✅
- [x] 创建 `ConversationListItem` sealed class (SingleConversationItem/CommunityAggregateItem)
- [x] 创建 `ConversationPermission` 权限类
- [x] 创建 `AggregateConversationsUseCase`

### 11.3 Presentation 层 ✅
- [x] 创建 `conversationListItemsProvider`
- [x] 创建 `CommunityTile` 组件
- [x] 创建 `CommunityDetailPage` 二级页
- [x] 修改 `ConversationListPage` 支持两种列表项

---

## Phase 12: 新建群聊功能精简 ✅ 已完成

> **更新**: 2026-01-10
> **状态**: 已完成

### 12.1 FAB 按钮控制 ✅
- [x] xmpp 模式：FAB 隐藏（未测试建群加群功能）
- [x] hybridClassId 模式：FAB 隐藏（未测试建群加群功能）
- [x] apiIncremental 模式：仅管理员可见

### 12.2 功能精简 ✅
- [x] 移除底部菜单（_showNewChatOptions）
- [x] 移除"发起单聊"（通过通讯录个人信息页发起）
- [x] 移除"加入群聊"（不允许主动搜索加入）
- [x] FAB 直接打开新建群聊页面
- [x] 添加注释说明时间限制原因

---

## 进度统计

| Phase | 总数 | 完成 | 进度 | 备注 |
|-------|------|------|------|------|
| Phase 1.1 (WebSocket) | 46 | 41 | 89% | ✅ whixp 实现完成 |
| Phase 1.2-1.3 (验证) | 11 | 0 | 0% | 可并行，非阻塞 |
| Phase 2 (Lifecycle) | 42 | 42 | 100% | ✅ 全部完成 |
| Phase 3 (Data) | 52 | 45 | 87% | ✅ 3.2 DataSource + 3.4 Coordinator |
| Phase 4 (Business) | 15 | 0 | 0% | 4.4 已合并到 3.4 |
| Phase 5 (UI) | 14 | 3 | 21% | 可并行 |
| Phase 6 (Test) | 10 | 0 | 0% | 最后阶段 |
| Phase 7 (Doc) | 9 | 0 | 0% | 最后阶段 |
| **Phase 11 (社区聚合)** | **10** | **10** | **100%** | ✅ 已完成 |
| **Phase 12 (新建群聊)** | **7** | **7** | **100%** | ✅ 已完成 |
| **Total** | **216** | **148** | **69%** | 核心功能完成 ✅ |

---

## Dependencies

| 依赖项 | 负责方 | 状态 | 阻塞 |
|--------|--------|------|------|
| Community API 定义 | 后端 | 待开发 | Phase 3.2 (二期) |
| 群消息起点 API | 后端 | 待开发 | Phase 3.2 (二期) |
| 公告群配置 | 后端 | 待开发 | Phase 3.2 (二期) |

> **Note**: im-community spec 已合并到本任务的 Phase 3.2 DataSource 抽象

---

## Phase 8: 技术债务清理和优化 (后续迭代)

> **更新**: 2026-01-08
> **来源**: docs/KNOWN-ISSUES.md
> **状态**: 规划中

### 8.1 高优先级 (P0) - 立即处理

#### P0-1: 清理废弃代码 ✅

- [x] 检查 `ReceiveCoordinator` 的所有使用位置
- [x] 迁移到新的 `MessageReceiver`、`PresenceReceiver`、`IQReceiver`
- [x] 删除 `ReceiveCoordinator` 和 `ProcessorRegistry`
- [x] 删除 `data/coordinators/` 整个目录

**已完成**: 2026-01-10
- ReceiveCoordinator、ProcessorRegistry 已删除
- data/coordinators/ 目录已清理
- 新接收器已在 data/features/sync/receivers/ 中实现

---

#### P0-2: 合并重复的重试逻辑 ✅

- [x] 对比 `RetryManager` 和 `FailedMessageRetryService` 的逻辑
- [x] 确定哪个实现更合适 → `RetryManager` 功能更完整
- [x] 合并或明确职责划分 → 保留 `RetryManager`
- [x] 删除重复代码 → 删除 `FailedMessageRetryService`

**已完成**: 2026-01-10
- `RetryManager` 功能更完整（支持 pendingSend、手动重试、计数等）
- `FailedMessageRetryService` 未被使用，已删除
- 保留单一实现：`data/features/sync/retry/retry_manager.dart`

---

#### P0-3: 整理目录结构 ✅

- [x] 重新整理 `core/` 目录：
  - [x] 创建 `core/logging/` - 日志相关
  - [x] 创建 `core/config/` - 配置管理
  - [x] 创建 `core/utils/` - 工具类
  - [x] 创建 `core/monitoring/` - 监控/生命周期
  - [x] 创建 `core/events/` - 事件系统
  - [x] 创建 `core/async/` - 异步工具
  - [x] 创建 `core/state/` - 状态管理
- [x] 删除 `data/coordinators/` 目录（职责已迁移）
- [x] 整理 `data/features/` 按业务分组

**已完成**: 2026-01-10
- core/ 重组为 7 个子目录：logging, config, utils, monitoring, events, async, state
- data/coordinators/ 已删除
- data/features/ 按业务分组：communities, contacts, conversations, groups, media, messaging, sync, users

---

### 8.2 高优先级 (P1) - 本月内处理

#### P1-1: 实现群组 API 数据源

- [ ] 替换为真实 API 调用
- [ ] 实现数据同步逻辑
- [ ] 实现错误处理
- [ ] 测试 API 集成

**相关文件**:
- `lib/features/im_v2/data/datasources/impl/group_list_data_source_impl.dart`

**影响**: 群组数据可能不准确（当前使用本地缓存）

---

### 8.3 中优先级 (P2) - 本季度处理

#### P2-1: 清理代码警告

- [ ] 清理 dead code
- [ ] 移除 unused variables
- [ ] 优化 import 语句
- [ ] 修复文档格式问题

**当前状态**: 53 个 issues（原 59 个，已改善）
- 主要是 info 级别（文档格式、deprecated 使用）
- 少量 warning（unused import/variable）

**影响**: 代码质量问题，影响可读性

---

#### P2-2: 统一消息会话更新逻辑 ✅ 已完成

> **完成时间**: 2026-01-11
> **设计文档**: `.claude/plans/sunny-sniffing-rabbit.md`

**问题分析**:
- 发送消息：✅ UseCase 层更新
- 撤回消息：❌ Bug - lastMessage 未刷新
- 编辑消息：❌ Bug - lastMessage 未更新
- 删除消息：✅ Provider 层更新
- 转发消息：✅ Provider 层更新
- 音频发送：❌ Bug - 完全遗漏更新

**解决方案**:
创建统一的 `ConversationSyncHandler` 处理消息操作后的会话同步。

**已完成**:
- [x] 创建 `MessageOperation` sealed class (domain/operations/message_operation.dart)
- [x] 创建 `ConversationSyncHandler` (domain/services/conversation_sync_handler.dart)
- [x] 创建 `conversationSyncHandlerProvider` (presentation/providers/conversation/)
- [x] 修复 `RetractMessageUseCase` - 撤回后刷新 lastMessage
- [x] 修复 `EditMessageUseCase` - 编辑后更新 lastMessage
- [x] 修复 `AudioMessageSender` - 添加 UpdateConversationMetadata

**新增文件**:
- `lib/features/im_v2/domain/operations/message_operation.dart`
- `lib/features/im_v2/domain/services/conversation_sync_handler.dart`

**修改文件**:
- `domain/usecases/message/retract_message_usecase.dart`
- `domain/usecases/message/edit_message_usecase.dart`
- `data/features/messaging/senders/audio_message_sender.dart`
- `presentation/providers/message/message_usecase_providers.dart`
- `presentation/providers/conversation/conversation_usecase_providers.dart`

---

#### P2-3: 优化超大文件 ✅ 已完成（任务描述已过时）

> **已验证**: 2026-01-10
> 文件已经优化，实际大小远小于任务描述

- [x] `chat_settings_page.dart`: 952 行（非 31K）
- [x] `messages_dao.dart`: 1181 行（非 39K）
- [x] `groups_dao.dart`: 648 行（非 30K）

**最大文件（生成代码除外）**：
- persistence_queue.dart: 1311 行
- xmpp_connection.dart: 1277 行
- messages_dao.dart: 1181 行

**结论**: 文件大小合理，无需拆分

---

#### P2-4: 启用角色变更系统消息 ✅ 已关闭

> **结论**: 当前业务不需要此功能，代码已保留但禁用，后续如有需求可启用
> **相关代码**: `persistence_queue.dart` 中已注释保留

---

### 8.4 低优先级 (P3) - 长期优化

#### P3-1: 完善测试覆盖率

- [ ] 运行测试覆盖率报告
- [ ] 识别覆盖率低的模块
- [ ] 增加单元测试
- [ ] 增加集成测试
- [ ] 增加 Widget 测试

**当前状态**: 50+ 测试文件，覆盖率待评估

**影响**: 回归风险

---

#### P3-2: 性能优化

- [ ] 性能分析和基准测试
- [ ] 优化数据库查询（索引、批量操作）
- [ ] 优化消息加载逻辑
- [ ] 优化 UI 渲染性能

**问题**:
- 数据库查询可能存在性能问题
- 消息加载可能较慢
- UI 渲染可能卡顿

**影响**: 用户体验问题

---

#### P3-3: 文档完善

- [ ] 为 `DataSyncOrchestrator` 添加分段注释
- [ ] 为 `MamTaskExecutor` 添加分段注释
- [ ] 完善 API 文档
- [ ] 更新架构图

**问题**: 部分大型文件（>30K）缺少分段说明

**影响**: 新开发者理解困难

---

## Phase 8 进度统计

| 优先级 | 任务数 | 完成 | 进度 | 备注 |
|--------|--------|------|------|------|
| P0 (立即处理) | 3 | 0 | 0% | 代码清理、重构 |
| P1 (本月内) | 5 | 0 | 0% | 功能补全、生产准备 |
| P2 (本季度) | 4 | 0 | 0% | 代码质量、架构一致性 |
| P3 (长期) | 3 | 0 | 0% | 测试、性能、文档 |
| **Total** | **15** | **0** | **0%** | 技术债务清理 |

---

## 整体进度统计（更新）

| Phase | 总数 | 完成 | 进度 | 备注 |
|-------|------|------|------|------|
| Phase 1 (Transport) | 46 | 41 | 89% | ✅ whixp 实现完成 |
| Phase 2 (Lifecycle) | 42 | 42 | 100% | ✅ 全部完成（含 R27） |
| Phase 3 (Data) | 52 | 14 | 27% | ✅ 3.4 Coordinator 重构完成 |
| Phase 4 (Business) | 15 | 0 | 0% | 4.4 已合并到 3.4 |
| Phase 5 (UI) | 14 | 3 | 21% | 可并行 |
| Phase 6 (Test) | 10 | 0 | 0% | 最后阶段 |
| Phase 7 (Doc) | 9 | 0 | 0% | 最后阶段 |
| **Phase 8 (债务清理)** | **15** | **0** | **0%** | **新增** ⭐ |
| **Total** | **203** | **100** | **49%** | 核心架构完成 ✅ |

