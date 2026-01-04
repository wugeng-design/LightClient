# MAM 逻辑分析报告

> 生成日期: 2026-01-03
> 分析范围: MAM 同步在不同用户场景下的行为
> 代码版本: 合并 MamManager + MamSyncManager 后

---

## 1. 执行摘要

### 1.1 分析目的

验证 MAM (Message Archive Management) 逻辑在以下 6 个场景中的正确性：

1. 第一次登录
2. 后台/前台切换
3. 登出再登录
4. 长时间未登录
5. 登录后立即后台
6. 登录后 2 秒后后台

### 1.2 总体结论

| 优先级 | 问题数量 | 风险等级 |
|--------|----------|----------|
| P0 (严重) | 3 | 高 - 可能导致消息遗漏 |
| P1 (重要) | 3 | 中 - 影响用户体验 |
| P2 (一般) | 2 | 低 - 边缘情况 |

---

## 2. 架构概览

### 2.1 核心组件关系

```
┌─────────────────────────────────────────────────────────────────┐
│                    ImLifecycleCoordinator                        │
│                                                                   │
│  • 监听 ConnectionStateChanged 事件                              │
│  • connected → _triggerDataSync()                                │
│  • disconnected → _stopDataSync()                                │
└───────────────────────────────┬───────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│                    DataSyncOrchestrator                          │
│                                                                   │
│  Phase 1: 首屏 MAM (置顶 + 最近 10 条会话)                        │
│  Phase 2: Roster + Bookmarks 并行                                │
│  Phase 3: 新会话 MAM                                             │
│  Phase 4: 后台任务 → _mamManager.startFullSync()                 │
└───────────────────────────────┬───────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│                         MamManager                               │
│                                                                   │
│  ┌─────────────────────┐    ┌─────────────────────┐             │
│  │   MamTaskExecutor   │    │   MamGapDetector    │             │
│  │                     │    │                     │             │
│  │ • 执行同步任务       │    │ • 检测消息空洞       │             │
│  │ • 正向/反向分页      │    │ • 创建修复任务       │             │
│  │ • 网络中断恢复       │    │ • 事件驱动模式       │             │
│  └─────────────────────┘    └─────────────────────┘             │
└─────────────────────────────────────────────────────────────────┘
```

### 2.2 关键文件

| 文件 | 行数 | 职责 |
|------|------|------|
| `mam_manager.dart` | 912 | MAM 统一入口，组合 Executor + Detector |
| `mam_task_executor.dart` | 517 | 执行 MAM 分页查询，处理任务状态 |
| `mam_gap_detector.dart` | 548 | 检测消息空洞，创建补全任务 |
| `data_sync_orchestrator.dart` | 629 | 4 阶段同步编排 |
| `im_lifecycle_coordinator.dart` | 241 | 连接状态监听，生命周期管理 |

---

## 3. 场景分析

### 3.1 场景 1: 第一次登录

#### 执行流程

```
ConnectionStateChanged(connected)
        │
        ▼
ImLifecycleCoordinator._onConnected()
        │
        ├─→ initializeStreamBridge()
        │
        ▼
DataSyncOrchestrator.startSync()
        │
        ├─→ Phase 1: 首屏 MAM
        │   └─ fetchForConversations(firstScreenJids, priority=true)
        │       └─ 无历史会话 → 跳过
        │
        ├─→ Phase 2: Roster + Bookmarks
        │   ├─ _rosterManager.syncRoster()
        │   ├─ _mucManager.syncBookmarks()
        │   └─ _classSyncManager.discoverAndSyncClasses()
        │
        ├─→ Phase 3: 新会话 MAM
        │   └─ fetchForConversations(allNewJids, priority=false)
        │       └─ 请求 MAM（反向分页，beforeId=''）
        │
        └─→ Phase 4: 后台任务
            └─ _mamManager.startFullSync()
                ├─ _initializeSyncMeta()
                ├─ _createTimeSliceTasks()
                └─ _taskExecutor.executeTasks()
```

#### 状态: ✅ 正常

首次登录无历史消息，MAM 反向分页从服务器最新消息开始拉取，符合预期。

---

### 3.2 场景 2: 后台/前台切换

#### 执行流程

```
App 进入后台
    │
    └─→ (无 MAM 相关操作，保持 XMPP 连接)

App 恢复前台 (>30秒)
    │
    ▼
AppLifecycleObserver.didChangeAppLifecycleState()
    │
    └─→ EventBus.emit(AppResumedEvent())
            │
            ▼
    MamGapDetector._subscribeToEvents() 监听 (当前未订阅!)
            │
            ▼
    MamManager.onAppResumed()
            │
            └─→ MamGapDetector.checkForGaps()
```

#### 问题发现

**🔴 P0-1: MUC 房间跳过 Gap Detection**

```dart
// mam_gap_detector.dart:414-419
Future<bool> _checkConversationGap(String conversationBareJid) async {
  // 跳过 MUC 房间的 MAM Metadata 查询
  if (JidHelper.isGroupJid(conversationBareJid)) {
    return false;  // ← 群聊永远返回 false，无法检测空洞
  }
  // ...
}
```

**影响**: 群聊消息在后台期间如果有遗漏，无法自动检测和补全。

**建议修复**:
```dart
if (JidHelper.isGroupJid(conversationBareJid)) {
  // 群聊使用时间对比策略而非 MAM Metadata
  return await _checkMucGapByTime(conversationBareJid);
}
```

---

**🔴 P0-2: onAppResumed() 无并发保护**

```dart
// mam_gap_detector.dart:235-238
Future<void> onAppResumed() async {
  imLog('🔍 应用切到前台，检查消息空洞...', tag: _tag);
  await checkForGaps();  // ← 直接调用，无防护
}
```

而 `checkForGaps()` 虽有 `_isCheckingGaps` 标志，但在快速切换前后台时可能产生竞态。

**建议修复**: 在 `onAppResumed()` 中添加状态检查：
```dart
Future<void> onAppResumed() async {
  if (_isCheckingGaps || _isSyncRunning()) return;
  // ...
}
```

---

### 3.3 场景 3: 登出再登录

#### 执行流程

```
ConnectionNotifier.disconnect()
        │
        └─→ EventBus.emit(ConnectionStateChanged(disconnected))
                │
                ▼
ImLifecycleCoordinator._onDisconnected()
        │
        ├─→ _retryMessagesTimer?.cancel()
        │
        └─→ await _stopDataSync()  // 异步等待
                │
                ▼
DataSyncOrchestrator.stopSync()
        │
        ├─→ _currentToken?.cancel()
        ├─→ await _backgroundSyncFuture (无超时!)
        ├─→ _rosterManager.resetSyncState()
        ├─→ _mucManager.resetSyncState()
        └─→ _mamManager.stopFullSync()
                │
                └─→ _isRunning = false
                └─→ _gapDetector.stopGapDetection()
```

#### 问题发现

**🔴 P0-3: stopDataSync() 无超时保护**

```dart
// data_sync_orchestrator.dart:233-240
final bgFuture = _backgroundSyncFuture;
if (bgFuture != null) {
  imLog('   等待后台任务完成...', tag: _tag);
  try {
    await bgFuture;  // ← 无超时，可能永久阻塞
  } catch (e) {
    imLogWarn('   后台任务已中断: $e', tag: _tag);
  }
}
```

**影响**: 如果后台任务卡住（如网络超时未处理），断开连接操作会永久等待。

**建议修复**:
```dart
await bgFuture.timeout(
  const Duration(seconds: 10),
  onTimeout: () {
    imLogWarn('后台任务等待超时，强制停止', tag: _tag);
  },
);
```

---

### 3.4 场景 4: 长时间未登录

#### 执行流程（假设离线 30 天）

```
ConnectionStateChanged(connected)
        │
        ▼
DataSyncOrchestrator.startSync()
        │
        └─→ Phase 4: _mamManager.startFullSync()
                │
                ▼
_createTimeSliceTasks()
        │
        ├─→ 计算离线天数: 30 天
        │
        ├─→ 超过 mamCatchupDays (7天) → 分段同步
        │
        └─→ _createSegmentedTasks()
                │
                ├─→ 创建 5 个任务:
                │   Task 1: Day 0-7
                │   Task 2: Day 7-14
                │   Task 3: Day 14-21
                │   Task 4: Day 21-28
                │   Task 5: Day 28-30
                │
                └─→ _syncMetaDao.startSegmentedSync(
                        rangeStart: Day 0,
                        rangeEnd: Day 7  // ← 只记录第一段
                    )
```

#### 问题发现

**🟡 P1-1: 分段同步 rangeEnd 计算问题**

```dart
// mam_manager.dart:800-804
await _syncMetaDao.startSegmentedSync(
  conversationBareJid,
  rangeStart: rangeStart,
  rangeEnd: rangeStart.add(segmentDuration),  // ← 固定为第一段结束时间
);
```

**影响**: SyncMeta 中记录的 `rangeEnd` 不是实际的最终目标时间，中断后恢复可能丢失后续段的进度信息。

**建议修复**:
```dart
await _syncMetaDao.startSegmentedSync(
  conversationBareJid,
  rangeStart: rangeStart,
  rangeEnd: rangeEnd,  // 使用实际的最终目标时间
);
```

---

### 3.5 场景 5: 登录后立即后台

#### 执行流程

```
ConnectionStateChanged(connected)
        │
        ▼
DataSyncOrchestrator.startSync() 开始
        │
        ├─→ Phase 1: 首屏 MAM (异步执行中)
        │
        ▼
App 立即进入后台 (< 1秒)
        │
        ├─→ 同步任务继续执行（不受后台影响）
        │
        └─→ iOS: 可能被系统暂停
            Android: 通常继续执行
```

#### 问题发现

**🟡 P1-2: 短时后台无 Gap Detection 触发**

```dart
// 当前设计：只有 >30秒 的后台才触发 Gap Detection
// 但如果在后台 1-30 秒期间有新消息，可能遗漏

// AppLifecycleObserver 通常只在 >30s 后台后才发送 AppResumedEvent
```

**影响**: 短时间后台切换可能遗漏少量实时消息，需依赖 SM (XEP-0198) 或下次全量同步补全。

**建议**: 考虑在 `onAppResumed()` 中检查后台时长，决定是否执行 Gap Detection。

---

### 3.6 场景 6: 登录后 2 秒后后台

#### 执行流程

```
t=0s: ConnectionStateChanged(connected)
        │
        ▼
t=0s: DataSyncOrchestrator.startSync()
        │
        ├─→ Phase 1: 首屏 MAM 开始
        │
t=2s: App 进入后台
        │
        ├─→ 同步任务继续执行
        │   (iOS 约有 30s 后台执行时间)
        │
t=32s: iOS 暂停应用
        │
        └─→ 如果 Phase 1-3 未完成 → CancellationToken 不会自动触发
```

#### 问题发现

**🟡 P1-3: 后台暂停无优雅处理**

当 iOS 暂停应用时：
1. XMPP 连接会断开
2. `ConnectionStateChanged(disconnected)` 会触发
3. 但已在执行中的 MAM 请求可能超时失败

**建议**: 在 `MamTaskExecutor` 中增加对 "应用即将进入后台" 的监听，主动保存进度。

---

## 4. 问题汇总

### 4.1 P0 (严重) - 需立即修复

| # | 问题 | 位置 | 影响 |
|---|------|------|------|
| P0-1 | MUC 房间跳过 Gap Detection | `mam_gap_detector.dart:414-419` | 群聊消息遗漏无法自动补全 |
| P0-2 | onAppResumed() 竞态条件 | `mam_gap_detector.dart:235-238` | 快速切换可能并发执行 |
| P0-3 | stopDataSync() 无超时 | `data_sync_orchestrator.dart:233-240` | 断开连接可能永久阻塞 |

### 4.2 P1 (重要) - 本周修复

| # | 问题 | 位置 | 影响 |
|---|------|------|------|
| P1-1 | 分段同步 rangeEnd 错误 | `mam_manager.dart:800-804` | 中断恢复可能丢失进度 |
| P1-2 | 短时后台无 Gap Detection | 设计层面 | 短期遗漏依赖其他机制补全 |
| P1-3 | 后台暂停无优雅处理 | `mam_task_executor.dart` | iOS 后台任务可能失败 |

### 4.3 P2 (一般) - 下次迭代

| # | 问题 | 位置 | 影响 |
|---|------|------|------|
| P2-1 | 重复 MAM 请求可能 | `mam_manager.dart:_fetchChatMam()` | 性能浪费 |
| P2-2 | 网络恢复与 Gap Detection 冲突 | `mam_manager.dart:_onNetworkRestored()` | 可能重复创建任务 |

---

## 5. 修复建议

### 5.1 P0-1: MUC Gap Detection

```dart
// mam_gap_detector.dart

Future<bool> _checkConversationGap(String conversationBareJid) async {
  if (JidHelper.isGroupJid(conversationBareJid)) {
    // 群聊使用时间对比策略
    return await _checkMucGapByTime(conversationBareJid);
  }
  // ... 原有单聊逻辑
}

/// 基于时间对比检测群聊空洞
Future<bool> _checkMucGapByTime(String roomBareJid) async {
  final meta = await _syncMetaDao.get(roomBareJid);
  if (meta?.lastSyncedUntil == null) return false;

  final now = DateTime.now().toUtc();
  final gap = now.difference(meta!.lastSyncedUntil!);

  // 如果最后同步时间超过 1 分钟，认为可能有空洞
  if (gap.inMinutes > 1) {
    await _createGapFillTask(roomBareJid, now);
    return true;
  }
  return false;
}
```

### 5.2 P0-3: 添加超时保护

```dart
// data_sync_orchestrator.dart

Future<void> stopSync() async {
  // ...
  final bgFuture = _backgroundSyncFuture;
  if (bgFuture != null) {
    imLog('   等待后台任务完成...', tag: _tag);
    try {
      await bgFuture.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          imLogWarn('后台任务等待超时，强制停止', tag: _tag);
        },
      );
    } catch (e) {
      imLogWarn('   后台任务已中断: $e', tag: _tag);
    }
  }
  // ...
}
```

### 5.3 P0-2: 并发保护

```dart
// mam_gap_detector.dart

Future<void> onAppResumed() async {
  // 添加前置检查
  if (_isCheckingGaps) {
    imLog('🔍 Gap Detection 已在进行中，跳过', tag: _tag);
    return;
  }
  if (_isSyncRunning()) {
    imLog('🔍 同步进行中，跳过 Gap Detection', tag: _tag);
    return;
  }

  imLog('🔍 应用切到前台，检查消息空洞...', tag: _tag);
  await checkForGaps();
}
```

---

## 6. 测试验证清单

### 6.1 场景测试

- [ ] 新用户首次登录，验证 MAM 反向分页正常
- [ ] 后台 30 秒后恢复，验证 Gap Detection 触发
- [ ] 登出后立即登录，验证同步正常重启
- [ ] 离线 7 天后登录，验证分段同步
- [ ] 离线 30 天后登录，验证分段任务数量
- [ ] 登录后立即后台，验证同步不中断
- [ ] 登录后 2 秒后台，验证进度保存

### 6.2 边界条件测试

- [ ] 网络断开时进行 MAM 请求，验证暂停恢复
- [ ] 快速连续切换前后台，验证无并发冲突
- [ ] 群聊消息在后台期间到达，验证补全

---

## 7. 附录

### 7.1 关键配置项 (ImConfig)

```dart
mamInitialSyncLimit: 50      // 首次同步每个会话拉取数
mamBatchConcurrency: 5       // 批量 MAM 并发数
mamBatchDelayMs: 200         // 批次间延迟
mamPageSize: 50              // 分页大小
mamTimeoutSeconds: 30        // MAM 请求超时
mamCatchupDays: 7            // 分段同步阈值
mamCatchupMaxMessages: 1000  // 单次同步最大消息数
mamMetadataTimeoutMs: 5000   // Metadata 查询超时
```

### 7.2 相关 XEP 协议

- **XEP-0313 (MAM)**: 消息归档管理
- **XEP-0198 (SM)**: 流管理，确保实时消息送达
- **XEP-0199 (Ping)**: 心跳检测连接状态

---

**报告生成**: Claude Code
**版本**: v1.0
