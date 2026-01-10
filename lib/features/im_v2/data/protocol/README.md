# Protocol Layer

XMPP 协议处理层，负责消息的解析、处理和序列化。

## 目录结构

```
protocol/
├── stanzas/         解析后的 Stanza 类型定义
├── parsers/         XML → Stanza 解析器
├── processors/      Stanza → 业务事件处理
├── receivers/       XMPP 消息接收入口
└── serializers/     Domain → Stanza 出站序列化
```

## 数据流

```
[XMPP 服务器]
      │
      ▼ (XML)
  receivers/     ← 接收入口，监听 XmppConnection
      │
      ▼
  parsers/       ← XML 解析为 Stanza 对象
      │
      ▼ (Stanza)
  stanzas/       ← 类型定义 (ParsedMessage, ParsedPresence, ParsedIQ)
      │
      ▼
  processors/    ← 业务处理，生成 PersistenceAction
      │
      ▼ (Action)
  [PersistenceQueue] → [Database]

---

[Domain Entity]
      │
      ▼
  serializers/   ← 转换为 whixp Stanza
      │
      ▼ (Stanza)
  [XmppConnection.send()]
```

## 支持的 XEP

- XEP-0045: Multi-User Chat
- XEP-0085: Chat State Notifications
- XEP-0184: Message Delivery Receipts
- XEP-0313: Message Archive Management
- XEP-0333: Chat Markers
- XEP-0308: Last Message Correction
- XEP-0424: Message Retraction
- XEP-0461: Message Replies
