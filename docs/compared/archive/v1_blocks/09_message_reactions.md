# Block 09: 消息反应 (XEP-0444)

> 对比 Conversations、whixp、arise_edx 的消息反应实现

---

## 1. 功能概述

**XEP-0444 Message Reactions** 允许用户对消息添加表情反应（类似微信、Telegram 的表情回复）。

核心功能：
1. **添加反应**: 对消息添加一个或多个表情符号
2. **撤销反应**: 移除之前添加的反应
3. **聚合显示**: 将相同表情的反应聚合显示（如 ❤️ x 5）
4. **MUC 支持**: 群聊中支持匿名/非匿名反应

---

## 2. 三方实现对比

### 2.1 Conversations - 完整实现

**ReactionManager.java** (239 行):

```java
public class ReactionManager extends AbstractManager {

    // 发送反应
    public void sendReactions(final Message message, final Collection<String> reactions) {
        final var messagePacket = new MessagePacket();
        messagePacket.setTo(message.getConversation().getJid());

        // MUC 消息使用 groupchat 类型
        if (message.getConversation().getMode() == Conversation.MODE_MULTI) {
            messagePacket.setType(MessagePacket.TYPE_GROUPCHAT);
        } else {
            messagePacket.setType(MessagePacket.TYPE_CHAT);
        }

        // 构建 reactions 元素
        final var reactionsElement = messagePacket.addChild("reactions", Namespace.REACTIONS);
        reactionsElement.setAttribute("id", message.getServerMsgId());

        // 添加每个反应
        for (final var reaction : reactions) {
            reactionsElement.addChild("reaction").setContent(reaction);
        }

        this.connection.sendMessagePacket(messagePacket);
    }

    // 处理接收的反应
    public void processReactions(final Message message, final Element reactions) {
        final var targetId = reactions.getAttribute("id");
        final var targetMessage = findMessageByServerMsgId(targetId);

        if (targetMessage == null) return;

        // 解析反应列表
        final var reactionList = new ArrayList<Reaction>();
        for (final var child : reactions.getChildren()) {
            if ("reaction".equals(child.getName())) {
                final var emoji = child.getContent();
                final var reaction = createReaction(message, emoji);
                reactionList.add(reaction);
            }
        }

        // 更新数据库
        updateMessageReactions(targetMessage, message.getCounterpart(), reactionList);
    }

    // MUC 反应处理（支持 occupantId）
    private Reaction createReactionForMuc(Element reactions, String emoji) {
        final var occupantId = reactions.findChildContent("occupant-id", Namespace.OCCUPANT_ID);
        return Reaction.withOccupantId(emoji, occupantId);
    }
}
```

**Reaction.java** (201 行) - 反应实体:

```java
public class Reaction {
    public static final List<String> SUGGESTIONS = Arrays.asList(
        "❤️", "👍", "👎", "😂", "😮", "😢"
    );

    private final String reaction;       // 表情符号
    private final boolean received;      // 接收 vs 发送
    private final Jid from;             // 发送者 JID
    private final Jid trueJid;          // 真实 JID（如果有）
    private final String occupantId;    // MUC 占用者 ID

    // 创建带发送者的反应
    public static Reaction withFrom(String emoji, Jid from) {
        return new Reaction(emoji, true, from, null, null);
    }

    // 创建带 occupantId 的反应（MUC）
    public static Reaction withOccupantId(String emoji, String occupantId) {
        return new Reaction(emoji, true, null, null, occupantId);
    }

    // 聚合反应（按表情分组）
    public static Map<String, List<Reaction>> aggregated(Collection<Reaction> reactions) {
        return reactions.stream()
            .collect(Collectors.groupingBy(Reaction::getReaction));
    }
}
```

**Reactions.java** (39 行) - Stanza 模型:

```java
@XmlRootElement(name = "reactions")
public class Reactions {
    @XmlAttribute
    private String id;  // 目标消息的 stanza-id

    @XmlElement(name = "reaction")
    private List<String> reactions;

    public static final String NAMESPACE = "urn:xmpp:reactions:0";
}
```

### 2.2 whixp - 未实现

**搜索结果**: 无任何 reaction 相关文件

```bash
# Glob 搜索结果
whixp/lib/src/plugins/**/reaction*.dart → 无结果
whixp/lib/src/stanza/**/reaction*.dart → 无结果
```

**状态**: whixp 完全不支持 XEP-0444 Message Reactions

### 2.3 arise_edx - 未实现

**搜索结果**: 仅在文档中提及为未来功能

```bash
# Grep 搜索结果
docs/compared/blocks/00_analysis_checklist.md:
> Block 09: 消息反应 (XEP-0444)
> arise_edx 状态: 未实现，未来功能
```

**状态**: arise_edx 未实现消息反应功能

---

## 3. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **发送反应** | ✅ | ❌ | ❌ | 未实现 |
| **接收反应** | ✅ | ❌ | ❌ | 未实现 |
| **撤销反应** | ✅ (发送空列表) | ❌ | ❌ | 未实现 |
| **反应聚合** | ✅ aggregated() | ❌ | ❌ | 未实现 |
| **MUC 反应** | ✅ occupantId | ❌ | ❌ | 未实现 |
| **建议表情** | ✅ SUGGESTIONS | ❌ | ❌ | 未实现 |
| **数据持久化** | ✅ | ❌ | ❌ | 未实现 |

---

## 4. XEP-0444 协议分析

### 4.1 Stanza 结构

**发送反应**:

```xml
<message to="target@example.com" type="chat" id="msg1">
  <reactions id="original-msg-stanza-id" xmlns="urn:xmpp:reactions:0">
    <reaction>❤️</reaction>
    <reaction>👍</reaction>
  </reactions>
</message>
```

**撤销反应** (发送空列表):

```xml
<message to="target@example.com" type="chat" id="msg2">
  <reactions id="original-msg-stanza-id" xmlns="urn:xmpp:reactions:0">
    <!-- 空列表表示撤销所有反应 -->
  </reactions>
</message>
```

### 4.2 MUC 反应

群聊反应需要额外处理：
- 使用 `type="groupchat"`
- 可选包含 `occupant-id` (XEP-0421)

```xml
<message to="room@conference.example.com" type="groupchat">
  <reactions id="muc-msg-id" xmlns="urn:xmpp:reactions:0">
    <reaction>😂</reaction>
  </reactions>
  <occupant-id id="xyz123" xmlns="urn:xmpp:occupant-id:0"/>
</message>
```

---

## 5. 实现依赖分析

### 5.1 前置条件

如果 arise_edx 要实现消息反应：

| 依赖 | whixp 状态 | 备注 |
|------|------------|------|
| Reactions Stanza | ❌ 需新增 | 定义 reactions 元素 |
| Reactions Plugin | ❌ 需新增 | 处理反应消息 |
| XEP-0421 Occupant ID | ⚠️ 部分支持 | MUC 反应需要 |

### 5.2 数据库设计

```sql
-- 消息反应表
CREATE TABLE MessageReactions (
  id INTEGER PRIMARY KEY,
  messageId INTEGER NOT NULL,          -- 关联消息
  reaction TEXT NOT NULL,               -- 表情符号
  senderBareJid TEXT NOT NULL,          -- 发送者
  occupantId TEXT,                      -- MUC occupantId
  timestamp INTEGER NOT NULL,
  FOREIGN KEY (messageId) REFERENCES Messages(id)
);

-- 索引
CREATE INDEX idx_reactions_message ON MessageReactions(messageId);
CREATE INDEX idx_reactions_sender ON MessageReactions(senderBareJid);
```

### 5.3 UI 设计

```
消息气泡
├── 消息内容
└── 反应栏 (如果有反应)
    ├── [❤️ 3] ← 聚合显示
    ├── [👍 2]
    └── [➕] ← 添加反应按钮
```

---

## 6. 实现建议

### 6.1 优先级评估

| 维度 | 评分 | 说明 |
|------|------|------|
| 用户价值 | ⭐⭐⭐ | 增强互动体验 |
| 实现复杂度 | ⭐⭐⭐⭐ | 需要 whixp 新增支持 |
| 依赖阻塞 | 高 | whixp 无支持 |
| 紧迫性 | 低 | MVP 非必需 |

**建议**: 作为 Post-MVP 功能，优先完成核心消息功能

### 6.2 实现步骤

如果要实现：

1. **whixp 层**:
   - 新增 `lib/src/plugins/reactions/` 目录
   - 实现 `ReactionsStanza` 类
   - 实现 `ReactionsPlugin` 处理器

2. **arise_edx Data 层**:
   - 新增 `MessageReactions` 表
   - 新增 `ReactionRepository`

3. **arise_edx Domain 层**:
   - 新增 `Reaction` 实体
   - 新增 `AddReactionUseCase`, `RemoveReactionUseCase`

4. **arise_edx Presentation 层**:
   - 修改消息气泡组件，添加反应栏
   - 新增反应选择器 UI

---

## 7. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/ReactionManager.java` | 反应管理 |
| Conversations | `entities/Reaction.java` | 反应实体 |
| Conversations | `xmpp/stanzas/Reactions.java` | Stanza 定义 |
| whixp | - | 无实现 |
| arise_edx | - | 无实现 |

---

## 8. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | ✅ 完整实现，包括 MUC 支持和聚合显示 |
| **whixp** | ❌ 完全不支持 |
| **arise_edx** | ❌ 未实现 |
| **实现阻塞** | whixp 需要先添加 XEP-0444 支持 |
| **优先级建议** | Post-MVP，核心消息功能完成后再实现 |

**消息反应是增强用户体验的功能，但由于 whixp 缺乏支持，实现成本较高。建议作为 Post-MVP 功能规划。**

---

**最后更新**: 2026-01-01
