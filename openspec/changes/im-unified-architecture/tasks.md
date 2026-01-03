# Tasks: IM 统一架构重构

> 更新: 2025-01-03
> 预估: 8 周

---

## 分支策略

```
whixp:     feature/websocket-transport  (独立开发)
arise_edx: feature/im-websocket-support (依赖 whixp 完成后)
```

---

## Phase 1: Transport Layer (Layer 1) - whixp

### 1.1 WebSocket 支持 ⚠️ P0 关键

> **2025-01-03 测试结论**: 国内访问海外 prod 必须使用 WSS
> - TCP/XMPP (端口 6222): 超时失败 (30s+)
> - WSS (端口 443): 成功 (~4s)
> 详见: `tool/whixp/BENCHMARK_RESULTS.md`

**设计文档**: design.md § 2.1.2

#### 1.1.1 TransportAdapter 接口 (Day 1)
- [ ] 创建 `whixp/lib/src/transport/transport_adapter.dart`
- [ ] 定义 `TransportAdapter` 抽象类
  - [ ] `stateStream: Stream<TransportState>`
  - [ ] `dataStream: Stream<String>`
  - [ ] `isConnected: bool`
  - [ ] `isSecure: bool`
  - [ ] `connect({host, port, secure})`
  - [ ] `disconnect()`
  - [ ] `send(String data)`
  - [ ] `upgradeToTls()` (可选)
  - [ ] `dispose()`

#### 1.1.2 TcpTransport 重构 (Day 2)
- [ ] 创建 `whixp/lib/src/transport/tcp_transport.dart`
- [ ] 从 `Connection` 类提取 TCP 相关逻辑
- [ ] 实现 `TransportAdapter` 接口
- [ ] 保持与现有 `Connecta` 的兼容
- [ ] 验证现有功能不受影响

#### 1.1.3 XmppProtocol 接口 (Day 3)
- [ ] 创建 `whixp/lib/src/transport/xmpp_protocol.dart`
- [ ] 定义 `XmppProtocol` 抽象类
  - [ ] `formatStreamOpen({to, from, version})`
  - [ ] `formatStreamClose()`
  - [ ] `isStreamOpen(String data)`
  - [ ] `isStreamClose(String data)`
  - [ ] `parseStreamId(String data)`
- [ ] 实现 `TcpXmppProtocol` (使用 `<stream:stream>`)
- [ ] 实现 `WebSocketXmppProtocol` (使用 `<open>` RFC 7395)

#### 1.1.4 WebSocketTransport 实现 (Day 3-4)
- [ ] 创建 `whixp/lib/src/transport/websocket_transport.dart`
- [ ] 实现 `TransportAdapter` 接口
- [ ] 使用 `dart:io WebSocket.connect()`
- [ ] 设置 WebSocket subprotocol 为 `xmpp`
- [ ] 处理连接状态变化
- [ ] 处理数据接收和发送
- [ ] 错误处理和断线检测

#### 1.1.5 Whixp 集成 (Day 5)
- [ ] 修改 `whixp/lib/src/client.dart`
- [ ] 添加 `TransportType` 枚举 (`tcp` / `websocket`)
- [ ] 添加 `Whixp.websocket()` 构造函数
- [ ] 内部自动选择 `TransportAdapter` 和 `XmppProtocol`
- [ ] 修改 `Transport` 类注入适配器

#### 1.1.6 单元测试 (Day 6-7)
- [ ] `TransportAdapter` 接口测试
- [ ] `WebSocketTransport` 单元测试
- [ ] `XmppProtocol` 解析测试
- [ ] Mock 服务器连接测试
- [ ] 国内 → 海外 prod WSS 连接验收

#### 1.1.7 arise_edx 集成 (Day 7+)
- [ ] `ImConfig` 添加 `transportType` 字段
- [ ] `XmppConnection._createWhixp()` 条件判断
- [ ] 集成测试验收

### 1.2 协议验证框架
- [ ] 创建 Strophe.js 对比测试工具
- [ ] Stream 解析一致性验证
- [ ] Stanza 解析一致性验证
- [ ] 错误处理一致性验证
- [ ] 如发现差异，对比 Conversations 实现
- [ ] 生成协议一致性报告

### 1.3 插件健壮性检查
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
- [ ] 后台降级策略 (iOS/Android 差异) → 见 2.6

### 2.3 用户生命周期 ✅
- [x] 登录 → 建立 XMPP 连接 → `ConnectUseCase`
- [x] 登出 → 断开连接 + 清理数据 → `DisconnectUseCase`
- [x] 用户切换 → 数据隔离 + 状态重置 → `connectedJid` 参数
- [ ] Token 过期处理 → 需补充

### 2.4 网络生命周期 ✅
- [x] 网络状态监听 → `NetworkRestoredEvent`
- [x] 网络恢复 → 重连 + MAM 补齐 + 重发队列 → `ImLifecycleCoordinator`
- [ ] 网络断开 → 标记离线 + 暂停发送 → 需验证
- [ ] WiFi ↔ 蜂窝切换处理 → 需验证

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

### 3.1 数据库分离
- [ ] 设计 ImDatabase schema (消息/会话/成员)
- [ ] 设计 BusinessDatabase schema (班级/课程)
- [ ] 数据库迁移脚本
- [ ] 用户级数据隔离 (userId 分区)
- [ ] 登出数据清理策略

### 3.2 DataSource 抽象
- [ ] 定义 `MessageDataSource` 接口
- [ ] 定义 `ConversationDataSource` 接口
- [ ] 定义 `GroupAdminDataSource` 接口
- [ ] 实现 `XmppMessageDataSource`
- [ ] 实现 `XmppConversationDataSource`
- [ ] 实现 `XmppGroupAdminDataSource`
- [ ] (二期) 实现 `ApiMessageDataSource`
- [ ] (二期) 实现 `ApiConversationDataSource`
- [ ] (二期) 实现 `ApiGroupAdminDataSource`

### 3.3 缓存层
- [ ] 定义 `CachePolicy` 枚举 (persistent/session/volatile)
- [ ] 实现持久缓存 (群列表/班级/成员)
- [ ] 实现会话缓存 (当前聊天消息)
- [ ] 实现临时缓存 (在线状态 TTL)
- [ ] UI 意图驱动刷新机制
- [ ] 缓存统计 + 调试工具

### 3.4 协议处理器
- [ ] 重构 `MamSyncManager` (拆分 <500 行)
- [ ] 重构 `DataSyncCoordinator` (拆分 <500 行)
- [ ] 启动流程顺序化 (解决竞态)
- [ ] Carbons 处理优化
- [ ] 消息去重 (stanzaId/originId/时间窗口)

### 3.5 MAM 同步增强 ⭐ (基于 Conversations 分析)

> **参考**: `docs/architecture/ARCHITECTURE-IMPROVEMENTS.md`
> **来源**: Conversations 项目最佳实践

#### 3.5.1 MamReference 双锚点 (高优先级)
- [ ] 创建 `MamReference` 值对象
  - [ ] `timestamp: DateTime` (必须)
  - [ ] `stanzaId: String?` (可选)
  - [ ] `max(a, b)` 静态方法 (取更晚的锚点)
- [ ] 修改 `ConversationSyncMeta` 使用 `MamReference`
  - [ ] `mamReferenceCatchup` (Catchup 位置)
  - [ ] `mamReferenceAlways` (最新消息位置)
- [ ] 更新 `MamManager` 使用双锚点逻辑
  - [ ] 优先使用 stanzaId 查询
  - [ ] 降级到 timestamp 查询
- [ ] 添加单元测试

#### 3.5.2 MAM Catchup 上限 (高优先级)
- [ ] 在 `ImConfig` 添加配置项
  - [ ] `mamCatchupDays: int = 3`
  - [ ] `mamCatchupMaxMessages: int = 750`
- [ ] 修改 `MamManager.performCatchup()`
  - [ ] 检查时间上限 (超过 3 天不 catchup)
  - [ ] 检查消息数上限 (超过 750 条标记 hasMessagesLeftOnServer)
- [ ] 添加 UI 提示 "更多历史消息请点击加载"

#### 3.5.3 hasMessagesLeftOnServer (中优先级)
- [ ] `ConversationSyncMeta` 添加 `hasMessagesLeftOnServer: bool`
- [ ] 完成 MAM 页后更新状态
  - [ ] 达到上限 → `true`
  - [ ] 收到空页 → `false`
- [ ] UI 层读取状态决定是否显示 "加载更多"
- [ ] 添加单元测试

### 3.6 MUC 能力缓存 (中优先级)

> **场景**: 避免每次加入群时重复发送 disco#info

- [ ] 创建 `MucCapabilities` 实体
  - [ ] `roomJid: String`
  - [ ] `features: Set<String>` (mam, members-only 等)
  - [ ] `fetchedAt: DateTime`
  - [ ] `isExpired()` 方法 (TTL 24 小时)
- [ ] 数据库持久化 `muc_capabilities` 表
- [ ] 修改 `MucManager.joinRoom()`
  - [ ] 先查缓存 → 命中且未过期则跳过 disco
  - [ ] 未命中或过期 → 发送 disco → 更新缓存
- [ ] 添加缓存命中率统计 (调试用)

### 3.7 会话归档 (中优先级)

> **场景**: 用户可隐藏不需要的会话但保留历史

- [ ] `Conversation` 添加 `status` 字段
  - [ ] `ConversationStatus.active` (默认)
  - [ ] `ConversationStatus.archived`
  - [ ] `ConversationStatus.deleted` (可选)
- [ ] 数据库添加 `status` 列 + 索引
- [ ] 会话列表默认过滤 `status = active`
- [ ] 提供 "归档会话" 入口查看已归档
- [ ] 收到新消息时自动恢复为 `active`
- [ ] 添加 UseCase
  - [ ] `ArchiveConversationUseCase`
  - [ ] `UnarchiveConversationUseCase`
  - [ ] `GetArchivedConversationsUseCase`

---

## Phase 4: Business Layer (Layer 4)

### 4.1 UseCase 补全 (继承 im-refactoring)
- [ ] 会话管理 UseCase (6个)
- [ ] 同步管理 UseCase (8个)
- [ ] 媒体上传 UseCase (6个)
- [ ] 连接管理 UseCase (4个)
- [ ] 通知管理 UseCase (4个)
- [ ] 用户信息 UseCase (4个)

### 4.2 统一错误处理
- [ ] 定义 `Result<T, E>` 类型
- [ ] 定义 IM 错误码枚举
- [ ] UseCase 全部返回 `Result<T>`
- [ ] Provider 统一错误展示

### 4.3 消息发送流水线
- [ ] 消息创建 → 入库 (乐观更新)
- [ ] 发送队列管理
- [ ] 发送状态追踪 (sending → sent → delivered → read)
- [ ] 失败重试机制
- [ ] 断网排队 + 恢复发送

### 4.4 多业务协同
- [ ] 拆分 Coordinator 职责
- [ ] Manager 注册表 (类型安全)
- [ ] 减少 EventBus 广播
- [ ] 直接调用替代事件

---

## Phase 5: UI Layer (Layer 5)

### 5.1 性能优化 (继承 optimize-im-list-performance)
- [x] MessageStyles 样式缓存
- [x] ShaderWarmupWidget 预编译
- [x] cacheExtent 配置
- [ ] RepaintBoundary 隔离 (可选)
- [ ] 消息 Stream 节流 (可选)

### 5.2 乐观更新
- [ ] 发送消息立即显示 (不等网络)
- [ ] 操作立即响应 + 后台同步
- [ ] 冲突解决策略

### 5.3 状态可见性
- [ ] ImConnectionBanner 完善
- [ ] 同步进度提示
- [ ] 未完成功能 Toast + TODO

### 5.4 可配置性
- [ ] ImConfig 扩展 (动态开关)
- [ ] Feature Flags 集成
- [ ] 调试工具入口

---

## Phase 6: 测试

### 6.1 单元测试
- [ ] Layer 1: Transport 测试
- [ ] Layer 2: Lifecycle 测试
- [ ] Layer 3: DataSource 测试
- [ ] Layer 4: UseCase 测试
- [ ] 覆盖率 >90%

### 6.2 集成测试
- [ ] 登录 → 同步 → 发消息 → 登出
- [ ] 断网 → 排队 → 恢复 → 补发
- [ ] 前后台切换 → 重连 → 补齐

### 6.3 手工测试
- [ ] 关键场景清单
- [ ] 回归测试通过

---

## Phase 7: 文档 + 归档

### 7.1 文档
- [ ] 架构文档更新 (docs/knowledge/architecture/)
- [ ] 模块文档更新 (docs/knowledge/modules/im/)
- [ ] 迁移指南

### 7.2 归档
- [ ] 归档 im-refactoring
- [ ] 归档 im-lifecycle
- [ ] 归档 im-connectivity
- [ ] 归档 refactor-im-messaging
- [ ] 归档 optimize-im-list-performance
- [ ] 归档 add-whixp-websocket

---

## 进度统计

| Phase | 总数 | 完成 | 进度 | 备注 |
|-------|------|------|------|------|
| Phase 1.1 (WebSocket) | 30 | 0 | 0% | ⭐ P0 关键路径 (whixp) |
| Phase 1.2-1.3 (验证) | 11 | 0 | 0% | 可并行 |
| Phase 2 (Lifecycle) | 16 | 0 | 0% | ✅ 可并行 (传输无关) |
| Phase 3 (Data) | 43 | 0 | 0% | ✅ 可并行，含 MAM 增强 ⭐ |
| Phase 4 (Business) | 17 | 0 | 0% | 依赖 P3 完成 |
| Phase 5 (UI) | 12 | 3 | 25% | 可并行 |
| Phase 6 (Test) | 9 | 0 | 0% | 最后阶段 |
| Phase 7 (Doc) | 9 | 0 | 0% | 最后阶段 |
| **Total** | **147** | **3** | **2%** | |

---

## Dependencies

| 依赖项 | 负责方 | 状态 | 阻塞 |
|--------|--------|------|------|
| Community API 定义 | 后端 | 待开发 | Phase 3.2 (二期) |
| 群消息起点 API | 后端 | 待开发 | im-community |
| 公告群配置 | 后端 | 待开发 | im-community |
