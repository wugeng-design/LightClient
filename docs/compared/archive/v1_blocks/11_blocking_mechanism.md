# Block 11: 黑名单机制 (XEP-0191)

> 对比 Conversations、whixp、arise_edx 的用户拉黑功能实现

---

## 1. 功能概述

**XEP-0191 Blocking Command** 允许用户阻止特定 JID 的通信：

1. **获取黑名单**: 查询当前已拉黑的用户列表
2. **拉黑用户**: 阻止接收来自特定 JID 的消息和 presence
3. **取消拉黑**: 恢复与特定 JID 的通信
4. **服务器推送**: 实时接收黑名单变更通知
5. **垃圾举报** (XEP-0377): 可选的垃圾邮件举报功能

---

## 2. 三方实现对比

### 2.1 Conversations - 完整实现

**BlockingManager.java** (233 行):

```java
public class BlockingManager extends AbstractManager {

    private final HashSet<Jid> blocklist = new HashSet<>();

    // 请求黑名单
    public void request() {
        final var future = this.connection.sendIqPacket(
            new Iq(Iq.Type.GET, new Blocklist())
        );

        Futures.addCallback(future, new FutureCallback<>() {
            @Override
            public void onSuccess(final Iq result) {
                final var blocklist = result.getExtension(Blocklist.class);
                if (blocklist == null) return;

                final var addresses = itemsAsAddresses(blocklist.getItems());
                setBlocklist(addresses);
                removeBlockedConversations(addresses);
                service.updateBlocklistUi(OnUpdateBlocklist.Status.BLOCKED);
            }

            @Override
            public void onFailure(@NonNull final Throwable throwable) {
                Log.w(Config.LOGTAG, "could not retrieve blocklist", throwable);
            }
        }, MoreExecutors.directExecutor());
    }

    // 处理服务器推送的拉黑通知
    public void pushBlock(final Iq request) {
        if (connection.fromServer(request)) {
            final var block = request.getExtension(Block.class);
            final var addresses = itemsAsAddresses(block.getItems());

            synchronized (this.blocklist) {
                this.blocklist.addAll(addresses);
            }

            this.removeBlockedConversations(addresses);
            this.service.updateBlocklistUi(OnUpdateBlocklist.Status.BLOCKED);
            this.connection.sendResultFor(request);
        } else {
            this.connection.sendErrorFor(request, new Condition.Forbidden());
        }
    }

    // 处理服务器推送的取消拉黑通知
    public void pushUnblock(final Iq request) {
        if (connection.fromServer(request)) {
            final var unblock = request.getExtension(Unblock.class);
            final var address = itemsAsAddresses(unblock.getItems());

            synchronized (this.blocklist) {
                this.blocklist.removeAll(address);
            }

            this.service.updateBlocklistUi(OnUpdateBlocklist.Status.UNBLOCKED);
            this.connection.sendResultFor(request);
        } else {
            this.connection.sendErrorFor(request, new Condition.Forbidden());
        }
    }

    // 拉黑用户（支持垃圾举报）
    public boolean block(
            @NonNull final Blockable blockable,
            final boolean reportSpam,
            @Nullable final String serverMsgId) {

        final var address = blockable.getBlockedAddress();
        final var iq = new Iq(Iq.Type.SET);
        final var block = iq.addExtension(new Block());
        final var item = block.addExtension(new Item());
        item.setJid(address);

        // XEP-0377: 垃圾邮件举报
        if (reportSpam) {
            final var report = item.addExtension(new Report());
            report.setReason(Namespace.REPORTING_REASON_SPAM);
            if (serverMsgId != null) {
                report.addExtension(new StanzaId(serverMsgId));
            }
        }

        final var future = this.connection.sendIqPacket(iq);
        Futures.addCallback(future, new FutureCallback<>() {
            @Override
            public void onSuccess(Iq result) {
                synchronized (blocklist) {
                    blocklist.add(address);
                }
                service.updateBlocklistUi(OnUpdateBlocklist.Status.BLOCKED);
            }

            @Override
            public void onFailure(@NonNull Throwable throwable) {
                Log.d(Config.LOGTAG, "could not block " + address, throwable);
            }
        }, MoreExecutors.directExecutor());

        // 移除被拉黑用户的会话
        if (address.isFullJid()) {
            return false;
        } else if (service.removeBlockedConversations(getAccount(), address)) {
            service.updateConversationUi();
            return true;
        } else {
            return false;
        }
    }

    // 取消拉黑
    public void unblock(@NonNull final Blockable blockable) {
        final var address = blockable.getBlockedAddress();
        final var iq = new Iq(Iq.Type.SET);
        final var unblock = iq.addExtension(new Unblock());
        final var item = unblock.addExtension(new Item());
        item.setJid(address);

        final var future = this.connection.sendIqPacket(iq);
        Futures.addCallback(future, new FutureCallback<Iq>() {
            @Override
            public void onSuccess(Iq result) {
                synchronized (blocklist) {
                    blocklist.remove(address);
                }
                service.updateBlocklistUi(OnUpdateBlocklist.Status.UNBLOCKED);
            }

            @Override
            public void onFailure(@NonNull Throwable t) {
                Log.d(Config.LOGTAG, "could not unblock " + address, t);
            }
        }, MoreExecutors.directExecutor());
    }

    // 获取黑名单
    public ImmutableSet<Jid> getBlocklist() {
        synchronized (this.blocklist) {
            return ImmutableSet.copyOf(this.blocklist);
        }
    }

    // 检查服务器是否支持 XEP-0191
    public boolean hasFeature() {
        return getManager(DiscoManager.class).hasServerFeature(Namespace.BLOCKING);
    }

    // 检查服务器是否支持垃圾举报
    public boolean hasSpamReporting() {
        return getManager(DiscoManager.class).hasServerFeature(Namespace.REPORTING);
    }
}
```

### 2.2 whixp - 未实现

**搜索结果**: 无任何 blocking 相关文件

```bash
# Grep 搜索结果
whixp/**/*blocking* → 无结果
whixp/**/*block* → 无结果（除 XmlBuilder block 等无关代码）
```

**状态**: whixp 完全不支持 XEP-0191 Blocking Command

### 2.3 arise_edx - 未实现

**搜索结果**: 仅有 result.dart 中的泛型代码块关键字

```bash
# Grep 搜索结果
im_v2/**/*block* → 只匹配到代码中的 "block" 关键字，非 XEP-0191
```

**状态**: arise_edx 未实现黑名单功能

---

## 3. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **获取黑名单** | ✅ request() | ❌ | ❌ | 未实现 |
| **拉黑用户** | ✅ block() | ❌ | ❌ | 未实现 |
| **取消拉黑** | ✅ unblock() | ❌ | ❌ | 未实现 |
| **服务器推送** | ✅ pushBlock/Unblock | ❌ | ❌ | 未实现 |
| **垃圾举报** | ✅ XEP-0377 | ❌ | ❌ | 未实现 |
| **服务器特性检测** | ✅ hasFeature() | ❌ | ❌ | 未实现 |
| **自动移除会话** | ✅ | ❌ | ❌ | 未实现 |
| **内存缓存** | ✅ HashSet | ❌ | ❌ | 未实现 |

---

## 4. XEP-0191 协议分析

### 4.1 Stanza 结构

**获取黑名单**:

```xml
<!-- 请求 -->
<iq type="get" id="bl1">
  <blocklist xmlns="urn:xmpp:blocking"/>
</iq>

<!-- 响应 -->
<iq type="result" id="bl1">
  <blocklist xmlns="urn:xmpp:blocking">
    <item jid="spam@example.com"/>
    <item jid="annoying@example.org"/>
  </blocklist>
</iq>
```

**拉黑用户**:

```xml
<iq type="set" id="bl2">
  <block xmlns="urn:xmpp:blocking">
    <item jid="user@example.com"/>
  </block>
</iq>
```

**取消拉黑**:

```xml
<iq type="set" id="bl3">
  <unblock xmlns="urn:xmpp:blocking">
    <item jid="user@example.com"/>
  </unblock>
</iq>
```

### 4.2 服务器推送

服务器会主动推送黑名单变更：

```xml
<!-- 拉黑推送 -->
<iq type="set" from="account@server.com">
  <block xmlns="urn:xmpp:blocking">
    <item jid="blocked@example.com"/>
  </block>
</iq>

<!-- 客户端需回复确认 -->
<iq type="result"/>
```

### 4.3 垃圾举报 (XEP-0377)

```xml
<iq type="set" id="bl4">
  <block xmlns="urn:xmpp:blocking">
    <item jid="spammer@example.com">
      <report xmlns="urn:xmpp:reporting:1" reason="urn:xmpp:reporting:spam">
        <stanza-id id="msg-123"/>
      </report>
    </item>
  </block>
</iq>
```

---

## 5. 实现依赖分析

### 5.1 前置条件

如果 arise_edx 要实现黑名单功能：

| 依赖 | whixp 状态 | 备注 |
|------|------------|------|
| Blocklist Stanza | ❌ 需新增 | blocklist/block/unblock 元素 |
| BlockingManager | ❌ 需新增 | 黑名单管理器 |
| IQ 推送处理 | ⚠️ 需扩展 | 处理服务器推送 |

### 5.2 数据库设计

```sql
-- 黑名单表
CREATE TABLE Blocklist (
  id INTEGER PRIMARY KEY,
  blockedBareJid TEXT NOT NULL UNIQUE,  -- 被拉黑的 JID
  blockedAt INTEGER NOT NULL,           -- 拉黑时间
  reason TEXT                           -- 可选原因
);

-- 索引
CREATE INDEX idx_blocklist_jid ON Blocklist(blockedBareJid);
```

### 5.3 业务逻辑

```dart
// 拉黑后的处理
Future<void> blockUser(String bareJid) async {
  // 1. 发送 block IQ
  await _blockingSender.block(bareJid);

  // 2. 更新本地缓存
  _blocklist.add(bareJid);

  // 3. 隐藏/删除相关会话
  await _conversationsDao.hideConversation(bareJid);

  // 4. 过滤该用户的消息
  _messageFilter.addBlockedJid(bareJid);
}
```

---

## 6. 实现建议

### 6.1 优先级评估

| 维度 | 评分 | 说明 |
|------|------|------|
| 用户价值 | ⭐⭐⭐⭐ | 隐私保护，防骚扰 |
| 实现复杂度 | ⭐⭐⭐ | 需要 whixp 新增支持 |
| 依赖阻塞 | 高 | whixp 无支持 |
| 紧迫性 | 中 | MVP 后期需要 |

**建议**: 作为 Post-MVP 功能，用户增长后优先实现

### 6.2 实现步骤

如果要实现：

1. **whixp 层**:
   - 新增 `lib/src/plugins/blocking/` 目录
   - 实现 `BlocklistStanza`, `BlockStanza`, `UnblockStanza`
   - 实现 `BlockingManager` 管理器

2. **arise_edx Data 层**:
   - 新增 `Blocklist` 表
   - 新增 `BlocklistDao`
   - 新增 `BlockingSender`

3. **arise_edx Domain 层**:
   - 新增 `BlockUserUseCase`, `UnblockUserUseCase`
   - 新增 `BlocklistRepository`

4. **arise_edx Presentation 层**:
   - 在联系人详情页添加"拉黑"按钮
   - 新增黑名单管理页面

---

## 7. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/BlockingManager.java` | 黑名单管理 |
| Conversations | `model/blocking/Blocklist.java` | Stanza 定义 |
| Conversations | `model/blocking/Block.java` | 拉黑 Stanza |
| Conversations | `model/blocking/Unblock.java` | 取消拉黑 Stanza |
| Conversations | `ui/BlockContactDialog.java` | 拉黑确认对话框 |
| whixp | - | 无实现 |
| arise_edx | - | 无实现 |

---

## 8. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | ✅ 完整实现，包括垃圾举报和服务器推送 |
| **whixp** | ❌ 完全不支持 |
| **arise_edx** | ❌ 未实现 |
| **实现阻塞** | whixp 需要先添加 XEP-0191 支持 |
| **优先级建议** | Post-MVP，用户增长后实现 |

**黑名单是重要的隐私保护功能，但由于 whixp 缺乏支持，需要先在底层库添加实现。建议作为 Post-MVP 功能规划。**

---

**最后更新**: 2026-01-01
