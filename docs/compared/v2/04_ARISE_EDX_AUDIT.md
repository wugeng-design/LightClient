# arise_edx 核心流程审计报告

> 基于 Conversations 设计决策对 arise_edx + whixp 的实现验证

**状态**: 完成 | **最后更新**: 2026-01-01

---

## 1. 审计范围

基于 `03_CONVERSATIONS_DESIGN_DECISIONS.md` 中的验证清单，对以下核心流程进行审计：

| 领域 | 审计内容 | 状态 |
|------|---------|------|
| 消息发送 | 乐观更新、状态机、重发 | ✅ 完成 |
| 消息接收 | 类型处理、去重 | ✅ 完成 |
| MAM 同步 | Gap Detection、分段同步 | ✅ 完成 |
| SM 队列 | 未确认消息管理 | ✅ 完成 |

---

## 2. 消息发送审计

### 2.1 流程追踪

```
UI
 ↓
SendMessageUseCase.execute()
 ↓ 生成 messageId, 构建 ImMessage
MessageRepository.sendMessage()
 ↓
SendCoordinator.sendMessage()
 ↓
MessageSender.send()
 ↓
 ├── 1. PersistenceQueue.enqueue(SaveMessage) ← 乐观更新
 ├── 2. 检查连接可用性
 ├── 3. MessageSerializer.serializeMessage()
 ├── 4. _sendWithTimeout(stanza)
 └── 5. 更新状态 (sent/failed)
```

### 2.2 与 Conversations 对比

| 特性 | Conversations | arise_edx | 状态 |
|------|---------------|-----------|------|
| **乐观更新** | 先写 DB (STATUS_UNSEND) | 先写 DB (sending) | ✅ 一致 |
| **状态机** | 8 种状态 | 5 种状态 | ✅ 够用 |
| **连接检查** | 发送前检查 | `_checkConnectionAvailable()` | ✅ 一致 |
| **超时处理** | 有 | `_sendWithTimeout()` + 配置 | ✅ 一致 |
| **重发机制** | 有 | `MessageSender.resend()` | ✅ 一致 |
| **失败通知** | Guardian 触发重连 | `_notifySendFailure` 回调 | ✅ 一致 |

### 2.3 发现的亮点

1. **MessageJourney 链路追踪**
   ```dart
   final journey = MessageJourney.send(messageId: message.id);
   journey.step('persist_sending');
   journey.step('check_connection');
   journey.step('serialize');
   journey.step('send_xmpp');
   journey.arrive(); // 或 journey.crash(e, stack);
   ```
   - 比 Conversations 更好的调试能力

2. **Metrics 埋点**
   ```dart
   final watch = _metrics?.startOperation('outbound_message');
   _metrics!.endOperation('outbound_message', watch, bytes: message.body.length);
   ```

### 2.4 待验证项

- [ ] SM 队列是否正确记录发送的 stanza（在 whixp 层）

---

## 3. 消息接收审计

### 3.1 流程追踪

```
whixp 收到 XML
 ↓
MessageParser.parse() → ParsedMessage
 ↓
ProcessorRegistry.dispatch()
 ↓
MessageProcessor.process()
 ↓
 ├── isError → MessageProcessingError
 ├── isReceipt → MessageStatusUpdated + UpdateMessageStatus
 ├── isMarker → ChatMarkerReceived
 ├── isRetraction → MessageRetracted + RetractMessage
 ├── isChatStateOnly → ChatStateChanged
 ├── isMucInvitation → GroupInvitationReceived
 ├── isSubjectOnly → UpdateGroupSubject
 ├── isCorrection → MessageEdited + UpdateMessageContent
 └── 普通消息 → MessageReceived + SaveMessageWithUnread
```

### 3.2 与 Conversations 对比

| 特性 | Conversations | arise_edx | 状态 |
|------|---------------|-----------|------|
| **回执处理** | ✅ | ReceiptRequested 事件 | ✅ 一致 |
| **标记处理** | ✅ | ChatMarkerReceived 事件 | ✅ 一致 |
| **撤回处理** | ✅ | RetractMessage action | ✅ 一致 |
| **编辑处理** | ✅ | UpdateMessageContent action | ✅ 一致 |
| **stanzaId 记录** | ✅ | RecordOnlineStanzaId action | ✅ 一致 |
| **未读计数** | 原子更新 | SaveMessageWithUnread 原子操作 | ✅ 一致 |

### 3.3 去重机制对比

| 层级 | Conversations | arise_edx | 状态 |
|------|---------------|-----------|------|
| **stanzaId** | ✅ | `_findByStanzaId()` | ✅ |
| **originId** | ✅ | ❌ 未实现 | ⚠️ 缺失 |
| **时间窗口** | ✅ 20秒内相同内容 | ❌ 未实现 | ⚠️ 缺失 |
| **消息 ID** | ✅ | `getById(messageId)` | ✅ |

**风险评估**:
- originId 去重缺失：当服务器不提供 stanzaId 时可能重复
- 时间窗口缺失：边缘场景可能重复（概率低）

### 3.4 待改进项

```dart
// MessagesDao 当前实现（2层去重）
if (stanzaId != null) {
  final existing = await _findByStanzaId(...);
  if (existing != null) return false;
}
final existingById = await getById(messageId);
if (existingById != null) return false;

// 建议：添加 originId 去重层（第 2 层）
// if (originId != null) {
//   final existing = await _findByOriginId(originId);
//   if (existing != null) return false;
// }
```

---

## 4. MAM 同步审计

### 4.1 MamSyncManager 能力

| 特性 | Conversations | arise_edx | 状态 |
|------|---------------|-----------|------|
| **Gap Detection** | MAM Metadata 对比 | `checkForGaps()` | ✅ |
| **分段同步** | - | 7天分段 `_shouldUseSegmentedSync()` | ✅ 更好 |
| **断点续传** | - | ConversationSyncMeta | ✅ 更好 |
| **网络感知** | 有 | `_subscribeToNetworkStatus()` | ✅ |
| **指数退避** | 有 | `_handleTaskFailure()` | ✅ |
| **Circuit Breaker** | - | 连续失败5次停止 | ✅ 更好 |
| **批量限流** | - | `mamBatchConcurrency` | ✅ 更好 |

### 4.2 分页策略

```dart
// 正向分页（增量同步）
await _executeForwardPaginationWithCursor(task, afterId);

// 反向分页（首次同步）
await _executeBackwardPagination(task);
```

- ✅ 支持正向/反向分页
- ✅ 任务持久化 (`MamSyncTasksDao`)
- ✅ 进度追踪 (`ConversationSyncMeta`)

### 4.3 Gap Detection 流程

```
DataSyncCompleted 事件
 ↓
startGapDetection() → 5分钟定时器
 ↓
checkForGaps()
 ↓
 ├── 获取所有会话 meta
 ├── 批量查询 MAM Metadata（限流）
 ├── 比较 lastOnlineStanzaId vs 服务器最新
 └── 不匹配 → 创建补全任务
```

### 4.4 已知限制

1. **MUC Gap Detection 跳过**
   ```dart
   if (JidHelper.isGroupJid(conversationBareJid)) {
     // MUC 房间暂时跳过 Gap Detection
     // ejabberd mod_muc_mam 不支持 MAM Metadata
     return false;
   }
   ```
   - 原因：ejabberd 的 mod_muc_mam 不支持 MAM Metadata
   - 影响：群聊可能有未检测到的消息空洞
   - 建议：使用 MAM Query with max=1 作为替代方案

---

## 5. SM (Stream Management) 审计

### 5.1 whixp SM 实现

```dart
// 位置：whixp/lib/src/plugins/sm/feature.dart

class StreamManagement {
  // 保存未确认 stanza 到本地
  static Future<void>? saveUnackedToLocal(int sequence, Stanza stanza) =>
      HiveController.writeUnackeds(sequence, stanza);

  // 获取所有未确认 stanza
  static Map<dynamic, String>? get unackeds => HiveController.unackeds;

  // 确认后弹出
  static String? popFromUnackeds() => HiveController.popUnacked();
}
```

### 5.2 SM 队列管理

```dart
// 位置：whixp/lib/src/session.dart

void _handleAck(SMAnswer packet) {
  int numAcked = ((packet.h ?? 0) - (state?.lastAck ?? 0)) % _seq;
  final unackeds = StreamManagement.unackeds;

  for (int i = 0; i < numAcked; i++) {
    final unacked = StreamManagement.popFromUnackeds();
    // 发送 ackedStanza 事件
    Transport.instance().emit<Stanza>('ackedStanza', data: stanza);
  }
}
```

### 5.3 与 Conversations 对比

| 特性 | Conversations | whixp | 状态 |
|------|---------------|-------|------|
| **队列存储** | SparseArray (内存) | Hive Box (持久化) | ✅ 更好 |
| **序列管理** | int 递增 | int 递增 | ✅ 一致 |
| **确认处理** | pop 已确认 | `popUnacked()` | ✅ 一致 |
| **Resume 重发** | 队列中所有 stanza | 读取 Hive Box | ✅ 一致 |
| **事件通知** | Delegate | `ackedStanza` 事件 | ✅ 一致 |

### 5.4 待验证项

- [ ] Resume 失败时 arise_edx 是否监听 whixp 的 `SMFailed` 事件
- [ ] arise_edx 是否有 SM resume 失败的处理逻辑

---

## 6. 审计总结

### 6.1 符合项（与 Conversations 一致或更好）

| 领域 | 评分 | 说明 |
|------|------|------|
| 消息发送 | A | 乐观更新、状态机、重发完整 |
| MAM 同步 | A+ | 分段同步、断点续传、限流优于 Conversations |
| SM 队列 | A | whixp 持久化优于 Conversations 内存队列 |
| Gap Detection | B+ | 单聊完整，群聊受限 |

### 6.2 需改进项

| 优先级 | 领域 | 问题 | 建议 |
|--------|------|------|------|
| **P1** | 去重 | 缺少 originId 层 | 添加 `_findByOriginId()` |
| **P2** | 去重 | 缺少时间窗口层 | 添加 20秒内容对比 |
| **P2** | Gap Detection | MUC 不支持 | 使用 max=1 查询替代 |
| **P3** | SM | 验证 resume 失败处理 | 审计 whixp 集成代码 |

### 6.3 arise_edx 独有优势

1. **MessageJourney** - 发送链路完整追踪
2. **Metrics 埋点** - 性能监控能力
3. **分段同步** - 长时间离线友好
4. **断点续传** - 中断恢复能力
5. **Circuit Breaker** - 防止雪崩
6. **SM 持久化** - 应用重启不丢数据

---

## 7. 下一步行动

基于审计结果，建议优先处理：

1. **P1 - originId 去重**
   - 文件：`lib/features/im_v2/data/database/daos/messages_dao.dart`
   - 工作量：约 2 小时

2. **P2 - MUC Gap Detection**
   - 文件：`lib/features/im_v2/data/coordinators/mam_sync_manager.dart`
   - 工作量：约 4 小时

3. **P3 - SM Resume 失败验证**
   - 文件：whixp 集成层
   - 工作量：约 2 小时

---

**导航**: [返回 v2/](.) | [设计决策](./03_CONVERSATIONS_DESIGN_DECISIONS.md) | [能力基准](./00_IM_CAPABILITY_BASELINE.md)
