# Conversations 核心流程剖析

> 深入分析消息发送、接收、同步等核心链路的实现细节

---

## 1. 消息发送完整链路

### 1.1 流程图

```
┌──────────────────────────────────────────────────────────────────────┐
│  UI Layer: 用户点击发送                                               │
│  ConversationFragment.sendMessage()                                   │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  XmppConnectionService.sendMessage(message)                          │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ 1. message.setStatus(STATUS_WAITING)                           │  │
│  │ 2. 检查账户在线状态                                              │  │
│  │ 3. 根据加密类型分支处理                                          │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
           ┌────────────────────┼────────────────────┐
           ↓                    ↓                    ↓
   ┌───────────────┐    ┌───────────────┐    ┌───────────────┐
   │ ENCRYPTION_   │    │ ENCRYPTION_   │    │ ENCRYPTION_   │
   │ NONE          │    │ PGP           │    │ AXOLOTL       │
   │               │    │               │    │ (OMEMO)       │
   └───────┬───────┘    └───────┬───────┘    └───────┬───────┘
           ↓                    ↓                    ↓
   ┌───────────────┐    ┌───────────────┐    ┌───────────────┐
   │needsUploading?│    │needsUploading?│    │needsUploading?│
   │ Y: sendFile   │    │ Y: sendFile   │    │ Y: sendFile   │
   │ N: genChat    │    │ N: genPgpChat │    │ N: genAxolotl │
   └───────┬───────┘    └───────┬───────┘    └───────┬───────┘
           └────────────────────┼────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  MessageGenerator.generateChat(message)                              │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ preparePacket(message):                                        │  │
│  │   - setTo(counterpart)                                         │  │
│  │   - setType(CHAT/GROUPCHAT)                                    │  │
│  │   - setFrom(account.getJid())                                  │  │
│  │   - setId(message.getUuid())                                   │  │
│  │   - addExtension(Markable)      // 可标记已读                   │  │
│  │   - addExtension(OriginId)      // 客户端 ID                    │  │
│  │   - addExtension(Replace)       // 如果是编辑                   │  │
│  │   - addChild("request", receipts) // 请求送达回执               │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  状态更新 & 持久化                                                    │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ if (SM 可用 || MUC):                                           │  │
│  │     message.setStatus(STATUS_UNSEND)  // 等待确认               │  │
│  │ else:                                                          │  │
│  │     message.setStatus(STATUS_SEND)    // 直接标记已发送          │  │
│  │                                                                 │  │
│  │ conversation.add(message)             // 加入会话               │  │
│  │ databaseBackend.createMessage(message) // 写入数据库            │  │
│  │ updateConversationUi()                 // 刷新 UI               │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  ChatState 处理                                                       │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ chatStateManager.setOutgoingChatState(conversation, ACTIVE)    │  │
│  │ if (sendChatStates):                                           │  │
│  │     packet.addExtension(chatStateExtension)                    │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  XmppConnectionService.sendMessagePacket(account, packet)            │
│  → XmppConnection.sendMessagePacket(packet)                          │
│  → XmppConnection.sendPacket(packet)                                 │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ synchronized (mStanzaQueue) {                                  │  │
│  │     tagWriter.writeStanzaAsync(packet)  // 异步写入            │  │
│  │     if (packet instanceof Stanza) {                            │  │
│  │         ++stanzasSent                   // SM 计数             │  │
│  │         mStanzaQueue.append(stanzasSent, stanza) // 缓存待确认  │  │
│  │         if (inSmacksSession) {                                 │  │
│  │             tagWriter.writeStanzaAsync(new Request()) // <r/>  │  │
│  │         }                                                      │  │
│  │     }                                                          │  │
│  │ }                                                              │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
                         TCP/TLS → Server
```

### 1.2 关键代码路径

| 步骤 | 文件 | 方法 | 职责 |
|------|------|------|------|
| 1 | XmppConnectionService | sendMessage() | 入口，状态初始化 |
| 2 | XmppConnectionService | sendMessage(4参数) | 分支处理 |
| 3 | MessageGenerator | generateChat() | 构建 packet |
| 4 | MessageGenerator | preparePacket() | 设置基础属性 |
| 5 | XmppConnectionService | 内部逻辑 | 持久化 + UI 更新 |
| 6 | XmppConnection | sendPacket() | 发送 + SM 计数 |

### 1.3 关键设计决策

**Q: 为什么先写数据库再发送？**

```java
// XmppConnectionService.sendMessage()
conversation.add(message);              // 1. 加入内存
databaseBackend.createMessage(message); // 2. 写入数据库
updateConversationUi();                 // 3. 刷新 UI
// ...
sendMessagePacket(account, packet);     // 4. 最后发送
```

**A**: 乐观更新策略
- 用户立即看到消息（体验好）
- 消息不会丢失（即使发送失败也在 DB 中）
- 状态通过 STATUS_WAITING/UNSEND/SEND 追踪

**Q: SM 确认机制如何工作？**

```java
// 发送时
++stanzasSent;
mStanzaQueue.append(stanzasSent, stanza);  // 缓存
tagWriter.writeStanzaAsync(new Request()); // 请求确认

// 收到 <a h='n'/> 时
while (mStanzaQueue.keyAt(0) <= h) {
    Stanza confirmed = mStanzaQueue.valueAt(0);
    mStanzaQueue.removeAt(0);
    // 触发消息确认回调
}
```

---

## 2. 消息接收处理流程

### 2.1 流程图

```
                         Server → TCP/TLS
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  XmppConnection.processStream()                                      │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ while ((tag = tagReader.readTag()) != null) {                  │  │
│  │     if (tag.isStart("message")) {                              │  │
│  │         processMessage(nextTag);                               │  │
│  │     }                                                          │  │
│  │ }                                                              │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  MessageParser.accept(message) // 实现 Consumer<Message>             │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ 1. 检查 Carbons (sent/received)                                │  │
│  │ 2. 检查 MAM Result                                             │  │
│  │ 3. 提取 stanzaId (XEP-0359)                                    │  │
│  │ 4. 解密 (OMEMO/PGP)                                            │  │
│  │ 5. 分发到对应处理器                                             │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
         ┌──────────────────────┼──────────────────────┐
         ↓                      ↓                      ↓
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│ ChatStateManager│    │ ReactionManager │    │ DisplayedManager│
│ 处理输入状态     │    │ 处理消息反应     │    │ 处理已读回执     │
└─────────────────┘    └─────────────────┘    └─────────────────┘
         ↓                      ↓                      ↓
         └──────────────────────┼──────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  消息处理主流程                                                        │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ 1. 查找/创建 Conversation                                      │  │
│  │ 2. 检查去重 (stanzaId / origin-id / 时间窗口)                   │  │
│  │ 3. 创建 Message 实体                                           │  │
│  │ 4. 处理特殊类型:                                                │  │
│  │    - Replace (消息编辑)                                         │  │
│  │    - Retract (消息撤回)                                         │  │
│  │    - Reactions (消息反应)                                       │  │
│  │ 5. conversation.add(message)                                   │  │
│  │ 6. databaseBackend.createMessage(message)                      │  │
│  └────────────────────────────────────────────────────────────────┘  │
└───────────────────────────────┬──────────────────────────────────────┘
                                ↓
┌───────────────────────────────▼──────────────────────────────────────┐
│  后处理                                                               │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │ 1. NotificationService.push()  // 推送通知                      │  │
│  │ 2. updateConversationUi()      // 刷新 UI                       │  │
│  │ 3. 发送送达回执 (如果请求)                                       │  │
│  └────────────────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────────────┘
```

### 2.2 Carbons 处理

```java
// MessageParser.accept()
final var received = message.getExtension(Received.class);
final var sent = message.getExtension(Sent.class);

if (received != null) {
    // 收到发给我的消息副本（另一个设备收到的）
    final var forwarded = received.getForwarded();
    processReceivedCarbon(forwarded);
} else if (sent != null) {
    // 收到我发出的消息副本（另一个设备发送的）
    final var forwarded = sent.getForwarded();
    processSentCarbon(forwarded);
}
```

### 2.3 去重逻辑

```java
// 三级去重策略
private boolean isDuplicate(Conversation conversation, Message message) {
    // 1. stanzaId 去重 (最可靠)
    if (message.getServerMsgId() != null) {
        return conversation.findMessageWithServerMsgId(
            message.getServerMsgId()) != null;
    }

    // 2. origin-id 去重
    if (message.getOriginId() != null) {
        return conversation.findMessageWithOriginId(
            message.getOriginId()) != null;
    }

    // 3. 时间窗口 + 内容去重
    return conversation.findDuplicateMessage(message) != null;
}
```

---

## 3. MAM 同步策略

### 3.1 同步触发时机

```java
// 1. 连接建立后
private void enableAdvancedStreamFeatures() {
    final var mam = getManager(MessageArchiveManager.class);
    if (mam.hasFeature()) {
        mam.catchup();  // 触发全局同步
    }
}

// 2. 进入会话时
public void loadMoreMessages(Conversation conversation) {
    mam.query(conversation);  // 拉取更多历史
}

// 3. MUC 加入后
public void onMucJoined(Conversation conversation) {
    mam.catchupMUC(conversation);  // MUC 专用同步
}
```

### 3.2 catchup() 实现

```java
public void catchup() {
    // 1. 计算同步起点
    MamReference mamReference = MamReference.max(
        databaseBackend.getLastMessageReceived(account),  // 最后收到的消息
        databaseBackend.getLastClearDate(account)         // 最后清空时间
    );

    // 2. 检查时间跨度
    long endCatchup = connection.getLastSessionEstablished();
    if (endCatchup - mamReference.getTimestamp() >= Config.MAM_MAX_CATCHUP) {
        // 跨度太大，只同步最近一段
        long startCatchup = endCatchup - Config.MAM_MAX_CATCHUP;

        // 对活跃会话单独同步
        for (Conversation conversation : conversations) {
            if (startCatchup > conversation.getLastMessageTransmitted()) {
                this.query(conversation, startCatchup, true);
            }
        }

        // 创建全局查询
        query = new Query(new MamReference(startCatchup), 0);
    } else {
        // 正常同步
        query = new Query(mamReference, 0);
    }

    // 3. 执行查询
    this.execute(query);
}
```

### 3.3 分页与完成检测

```java
// Query 执行
private void execute(Query query) {
    // 发送 MAM 查询
    final var iq = buildMamQuery(query);
    connection.sendIqPacket(iq, response -> {
        if (response.isSuccess()) {
            Fin fin = response.getExtension(Fin.class);
            if (fin.isComplete()) {
                // 同步完成
                query.complete();
            } else {
                // 继续下一页
                query.setLastId(fin.getLast());
                execute(query);
            }
        }
    });
}
```

---

## 4. 连接恢复与重发

### 4.1 SM Resume 流程

```
断开连接
    ↓
XmppConnection.disconnect()
    ↓
保留 streamId 和 mStanzaQueue
    ↓
重连
    ↓
发送 <resume h='x' previd='xxx'/>
    ↓
服务器响应
    ↓
    ├── <resumed h='y'/>  → 恢复成功
    │   ↓
    │   确认 h 之前的消息
    │   重发 h 之后的消息
    │
    └── <failed/>  → 恢复失败
        ↓
        onSmResumeFailed()
        重新建立会话
        处理未确认消息
```

### 4.2 失败后的消息重发

```java
private void onSmResumeFailed() {
    // 1. 清除 SM 状态
    resetStreamId();

    // 2. 标记队列中的消息为失败
    for (int i = 0; i < mStanzaQueue.size(); i++) {
        Stanza stanza = mStanzaQueue.valueAt(i);
        if (stanza instanceof Message) {
            // 触发消息确认失败回调
            mXmppConnectionService.onMessageAcknowledgementFailed(
                account, stanza.getId());
        }
    }
    mStanzaQueue.clear();
}

// XmppConnectionService.onMessageAcknowledgementFailed()
public void onMessageAcknowledgementFailed(Account account, String id) {
    // 查找消息并标记为失败
    Message message = findMessage(account, id);
    if (message != null) {
        markMessage(message, Message.STATUS_SEND_FAILED);
    }
}
```

---

## 5. 关键边界情况处理

### 5.1 离线消息处理

```java
// 离线时发送
if (!account.isOnlineAndConnected()) {
    message.setStatus(Message.STATUS_WAITING);
    // 存入数据库，等待上线后发送
    return;
}

// 上线后
public void sendUnsentMessages(Conversation conversation) {
    conversation.findWaitingMessages(message -> {
        resendMessage(message, true);
    });
}
```

### 5.2 MUC 加入进行中

```java
// 检查是否正在加入 MUC
final boolean inProgressJoin = mucManager.isJoinInProgress(conversation);
if (inProgressJoin) {
    // 延迟发送，等待加入完成
    message.setStatus(Message.STATUS_WAITING);
    return;
}
```

### 5.3 编辑消息处理

```java
// MessageGenerator.preparePacket()
if (message.edited()) {
    packet.addExtension(new Replace(message.getEditedIdWireFormat()));
}

// 接收端 MessageParser
Replace replace = message.getExtension(Replace.class);
if (replace != null) {
    String editedId = replace.getId();
    Message original = conversation.findMessageWithRemoteId(editedId);
    if (original != null) {
        original.setBody(message.getBody());
        original.setEdited(true);
        databaseBackend.updateMessage(original);
    }
}
```

---

## 6. arise_edx 对照检查清单

基于以上分析，检查 arise_edx 是否覆盖：

### 6.1 消息发送

| 检查项 | Conversations | arise_edx 需验证 |
|--------|---------------|------------------|
| 乐观更新（先写 DB 再发送） | ✅ | ? |
| SM 队列管理 | ✅ 完整 | ? |
| 发送后请求 SM 确认 | ✅ <r/> | ? |
| ChatState 附加 | ✅ | ? |
| 离线队列 | ✅ STATUS_WAITING | ? |
| MUC 加入检查 | ✅ | ? |

### 6.2 消息接收

| 检查项 | Conversations | arise_edx 需验证 |
|--------|---------------|------------------|
| Carbons 处理 | ✅ sent/received | ? |
| 三级去重 | ✅ stanzaId/originId/时间 | ? |
| 编辑消息处理 | ✅ Replace | ? |
| 撤回消息处理 | ✅ Retract | ? |
| 反应处理 | ✅ ReactionManager | ❌ 未实现 |

### 6.3 MAM 同步

| 检查项 | Conversations | arise_edx 需验证 |
|--------|---------------|------------------|
| 连接后自动 catchup | ✅ | ? |
| 大跨度限制 | ✅ MAM_MAX_CATCHUP | ? |
| 活跃会话单独同步 | ✅ | ? |
| MUC 专用同步 | ✅ catchupMUC | ? |

### 6.4 连接恢复

| 检查项 | Conversations | arise_edx 需验证 |
|--------|---------------|------------------|
| SM Resume | ✅ | ? |
| Resume 失败处理 | ✅ 消息重发 | ? |
| 队列消息状态更新 | ✅ | ? |

---

**下一步**: 用此检查清单对照 arise_edx 代码，逐项验证
