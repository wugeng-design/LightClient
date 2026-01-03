# 架构改进建议

> 基于 Conversations (Android XMPP 客户端) 的设计模式分析，对 AriseEdx IM 模块提出的改进建议

---

## 1. 总体评估

### 1.1 AriseEdx 当前优势 ✅

| 方面 | AriseEdx 设计 | 说明 |
|------|--------------|------|
| **Clean Architecture** | ✅ 分层清晰 | Domain/Data/Presentation 分离，可测试性高 |
| **类型安全** | ✅ Dart 枚举 | 使用 `MessageStatus` 枚举而非 int 常量 |
| **响应式数据流** | ✅ Stream + Riverpod | 数据变更自动传播到 UI |
| **XMPP 解耦** | ✅ whixp 独立库 | 可复用，边界清晰 |
| **同步可追踪** | ✅ 任务队列 | MamSyncTask 表，可监控进度 |
| **取消令牌** | ✅ CancellationToken | 优雅取消异步操作 |

### 1.2 需要改进的领域 ⚠️

| 方面 | 问题 | Conversations 做法 | 优先级 |
|------|------|-------------------|-------|
| **MAM 锚点** | 缺少 `MamReference` 概念 | 使用 (timestamp, stanzaId) 双锚点 | 🔴 高 |
| **Conversation 内存模型** | 完全依赖数据库 | 内存中维护消息列表 + 懒加载 | 🟡 中 |
| **MUC 能力发现** | 缺少 Disco 结果缓存 | MucOptions 缓存群能力 | 🟡 中 |
| **消息链表** | 无 | `prev()`/`next()` 链接 | 🟢 低 |
| **归档状态** | 缺少 | `STATUS_ARCHIVED` 归档会话 | 🟡 中 |

---

## 2. MAM 同步机制改进 🔴

### 2.1 问题分析

**当前问题**: AriseEdx 只使用 `lastOnlineStanzaId` 作为同步锚点，缺少 timestamp 配合

**Conversations 设计**: 使用 `MamReference` 类封装双锚点

```java
// Conversations: MamReference.java
public class MamReference {
    private final long timestamp;      // 时间戳（必须）
    private final String reference;    // stanzaId（可选）

    public static MamReference max(MamReference a, MamReference b) {
        return a.timestamp > b.timestamp ? a : b;
    }
}
```

### 2.2 改进建议

**创建 `MamReference` 值对象**:

```dart
// lib/features/im_v2/domain/value_objects/mam_reference.dart

/// MAM 同步锚点
///
/// 使用双锚点策略：
/// - timestamp: 时间戳，用于范围查询
/// - stanzaId: 精确定位，用于分页
@freezed
class MamReference with _$MamReference {
  const factory MamReference({
    required DateTime timestamp,
    String? stanzaId,
  }) = _MamReference;

  const MamReference._();

  /// 比较两个锚点，返回较新的
  static MamReference max(MamReference a, MamReference b) {
    return a.timestamp.isAfter(b.timestamp) ? a : b;
  }

  /// 仅保留时间戳（用于 catchup 查询）
  MamReference timeOnly() => MamReference(timestamp: timestamp);

  /// 是否有 stanzaId（用于精确分页）
  bool get hasStanzaId => stanzaId != null && stanzaId!.isNotEmpty;
}
```

**更新 `ConversationSyncMeta` 表**:

```dart
// 添加字段
class ConversationSyncMeta extends Table {
  // 现有字段...

  // 新增: 第一条 MAM 消息的锚点（用于"加载更多"）
  TextColumn get firstMamReference => text().nullable()();

  // 新增: 服务器是否还有更多消息
  BoolColumn get hasMessagesLeftOnServer => boolean().withDefault(const Constant(true))();
}
```

### 2.3 MAM Catchup 策略改进

**Conversations 策略**:
```java
// 1. 计算 catchup 起点
MamReference mamReference = MamReference.max(
    databaseBackend.getLastMessageReceived(account),  // 最后收到的消息
    databaseBackend.getLastClearDate(account),        // 最后清空历史时间
    getAutomaticMessageDeletionDate()                 // 自动删除时间
);

// 2. 限制最大 catchup 范围（3天）
if (endCatchup - mamReference.timestamp >= Config.MAM_MAX_CATCHUP) {
    startCatchup = endCatchup - Config.MAM_MAX_CATCHUP;
}
```

**AriseEdx 改进**:

```dart
// lib/features/im_v2/data/managers/mam_manager.dart

/// 计算 MAM catchup 起点
Future<MamReference> calculateCatchupStart() async {
  final lastReceived = await _messageDao.getLastReceivedTime();
  final lastClearDate = await _settingsDao.getLastClearDate();
  final autoDeleteDate = DateTime.now().subtract(_config.messageRetentionDays);

  // 取最大值
  var reference = MamReference.max(
    MamReference(timestamp: lastReceived ?? DateTime.fromMillisecondsSinceEpoch(0)),
    MamReference(timestamp: lastClearDate ?? DateTime.fromMillisecondsSinceEpoch(0)),
  );
  reference = MamReference.max(
    reference,
    MamReference(timestamp: autoDeleteDate),
  );

  // 限制最大 catchup 范围
  final maxCatchup = DateTime.now().subtract(_config.mamMaxCatchupDuration);
  if (reference.timestamp.isBefore(maxCatchup)) {
    return MamReference(timestamp: maxCatchup);
  }

  return reference;
}
```

---

## 3. Conversation 内存模型改进 🟡

### 3.1 问题分析

**当前问题**: AriseEdx 的 Conversation 实体是纯数据类，没有内存中的消息列表

**Conversations 设计**:
```java
public class Conversation {
    protected final ArrayList<Message> messages = new ArrayList<>();
    private boolean messagesLeftOnServer = true;

    // 内存消息管理
    public synchronized void addMessage(Message msg);
    public void trim();  // 内存消息数量限制
    public void sort();  // 按时间排序
}
```

### 3.2 改进建议

AriseEdx 使用 Drift 的 `watch()` 机制，不需要完全复制 Conversations 的内存模型，但可以引入部分概念：

**方案 A: 保持现状 + 增强 Provider**

```dart
// 已实现的 conversationMessagesProvider 已经提供了响应式消息列表
// 只需要增加以下功能：

/// 会话消息 Provider（带内存缓存）
final conversationMessagesProvider = StreamProvider.family<List<ImMessage>, String>(
  (ref, conversationId) {
    final messageDao = ref.watch(messagesDaoProvider);

    // 使用 Drift 的分页 watch
    return messageDao.watchMessages(
      conversationId,
      limit: Config.PAGE_SIZE * Config.MAX_NUM_PAGES,  // 内存限制
    );
  },
);

/// "服务器是否还有更多消息" 状态
final hasMoreMessagesProvider = FutureProvider.family<bool, String>(
  (ref, conversationId) async {
    final syncMetaDao = ref.watch(conversationSyncMetaDaoProvider);
    final meta = await syncMetaDao.get(conversationId);
    return meta?.hasMessagesLeftOnServer ?? true;
  },
);
```

**方案 B: 引入 ConversationState（复杂场景）**

```dart
/// 会话运行时状态
class ConversationState {
  final String conversationId;
  final List<ImMessage> messages;
  final bool hasMessagesLeftOnServer;
  final bool isLoadingMore;
  final MamReference? firstMamReference;

  // 消息操作
  void addMessage(ImMessage msg);
  void trim(int maxSize);
  void sort();
}
```

**建议**: 采用方案 A，利用 Dart/Flutter 的响应式优势

---

## 4. MUC 能力发现改进 🟡

### 4.1 问题分析

**当前问题**: AriseEdx 每次需要检查群能力时都要重新查询

**Conversations 设计**:
```java
public class MucOptions {
    // 缓存 Disco 结果
    private InfoQuery getServiceDiscoveryResult() {
        return account.getXmppConnection()
            .getManager(DiscoManager.class)
            .get(conversation.getAddress().asBareJid());
    }

    // 基于缓存判断能力
    public boolean mamSupport() {
        return getFeatures().contains(Namespace.MESSAGE_ARCHIVE_MANAGEMENT);
    }

    public boolean hasVCards() {
        return hasFeature("vcard-temp");
    }
}
```

### 4.2 改进建议

**创建 `MucCapabilities` 缓存**:

```dart
// lib/features/im_v2/domain/entities/muc_capabilities.dart

/// MUC 群能力
@freezed
class MucCapabilities with _$MucCapabilities {
  const factory MucCapabilities({
    required String roomJid,
    required Set<String> features,
    String? roomName,
    String? description,
    int? maxUsers,
    DateTime? fetchedAt,
  }) = _MucCapabilities;

  const MucCapabilities._();

  /// MAM 支持
  bool get supportsMam => features.contains('urn:xmpp:mam:2');

  /// vCard 支持
  bool get supportsVCard => features.contains('vcard-temp');

  /// 邀请支持
  bool get supportsInvites => features.contains('http://jabber.org/protocol/muc#invite');

  /// 成员列表支持
  bool get supportsMembers => features.contains('muc_membersonly');

  /// 是否过期（超过1小时需要刷新）
  bool get isStale {
    if (fetchedAt == null) return true;
    return DateTime.now().difference(fetchedAt!) > const Duration(hours: 1);
  }
}
```

**更新 `MucManager`**:

```dart
// lib/features/im_v2/data/managers/muc_manager.dart

class MucManagerImpl implements MucManager {
  /// 能力缓存
  final Map<String, MucCapabilities> _capabilitiesCache = {};

  /// 获取群能力（带缓存）
  Future<MucCapabilities> getRoomCapabilities(String roomJid) async {
    final cached = _capabilitiesCache[roomJid];
    if (cached != null && !cached.isStale) {
      return cached;
    }

    // 查询 Disco
    final features = await _sendCoordinator.discoverFeatures(roomJid);
    final capabilities = MucCapabilities(
      roomJid: roomJid,
      features: features.toSet(),
      fetchedAt: DateTime.now(),
    );

    _capabilitiesCache[roomJid] = capabilities;
    return capabilities;
  }

  /// 检查群是否支持 MAM
  Future<bool> roomSupportsMam(String roomJid) async {
    final caps = await getRoomCapabilities(roomJid);
    return caps.supportsMam;
  }
}
```

---

## 5. 会话归档功能 🟡

### 5.1 问题分析

**当前问题**: AriseEdx 没有会话归档功能

**Conversations 设计**:
```java
public class Conversation {
    public static final int STATUS_AVAILABLE = 0;
    public static final int STATUS_ARCHIVED = 1;

    private int status;
}
```

### 5.2 改进建议

**更新 `Conversation` 实体**:

```dart
// lib/features/im_v2/domain/entities/conversation.dart

enum ConversationStatus {
  active,    // 正常会话
  archived,  // 归档会话
  muted,     // 静音会话
}

@freezed
class Conversation with _$Conversation {
  const factory Conversation({
    // 现有字段...

    // 新增
    @Default(ConversationStatus.active) ConversationStatus status,
    DateTime? archivedAt,
  }) = _Conversation;
}
```

**更新数据库表**:

```dart
// lib/features/im_v2/data/database/tables.dart

class ImConversations extends Table {
  // 现有字段...

  // 新增: 会话状态
  IntColumn get status => intEnum<ConversationStatus>()
      .withDefault(Constant(ConversationStatus.active.index))();

  // 新增: 归档时间
  DateTimeColumn get archivedAt => dateTime().nullable()();
}
```

---

## 6. 消息链表优化 🟢

### 6.1 问题分析

**Conversations 设计**: 消息之间有 `prev()`/`next()` 链接，方便导航

```java
public class Message {
    private Message mNextMessage = null;
    private Message mPreviousMessage = null;

    public Message next() {
        if (mNextMessage == null) {
            int index = conversation.messages.indexOf(this);
            mNextMessage = conversation.messages.get(index + 1);
        }
        return mNextMessage;
    }
}
```

### 6.2 评估

**AriseEdx 不需要此功能**:
- Dart 的 List 操作足够高效
- 使用 Drift 查询可以直接获取相邻消息
- 消息是不可变的 Freezed 类，不适合双向链接

**结论**: 跳过此改进

---

## 7. 配置常量对齐

### 7.1 Conversations 配置

```java
// Config.java
public static final int PAGE_SIZE = 50;
public static final int MAX_NUM_PAGES = 20;  // 最大内存页数
public static final long MAM_MAX_CATCHUP = 3 * 24 * 60 * 60 * 1000;  // 3天
public static final int MAM_MAX_MESSAGES = 750;  // 单次 catchup 最大消息数
```

### 7.2 AriseEdx 配置建议

```dart
// lib/features/im_v2/core/im_config.dart

class ImConfig {
  // MAM 配置
  final int mamPageSize = 50;                    // 单页消息数
  final int mamMaxPages = 20;                    // 最大内存页数
  final Duration mamMaxCatchupDuration = const Duration(days: 3);
  final int mamMaxMessagesPerCatchup = 750;

  // 消息保留
  final Duration messageRetentionDays = const Duration(days: 90);

  // 内存限制
  int get maxMessagesInMemory => mamPageSize * mamMaxPages;  // 1000
}
```

---

## 8. 实施计划

### Phase 1: MAM 锚点改进 (优先级最高)

| 任务 | 文件 | 预估 |
|------|------|------|
| 1.1 创建 `MamReference` 值对象 | `domain/value_objects/mam_reference.dart` | 1h |
| 1.2 更新 `ConversationSyncMeta` 表 | `data/database/tables.dart` | 0.5h |
| 1.3 更新 `ConversationSyncMetaDao` | `data/database/daos/` | 1h |
| 1.4 更新 `MamManager` catchup 策略 | `data/managers/mam_manager.dart` | 2h |
| 1.5 更新 `SyncRepository` | `data/repositories/` | 1h |

### Phase 2: MUC 能力缓存

| 任务 | 文件 | 预估 |
|------|------|------|
| 2.1 创建 `MucCapabilities` 实体 | `domain/entities/muc_capabilities.dart` | 0.5h |
| 2.2 更新 `MucManager` 添加缓存 | `data/managers/muc_manager.dart` | 1.5h |
| 2.3 更新 Provider | `presentation/providers/` | 0.5h |

### Phase 3: 会话归档

| 任务 | 文件 | 预估 |
|------|------|------|
| 3.1 添加 `ConversationStatus` 枚举 | `domain/entities/conversation.dart` | 0.5h |
| 3.2 更新数据库表 | `data/database/tables.dart` | 0.5h |
| 3.3 添加归档 UseCase | `domain/usecases/` | 1h |
| 3.4 更新 UI | `presentation/` | 2h |

### Phase 4: 配置统一

| 任务 | 文件 | 预估 |
|------|------|------|
| 4.1 对齐配置常量 | `core/im_config.dart` | 0.5h |
| 4.2 更新使用方 | 多个文件 | 1h |

---

## 9. 总结

### 立即行动 🔴

1. **MamReference 值对象**: 双锚点策略，解决 Gap Detection 不准确问题
2. **MAM Catchup 上限**: 限制 3 天 + 750 条消息，避免首次同步过载

### 近期改进 🟡

3. **MucCapabilities 缓存**: 减少重复 Disco 查询
4. **会话归档**: 用户体验改进
5. **hasMessagesLeftOnServer**: 正确处理"加载更多"

### 保持现状 🟢

6. **消息内存模型**: Drift watch + Riverpod 已经足够好
7. **消息链表**: 不需要，Dart List 足够

---

`★ Insight ─────────────────────────────────────`

**关键学习**:

1. **Conversations 的 MamReference** 是一个优雅的设计，用 (timestamp, stanzaId) 双锚点解决了 MAM 分页的复杂性
2. **MAM Catchup 上限** 非常重要，避免首次同步拉取过多历史消息
3. **MucOptions 缓存 Disco 结果** 减少了不必要的网络请求
4. AriseEdx 的 **Clean Architecture + Riverpod** 在数据流管理上比 Conversations 更现代

`─────────────────────────────────────────────────`

---

**Last Updated:** 2026-01-03
