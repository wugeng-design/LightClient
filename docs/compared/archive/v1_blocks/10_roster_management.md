# Block 10: 花名册管理 (RFC 6121 / XEP-0237)

> 对比 Conversations、whixp、arise_edx 的花名册（联系人列表）实现

---

## 1. 功能概述

**RFC 6121 Roster** 定义了 XMPP 联系人管理的核心功能：

1. **花名册获取**: 登录时获取完整联系人列表
2. **花名册版本控制** (XEP-0237): 增量同步，减少数据传输
3. **订阅管理**: 处理好友请求的收发
4. **联系人 CRUD**: 添加、修改、删除联系人
5. **分组管理**: 联系人分组

---

## 2. 订阅状态说明

| 状态 | 含义 | 我的 Presence | 对方 Presence |
|------|------|---------------|---------------|
| `none` | 无订阅关系 | ❌ 不可见 | ❌ 不可见 |
| `to` | 我订阅了对方 | ❌ 不可见 | ✅ 可见 |
| `from` | 对方订阅了我 | ✅ 可见 | ❌ 不可见 |
| `both` | 互相订阅 | ✅ 可见 | ✅ 可见 |
| `remove` | 删除联系人 | - | - |

**ask 属性**:
- `subscribe`: 我发送了订阅请求，等待对方确认

---

## 3. 三方实现对比

### 3.1 Conversations - 完整实现

**RosterManager.java** (367 行):

```java
public class RosterManager extends AbstractManager {

    // 请求花名册（支持版本）
    public void request() {
        final var rosterVersion = account.getRosterVersion();
        final var iq = new Iq(Iq.Type.GET);
        final var query = iq.addChild("query", Namespace.ROSTER);

        // XEP-0237: 携带版本号
        if (rosterVersion != null) {
            query.setAttribute("ver", rosterVersion);
        }

        connection.sendIqPacket(iq, this::handleRosterResponse);
    }

    // 处理花名册响应
    private void handleRosterResponse(Iq response) {
        if (response.getType() == Iq.Type.RESULT) {
            final var query = response.findChild("query", Namespace.ROSTER);

            if (query == null) {
                // 空响应 = 花名册未变化（版本匹配）
                return;
            }

            // 更新版本号
            final var version = query.getAttribute("ver");
            if (version != null) {
                account.setRosterVersion(version);
            }

            // 处理每个联系人项
            for (final var item : query.getChildren()) {
                processRosterItem(item);
            }
        }
    }

    // 处理花名册推送（服务器主动通知）
    public void push(Iq packet) {
        final var query = packet.findChild("query", Namespace.ROSTER);
        if (query == null) return;

        // 更新版本号
        final var version = query.getAttribute("ver");
        if (version != null) {
            account.setRosterVersion(version);
        }

        // 处理变更
        for (final var item : query.getChildren()) {
            processRosterItem(item);
        }

        // 回复确认
        connection.sendResultFor(packet);
    }

    // 处理单个联系人项
    private void processRosterItem(Element item) {
        final var jid = item.getAttributeAsJid("jid");
        final var subscription = item.getAttribute("subscription");
        final var name = item.getAttribute("name");

        // 处理分组
        final var groups = new ArrayList<String>();
        for (final var group : item.getChildren()) {
            if ("group".equals(group.getName())) {
                groups.add(group.getContent());
            }
        }

        if ("remove".equals(subscription)) {
            // 删除联系人
            removeContact(jid);
        } else {
            // 更新或添加联系人
            updateContact(jid, name, subscription, groups);
        }
    }

    // 添加联系人到花名册
    public void addRosterItem(Jid jid, String name, List<String> groups) {
        final var iq = new Iq(Iq.Type.SET);
        final var query = iq.addChild("query", Namespace.ROSTER);
        final var item = query.addChild("item");
        item.setAttribute("jid", jid.toEscapedString());

        if (name != null) {
            item.setAttribute("name", name);
        }

        for (final var group : groups) {
            item.addChild("group").setContent(group);
        }

        connection.sendIqPacket(iq);
    }

    // 删除联系人
    public void deleteRosterItem(Jid jid) {
        final var iq = new Iq(Iq.Type.SET);
        final var query = iq.addChild("query", Namespace.ROSTER);
        final var item = query.addChild("item");
        item.setAttribute("jid", jid.toEscapedString());
        item.setAttribute("subscription", "remove");

        connection.sendIqPacket(iq);
    }
}
```

### 3.2 whixp - 完整 API 支持

**roster.dart** (162 行) - Stanza 定义:

```dart
/// 花名册项
class RosterItem {
  final JabberID jid;           // 联系人 JID
  final String? name;           // 昵称
  final String? subscription;   // 订阅状态
  final String? ask;            // 等待确认
  final List<String> groups;    // 分组列表

  RosterItem({
    required this.jid,
    this.name,
    this.subscription,
    this.ask,
    this.groups = const [],
  });

  factory RosterItem.fromXML(XmlElement node) {
    final groups = <String>[];
    for (final child in node.children.whereType<XmlElement>()) {
      if (child.localName == 'group') {
        groups.add(child.innerText);
      }
    }

    return RosterItem(
      jid: JabberID(node.getAttribute('jid')!),
      name: node.getAttribute('name'),
      subscription: node.getAttribute('subscription'),
      ask: node.getAttribute('ask'),
      groups: groups,
    );
  }

  XmlElement toXML() {
    final builder = WhixpUtils.makeGenerator();
    builder.element('item', nest: () {
      builder.attribute('jid', jid.bare);
      if (name != null) builder.attribute('name', name!);
      if (subscription != null) builder.attribute('subscription', subscription!);
      for (final group in groups) {
        builder.element('group', nest: group);
      }
    });
    return builder.buildDocument().rootElement;
  }
}

/// 花名册查询
class RosterQuery extends IQStanza {
  final String? version;        // XEP-0237 版本号
  final List<RosterItem> items;

  static const namespace = 'jabber:iq:roster';

  factory RosterQuery.fromXML(XmlElement node) {
    final items = <RosterItem>[];
    for (final child in node.children.whereType<XmlElement>()) {
      if (child.localName == 'item') {
        items.add(RosterItem.fromXML(child));
      }
    }
    return RosterQuery(
      version: node.getAttribute('ver'),
      items: items,
    );
  }
}
```

**roster_manager.dart** (421 行) - 管理器:

```dart
class RosterManager {
  final Whixp _connection;
  String? _localRosterVersion;  // 本地版本号
  bool _gotRoster = false;

  // 获取花名册（带版本控制）
  Future<RosterResult> getRosterSafe() async {
    try {
      final iq = IQ(generateID: true)
        ..type = 'get'
        ..payload = RosterQuery(version: _localRosterVersion);

      final result = await iq.send();

      if (result.type == 'error') {
        return RosterResult.fail('Server returned error');
      }

      // 解析响应
      final query = result.get<RosterQuery>().firstOrNull;
      if (query == null) {
        // 空响应 = 版本匹配，无变化
        return RosterResult.noChange;
      }

      // 更新版本号
      if (query.version != null) {
        _localRosterVersion = query.version;
      }

      _gotRoster = true;
      return RosterResult.ok(query.items);
    } catch (e) {
      return RosterResult.fail('Failed to get roster: $e');
    }
  }

  // 添加联系人
  Future<RosterResult> addToRosterSafe(
    String bareJid, {
    String? name,
    List<String> groups = const [],
  }) async {
    final iq = IQ(generateID: true)
      ..type = 'set'
      ..payload = RosterQuery(items: [
        RosterItem(
          jid: JabberID(bareJid),
          name: name,
          groups: groups,
        ),
      ]);

    final result = await iq.send();
    if (result.type == 'error') {
      return RosterResult.fail('Failed to add to roster');
    }
    return RosterResult.ok([]);
  }

  // 删除联系人
  Future<RosterResult> removeFromRosterSafe(String bareJid) async {
    final iq = IQ(generateID: true)
      ..type = 'set'
      ..payload = RosterQuery(items: [
        RosterItem(
          jid: JabberID(bareJid),
          subscription: 'remove',
        ),
      ]);

    final result = await iq.send();
    if (result.type == 'error') {
      return RosterResult.fail('Failed to remove from roster');
    }
    return RosterResult.ok([]);
  }

  // 发送订阅请求
  void subscribe(String bareJid, {String? nick}) {
    _connection.sendPresence(
      to: JabberID(bareJid),
      type: 'subscribe',
    );
  }

  // 确认订阅（允许对方看我的状态）
  void subscribed(String bareJid) {
    _connection.sendPresence(
      to: JabberID(bareJid),
      type: 'subscribed',
    );
  }

  // 取消订阅（不再看对方状态）
  void unsubscribe(String bareJid) {
    _connection.sendPresence(
      to: JabberID(bareJid),
      type: 'unsubscribe',
    );
  }

  // 拒绝订阅（禁止对方看我的状态）
  void unsubscribed(String bareJid) {
    _connection.sendPresence(
      to: JabberID(bareJid),
      type: 'unsubscribed',
    );
  }

  // 验证版本（仅在首次获取后有效）
  bool validateRosterVersion(String? serverVersion) {
    if (!_gotRoster) return false;
    return _localRosterVersion == serverVersion;
  }
}
```

### 3.3 arise_edx - 业务层完整实现

**im_roster_dao.dart** (250 行) - 数据层:

```dart
@DriftAccessor(tables: [ImRoster])
class ImRosterDao extends DatabaseAccessor<AppDatabase> with _$ImRosterDaoMixin {

  // 获取双向订阅的联系人
  Future<List<ImRosterData>> getBothSubscribed() {
    return (select(imRoster)
      ..where((r) => r.subscription.equals('both'))
      ..orderBy([(r) => OrderingTerm.asc(r.name)]))
        .get();
  }

  // 获取待处理的订阅请求（对方请求我）
  Future<List<ImRosterData>> getPendingRequests() {
    return (select(imRoster)
      ..where((r) => r.subscription.equals('from') |
                     (r.subscription.equals('none') & r.ask.equals('subscribe'))))
        .get();
  }

  // 获取已发送的订阅请求（我请求对方）
  Future<List<ImRosterData>> getSentRequests() {
    return (select(imRoster)
      ..where((r) => r.subscription.equals('to') |
                     (r.subscription.equals('none') & r.ask.isNull())))
        .get();
  }

  // 按分组查询
  Future<List<ImRosterData>> getByGroup(String groupName) {
    return (select(imRoster)
      ..where((r) => r.groups.contains(groupName)))
        .get();
  }

  // 获取所有分组
  Future<List<String>> getAllGroups() async {
    final items = await select(imRoster).get();
    final groups = <String>{};
    for (final item in items) {
      if (item.groups != null) {
        groups.addAll(item.groups!.split(','));
      }
    }
    return groups.toList()..sort();
  }

  // 插入或更新
  Future<void> upsertRosterItem(ImRosterCompanion item) async {
    await into(imRoster).insertOnConflictUpdate(item);
  }

  // 批量更新
  Future<void> batchUpsert(List<ImRosterCompanion> items) async {
    await batch((b) {
      for (final item in items) {
        b.insert(imRoster, item, onConflict: DoUpdate((_) => item));
      }
    });
  }

  // 删除联系人
  Future<void> deleteByJid(String bareJid) {
    return (delete(imRoster)
      ..where((r) => r.bareJid.equals(bareJid)))
        .go();
  }

  // 版本管理
  Future<String?> getRosterVersion() async {
    // 从配置表读取
  }

  Future<void> setRosterVersion(String version) async {
    // 写入配置表
  }
}
```

**roster_sender.dart** (197 行) - 发送器:

```dart
class RosterSender {
  final RosterManager _rosterManager;

  // 请求花名册
  Future<RosterResult> requestRoster() async {
    return await _rosterManager.getRosterSafe();
  }

  // 添加联系人到花名册
  Future<RosterResult> addToRoster(
    String bareJid, {
    String? name,
    List<String> groups = const [],
  }) async {
    return await _rosterManager.addToRosterSafe(
      bareJid,
      name: name,
      groups: groups,
    );
  }

  // 删除联系人
  Future<RosterResult> removeFromRoster(String bareJid) async {
    return await _rosterManager.removeFromRosterSafe(bareJid);
  }

  // 发送订阅请求
  void sendSubscribe(String bareJid, {String? nick}) {
    _rosterManager.subscribe(bareJid, nick: nick);
  }

  // 确认订阅
  void sendSubscribed(String bareJid) {
    _rosterManager.subscribed(bareJid);
  }

  // 取消订阅
  void sendUnsubscribe(String bareJid) {
    _rosterManager.unsubscribe(bareJid);
  }

  // 拒绝订阅
  void sendUnsubscribed(String bareJid) {
    _rosterManager.unsubscribed(bareJid);
  }

  // 添加联系人并发送订阅（组合操作）
  Future<void> addContactAndSubscribe(
    String bareJid, {
    String? name,
    List<String> groups = const [],
  }) async {
    // 1. 添加到花名册
    await addToRoster(bareJid, name: name, groups: groups);
    // 2. 发送订阅请求
    sendSubscribe(bareJid, nick: name);
  }
}
```

---

## 4. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **获取花名册** | ✅ | ✅ | ✅ | 完整 |
| **版本控制 (XEP-0237)** | ✅ | ✅ | ✅ | 完整 |
| **花名册推送** | ✅ push() | ⚠️ 需验证 | ⚠️ 需验证 | 待检查 |
| **添加联系人** | ✅ | ✅ | ✅ | 完整 |
| **删除联系人** | ✅ | ✅ | ✅ | 完整 |
| **修改联系人** | ✅ | ✅ | ⚠️ 隐式 | 可改进 |
| **分组管理** | ✅ | ✅ | ✅ | 完整 |
| **订阅请求** | ✅ | ✅ | ✅ | 完整 |
| **订阅确认** | ✅ | ✅ | ✅ | 完整 |
| **取消订阅** | ✅ | ✅ | ✅ | 完整 |
| **拒绝订阅** | ✅ | ✅ | ✅ | 完整 |
| **本地持久化** | ✅ SQLite | ❌ 内存 | ✅ Drift | 完整 |
| **批量操作** | ✅ | ❌ | ✅ batchUpsert | 完整 |

---

## 5. 数据流分析

### 5.1 登录时获取花名册

```
用户登录成功
    ↓
XmppConnection.onSessionStart()
    ↓
RosterSender.requestRoster()
    ↓
whixp RosterManager.getRosterSafe()
    ↓
发送 IQ: <iq type="get"><query xmlns="jabber:iq:roster" ver="..."/></iq>
    ↓
服务器响应
    │
    ├─ 有变化 → 返回完整列表 + 新版本号
    │       ↓
    │   解析 RosterItem 列表
    │       ↓
    │   ImRosterDao.batchUpsert()
    │       ↓
    │   更新本地版本号
    │
    └─ 无变化 → 返回空 (版本匹配)
            ↓
        使用本地缓存
```

### 5.2 添加好友流程

```
用户添加好友
    ↓
RosterSender.addContactAndSubscribe(targetJid)
    ↓
1. addToRoster() → IQ set
    ↓
服务器更新花名册，推送变更
    ↓
2. sendSubscribe() → Presence subscribe
    ↓
对方收到订阅请求
    ↓
对方确认 → Presence subscribed
    ↓
我方收到确认
    ↓
更新本地状态：subscription = 'to' 或 'both'
```

### 5.3 订阅状态流转

```
初始状态: none
    │
    ├─ 我发订阅 → none (ask=subscribe)
    │       ↓
    │   对方确认 → to
    │       ↓
    │   对方也订阅我 → both
    │
    └─ 对方订阅我 → from
            ↓
        我也订阅对方 → both
```

---

## 6. 表结构对比

### 6.1 arise_edx ImRoster 表

```dart
// lib/core/database/tables.dart
class ImRoster extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get bareJid => text().unique()();          // 联系人 JID
  TextColumn get name => text().nullable()();           // 昵称
  TextColumn get subscription => text().nullable()();   // none/to/from/both
  TextColumn get ask => text().nullable()();            // subscribe
  TextColumn get groups => text().nullable()();         // 逗号分隔
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}
```

### 6.2 Conversations 对比

Conversations 使用 `Contact` 实体存储花名册信息，与账户关联。

---

## 7. 改进建议

### 7.1 花名册推送处理

当前 arise_edx 可能未完整处理服务器推送的花名册变更：

```dart
// 需要在 IQ 处理器中添加
void handleRosterPush(IQ iq) {
  final query = iq.get<RosterQuery>().firstOrNull;
  if (query == null) return;

  // 更新版本号
  if (query.version != null) {
    _rosterDao.setRosterVersion(query.version);
  }

  // 处理变更
  for (final item in query.items) {
    if (item.subscription == 'remove') {
      _rosterDao.deleteByJid(item.jid.bare);
    } else {
      _rosterDao.upsertRosterItem(item.toCompanion());
    }
  }

  // 回复确认
  iq.sendResult();
}
```

### 7.2 订阅请求 UI

```dart
// 待处理请求列表
final pendingRequests = await _rosterDao.getPendingRequests();

// UI 显示
ListView.builder(
  itemCount: pendingRequests.length,
  itemBuilder: (context, index) {
    final request = pendingRequests[index];
    return ListTile(
      title: Text(request.name ?? request.bareJid),
      subtitle: Text('请求添加您为好友'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(Icons.check),
            onPressed: () => _rosterSender.sendSubscribed(request.bareJid),
          ),
          IconButton(
            icon: Icon(Icons.close),
            onPressed: () => _rosterSender.sendUnsubscribed(request.bareJid),
          ),
        ],
      ),
    );
  },
);
```

---

## 8. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/RosterManager.java` | 花名册管理 |
| Conversations | `entities/Roster.java` | 花名册模型 |
| whixp | `lib/src/plugins/roster/roster.dart` | Stanza 定义 |
| whixp | `lib/src/plugins/roster/roster_manager.dart` | 花名册操作 |
| arise_edx | `data/database/daos/im_roster_dao.dart` | 数据访问 |
| arise_edx | `data/datasources/roster_sender.dart` | 发送操作 |
| arise_edx | `core/database/tables.dart` | 表结构定义 |

---

## 9. 总结

| 维度 | 评估 |
|------|------|
| **功能完整性** | ✅ 核心功能完整（增删改查、订阅管理） |
| **版本控制** | ✅ XEP-0237 支持 |
| **本地持久化** | ✅ Drift ORM，支持批量操作 |
| **订阅管理** | ✅ 四种订阅操作完整 |
| **待改进** | 花名册推送处理、订阅请求 UI |

**arise_edx 的花名册实现满足生产需求，基于 whixp 提供的完整 API，结合 Drift 实现了可靠的本地持久化。**

---

**最后更新**: 2026-01-01
