# 模块对应关系表

> Conversations ↔ arise_edx ↔ whixp 三方对应

---

## 1. 整体架构对应

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        Conversations (Java/Android)                      │
├─────────────────────────────────────────────────────────────────────────┤
│  ui/                    │  services/              │  xmpp/               │
│  (Activity/Fragment)    │  (XmppConnectionService)│  (Connection+Manager)│
│                         │                         │                      │
│  entities/              │  persistance/           │  parser/             │
│  (数据模型)              │  (SQLite)               │  (XML解析)           │
└─────────────────────────────────────────────────────────────────────────┘
                                   ↕
┌─────────────────────────────────────────────────────────────────────────┐
│                         arise_edx (Dart/Flutter)                         │
├─────────────────────────────────────────────────────────────────────────┤
│  presentation/          │  domain/                │  data/               │
│  ├─ pages/              │  ├─ entities/           │  ├─ datasources/     │
│  ├─ providers/          │  ├─ usecases/           │  │   └─ xmpp_*.dart  │
│  └─ widgets/            │  └─ repositories/       │  ├─ database/        │
│                         │                         │  │   └─ daos/        │
│                         │                         │  ├─ coordinators/    │
│                         │                         │  └─ repositories/    │
└─────────────────────────────────────────────────────────────────────────┘
                                   ↕
┌─────────────────────────────────────────────────────────────────────────┐
│                            whixp (Dart)                                  │
├─────────────────────────────────────────────────────────────────────────┤
│  client.dart            │  transport.dart         │  plugins/            │
│  (Whixp 类)             │  (底层通信)              │  ├─ sm/             │
│                         │                         │  ├─ mam/            │
│  session.dart           │  stanza/                │  ├─ muc/            │
│  (会话管理)              │  (消息结构)              │  └─ ...             │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 2. 模块级对应表

### 2.1 连接管理

| 功能 | Conversations | arise_edx | whixp | 状态 |
|------|---------------|-----------|-------|------|
| **连接核心** | `xmpp/XmppConnection.java` | `datasources/xmpp_connection.dart` | `client.dart` + `transport.dart` | ⚠️ |
| **心跳检测** | `xmpp/manager/PingManager.java` | `datasources/xmpp_heartbeat_manager.dart` | `plugins/ping/` | ✅ |
| **重连管理** | XmppConnection 内置 | `datasources/xmpp_reconnect_manager.dart` | - | ✅ |
| **Stream Management** | XmppConnection 内置 | `session.dart` (whixp) | `plugins/sm/` | ⚠️ |
| **连接状态** | `Account.State` enum | `ImConnectionState` enum | `TransportState` enum | ✅ |

**差异分析:**

```
┌────────────────────────────────────────────────────────────────────────┐
│ [连接管理] 差异点                                                       │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│ 1. Stream Resume 后消息重发                                            │
│    Conversations: ✅ failedStanzas 收集并重发                          │
│    arise_edx:     ❌ 没有实现                                          │
│    whixp:         ❌ Session 层不处理                                  │
│    ➜ 需要在 arise_edx 层补充                                          │
│                                                                        │
│ 2. Resume Location                                                     │
│    Conversations: ✅ 保存并优先使用                                    │
│    arise_edx:     ❌ 不保存                                            │
│    whixp:         ❌ 不支持                                            │
│    ➜ 优先级: 低                                                        │
│                                                                        │
│ 3. 连接状态粒度                                                        │
│    Conversations: 12 种状态 (CONNECTING, ONLINE, OFFLINE...)          │
│    arise_edx:     5 种状态                                             │
│    ➜ 可能需要细化                                                      │
│                                                                        │
└────────────────────────────────────────────────────────────────────────┘
```

### 2.2 消息处理

| 功能 | Conversations | arise_edx | whixp | 状态 |
|------|---------------|-----------|-------|------|
| **消息解析** | `parser/MessageParser.java` | `data/parsers/` | 内置 handler | ⚠️ |
| **消息构建** | `generator/MessageGenerator.java` | `data/outbound/serializers/` | - | ✅ |
| **消息实体** | `entities/Message.java` | `domain/entities/im_message.dart` | `stanza/message.dart` | ✅ |
| **消息发送** | XmppConnectionService | `coordinators/send_coordinator.dart` | Whixp.send() | ✅ |
| **消息状态** | 8 种状态 | 6 种状态 | - | ⚠️ |

**差异分析:**

```
┌────────────────────────────────────────────────────────────────────────┐
│ [消息处理] 差异点                                                       │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│ 1. 消息状态                                                            │
│    Conversations:                                                      │
│      STATUS_RECEIVED (0)      ← 收到                                   │
│      STATUS_UNSEND (1)        ← 待发送                                 │
│      STATUS_SEND (2)          ← 已发送                                 │
│      STATUS_SEND_FAILED (3)   ← 发送失败                               │
│      STATUS_WAITING (5)       ← 等待中                                 │
│      STATUS_OFFERED (6)       ← 已提供                                 │
│      STATUS_SEND_RECEIVED (7) ← 已送达 ⭐                              │
│      STATUS_SEND_DISPLAYED (8)← 已读 ⭐                                │
│                                                                        │
│    arise_edx:                                                          │
│      pending, sending, sent, failed, delivered, read                   │
│    ➜ 基本对应，但处理逻辑可能不完整                                    │
│                                                                        │
│ 2. 消息去重                                                            │
│    Conversations: origin-id + stanza-id + remoteMsgId + 内容相似度     │
│    arise_edx:     仅 stanzaId                                         │
│    ➜ 需要增强去重逻辑                                                  │
│                                                                        │
│ 3. Carbon 消息处理                                                     │
│    Conversations: 完整的 sent/received 处理                            │
│    arise_edx:     基础支持                                             │
│    whixp:         plugins/carbons/ 已实现                              │
│    ➜ 需要验证 arise_edx 是否正确使用                                   │
│                                                                        │
└────────────────────────────────────────────────────────────────────────┘
```

### 2.3 消息操作

| 功能 | Conversations | arise_edx | whixp | 状态 |
|------|---------------|-----------|-------|------|
| **编辑** | MessageParser + Edit entity | `usecases/` | `plugins/corrections/` | ⚠️ |
| **撤回** | `ModerationManager.java` | `usecases/` | `plugins/retraction/` | ⚠️ |
| **引用** | MessageParser 内置 | `usecases/` | `plugins/replies/` | ⚠️ |
| **转发** | UI 层处理 | `usecases/` | - | ⚠️ |
| **反应** | `ReactionManager.java` | ❌ 未实现 | ❌ 未实现 | ❌ |

**差异分析:**

```
┌────────────────────────────────────────────────────────────────────────┐
│ [消息操作] 差异点                                                       │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│ 1. 消息编辑 (XEP-0308)                                                 │
│    Conversations:                                                      │
│      - edits: List<Edit> 保留完整历史                                  │
│      - 编辑后更新 Conversation.lastMessage                             │
│    arise_edx:                                                          │
│      - editedAt: 仅时间戳                                              │
│      - lastMessage 更新有 bug (时间戳相同不更新) ⭐                     │
│    whixp:                                                              │
│      - plugins/corrections/ 提供 <replace> stanza                     │
│    ➜ 需要修复 lastMessage 更新逻辑                                     │
│                                                                        │
│ 2. 消息撤回 (XEP-0424)                                                 │
│    Conversations:                                                      │
│      - deleted: boolean 标记                                           │
│      - 可选保留 "此消息已撤回" 占位                                    │
│    arise_edx:                                                          │
│      - isRecalled: boolean                                             │
│      - retracted_originals 表保留原文                                  │
│    whixp:                                                              │
│      - plugins/retraction/ 提供完整支持                                │
│    ➜ 基本完整，需验证流程                                              │
│                                                                        │
│ 3. 消息引用 (XEP-0461)                                                 │
│    Conversations:                                                      │
│      - <reply to="jid" id="X"/> 解析                                  │
│      - <fallback> 兼容处理                                             │
│    arise_edx:                                                          │
│      - metadata.replyToId 存储                                         │
│      - 引用跳转有 bug (onReplyTap 未传递) ⭐                           │
│    whixp:                                                              │
│      - plugins/replies/ 提供 stanza                                   │
│    ➜ 需要修复引用跳转                                                  │
│                                                                        │
└────────────────────────────────────────────────────────────────────────┘
```

### 2.4 数据持久化

| 功能 | Conversations | arise_edx | whixp | 状态 |
|------|---------------|-----------|-------|------|
| **数据库** | SQLite (手写) | Drift (ORM) | - | ✅ |
| **消息表** | messages | messages | - | ✅ |
| **会话表** | conversations | conversations | - | ✅ |
| **联系人** | contacts | im_roster | - | ✅ |
| **SM 状态** | 内存 + 持久化 | 持久化 | controller.dart | ✅ |

**差异分析:**

```
┌────────────────────────────────────────────────────────────────────────┐
│ [数据持久化] 差异点                                                     │
├────────────────────────────────────────────────────────────────────────┤
│                                                                        │
│ 1. 消息表字段                                                          │
│    Conversations 有但 arise_edx 没有:                                  │
│      - carbon: 是否 Carbon 消息                                        │
│      - serverMsgId: MAM 服务器 ID                                      │
│      - edits: 编辑历史 JSON                                            │
│      - readByMarkers: 群已读标记                                       │
│      - reactions: 反应 JSON                                            │
│      - occupantId: 群成员 ID                                           │
│                                                                        │
│ 2. 会话表字段                                                          │
│    Conversations 有但 arise_edx 没有:                                  │
│      - attributes: 扩展属性 JSON                                       │
│    arise_edx 多出:                                                     │
│      - isPinned, isMuted: 置顶/静音                                    │
│                                                                        │
│ 3. 索引设计                                                            │
│    Conversations:                                                      │
│      - message_time_index                                              │
│      - message_conversation_index                                      │
│      - message_deleted_index                                           │
│      - message_file_path_index                                         │
│    arise_edx:                                                          │
│      - 需要检查 Drift 生成的索引                                       │
│                                                                        │
└────────────────────────────────────────────────────────────────────────┘
```

### 2.5 XEP 实现对应

| XEP | 名称 | Conversations | arise_edx | whixp |
|-----|------|---------------|-----------|-------|
| 0030 | Service Discovery | `DiscoManager` | 通过 whixp | `plugins/disco/` ✅ |
| 0045 | MUC (群聊) | `MultiUserChatManager` | `coordinators/senders/room_sender.dart` | `plugins/muc/` ✅ |
| 0048 | Bookmarks | `BookmarkManager` | `coordinators/senders/bookmarks_sender.dart` | `plugins/bookmarks/` ✅ |
| 0085 | Chat States | `ChatStateManager` | 部分实现 | `plugins/chatstates/` ✅ |
| 0184 | Receipts | `DeliveryReceiptManager` | `receipt_handler.dart` | `plugins/receipts/` ✅ |
| 0191 | Blocking | `BlockingManager` | ❌ | ❌ |
| 0198 | Stream Management | XmppConnection | `session.dart` | `plugins/sm/` ✅ |
| 0199 | Ping | `PingManager` | `xmpp_heartbeat_manager.dart` | `plugins/ping/` ✅ |
| 0280 | Carbons | `CarbonsManager` | 基础支持 | `plugins/carbons/` ✅ |
| 0308 | Last Correction | MessageParser | UseCase | `plugins/corrections/` ✅ |
| 0313 | MAM | `MessageArchiveManager` | `data_sync_coordinator.dart` | `plugins/mam/` ✅ |
| 0333 | Chat Markers | `DisplayedManager` | 部分支持 | `plugins/markers/` ✅ |
| 0352 | CSI | XmppConnection | ❌ | `plugins/csi.dart` ✅ |
| 0359 | Unique IDs | MessageParser | 部分支持 | `plugins/id/` ✅ |
| 0363 | HTTP Upload | `HttpUploadManager` | `upload/` | `plugins/http_upload/` ✅ |
| 0424 | Retraction | `ModerationManager` | UseCase | `plugins/retraction/` ✅ |
| 0444 | Reactions | `ReactionManager` | ❌ | ❌ |
| 0461 | Replies | MessageParser | UseCase | `plugins/replies/` ✅ |

---

## 3. 文件级对应表

### 3.1 核心连接

| Conversations | arise_edx | whixp | 备注 |
|---------------|-----------|-------|------|
| `XmppConnection.java` | `xmpp_connection.dart` | `client.dart` | 连接入口 |
| - | `xmpp_heartbeat_manager.dart` | `plugins/ping/` | 心跳 |
| - | `xmpp_reconnect_manager.dart` | - | 重连调度 |
| - | - | `transport.dart` | 底层通信 |
| - | - | `session.dart` | SM 会话 |

### 3.2 消息处理

| Conversations | arise_edx | whixp | 备注 |
|---------------|-----------|-------|------|
| `MessageParser.java` | `data/parsers/*.dart` | 内置 handler | 消息解析 |
| `MessageGenerator.java` | `outbound/serializers/*.dart` | - | 消息构建 |
| `Message.java` | `im_message.dart` | `stanza/message.dart` | 消息实体 |

### 3.3 数据持久化

| Conversations | arise_edx | whixp | 备注 |
|---------------|-----------|-------|------|
| `DatabaseBackend.java` | `app_database.dart` | - | 数据库核心 |
| - | `messages_dao.dart` | - | 消息 DAO |
| - | `conversations_dao.dart` | - | 会话 DAO |
| `FileBackend.java` | `upload/*.dart` | - | 文件处理 |

### 3.4 服务/Provider

| Conversations | arise_edx | whixp | 备注 |
|---------------|-----------|-------|------|
| `XmppConnectionService.java` | `connection_provider.dart` | - | 连接状态 |
| - | `messages_provider.dart` | - | 消息管理 |
| - | `conversations_provider.dart` | - | 会话管理 |

---

## 4. 功能块详细分析模板

每个功能块应包含以下分析：

```markdown
## [功能名称]

### 流程对比图
[ASCII 流程图]

### 代码位置
| 层级 | Conversations | arise_edx | whixp |
|------|---------------|-----------|-------|
| 入口 | | | |
| 处理 | | | |
| 存储 | | | |

### 差异点
1. 差异1...
2. 差异2...

### 问题发现
- [ ] 问题1
- [ ] 问题2

### 优化建议
1. 建议1...
2. 建议2...
```

---

## 5. 待分析功能块清单

按优先级排序：

### P0 - 必须修复

| # | 功能块 | 当前问题 | 相关文件 |
|---|--------|----------|----------|
| 1 | Stream Resume 消息重发 | 未实现 | `session.dart`, `xmpp_connection.dart` |
| 2 | lastMessage 编辑更新 | 时间戳相同不更新 | `conversations_dao.dart` |
| 3 | 引用消息跳转 | onReplyTap 未传递 | `chat_builders_factory.dart` |

### P1 - 应该修复

| # | 功能块 | 当前问题 | 相关文件 |
|---|--------|----------|----------|
| 4 | 消息去重增强 | 缺少 origin-id | parsers |
| 5 | 转发后定位 | scrollToMessageId 未传递 | chat_multi_select_mixin |
| 6 | 断连保持显示 | 直接显示错误页面 | chat_message_list_mixin |

### P2 - 可以优化

| # | 功能块 | 当前状态 | 相关文件 |
|---|--------|----------|----------|
| 7 | Carbon 消息完整处理 | 基础支持 | - |
| 8 | Resume Location | 未实现 | - |
| 9 | CSI (省电优化) | 未使用 | - |

---

## 下一步

选择一个功能块，创建 `docs/knowledge/architecture/blocks/` 目录，每个功能块一个分析文件：

```
blocks/
├── 01_stream_resume.md      # Stream Resume 详细分析
├── 02_message_edit.md       # 消息编辑详细分析
├── 03_message_reply.md      # 消息引用详细分析
├── 04_message_forward.md    # 消息转发详细分析
├── 05_message_dedup.md      # 消息去重详细分析
└── ...
```

---

**最后更新:** 2026-01-01
