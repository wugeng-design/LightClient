# Conversations 设计决策总结

> 从 Conversations 源码中提炼的核心设计模式和权衡决策

**状态**: 完成 | **最后更新**: 2026-01-01

---

## 1. 架构设计决策

### 1.1 Manager 模式 vs 单体服务

**决策**: 将 XmppConnectionService 拆分为 36 个 Manager

**实现**:
```java
// Managers.java - 类型安全的 Manager 注册
public static ClassToInstanceMap<AbstractManager> get(...) {
    return new ImmutableClassToInstanceMap.Builder<AbstractManager>()
        .put(CarbonsManager.class, new CarbonsManager(context, connection))
        .put(MessageArchiveManager.class, new MessageArchiveManager(context, connection))
        // ... 36 managers
        .build();
}
```

**权衡**:
| 方面 | 优势 | 代价 |
|------|------|------|
| 职责分离 | 每个 Manager 专注一个 XEP | 需要跨 Manager 协调 |
| 可测试性 | 可独立 mock 单个 Manager | 需要 Manager 间通信机制 |
| 可扩展性 | 新功能只需新增 Manager | 注册表需手动维护 |

**arise_edx 启示**:
- 当前 `im_v2` 模块混合了多个职责
- 考虑按 XEP 功能拆分 UseCase

---

### 1.2 Delegate 模式 vs 直接回调

**决策**: XmppConnection.Delegate 作为事件分发中心

**实现**:
```java
public abstract static class Delegate {
    void onStreamResumed(XmppConnection connection) {}
    void onStreamResumeFailure(XmppConnection connection) {}
    void onBind(Account account) {}
    void onReconnect(Account account) {}
    // ...
}
```

**关键设计**:
- AbstractManager extends Delegate（自动接收生命周期事件）
- 空实现作为默认值（子类按需覆盖）
- 避免回调地狱

**arise_edx 启示**:
- whixp 使用 Dart Stream 替代 Delegate
- 需确保 Stream 订阅生命周期管理正确

---

## 2. 消息可靠性决策

### 2.1 乐观更新 vs 悲观更新

**决策**: 采用乐观更新（先写库再发送）

**流程**:
```
发送消息 → 写入数据库(STATUS_UNSEND) → 发送到服务器 → 收到 ack 更新状态
```

**权衡**:
| 方面 | 乐观更新 | 悲观更新 |
|------|----------|----------|
| 用户体验 | 消息立即出现 ✓ | 等待发送成功 |
| 失败处理 | 需要重试/标记失败 | 简单 |
| 离线场景 | 无缝支持 ✓ | 需特殊处理 |
| 数据一致性 | 需要状态机 | 自然一致 |

**Conversations 状态机**:
```
UNSEND → SEND → SEND_DELIVERED → SEND_DISPLAYED → SEND_FAILED
                                                 ↳ SEND_CANCELLED
```

**arise_edx 启示**:
- 当前实现与 Conversations 一致
- 需验证失败重试逻辑完整性

---

### 2.2 SM 队列管理策略

**决策**: 使用 SparseArray 管理未确认 stanza

**实现**:
```java
private final SparseArray<AbstractAcknowledgeableStanza> stanzaQueue = new SparseArray<>();

// 发送时入队
synchronized void sendPacket(AbstractAcknowledgeableStanza stanza) {
    int tag = this.stanzasSent;
    stanza.setTag(tag);
    stanzaQueue.put(tag, stanza);
    stanzasSent++;
    // 发送...
}

// 收到 <a h="n"/> 时出队
void processAcknowledge(int h) {
    synchronized (stanzaQueue) {
        while (stanzaQueue.size() > 0) {
            int key = stanzaQueue.keyAt(0);
            if (key < h) {
                stanzaQueue.remove(key);
            } else {
                break;
            }
        }
    }
}
```

**关键细节**:
- SparseArray 比 HashMap 更省内存（key 为 int）
- 按顺序确认（FIFO）
- Resume 失败时重发队列中所有 stanza

**arise_edx 启示**:
- 检查 whixp SM 实现是否有类似队列
- 验证 resume 失败时的重发逻辑

---

### 2.3 三级消息去重

**决策**: 多层去重确保不丢不重

**层级**:
```
1. stanzaId (XEP-0359)    - 服务器分配的唯一 ID
         ↓ (未命中)
2. originId (XEP-0359)    - 客户端生成的 UUID
         ↓ (未命中)
3. 时间窗口 + 内容        - 20秒内相同内容视为重复
```

**代码位置**: `MessageParser.java`

```java
// 伪代码
if (existsByStanzaId(stanzaId)) return DUPLICATE;
if (existsByOriginId(originId)) return DUPLICATE;
if (existsByContentInTimeWindow(body, 20_000)) return DUPLICATE;
return NEW_MESSAGE;
```

**权衡**:
| 层级 | 准确性 | 性能开销 |
|------|--------|----------|
| stanzaId | 最准确 | 索引查询 |
| originId | 高 | 索引查询 |
| 时间窗口 | 中（可能误判） | 范围查询 |

**arise_edx 启示**:
- 验证是否实现了全部三层
- 时间窗口层可能导致正常消息被误判

---

## 3. 历史同步决策

### 3.1 MAM Gap Detection

**决策**: 检测历史消息缺口并自动补全

**场景**:
```
本地最新消息: ID=100, Time=10:00
服务器返回: ID=105, Time=10:05
→ 检测到 Gap (100-105)，触发 catchup
```

**实现策略**:
```java
// 1. 启动时检查
if (hasStoredMessagesWithoutMamId()) {
    performCatchup();
}

// 2. 收到新消息时检查
if (message.getDelay() != null && !continuousWithLocalHistory()) {
    triggerGapFill();
}
```

**arise_edx 启示**:
- 当前是否有 Gap Detection？
- 离线期间大量消息的处理策略

---

### 3.2 MAM 大跨度限制

**决策**: 超过 7 天的消息缺口不自动同步

**原因**:
- 避免拉取海量历史消息阻塞 UI
- 节省带宽和存储
- 用户可手动触发"加载更多"

**实现**:
```java
static final long MAX_CATCHUP_TIME = 7 * 24 * 60 * 60 * 1000L; // 7 days

if (System.currentTimeMillis() - lastMessageTime > MAX_CATCHUP_TIME) {
    // 不自动 catchup，等用户手动触发
    return;
}
```

**arise_edx 启示**:
- 实现类似阈值限制
- 提供 UI 让用户手动加载旧消息

---

## 4. 连接管理决策

### 4.1 SM Resume 失败处理

**决策**: Resume 失败时完整重新绑定

**流程**:
```
Resume 失败 → 重置 SM 状态 → 重新认证 → 重新绑定资源 → 重发未确认消息 → 重新 enable SM
```

**关键代码**:
```java
void onStreamResumeFailure() {
    // 1. 保存待重发消息
    List<AbstractAcknowledgeableStanza> pending = new ArrayList<>(stanzaQueue.values());
    stanzaQueue.clear();

    // 2. 重置状态
    smState = SMState.DISABLED;

    // 3. 重新绑定后重发
    for (AbstractAcknowledgeableStanza stanza : pending) {
        resend(stanza);
    }
}
```

**arise_edx 启示**:
- 验证 whixp SM resume 失败处理
- 确保未确认消息不丢失

---

### 4.2 心跳策略

**决策**: 自适应心跳间隔

**策略**:
```
正常状态: 5 分钟 ping
连续失败: 缩短间隔（指数退避）
网络恢复: 恢复正常间隔
```

**实现细节**:
- 使用 XEP-0199 (XMPP Ping) 或 XEP-0198 (SM request)
- 心跳超时 → 判定连接断开 → 触发重连

---

## 5. 群聊 (MUC) 决策

### 5.1 MUC Subject 作为同步锚点

**决策**: 收到 Subject 表示历史同步完成

**流程**:
```
加入房间 → 接收历史消息 → 收到 Subject → 开始处理新消息
```

**原因**:
- Subject 是 MUC 规范中最后发送的元素
- 明确的同步完成信号

**arise_edx 启示**:
- 确认是否使用相同策略
- 验证 MUC 历史消息顺序处理

---

### 5.2 occupantId 追踪

**决策**: 为每个 MUC 成员维护 occupantId

**用途**:
- 关联匿名房间中的消息与发送者
- 支持消息反应聚合
- 支持消息编辑/撤回

**arise_edx 启示**:
- 当前 DB schema 是否存储 occupantId？
- 影响消息反应等功能实现

---

## 6. 多设备决策

### 6.1 Carbons 启用时机

**决策**: 连接成功后立即启用

**流程**:
```java
void onBind(Account account) {
    if (serverSupports(Namespace.CARBONS)) {
        enableCarbons();
    }
}
```

**处理策略**:
- Carbons 消息与直接消息同等处理
- 去重逻辑统一

**arise_edx 启示**:
- 验证 Carbons 启用时机
- 确认多设备消息同步正确

---

## 7. 安全性决策

### 7.1 文件传输安全

**决策**: 使用 HTTP Upload + 加密

**流程**:
```
文件 → OMEMO 加密 → HTTP 上传 → 获取 URL → 发送加密 URL
```

**arise_edx 启示**:
- 当前文件传输是否加密？
- 考虑 E2EE 支持路径

---

## 8. 决策总结表

| 领域 | Conversations 决策 | 关键优势 | arise_edx 对照 |
|------|-------------------|----------|---------------|
| 架构 | 36 Manager 模式 | 职责清晰、可测试 | 待审计 |
| 消息发送 | 乐观更新 | 用户体验好 | ✓ 一致 |
| SM 队列 | SparseArray FIFO | 内存高效 | 待验证 |
| 去重 | 三级策略 | 准确性高 | 待验证 |
| MAM | Gap Detection + 7天限制 | 平衡完整性和性能 | 待验证 |
| Resume | 完整重绑定 + 重发 | 消息不丢 | 待验证 |
| MUC | Subject 锚点 | 明确同步边界 | 待验证 |
| Carbons | 连接后立即启用 | 多设备无缝 | 待验证 |

---

## 9. arise_edx 验证清单

基于上述设计决策，需要验证：

### 高优先级
- [ ] SM 队列实现和 resume 失败处理
- [ ] 消息去重层级完整性
- [ ] MAM Gap Detection 存在性
- [ ] Carbons 启用时机

### 中优先级
- [ ] 消息状态机完整性
- [ ] MUC Subject 同步锚点
- [ ] 心跳自适应策略

### 低优先级
- [ ] occupantId 追踪
- [ ] 文件传输安全

---

**导航**: [返回 v2/](.) | [架构分析](./01_CONVERSATIONS_ARCHITECTURE.md) | [核心流程](./02_CONVERSATIONS_CORE_FLOWS.md)
