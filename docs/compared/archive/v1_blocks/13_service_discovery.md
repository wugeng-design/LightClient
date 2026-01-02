# Block 13: 服务发现 (XEP-0030)

> 对比 Conversations、whixp、arise_edx 的服务发现实现

---

## 1. 功能概述

**XEP-0030 Service Discovery** 是 XMPP 的基础协议，用于发现实体的功能和服务：

1. **disco#info**: 查询实体支持的功能 (features) 和身份 (identities)
2. **disco#items**: 查询实体提供的服务/项目列表
3. **Entity Capabilities** (XEP-0115/0390): 功能缓存，减少查询次数
4. **应用场景**:
   - 检测服务器支持的 XEP
   - 发现 MUC 服务地址
   - 检查对方是否支持回执/编辑/加密

---

## 2. 三方实现对比

### 2.1 Conversations - 完整实现

**DiscoManager.java** (583 行):

```java
public class DiscoManager extends AbstractManager {

    // 运行时缓存
    private final Map<Jid, InfoQuery> entityInformation = new HashMap<>();
    private final Map<Jid, ImmutableSet<Jid>> discoItems = new HashMap<>();
    private final Map<String, Jid> commands = new HashMap<>();

    // 静态功能声明
    private final List<String> STATIC_FEATURES = Arrays.asList(
        Namespace.JINGLE,
        Namespace.MUC,
        Namespace.OOB,
        Namespace.ENTITY_CAPABILITIES,
        Namespace.DISCO_INFO,
        Namespace.PING,
        Namespace.VERSION,
        Namespace.CHAT_STATES,
        Namespace.REACTIONS
    );

    // 查询 disco#info（带缓存）
    public ListenableFuture<Void> infoOrCache(
            final Entity entity,
            final String node,
            final EntityCapabilities.Hash hash) {
        if (loadFromCache(entity, node, hash)) {
            return Futures.immediateFuture(null);
        }
        return Futures.transform(
            info(entity, node, hash),
            f -> null,
            MoreExecutors.directExecutor());
    }

    // 从缓存加载
    public boolean loadFromCache(
            final Entity entity,
            final String node,
            final EntityCapabilities.Hash hash) {
        final var cached = getDatabase().getInfoQuery(hash);
        if (cached != null && Config.ENABLE_CAPS_CACHE) {
            this.put(entity.address, cached);
            return true;
        }
        return false;
    }

    // 查询 disco#info
    public ListenableFuture<InfoQuery> info(
            final Entity entity,
            @Nullable final String node,
            final EntityCapabilities.Hash hash) {

        final var iqRequest = new Iq(Iq.Type.GET);
        iqRequest.setTo(entity.address);
        final InfoQuery infoQueryRequest = iqRequest.addExtension(new InfoQuery());
        if (node != null) {
            infoQueryRequest.setNode(node);
        }

        final var future = connection.sendIqPacket(iqRequest);
        return Futures.transform(future, iqResult -> {
            final var infoQuery = iqResult.getExtension(InfoQuery.class);

            // 缓存结果
            this.put(entity.address, infoQuery);

            // 计算 Entity Capabilities hash
            final var caps = EntityCapabilities.hash(infoQuery);
            final var caps2 = EntityCapabilities2.hash(infoQuery);

            // 验证 hash 匹配
            if (hash instanceof EntityCapabilities.EntityCapsHash) {
                checkMatch(hash, caps, EntityCapabilities.EntityCapsHash.class);
            }

            // 存入数据库缓存
            if (shouldCache(infoQuery)) {
                getDatabase().insertCapsCache(caps, caps2, infoQuery);
            }

            return infoQuery;
        }, MoreExecutors.directExecutor());
    }

    // 查询 disco#items
    public ListenableFuture<Collection<Item>> items(
            final Entity.DiscoItem entity,
            @Nullable final String node) {

        final var iqPacket = new Iq(Iq.Type.GET);
        iqPacket.setTo(entity.address);
        final ItemsQuery itemsQueryRequest = iqPacket.addExtension(new ItemsQuery());
        if (node != null) {
            itemsQueryRequest.setNode(node);
        }

        final var future = connection.sendIqPacket(iqPacket);
        return Futures.transform(future, iqResult -> {
            final var itemsQuery = iqResult.getExtension(ItemsQuery.class);
            final var items = itemsQuery.getExtensions(Item.class);

            // 过滤有效项
            final var validItems = Collections2.filter(items, i -> Objects.nonNull(i.getJid()));

            // 缓存结果
            if (node == null) {
                this.discoItems.put(entity.address, ImmutableSet.copyOf(
                    Collections2.transform(validItems, Item::getJid)));
            }

            return validItems;
        }, MoreExecutors.directExecutor());
    }

    // 检查服务器是否支持某功能
    public boolean hasServerFeature(final String feature) {
        final var infoQuery = this.get(getAccount().getDomain());
        return infoQuery != null && infoQuery.hasFeature(feature);
    }

    // 检查账户是否支持某功能
    public boolean hasAccountFeature(final String feature) {
        final var infoQuery = this.get(getAccount().getJid().asBareJid());
        return infoQuery != null && infoQuery.hasFeature(feature);
    }

    // 按功能查找服务
    public Map<Jid, InfoQuery> findDiscoItemsByFeature(final String feature) {
        return Maps.filterValues(getServerItems(), v -> v.hasFeature(feature));
    }

    // 响应 disco#info 请求
    public void handleInfoQuery(final Iq request) {
        final var nodeRequest = request.getExtension(InfoQuery.class).getNode();
        final ServiceDescription serviceDescription;

        if (Strings.isNullOrEmpty(nodeRequest)) {
            serviceDescription = getServiceDescription();
        } else {
            // 根据 node 查找缓存的描述
            final var hash = buildHashFromNode(nodeRequest);
            final var cached = getManager(PresenceManager.class)
                .getCachedServiceDescription(hash);
            if (cached != null) {
                serviceDescription = cached;
            } else {
                connection.sendErrorFor(request, new Condition.ItemNotFound());
                return;
            }
        }

        connection.sendResultFor(request, serviceDescription.asInfoQuery());
    }
}
```

### 2.2 whixp - 基础实现

**disco/info.dart** (122 行):

```dart
/// Disco information IQ stanza
class DiscoInformation extends IQStanza {
  final String? node;
  final identities = <Identity>[];
  final features = <Feature>[];

  DiscoInformation({this.node});

  factory DiscoInformation.fromXML(XmlElement node) {
    final info = DiscoInformation(node: nod);

    for (final child in node.children.whereType<XmlElement>()) {
      switch (child.localName) {
        case 'identity':
          info.identities.add(Identity.fromXML(child));
        case 'feature':
          info.features.add(Feature.fromXML(child));
      }
    }

    return info;
  }

  void addIdentity(String name, String category, {String? type}) {
    identities.add(Identity(name: name, category: category, type: type));
  }

  void addFeature(List<String> namespaces) {
    for (final namespace in namespaces) {
      features.add(Feature(variable: namespace));
    }
  }
}

/// Entity identity
class Identity {
  final String name;
  final String category;
  final String? type;
}

/// Feature
class Feature {
  final String variable;
}
```

**disco/items.dart**: 类似结构，支持 disco#items 查询

### 2.3 arise_edx - 事件驱动实现

**parsed_iq_disco.dart** (106 行):

```dart
/// 服务发现 - 信息查询（Disco#info）
class ParsedDiscoInfoIQ extends ParsedIQ {
  final List<DiscoIdentity> identities;
  final List<String> features;
  final String? node;

  const ParsedDiscoInfoIQ({
    required super.id,
    super.from,
    super.to,
    required super.type,
    required this.identities,
    required this.features,
    this.node,
  });

  /// 是否支持某个功能
  bool hasFeature(String feature) => features.contains(feature);
}

/// 服务发现身份
class DiscoIdentity {
  final String category;  // 'client', 'server', 'conference'
  final String type;      // 'pc', 'phone', 'text'
  final String? name;
}

/// 服务发现 - 项目查询（Disco#items）
class ParsedDiscoItemsIQ extends ParsedIQ {
  final List<DiscoItem> items;
  final String? node;
}

/// 服务发现项目
class DiscoItem {
  final String xmppJid;
  final String? name;
  final String? node;
}
```

**discovery_events.dart** (116 行):

```dart
/// Entity capabilities discovered (XEP-0115)
class CapabilitiesDiscovered extends IMEvent {
  final String userBareJid;
  final Set<String> features;
  final String? node;
  final String? verificationString;

  bool hasFeature(String feature) => features.contains(feature);
}

/// Service discovery result (XEP-0030)
class ServiceDiscovered extends IMEvent {
  final String userBareJid;
  final List<ServiceIdentity> identities;
  final Set<String> features;
  final List<ServiceItem> items;
}

/// External service discovered (XEP-0215 STUN/TURN)
class ExternalServiceDiscovered extends IMEvent {
  final String serviceType;  // 'stun', 'turn'
  final String host;
  final int port;
  final String? username;
  final String? password;
  final int? ttl;
}
```

---

## 3. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **disco#info 查询** | ✅ | ✅ | ✅ | 完整 |
| **disco#items 查询** | ✅ | ✅ | ✅ | 完整 |
| **disco#info 响应** | ✅ | ⚠️ 基础 | ❌ | 可改进 |
| **Entity Caps (XEP-0115)** | ✅ | ⚠️ 部分 | ✅ 事件 | 完整 |
| **Entity Caps 2 (XEP-0390)** | ✅ | ❌ | ❌ | 可改进 |
| **数据库缓存** | ✅ | ❌ | ❌ | 可改进 |
| **内存缓存** | ✅ | ❌ | ❌ | 可改进 |
| **hasServerFeature()** | ✅ | ❌ | ⚠️ 事件 | 可改进 |
| **hasAccountFeature()** | ✅ | ❌ | ⚠️ 事件 | 可改进 |
| **findByFeature()** | ✅ | ❌ | ❌ | 可改进 |
| **版本查询响应** | ✅ | ❌ | ❌ | 可改进 |
| **Ad-hoc Commands** | ✅ | ❌ | ❌ | 低优先级 |

---

## 4. 服务发现流程

### 4.1 连接时发现

```
连接成功
    ↓
查询服务器 disco#info
    ↓
缓存服务器功能 (SM, MAM, Carbons, etc.)
    ↓
查询服务器 disco#items
    ↓
发现子服务 (conference.domain, proxy.domain)
    ↓
查询每个子服务的 disco#info
    ↓
找到 MUC 服务、文件上传服务等
```

### 4.2 聊天时发现

```
开始与用户聊天
    ↓
检查用户 Presence 中的 caps
    ↓
有 caps? → 从缓存加载
    ↓
无缓存? → 发送 disco#info 查询
    ↓
解析功能列表 (receipts, corrections, etc.)
    ↓
发送 CapabilitiesDiscovered 事件
    ↓
UI 根据能力显示/隐藏功能
```

---

## 5. 常用功能命名空间

| 功能 | 命名空间 | 说明 |
|------|----------|------|
| 消息回执 | `urn:xmpp:receipts` | XEP-0184 |
| 聊天标记 | `urn:xmpp:chat-markers:0` | XEP-0333 |
| 消息编辑 | `urn:xmpp:message-correct:0` | XEP-0308 |
| 消息撤回 | `urn:xmpp:message-retract:1` | XEP-0424 |
| MAM | `urn:xmpp:mam:2` | XEP-0313 |
| Carbons | `urn:xmpp:carbons:2` | XEP-0280 |
| SM | `urn:xmpp:sm:3` | XEP-0198 |
| MUC | `http://jabber.org/protocol/muc` | XEP-0045 |
| 反应 | `urn:xmpp:reactions:0` | XEP-0444 |

---

## 6. 改进建议

### 6.1 添加功能缓存

```dart
// arise_edx 可添加 DiscoCache
class DiscoCache {
  final Map<String, Set<String>> _serverFeatures = {};
  final Map<String, Set<String>> _userCapabilities = {};

  bool hasServerFeature(String serverDomain, String feature) {
    return _serverFeatures[serverDomain]?.contains(feature) ?? false;
  }

  bool hasUserCapability(String userBareJid, String feature) {
    return _userCapabilities[userBareJid]?.contains(feature) ?? false;
  }

  void cacheServerFeatures(String serverDomain, Set<String> features) {
    _serverFeatures[serverDomain] = features;
  }

  void cacheUserCapabilities(String userBareJid, Set<String> features) {
    _userCapabilities[userBareJid] = features;
  }
}
```

### 6.2 添加便捷查询方法

```dart
// 在 DataSyncCoordinator 或专门的 DiscoManager 中
class DiscoManager {
  final DiscoCache _cache;

  /// 检查是否支持消息回执
  bool supportsReceipts(String userBareJid) {
    return _cache.hasUserCapability(userBareJid, 'urn:xmpp:receipts');
  }

  /// 检查是否支持消息编辑
  bool supportsCorrections(String userBareJid) {
    return _cache.hasUserCapability(userBareJid, 'urn:xmpp:message-correct:0');
  }

  /// 检查服务器是否支持 MAM
  bool serverSupportsMAM() {
    return _cache.hasServerFeature(_serverDomain, 'urn:xmpp:mam:2');
  }
}
```

---

## 7. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/DiscoManager.java` | 服务发现管理 |
| Conversations | `model/disco/info/InfoQuery.java` | disco#info 模型 |
| Conversations | `model/disco/items/ItemsQuery.java` | disco#items 模型 |
| whixp | `lib/src/plugins/disco/info.dart` | disco#info stanza |
| whixp | `lib/src/plugins/disco/items.dart` | disco#items stanza |
| arise_edx | `data/stanzas/parsed_iq_disco.dart` | 解析后的 disco IQ |
| arise_edx | `domain/events/discovery_events.dart` | 发现事件 |

---

## 8. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | ✅ 完整实现，包括缓存和 Entity Caps 2 |
| **whixp** | ✅ 基础 stanza 支持 |
| **arise_edx** | ✅ 事件驱动，解析完整 |
| **待改进** | 功能缓存、便捷查询方法 |

**arise_edx 的服务发现基础已完整，但缺少功能缓存和便捷查询方法。建议添加 DiscoCache 以支持快速功能检测。**

---

**最后更新**: 2026-01-01
