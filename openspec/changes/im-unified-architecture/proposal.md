# Proposal: IM 统一架构重构

> **Change ID**: im-unified-architecture
> **Status**: In Progress (核心完成)
> **Created**: 2025-01-03
> **Updated**: 2026-01-10
> **Priority**: P0 (架构基础)
> **Scope**: 跨层重构
>
> **进度统计** (2026-01-11):
> - 任务完成: 165/230 (71.7%)
> - 核心功能: ✅ Phase 1-6 基本完成
> - Phase 7.2: ✅ 6个旧spec已归档 (2025-01-03)
> - 剩余任务: Phase 7.1 文档、Phase 8 技术债务清理

## Summary

统一整合 IM 相关的所有变更（im-refactoring, im-lifecycle, im-connectivity, refactor-im-messaging, optimize-im-list-performance），建立清晰的 5 层架构，为 Community API 和 WebSocket 支持提供基础。

## Motivation

### 当前问题

1. **任务分散**: 6+ 个 IM 相关 spec，共 300+ 任务，依赖关系复杂
2. **架构不清**: 层级职责混乱，Presentation 层泄漏 Data 层逻辑
3. **扩展受阻**: 无法优雅支持 Community API 和 WebSocket 双协议
4. **体验问题**: 断网闪烁、消息丢失、重连卡顿等用户痛点

### 整合范围

| 原 Spec | 进度 | 归入层级 |
|---------|------|----------|
| im-refactoring | 108/136 | Layer 3-4 |
| im-lifecycle | 0/31 | Layer 2 |
| im-connectivity | 0/31 | Layer 2 |
| refactor-im-messaging | 14/88 | Layer 3-4 |
| optimize-im-list-performance | 15/18 | Layer 5 |
| add-whixp-websocket | 0/? | Layer 1 |

## 5 层架构

```
┌─────────────────────────────────────────────────────────────────────────┐
│ Layer 5: UI Layer                                                        │
│ ┌─────────────────────────────────────────────────────────────────────┐ │
│ │ 性能优化: MessageStyles 缓存 | ShaderWarmup | cacheExtent           │ │
│ │ 用户体验: 乐观更新 | 状态 Banner | 无闪烁操作                        │ │
│ │ 可配置性: Feature Flags | 未完成功能 Toast + TODO                   │ │
│ └─────────────────────────────────────────────────────────────────────┘ │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 4: Business Layer (UseCase + Coordinator)                          │
│ ┌─────────────────────────────────────────────────────────────────────┐ │
│ │ UseCase 编排: 消息发送流水线 | 同步协调 | 多业务协同                 │ │
│ │ Result<T> 统一错误处理 | 操作队列 | 重试机制                         │ │
│ │ 配置中心: ImConfig | 动态开关 | 调试工具                            │ │
│ └─────────────────────────────────────────────────────────────────────┘ │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 3: Data Layer (Repository + DataSource + Cache)                    │
│ ┌─────────────────────────────────────────────────────────────────────┐ │
│ │ 数据源抽象:                                                          │ │
│ │   ├── MessageDataSource (XMPP/API)                                   │ │
│ │   ├── ConversationDataSource (XMPP/API)                              │ │
│ │   └── GroupAdminDataSource (XMPP/API)                                │ │
│ │                                                                       │ │
│ │ 数据库分离:                                                          │ │
│ │   ├── ImDatabase (消息/会话/成员) ─ 用户级隔离                       │ │
│ │   └── BusinessDatabase (班级/课程) ─ 可共享                          │ │
│ │                                                                       │ │
│ │ 缓存层:                                                              │ │
│ │   ├── 持久缓存: 群列表/班级/成员 (UI 意图驱动刷新)                   │ │
│ │   └── 内存缓存: 消息/状态 (LRU + TTL)                                │ │
│ │                                                                       │ │
│ │ 协议处理: MAM | Carbons | MUC | Roster | Presence | ChatState        │ │
│ └─────────────────────────────────────────────────────────────────────┘ │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 2: Lifecycle Layer (Connection + State Machine)                    │
│ ┌─────────────────────────────────────────────────────────────────────┐ │
│ │ 应用生命周期:                                                        │ │
│ │   ├── 前台 → 全速连接 + 实时推送                                     │ │
│ │   ├── 后台 → 降级保活 + 静默同步                                     │ │
│ │   └── 恢复 → 快速重连 + MAM 补齐                                     │ │
│ │                                                                       │ │
│ │ 用户生命周期:                                                        │ │
│ │   ├── 登录 → 建立连接 + 初始化数据                                   │ │
│ │   ├── 登出 → 断开连接 + 清理 IM 数据                                 │ │
│ │   └── 切换 → 数据隔离 + 状态重置                                     │ │
│ │                                                                       │ │
│ │ 连接生命周期:                                                        │ │
│ │   ├── 状态机: Disconnected → Connecting → Connected → Reconnecting   │ │
│ │   ├── 重连策略: 指数退避 + 最大重试 + 用户可触发                     │ │
│ │   └── 网络切换: WiFi ↔ 蜂窝无感切换                                  │ │
│ └─────────────────────────────────────────────────────────────────────┘ │
├─────────────────────────────────────────────────────────────────────────┤
│ Layer 1: Transport Layer (whixp)                                         │
│ ┌─────────────────────────────────────────────────────────────────────┐ │
│ │ 传输抽象:                                                            │ │
│ │   ├── TransportAdapter 接口                                          │ │
│ │   ├── TcpTransport (现有 Connecta)                                   │ │
│ │   └── WebSocketTransport (新增 RFC 7395)                             │ │
│ │                                                                       │ │
│ │ 协议验证:                                                            │ │
│ │   ├── 对比 Strophe.js 解析结果                                       │ │
│ │   ├── 对比 Conversations 行为                                        │ │
│ │   └── 自动化一致性测试                                               │ │
│ │                                                                       │ │
│ │ 插件体系: 30+ XEP 支持 (MAM/MUC/Carbons/Roster/...)                  │ │
│ └─────────────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────────────┘
```

## 核心设计原则

### 1. 乐观更新 (Optimistic Update)

```dart
// ❌ 错误: 等待网络响应
Future<void> sendMessage(String body) async {
  final response = await xmppClient.send(message);  // 阻塞 UI
  await repository.save(response);
}

// ✅ 正确: 先入库再发送
Future<void> sendMessage(String body) async {
  // 1. 立即入库 (status: sending)
  final message = ImMessage(body: body, status: MessageStatus.sending);
  await repository.save(message);  // UI 立即看到消息

  // 2. 后台发送
  _sendQueue.add(message);  // 队列处理，支持断网恢复
}
```

### 2. 状态可见性 (Status Visibility)

```dart
// 连接状态 Banner (非 Toast)
ImConnectionBanner(
  state: connectionState,  // connecting/connected/reconnecting/disconnected
  syncProgress: syncState, // syncing/synced/error
)

// 未完成功能提示
@Deprecated('TODO: 待实现群公告功能')
void showAnnouncement() {
  showToast('功能开发中，敬请期待');
  // TODO: [im-community] 群公告功能
}
```

### 3. 线程安全 (Thread Safety)

```dart
// 重操作隔离到 Isolate
final messages = await compute(MessageMapper.toDomainList, driftMessages);

// 对象复用
static final Map<int, TextStyle> _styleCache = {};  // 样式缓存
static final Map<String, ImMessage> _messageCache = {};  // 消息缓存

// 生命周期绑定
class ChatSession with WidgetsBindingObserver {
  @override
  void dispose() {
    _subscription?.cancel();
    _cache.clear();
    super.dispose();
  }
}
```

### 4. 数据源抽象 (DataSource Abstraction)

```dart
/// 数据源接口 - XMPP 和 API 统一
abstract class GroupAdminDataSource {
  Future<List<GroupMember>> getMembers(String groupId);
  Future<void> setAffiliation(String groupId, String userJid, Affiliation affiliation);
  Future<void> kick(String groupId, String userJid);
}

/// XMPP 实现 (一期)
class XmppGroupAdminDataSource implements GroupAdminDataSource {
  final MucManager _mucManager;
  // 通过 XMPP 协议操作
}

/// API 实现 (二期 - Community)
class ApiGroupAdminDataSource implements GroupAdminDataSource {
  final ImApiClient _apiClient;
  // 通过业务 API 操作
}

/// UseCase 自动切换
class SetAffiliationUseCase {
  final GroupAdminDataSource _dataSource;  // 注入时决定
}
```

### 5. 缓存策略 (Cache Strategy)

```dart
/// 缓存分级
enum CachePolicy {
  /// 持久缓存 - 群列表、班级、成员 (UI 意图驱动刷新)
  persistent,

  /// 会话缓存 - 当前聊天消息 (页面生命周期)
  session,

  /// 临时缓存 - 在线状态 (TTL 过期)
  volatile,
}

/// UI 意图驱动刷新
class GroupListPage {
  Future<void> onRefresh() async {
    // 用户主动下拉 → 强制刷新
    await groupRepository.forceRefresh();
  }

  Future<void> onInit() async {
    // 首次加载 → 使用缓存，后台静默更新
    await groupRepository.getWithCache(maxAge: Duration(hours: 1));
  }
}
```

## 实施阶段

### Phase 1: 基础层 (Layer 1-2) - 2 周

| 任务 | 来源 | 优先级 |
|------|------|--------|
| whixp WebSocket 支持 | add-whixp-websocket | P0 |
| 协议验证框架 (Strophe 对比) | 新增 | P0 |
| 连接状态机重构 | im-connectivity | P0 |
| 应用生命周期集成 | im-lifecycle | P0 |
| 用户生命周期集成 | im-lifecycle | P0 |

### Phase 2: 数据层 (Layer 3) - 2 周

| 任务 | 来源 | 优先级 |
|------|------|--------|
| 数据库分离 (IM/Business) | im-refactoring | P0 |
| DataSource 接口定义 | im-refactoring | P0 |
| 缓存层实现 | 新增 | P0 |
| 协议处理器重构 | refactor-im-messaging | P1 |

### Phase 3: 业务层 (Layer 4) - 2 周

| 任务 | 来源 | 优先级 |
|------|------|--------|
| UseCase 补全 (32个) | im-refactoring | P0 |
| Result<T> 错误处理 | im-refactoring | P0 |
| 消息发送流水线 | refactor-im-messaging | P0 |
| 操作队列 + 重试 | refactor-im-messaging | P1 |

### Phase 4: UI 层 (Layer 5) - 1 周

| 任务 | 来源 | 优先级 |
|------|------|--------|
| 性能优化收尾 | optimize-im-list-performance | P0 |
| 乐观更新改造 | 新增 | P0 |
| 状态 Banner 完善 | im-connectivity | P1 |
| Feature Flags 集成 | 新增 | P1 |

### Phase 5: 测试 + 文档 - 1 周

| 任务 | 优先级 |
|------|--------|
| 单元测试覆盖率 >90% | P0 |
| 集成测试关键路径 | P0 |
| 架构文档更新 | P1 |
| 迁移指南 | P1 |

## 验收标准

| 指标 | 目标 |
|------|------|
| 单元测试覆盖率 | >90% |
| 消息发送成功率 | >99.9% |
| 断网恢复时间 | <3s |
| 列表滚动帧率 | 60fps |
| 冷启动同步时间 | <5s |
| 内存占用 (100条消息) | <50MB |

## 与其他 Change 的关系

```
im-unified-architecture (本 Spec)
    │
    ├── 合并 ──→ im-refactoring (归档)
    ├── 合并 ──→ im-lifecycle (归档)
    ├── 合并 ──→ im-connectivity (归档)
    ├── 合并 ──→ refactor-im-messaging (归档)
    ├── 合并 ──→ optimize-im-list-performance (归档)
    ├── 合并 ──→ add-whixp-websocket (归档)
    │
    ├── 支撑 ──→ im-community (后续)
    ├── 支撑 ──→ im-discovery (后续)
    └── 支撑 ──→ im-enhancement (后续)
```

## Owner

- **负责人**: Daniel (前端)
- **协作**: whixp 维护者
