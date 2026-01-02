# Conversations 架构深度分析

> 深入剖析 Conversations 的架构设计、模式和关键决策

**分析版本**: Conversations (2024)
**代码规模**: 388 个 Java 文件

---

## 1. 整体架构

### 1.1 架构图

```
┌────────────────────────────────────────────────────────────────────┐
│                          UI Layer (ui/)                            │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐             │
│  │ConversationFr│  │ ChatActivity │  │ SettingsActi │    ...      │
│  └──────────────┘  └──────────────┘  └──────────────┘             │
└───────────────────────────┬────────────────────────────────────────┘
                            │ bind/callback
┌───────────────────────────▼────────────────────────────────────────┐
│                   XmppConnectionService (4098 行)                   │
│  ┌─────────────────────────────────────────────────────────────┐  │
│  │  - Android Service，应用核心入口                              │  │
│  │  - 管理多个 Account 的 XmppConnection                        │  │
│  │  - 提供业务方法供 UI 调用                                     │  │
│  │  - 协调 Generator/Parser/Database                            │  │
│  └─────────────────────────────────────────────────────────────┘  │
└───────────────────────────┬────────────────────────────────────────┘
                            │
┌───────────────────────────▼────────────────────────────────────────┐
│              XmppConnection (~3000 行) - 每个账户一个实例            │
│  ┌─────────────────────────────────────────────────────────────┐  │
│  │  - 连接状态机 (connecting/connected/disconnected)            │  │
│  │  - Stream Management (XEP-0198)                              │  │
│  │  - SASL 认证 (支持 SASL2, FAST, Bind2)                       │  │
│  │  - 管理 36 个 Managers                                       │  │
│  └─────────────────────────────────────────────────────────────┘  │
│                            │                                       │
│  ┌─────────────────────────▼───────────────────────────────────┐  │
│  │                    Managers (36 个)                          │  │
│  │  ┌────────────┐ ┌────────────┐ ┌────────────┐ ┌──────────┐ │  │
│  │  │ CarbonsMgr │ │ MAM Manager│ │ MUC Manager│ │ PingMgr  │ │  │
│  │  └────────────┘ └────────────┘ └────────────┘ └──────────┘ │  │
│  │  ┌────────────┐ ┌────────────┐ ┌────────────┐ ┌──────────┐ │  │
│  │  │ RosterMgr  │ │ DiscoMgr   │ │BlockingMgr │ │ AvatarMgr│ │  │
│  │  └────────────┘ └────────────┘ └────────────┘ └──────────┘ │  │
│  │           ... 更多 Manager (见完整列表)                       │  │
│  └─────────────────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────────────────┘
                            │
┌───────────────────────────▼────────────────────────────────────────┐
│                     横切关注点                                       │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐                 │
│  │  Generator  │  │   Parser    │  │  Database   │                 │
│  │ (消息生成)   │  │ (消息解析)   │  │ (2694 行)   │                 │
│  └─────────────┘  └─────────────┘  └─────────────┘                 │
└────────────────────────────────────────────────────────────────────┘
```

### 1.2 目录结构

```
eu.siacs.conversations/
├── services/
│   └── XmppConnectionService.java  # 核心服务 (4098 行)
├── xmpp/
│   ├── XmppConnection.java         # 连接管理 (~3000 行)
│   ├── Managers.java               # Manager 注册表
│   └── manager/                    # 36 个 Manager
│       ├── AbstractManager.java
│       ├── CarbonsManager.java
│       ├── MessageArchiveManager.java
│       └── ...
├── entities/                       # 实体类
│   ├── Account.java
│   ├── Conversation.java
│   ├── Message.java
│   └── Contact.java
├── generator/                      # 消息生成器
│   ├── MessageGenerator.java
│   └── IqGenerator.java
├── parser/                         # 消息解析器
│   ├── MessageParser.java
│   ├── PresenceParser.java
│   └── IqParser.java
├── persistance/                    # 持久化
│   ├── DatabaseBackend.java        # SQLite (2694 行)
│   └── FileBackend.java
├── ui/                             # 用户界面
│   ├── ConversationFragment.java
│   ├── ConversationsActivity.java
│   └── ... (60 个文件)
├── crypto/                         # 加密
│   ├── axolotl/                    # OMEMO
│   └── sasl/                       # SASL 认证
└── utils/                          # 工具类 (52 个文件)
```

---

## 2. Manager 模式 (核心设计)

### 2.1 设计思想

**问题**: XMPP 协议复杂，涉及几十个 XEP，如何组织代码？

**解决方案**: 每个功能域一个 Manager，通过统一接口协作。

```java
// 1. 抽象基类 - 提供统一的上下文访问
public abstract class AbstractManager extends XmppConnection.Delegate {
    protected AbstractManager(Context context, XmppConnection connection) {
        super(context.getApplicationContext(), connection);
    }
}

// 2. Delegate 模式 - Manager 可以访问的能力
public abstract static class Delegate {
    protected final Context context;
    protected final XmppConnection connection;

    protected Account getAccount() { return connection.account; }
    protected DatabaseBackend getDatabase() { return DatabaseBackend.getInstance(context); }
    protected <T extends AbstractManager> T getManager(Class<T> type) {
        return connection.getManager(type);
    }
}
```

### 2.2 Manager 注册表

```java
// Managers.java - 使用 Guava ImmutableClassToInstanceMap
public static ClassToInstanceMap<AbstractManager> get(
        XmppConnectionService context, XmppConnection connection) {
    return new ImmutableClassToInstanceMap.Builder<AbstractManager>()
            .put(CarbonsManager.class, new CarbonsManager(context, connection))
            .put(MessageArchiveManager.class, new MessageArchiveManager(context, connection))
            .put(MultiUserChatManager.class, new MultiUserChatManager(context, connection))
            // ... 36 个 Manager
            .build();
}
```

### 2.3 完整 Manager 列表

| Manager | 职责 | 涉及 XEP |
|---------|------|----------|
| ActivityManager | 用户活动状态 | - |
| AvatarManager | 头像管理 | XEP-0084 |
| AxolotlManager | OMEMO 加密 | XEP-0384 |
| BlockingManager | 黑名单 | XEP-0191 |
| BookmarkManager | 书签（抽象） | - |
| CarbonsManager | 多设备同步 | XEP-0280 |
| ChatStateManager | 输入状态 | XEP-0085 |
| DeliveryReceiptManager | 送达回执 | XEP-0184 |
| DiscoManager | 服务发现 | XEP-0030 |
| DisplayedManager | 已读回执 | XEP-0333 |
| EasyOnboardingManager | 引导流程 | - |
| EntityTimeManager | 时间同步 | XEP-0202 |
| ExternalServiceDiscoveryManager | 外部服务 | XEP-0215 |
| HttpUploadManager | HTTP 上传 | XEP-0363 |
| LegacyBookmarkManager | 旧版书签 | XEP-0048 |
| MessageArchiveManager | MAM 历史 | XEP-0313 |
| MessageDisplayedSynchronizationManager | 已读同步 | - |
| ModerationManager | 消息审核 | XEP-0425 |
| MultiUserChatManager | 群聊 | XEP-0045 |
| NativeBookmarkManager | 原生书签 | XEP-0402 |
| NickManager | 昵称管理 | XEP-0172 |
| OfflineMessagesManager | 离线消息 | - |
| PepManager | PEP | XEP-0163 |
| PingManager | 心跳 | XEP-0199 |
| PresenceManager | 在线状态 | - |
| PrivateStorageManager | 私有存储 | XEP-0049 |
| PubSubManager | 发布订阅 | XEP-0060 |
| PushNotificationManager | 推送 | XEP-0357 |
| ReactionManager | 消息反应 | XEP-0444 |
| RegistrationManager | 账户注册 | XEP-0077 |
| RosterManager | 花名册 | RFC 6121 |
| StreamHostManager | 流主机 | XEP-0065 |
| UnifiedPushManager | 统一推送 | - |
| VCardManager | 名片 | XEP-0054/XEP-0292 |

### 2.4 Manager 之间的协作

```java
// 示例：CarbonsManager 检查服务器支持
public class CarbonsManager extends AbstractManager {
    public boolean hasFeature() {
        return getManager(DiscoManager.class).hasServerFeature(Namespace.CARBONS);
    }
}

// 示例：连接建立后自动启用功能
private void enableAdvancedStreamFeatures() {
    // 1. 黑名单
    final var blockingManager = getManager(BlockingManager.class);
    if (blockingManager.hasFeature()) {
        blockingManager.request();
    }

    // 2. Carbons
    final var carbonsManager = getManager(CarbonsManager.class);
    if (carbonsManager.hasFeature() && !carbonsManager.isEnabled()) {
        carbonsManager.enable();
    }

    // 3. MAM
    final var messageArchiveManager = getManager(MessageArchiveManager.class);
    if (messageArchiveManager.hasFeature()) {
        messageArchiveManager.catchup();  // 自动同步历史
    }
}
```

---

## 3. 消息处理流水线

### 3.1 发送流程

```
用户输入 → UI Layer
           ↓
    XmppConnectionService.sendMessage(message)
           ↓
    MessageGenerator.generate*(message)
      - preparePacket(): 设置 to/from/type/id
      - 添加扩展: Markable, OriginId, Replace (编辑)
      - 加密处理 (如果启用 OMEMO)
           ↓
    XmppConnection.sendMessagePacket(packet)
           ↓
    sendPacket() - 同步方法
      - 检查 isBound
      - tagWriter.writeStanzaAsync(packet)
      - 如果是 Message: stanzasSent++, 加入 mStanzaQueue
      - 如果在 SM 会话中: 发送 <r/> 请求确认
           ↓
    TCP/TLS → Server
```

**关键代码路径**:
- `XmppConnectionService:sendMessage()` → 入口
- `MessageGenerator:preparePacket()` → 构建消息
- `XmppConnection:sendPacket()` → 发送 + SM 计数

### 3.2 接收流程

```
Server → TCP/TLS
           ↓
    XmlReader.readTag() - 读取 XML
           ↓
    XmppConnection.processStream()
      - 根据 tag 分发
           ↓
    MessageParser.accept(message)  // Consumer<Message>
      - extractStanzaId(): 提取服务器 ID
      - 检查 Carbons (sent/received)
      - 检查 MAM (result)
      - 解密 (如果是 OMEMO)
      - 分发到对应 Manager:
        - ChatStateManager: 处理输入状态
        - ReactionManager: 处理消息反应
        - DisplayedManager: 处理已读回执
        - DeliveryReceiptManager: 处理送达回执
           ↓
    XmppConnectionService.databaseBackend.createMessage()
           ↓
    NotificationService.push() - 推送通知
           ↓
    UI 刷新 (通过 callback)
```

---

## 4. 连接生命周期

### 4.1 状态机

```
    ┌─────────────────────────────────────────────────────────────┐
    │                                                             │
    │  ┌──────────┐    成功    ┌───────────┐    绑定    ┌──────┐ │
    │  │CONNECTING│ ────────→ │REGISTERING│ ────────→ │ONLINE│ │
    │  └──────────┘           └───────────┘           └──────┘ │
    │       ↑                       │                    │      │
    │       │ 重试                  │ 失败              │ 断开  │
    │       │                       ↓                    ↓      │
    │  ┌──────────┐           ┌───────────┐         ┌───────┐  │
    │  │ WAITING  │ ←──────── │   ERROR   │ ←────── │OFFLINE│  │
    │  └──────────┘  退避重试  └───────────┘         └───────┘  │
    │                                                             │
    └─────────────────────────────────────────────────────────────┘
```

### 4.2 连接建立流程

```java
// XmppConnection.run() - 主循环
1. DNS 解析 (Resolver)
2. Socket 连接 (带超时)
3. TLS 握手 (STARTTLS 或直连)
4. SASL 认证 (支持 SASL2, FAST)
5. 资源绑定 (Bind2)
6. Stream Management (启用或恢复)
7. 服务发现 (DiscoManager)
8. 启用高级功能 (Carbons, MAM, Blocking...)
```

### 4.3 Stream Management

```java
// SM 会话状态
private boolean inSmacksSession = false;
private StreamId streamId = null;
private int stanzasReceived = 0;
private int stanzasSent = 0;
private final SparseArray<Stanza> mStanzaQueue = new SparseArray<>();

// 发送消息时
private synchronized void sendPacket(StreamElement packet) {
    if (packet instanceof Stanza stanza) {
        ++stanzasSent;
        this.mStanzaQueue.append(stanzasSent, stanza);  // 缓存待确认
        if (stanza instanceof Message && inSmacksSession) {
            tagWriter.writeStanzaAsync(new Request());  // 请求 <r/>
        }
    }
}

// 收到 <a h='n'/> 确认
private void processAck(Ack ack) {
    int h = ack.getH();
    // 移除已确认的 stanza
    while (mStanzaQueue.size() > 0 && mStanzaQueue.keyAt(0) <= h) {
        mStanzaQueue.removeAt(0);
    }
}

// SM Resume 失败后
private void onSmResumeFailed() {
    // 所有队列中的消息需要重发
    for (int i = 0; i < mStanzaQueue.size(); i++) {
        Stanza stanza = mStanzaQueue.valueAt(i);
        // 触发重发逻辑
    }
}
```

---

## 5. 数据库设计

### 5.1 表结构 (版本 54)

```sql
-- 核心表
accounts          -- 账户配置
conversations     -- 会话
messages          -- 消息 (全文搜索)
contacts          -- 联系人

-- 加密相关 (OMEMO)
prekeys           -- 预密钥
signed_prekeys    -- 签名预密钥
sessions          -- 加密会话
identities        -- 身份密钥

-- 缓存表
caps_cache        -- Entity Capabilities
resolver_results  -- DNS 缓存
presence_templates -- Presence 模板
```

### 5.2 索引策略

```sql
-- 消息查询优化
CREATE INDEX message_time_index ON messages(timeSent);
CREATE INDEX message_conversation_index ON messages(conversationUuid);
CREATE INDEX message_deleted_index ON messages(deleted);
CREATE INDEX message_file_path_index ON messages(relativeFilePath);

-- Entity Capabilities
CREATE INDEX idx_caps ON caps_cache(caps);
CREATE INDEX idx_caps2 ON caps_cache(caps2);
```

---

## 6. 关键设计决策

### 6.1 为什么用 Android Service？

**决策**: XmppConnectionService 继承 android.app.Service

**原因**:
- 需要后台保活（接收消息）
- 生命周期独立于 Activity
- 可被多个 Activity 绑定

**Trade-off**:
- 增加了复杂度
- 需要处理前台服务通知

### 6.2 为什么每个账户一个 XmppConnection？

**决策**: Account → XmppConnection 是 1:1 关系

**原因**:
- XMPP 协议本身是单连接设计
- 状态隔离，一个账户出问题不影响其他
- 简化重连逻辑

### 6.3 为什么用 Manager 模式而不是 Event Bus？

**决策**: 36 个 Manager 通过 getManager() 协作

**原因**:
- 类型安全（编译时检查）
- 明确的依赖关系
- 更容易调试和理解

**Trade-off**:
- Manager 之间可能产生循环依赖
- 初始化顺序需要注意

### 6.4 为什么用 ListenableFuture？

**决策**: 异步操作返回 Guava ListenableFuture

**原因**:
- 比 Callback 更易组合
- 支持链式调用
- 统一的错误处理

**示例**:
```java
final var future = connection.sendIqPacket(request);
Futures.addCallback(future, new FutureCallback<>() {
    @Override public void onSuccess(Iq result) { ... }
    @Override public void onFailure(Throwable t) { ... }
}, MoreExecutors.directExecutor());
```

---

## 7. 对 arise_edx 的启示

### 7.1 可借鉴的设计

| 设计 | Conversations | arise_edx 现状 | 建议 |
|------|---------------|----------------|------|
| Manager 模式 | 36 个独立 Manager | UseCase 分散 | 考虑引入 Manager 层 |
| 类型安全注册 | ClassToInstanceMap | Provider + ref | 保持现状 |
| SM 队列管理 | SparseArray 缓存 | 已有类似实现 | 验证边界情况 |
| 连接后自动启用 | enableAdvancedStreamFeatures | 需检查 | 确保一致性 |
| 服务器功能检测 | hasFeature() 模式 | 部分实现 | 统一封装 |

### 7.2 差距总结

| 维度 | Conversations | arise_edx | 差距 |
|------|---------------|-----------|------|
| 代码规模 | ~4万行 Java | ~2万行 Dart | 功能覆盖差 |
| Manager 数量 | 36 个 | ~10 个 UseCase | 功能域划分粗 |
| XEP 支持 | 30+ XEP | 15+ XEP | 协议覆盖差 |
| 加密支持 | OMEMO 完整 | 无 E2EE | 安全差距 |
| 数据库版本 | 54 | 14 | 迭代次数差 |

---

## 8. 代码索引

### 8.1 关键入口点

| 功能 | 文件 | 方法 |
|------|------|------|
| 发送消息 | XmppConnectionService | sendMessage() |
| 接收消息 | MessageParser | accept() |
| 建立连接 | XmppConnection | run() |
| 服务发现 | DiscoManager | info(), items() |
| 启用 Carbons | CarbonsManager | enable() |
| MAM 同步 | MessageArchiveManager | catchup() |
| 发送心跳 | PingManager | ping() |

### 8.2 文件行数统计

| 文件 | 行数 | 职责 |
|------|------|------|
| XmppConnectionService | 4098 | 核心服务 |
| XmppConnection | ~3000 | 连接管理 |
| DatabaseBackend | 2694 | 数据库 |
| MessageParser | ~800 | 消息解析 |
| Conversation | ~700 | 会话实体 |
| Message | ~600 | 消息实体 |

---

**下一步**: [02_CONVERSATIONS_CORE_FLOWS.md](./02_CONVERSATIONS_CORE_FLOWS.md) - 核心流程详细剖析
