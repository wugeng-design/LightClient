# Block 14: 发布订阅 (XEP-0060)

> 对比 Conversations、whixp、arise_edx 的 PubSub 实现

---

## 1. 功能概述

**XEP-0060 Publish-Subscribe** 是 XMPP 的核心扩展，用于发布/订阅模式：

1. **节点管理**: 创建、配置、删除节点
2. **发布/撤回**: 发布条目、撤回已发布内容
3. **订阅管理**: 订阅/取消订阅节点
4. **事件通知**: 实时接收节点更新
5. **应用场景**:
   - 书签同步 (XEP-0048/0402)
   - 用户头像 (XEP-0084)
   - 用户昵称 (XEP-0172)
   - vCard4 (XEP-0292)
   - OMEMO 密钥分发

---

## 2. 三方实现对比

### 2.1 Conversations - 完整实现

**PubSubManager.java** (400 行):

```java
public class PubSubManager extends AbstractManager {

    // 获取节点条目
    public ListenableFuture<PubSub> fetchItems(
            final Jid service,
            final String node,
            final Collection<String> ids) {

        final var iq = new Iq(Iq.Type.GET);
        iq.setTo(service);
        final var pubsub = iq.addExtension(new PubSub());
        final var items = pubsub.addExtension(new Items());
        items.setNode(node);

        for (final String id : ids) {
            final var item = items.addExtension(new Item());
            item.setId(id);
        }

        return connection.sendIqPacket(iq);
    }

    // 获取所有条目
    public ListenableFuture<PubSub> fetchItems(
            final Jid service,
            final String node) {

        final var iq = new Iq(Iq.Type.GET);
        iq.setTo(service);
        final var pubsub = iq.addExtension(new PubSub());
        final var items = pubsub.addExtension(new Items());
        items.setNode(node);

        return connection.sendIqPacket(iq);
    }

    // 发布条目
    public ListenableFuture<Iq> publish(
            final Jid service,
            final String node,
            final Item item,
            final PublishOptions publishOptions) {

        final var iq = new Iq(Iq.Type.SET);
        iq.setTo(service);
        final var pubsub = iq.addExtension(new PubSub());
        final var publish = pubsub.addExtension(new Publish());
        publish.setNode(node);
        publish.addExtension(item);

        if (publishOptions != null) {
            pubsub.addExtension(publishOptions);
        }

        return connection.sendIqPacket(iq);
    }

    // 撤回条目
    public ListenableFuture<Iq> retract(
            final Jid service,
            final String node,
            final String itemId) {

        final var iq = new Iq(Iq.Type.SET);
        iq.setTo(service);
        final var pubsub = iq.addExtension(new PubSub());
        final var retract = pubsub.addExtension(new Retract());
        retract.setNode(node);

        final var item = retract.addExtension(new Item());
        item.setId(itemId);

        return connection.sendIqPacket(iq);
    }

    // 处理 PubSub 事件消息
    public void handleEvent(final Message message) {
        final var event = message.getExtension(Event.class);
        if (event == null) return;

        final var items = event.getExtension(Items.class);
        final var purge = event.getExtension(Purge.class);
        final var delete = event.getExtension(Delete.class);

        if (items != null) {
            handleItems(message.getFrom(), items);
        } else if (purge != null) {
            handlePurge(message.getFrom(), purge);
        } else if (delete != null) {
            handleDelete(message.getFrom(), delete);
        }
    }

    // 处理条目更新
    private void handleItems(final Jid from, final Items items) {
        final String node = items.getNode();

        // 根据节点类型分发
        switch (node) {
            case Namespace.AVATAR_DATA:
                handleAvatarData(from, items);
                break;
            case Namespace.AVATAR_METADATA:
                handleAvatarMetadata(from, items);
                break;
            case Namespace.NICK:
                handleNickname(from, items);
                break;
            case Namespace.BOOKMARKS2:
                handleBookmarks(from, items);
                break;
            // ... 更多节点处理
        }
    }

    // 创建节点
    public ListenableFuture<Iq> createNode(
            final Jid service,
            final String node,
            final NodeConfiguration config) {

        final var iq = new Iq(Iq.Type.SET);
        iq.setTo(service);
        final var pubsub = iq.addExtension(new PubSub());
        final var create = pubsub.addExtension(new Create());
        create.setNode(node);

        if (config != null) {
            pubsub.addExtension(config);
        }

        return connection.sendIqPacket(iq);
    }
}
```

### 2.2 whixp - 完整实现

**pubsub.dart** (528 行):

```dart
/// PubSub manager for XEP-0060
class PubSub {
  final Whixp _whixp;

  PubSub(this._whixp);

  /// Create a new pubsub node
  Future<IQ?> createNode(
    JabberID jid,
    String node, {
    Map<String, String>? config,
    String? nodeType,
  }) async {
    final iq = _whixp.makeIQSet(ito: jid);
    final pubsub = PubSubStanza();

    final create = XMLBase()
      ..element = XmlElement(XmlName('create'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB');
    create['node'] = node;

    if (nodeType != null) {
      create['type'] = nodeType;
    }

    pubsub.append(create.element!);

    if (config != null) {
      final configureElement = _buildConfigElement(config);
      pubsub.append(configureElement);
    }

    iq.append(pubsub.element!);
    return _whixp.sendIQ(iq);
  }

  /// Delete a pubsub node
  Future<IQ?> deleteNode(JabberID jid, String node) async {
    final iq = _whixp.makeIQSet(ito: jid);
    final pubsubOwner = PubSubOwnerStanza();

    final delete = XMLBase()
      ..element = XmlElement(XmlName('delete'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB_OWNER');
    delete['node'] = node;

    pubsubOwner.append(delete.element!);
    iq.append(pubsubOwner.element!);

    return _whixp.sendIQ(iq);
  }

  /// Get node configuration
  Future<Map<String, String>?> getNodeConfig(
    JabberID jid,
    String node,
  ) async {
    final iq = _whixp.makeIQGet(ito: jid);
    final pubsubOwner = PubSubOwnerStanza();

    final configure = XMLBase()
      ..element = XmlElement(XmlName('configure'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB_OWNER');
    configure['node'] = node;

    pubsubOwner.append(configure.element!);
    iq.append(pubsubOwner.element!);

    final result = await _whixp.sendIQ(iq);
    if (result == null) return null;

    return _parseConfig(result);
  }

  /// Set node configuration
  Future<IQ?> setNodeConfig(
    JabberID jid,
    String node,
    Map<String, String> config,
  ) async {
    final iq = _whixp.makeIQSet(ito: jid);
    final pubsubOwner = PubSubOwnerStanza();

    final configure = XMLBase()
      ..element = XmlElement(XmlName('configure'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB_OWNER');
    configure['node'] = node;

    final form = _buildFormElement(config);
    configure.element!.children.add(form);

    pubsubOwner.append(configure.element!);
    iq.append(pubsubOwner.element!);

    return _whixp.sendIQ(iq);
  }

  /// Subscribe to a node
  Future<IQ?> subscribe(
    JabberID jid,
    String node,
    JabberID subscriber,
  ) async {
    final iq = _whixp.makeIQSet(ito: jid);
    final pubsub = PubSubStanza();

    final subscribe = XMLBase()
      ..element = XmlElement(XmlName('subscribe'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB');
    subscribe['node'] = node;
    subscribe['jid'] = subscriber.toString();

    pubsub.append(subscribe.element!);
    iq.append(pubsub.element!);

    return _whixp.sendIQ(iq);
  }

  /// Unsubscribe from a node
  Future<IQ?> unsubscribe(
    JabberID jid,
    String node,
    JabberID subscriber,
  ) async {
    final iq = _whixp.makeIQSet(ito: jid);
    final pubsub = PubSubStanza();

    final unsubscribe = XMLBase()
      ..element = XmlElement(XmlName('unsubscribe'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB');
    unsubscribe['node'] = node;
    unsubscribe['jid'] = subscriber.toString();

    pubsub.append(unsubscribe.element!);
    iq.append(pubsub.element!);

    return _whixp.sendIQ(iq);
  }

  /// Get node subscriptions
  Future<List<PubSubSubscription>> getNodeSubscriptions(
    JabberID jid,
    String node,
  ) async {
    final iq = _whixp.makeIQGet(ito: jid);
    final pubsubOwner = PubSubOwnerStanza();

    final subscriptions = XMLBase()
      ..element = XmlElement(XmlName('subscriptions'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB_OWNER');
    subscriptions['node'] = node;

    pubsubOwner.append(subscriptions.element!);
    iq.append(pubsubOwner.element!);

    final result = await _whixp.sendIQ(iq);
    return _parseSubscriptions(result);
  }

  /// Publish vCard4 (XEP-0292)
  Future<IQ?> publishVCard4(VCard4 vcard) async {
    final jid = _whixp.jid;
    if (jid == null) return null;

    final iq = _whixp.makeIQSet(ito: jid.bare);
    final pubsub = PubSubStanza();

    final publish = XMLBase()
      ..element = XmlElement(XmlName('publish'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB');
    publish['node'] = WhixpUtils.getNamespace('VCARD4');

    final item = XmlElement(XmlName('item'));
    item.setAttribute('id', 'current');
    item.children.add(vcard.toXML());

    publish.element!.children.add(item);
    pubsub.append(publish.element!);
    iq.append(pubsub.element!);

    return _whixp.sendIQ(iq);
  }

  /// Retrieve vCard4
  Future<VCard4?> retrieveVCard4(JabberID jid) async {
    final iq = _whixp.makeIQGet(ito: jid.bare);
    final pubsub = PubSubStanza();

    final items = XMLBase()
      ..element = XmlElement(XmlName('items'))
      ..namespace = WhixpUtils.getNamespace('PUBSUB');
    items['node'] = WhixpUtils.getNamespace('VCARD4');

    pubsub.append(items.element!);
    iq.append(pubsub.element!);

    final result = await _whixp.sendIQ(iq);
    return _parseVCard4(result);
  }
}
```

### 2.3 arise_edx - 事件驱动实现

**pubsub_events.dart** (107 行):

```dart
/// PubSub 事件类型
enum PubSubEventType {
  itemsPublished,   // 条目发布
  itemsRetracted,   // 条目撤回
  nodePurged,       // 节点清空
  nodeDeleted,      // 节点删除
  subscriptionChanged,  // 订阅变更
  configurationChanged, // 配置变更
}

/// PubSub 事件接收
class PubSubEventReceived extends IMEvent {
  final String serviceJid;
  final String node;
  final PubSubEventType pubSubEventType;
  final Map<String, dynamic> payload;

  const PubSubEventReceived({
    required this.serviceJid,
    required this.node,
    required this.pubSubEventType,
    required this.payload,
  });

  /// 获取发布的条目
  List<PubSubItem> get items =>
      (payload['items'] as List?)?.cast<PubSubItem>() ?? [];

  /// 获取撤回的条目 ID
  List<String> get retractedIds =>
      (payload['retracted_ids'] as List?)?.cast<String>() ?? [];
}

/// PubSub 条目
class PubSubItem {
  final String id;
  final String? publisher;
  final Map<String, dynamic> content;

  const PubSubItem({
    required this.id,
    this.publisher,
    required this.content,
  });
}

/// 书签更新事件（PubSub 的具体应用）
class BookmarksUpdated extends IMEvent {
  final BookmarkUpdateType updateType;
  final String roomJid;
  final String? roomName;
  final bool? autoJoin;

  const BookmarksUpdated({
    required this.updateType,
    required this.roomJid,
    this.roomName,
    this.autoJoin,
  });
}

/// 书签更新类型
enum BookmarkUpdateType {
  added,
  modified,
  removed,
}

/// vCard 更新事件
class VCardUpdated extends IMEvent {
  final String userBareJid;
  final String? nickname;
  final String? avatarHash;

  const VCardUpdated({
    required this.userBareJid,
    this.nickname,
    this.avatarHash,
  });
}
```

---

## 3. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **创建节点** | ✅ createNode() | ✅ createNode() | ❌ | 可通过 whixp |
| **删除节点** | ✅ deleteNode() | ✅ deleteNode() | ❌ | 可通过 whixp |
| **获取配置** | ✅ getConfig() | ✅ getNodeConfig() | ❌ | 可通过 whixp |
| **设置配置** | ✅ setConfig() | ✅ setNodeConfig() | ❌ | 可通过 whixp |
| **发布条目** | ✅ publish() | ⚠️ 需封装 | ❌ | 需添加 |
| **撤回条目** | ✅ retract() | ⚠️ 需封装 | ❌ | 需添加 |
| **获取条目** | ✅ fetchItems() | ⚠️ 需封装 | ❌ | 需添加 |
| **订阅节点** | ✅ subscribe() | ✅ subscribe() | ❌ | 可通过 whixp |
| **取消订阅** | ✅ unsubscribe() | ✅ unsubscribe() | ❌ | 可通过 whixp |
| **事件处理** | ✅ handleEvent() | ⚠️ 回调 | ✅ 事件 | 完整 |
| **vCard4 发布** | ✅ | ✅ publishVCard4() | ⚠️ 事件 | 需整合 |
| **头像 PEP** | ✅ | ⚠️ 需封装 | ⚠️ 事件 | 需整合 |
| **书签 PEP** | ✅ | ⚠️ 需封装 | ✅ 事件 | 完整 |

---

## 4. PubSub 工作流程

### 4.1 发布流程

```
应用层调用发布 API
    ↓
构建 PubSub IQ (type=set)
    ↓
    <iq type="set">
      <pubsub xmlns="...">
        <publish node="storage:bookmarks">
          <item id="room@conference.example">
            <conference name="Room" autojoin="true"/>
          </item>
        </publish>
      </pubsub>
    </iq>
    ↓
服务器存储并广播
    ↓
订阅者收到 Message 事件
```

### 4.2 事件接收流程

```
收到 PubSub Message
    ↓
解析 <event> 元素
    ↓
识别事件类型 (items/retract/purge/delete)
    ↓
根据节点分发到对应处理器
    ↓
触发 IMEvent (BookmarksUpdated, VCardUpdated 等)
    ↓
UI 层响应更新
```

---

## 5. 常用 PubSub 节点

| 节点 | 命名空间 | 用途 | XEP |
|------|----------|------|-----|
| 书签 | `urn:xmpp:bookmarks:1` | 群聊书签 | XEP-0402 |
| 头像数据 | `urn:xmpp:avatar:data` | 头像二进制 | XEP-0084 |
| 头像元数据 | `urn:xmpp:avatar:metadata` | 头像信息 | XEP-0084 |
| 昵称 | `http://jabber.org/protocol/nick` | 用户昵称 | XEP-0172 |
| vCard4 | `urn:ietf:params:xml:ns:vcard-4.0` | 名片 | XEP-0292 |
| OMEMO 设备 | `eu.siacs.conversations.axolotl.devicelist` | 设备列表 | XEP-0384 |

---

## 6. 改进建议

### 6.1 添加 PubSub 便捷方法

```dart
// arise_edx 可添加 PubSubService
class PubSubService {
  final Whixp _whixp;

  /// 发布条目到 PEP 节点
  Future<void> publishToPep(String node, String itemId, XmlElement content) async {
    final jid = _whixp.jid;
    if (jid == null) return;

    final iq = _whixp.makeIQSet(ito: jid.bare);
    // ... 构建 PubSub stanza
    await _whixp.sendIQ(iq);
  }

  /// 获取 PEP 节点条目
  Future<List<XmlElement>> fetchFromPep(String node, {List<String>? itemIds}) async {
    final jid = _whixp.jid;
    if (jid == null) return [];

    final iq = _whixp.makeIQGet(ito: jid.bare);
    // ... 构建查询 stanza
    final result = await _whixp.sendIQ(iq);
    return _parseItems(result);
  }

  /// 撤回 PEP 条目
  Future<void> retractFromPep(String node, String itemId) async {
    final jid = _whixp.jid;
    if (jid == null) return;

    final iq = _whixp.makeIQSet(ito: jid.bare);
    // ... 构建撤回 stanza
    await _whixp.sendIQ(iq);
  }
}
```

### 6.2 整合现有事件

```dart
// 在 DataSyncCoordinator 中统一处理 PubSub 事件
void _handlePubSubEvent(PubSubEventReceived event) {
  switch (event.node) {
    case 'urn:xmpp:bookmarks:1':
      _handleBookmarkEvent(event);
      break;
    case 'urn:xmpp:avatar:metadata':
      _handleAvatarEvent(event);
      break;
    case 'http://jabber.org/protocol/nick':
      _handleNicknameEvent(event);
      break;
  }
}
```

---

## 7. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/PubSubManager.java` | PubSub 管理 |
| Conversations | `model/pubsub/PubSub.java` | Stanza 定义 |
| Conversations | `model/pubsub/Items.java` | Items 元素 |
| Conversations | `model/pubsub/Event.java` | 事件元素 |
| whixp | `lib/src/plugins/pubsub.dart` | PubSub 实现 |
| whixp | `lib/src/stanza/pubsub.dart` | Stanza 定义 |
| arise_edx | `domain/events/pubsub_events.dart` | 事件定义 |
| arise_edx | `data/stanzas/parsed_message_pubsub.dart` | 解析逻辑 |

---

## 8. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | ✅ 完整实现，包括事件分发和节点管理 |
| **whixp** | ✅ 完整底层支持，部分高层 API 需封装 |
| **arise_edx** | ⚠️ 事件驱动接收完整，主动发布需通过 whixp |
| **待改进** | 添加 PubSubService 封装常用操作 |

**arise_edx 的 PubSub 事件接收已完整，但主动发布操作需要通过 whixp 的 PubSub 类。建议添加 PubSubService 统一封装常用操作。**

---

**最后更新**: 2026-01-01
