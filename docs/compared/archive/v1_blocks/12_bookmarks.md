# Block 12: 书签管理 (XEP-0048 / XEP-0402)

> 对比 Conversations、whixp、arise_edx 的群聊书签功能实现

---

## 1. 功能概述

**Bookmarks** 用于存储用户收藏的群聊（MUC）信息，支持自动加入等功能：

1. **XEP-0048**: 传统书签存储（Private XML Storage）
2. **XEP-0402**: 原生 PEP 书签（Bookmark 2.0，推荐）
3. **核心功能**:
   - 保存群聊到通讯录
   - 自动加入 (autojoin) 标记
   - 昵称和密码存储

---

## 2. 协议版本对比

| 协议 | 存储方式 | 实时推送 | 推荐度 |
|------|----------|----------|--------|
| **XEP-0048** | Private XML Storage | ❌ 无 | 传统 |
| **XEP-0223** | PEP (XEP-0048 over PEP) | ✅ 有 | 过渡 |
| **XEP-0402** | PEP Native Bookmarks | ✅ 有 | 推荐 |

---

## 3. 三方实现对比

### 3.1 Conversations - 多策略支持

Conversations 实现了智能策略选择：

**BookmarkManager.java** (233 行) - 主管理器:

```java
public class BookmarkManager extends AbstractManager {

    private final Map<Jid, Bookmark> bookmarks = new HashMap<>();

    // 请求书签（智能选择策略）
    public void request() {
        if (getManager(NativeBookmarkManager.class).hasFeature()) {
            // 优先使用 XEP-0402 Native Bookmarks
            getManager(NativeBookmarkManager.class).fetch();
        } else if (getManager(LegacyBookmarkManager.class).hasConversion()) {
            // 服务器支持转换，等待推送
            Log.d(Config.LOGTAG, "waiting for server to push");
        } else {
            // 回退到 Private XML Storage
            getManager(PrivateStorageManager.class).fetchBookmarks();
        }
    }

    // 保存书签
    public void save(final Conversation conversation, final String name) {
        final var bookmark = ImmutableBookmark.builder()
            .account(account)
            .address(address.asBareJid())
            .nick(nick)
            .name(name)
            .isAutoJoin(true)
            .build();
        this.create(bookmark);
    }

    // 创建书签（智能选择策略）
    public void create(final Bookmark bookmark) {
        this.putBookmark(bookmark);

        final ListenableFuture<Void> future;
        if (getManager(NativeBookmarkManager.class).hasFeature()) {
            future = getManager(NativeBookmarkManager.class).publish(bookmark);
        } else if (getManager(LegacyBookmarkManager.class).hasConversion()) {
            future = getManager(LegacyBookmarkManager.class).publish(this.getBookmarks());
        } else {
            future = getManager(PrivateStorageManager.class).publishBookmarks(this.getBookmarks());
        }

        Futures.addCallback(future, ...);
    }

    // 删除书签
    public void delete(final Bookmark bookmark) {
        this.removeBookmark(bookmark);

        final ListenableFuture<Void> future;
        if (getManager(NativeBookmarkManager.class).hasFeature()) {
            future = getManager(NativeBookmarkManager.class).retract(bookmark.getAddress());
        } else if (getManager(LegacyBookmarkManager.class).hasConversion()) {
            future = getManager(LegacyBookmarkManager.class).publish(this.getBookmarks());
        } else {
            future = getManager(PrivateStorageManager.class).publishBookmarks(this.getBookmarks());
        }

        Futures.addCallback(future, ...);
    }

    // 处理书签变更（PEP 推送）
    public void processModifiedBookmark(final Bookmark bookmark, final boolean pep) {
        final var existing = this.service.find(bookmark);

        if (existing != null) {
            if (pep && !bookmark.isAutoJoin()) {
                // PEP 推送显示 autojoin=false，归档会话
                service.archiveConversation(existing, false);
            } else {
                // 检查是否需要重命名
                getManager(MultiUserChatManager.class).checkMucRequiresRename(existing);
            }
        } else if (bookmark.isAutoJoin()) {
            // autojoin=true 且会话不存在，自动创建并加入
            this.service.findOrCreateConversation(
                getAccount(), bookmark.getFullAddress(), true, true, false);
        }
    }
}
```

**NativeBookmarkManager.java** (177 行) - XEP-0402 实现:

```java
public class NativeBookmarkManager extends AbstractBookmarkManager {

    // 获取书签（通过 PEP）
    public void fetch() {
        final var future = getManager(PepManager.class).fetchItems(Conference.class);

        Futures.addCallback(future, new FutureCallback<>() {
            @Override
            public void onSuccess(final Map<String, Conference> bookmarks) {
                final var builder = new ImmutableMap.Builder<Jid, Bookmark>();
                for (final var entry : bookmarks.entrySet()) {
                    final Bookmark bookmark = itemToBookmark(entry.getKey(), entry.getValue());
                    if (bookmark != null) {
                        builder.put(bookmark.getAddress(), bookmark);
                    }
                }
                setBookmarks(builder.buildKeepingLast(), true);
            }

            @Override
            public void onFailure(@NonNull final Throwable throwable) {
                Log.d(Config.LOGTAG, "Could not fetch bookmarks", throwable);
            }
        }, MoreExecutors.directExecutor());
    }

    // 发布书签
    public ListenableFuture<Void> publish(final Bookmark bookmark) {
        final var itemId = bookmark.getAddress().toString();
        final var conference = bookmarkToItem(bookmark);
        return getManager(PepManager.class).publish(
            conference, itemId, NodeConfiguration.WHITELIST_MAX_ITEMS);
    }

    // 撤回书签
    public ListenableFuture<Void> retract(final Jid address) {
        final var itemId = address.toString();
        return getManager(PepManager.class).retract(itemId, Namespace.BOOKMARKS2);
    }

    // 处理 PEP 推送
    public void handleItems(final Items items) {
        this.handleItems(items.getItemMap(Conference.class));
        this.handleRetractions(items.getRetractions());
    }

    // 检查服务器是否支持 Native Bookmarks
    public boolean hasFeature() {
        final var pep = getManager(PepManager.class);
        final var disco = getManager(DiscoManager.class);
        return pep.hasPublishOptions()
            && pep.hasConfigNodeMax()
            && disco.hasAccountFeature(Namespace.BOOKMARKS2_COMPAT);
    }
}
```

### 3.2 whixp - Private XML Storage 实现

**bookmarks.dart** (417 行):

```dart
/// Bookmark 操作结果
class BookmarkResult<T> {
  final bool success;
  final T? data;
  final String? error;
}

/// Bookmark Storage (XEP-0048) manager.
class BookmarksManager {
  static const String privateNamespace = 'jabber:iq:private';
  static const String bookmarkNamespace = 'storage:bookmarks';

  /// 获取所有书签
  static Future<BookmarkResult<List<ConferenceBookmark>>> getBookmarksSafe() async {
    try {
      final iq = IQ(generateID: true)
        ..type = 'get'
        ..payload = PrivateStorageQuery();

      final result = await iq.send();

      if (result.type == 'error') {
        return BookmarkResult.fail('Server returned error');
      }

      final bookmarks = <ConferenceBookmark>[];
      // 解析 XML...
      return BookmarkResult.ok(bookmarks);
    } catch (e) {
      return BookmarkResult.fail('Failed to get bookmarks: $e');
    }
  }

  /// 保存所有书签（替换模式）
  static Future<BookmarkResult<IQ>> setBookmarksSafe(
    List<ConferenceBookmark> bookmarks,
  ) async {
    final iq = IQ(generateID: true)
      ..type = 'set'
      ..payload = PrivateStorageQuery(bookmarks: bookmarks);

    final result = await iq.send();
    if (result.type == 'error') {
      return BookmarkResult.fail('Server returned error');
    }
    return BookmarkResult.ok(result);
  }

  /// 添加单个书签
  static Future<BookmarkResult<IQ>> addBookmarkSafe(ConferenceBookmark bookmark) async {
    final getResult = await getBookmarksSafe();
    if (!getResult.success) {
      return BookmarkResult.fail('Failed to get existing bookmarks');
    }

    final existing = getResult.data!;
    // 移除同 JID 的旧书签
    existing.removeWhere((b) => _toBareJid(b.jid) == _toBareJid(bookmark.jid));
    existing.add(bookmark);

    return await setBookmarksSafe(existing);
  }

  /// 删除书签
  static Future<BookmarkResult<IQ>> removeBookmarkSafe(String jid) async {
    final getResult = await getBookmarksSafe();
    if (!getResult.success) {
      return BookmarkResult.fail('Failed to get existing bookmarks');
    }

    final existing = getResult.data!;
    existing.removeWhere((b) => _toBareJid(b.jid) == _toBareJid(jid));

    return await setBookmarksSafe(existing);
  }
}

/// 群聊书签实体
class ConferenceBookmark {
  final String jid;           // 群聊 JID
  final String? name;         // 显示名称
  final String? nick;         // 群内昵称
  final String? password;     // 群密码
  final bool autojoin;        // 是否自动加入

  factory ConferenceBookmark.fromXML(XmlElement node) { ... }
  XmlElement toXML() { ... }
}
```

### 3.3 arise_edx - 完整业务层实现

**bookmarks_sender.dart** (141 行):

```dart
/// Bookmarks 发送器
class BookmarksSender {
  final EventBus _eventBus;
  final ImMetricsCollector? _metrics;

  /// 请求 Bookmarks（群聊列表）
  Future<void> requestBookmarks() async {
    final watch = _metrics?.startOperation('outbound_bookmarks');

    final result = await BookmarksManager.getBookmarksSafe();

    if (!result.success) {
      imLogError('请求失败: ${result.error}', tag: 'Bookmarks');
      _eventBus.emit(BookmarksSyncCompleted(0));
      throw Exception(result.error);
    }

    final count = result.data?.length ?? 0;
    imLogSuccess('请求成功: $count 个群组', tag: 'Bookmarks');

    // 发送同步完成事件
    _eventBus.emit(BookmarksSyncCompleted(count));
  }

  /// 获取所有书签
  Future<List<ConferenceBookmark>> getBookmarks() async {
    final result = await BookmarksManager.getBookmarksSafe();
    if (!result.success) throw Exception(result.error);
    return result.data ?? [];
  }

  /// 添加书签
  Future<void> addBookmark(ConferenceBookmark bookmark) async {
    final result = await BookmarksManager.addBookmarkSafe(bookmark);
    if (!result.success) throw Exception(result.error);
    imLog('已添加: ${bookmark.name ?? bookmark.jid}', tag: 'Bookmarks');
  }

  /// 删除书签
  Future<void> removeBookmark(String roomBareJid) async {
    final result = await BookmarksManager.removeBookmarkSafe(roomBareJid);
    if (!result.success) throw Exception(result.error);
    imLog('已删除: $roomBareJid', tag: 'Bookmarks');
  }
}
```

**bookmark_provider.dart** (219 行) - Riverpod Provider:

```dart
/// 已收藏群组 JID 集合 Provider
final bookmarkedGroupsProvider =
    StateNotifierProvider<BookmarkedGroupsNotifier, AsyncValue<Set<String>>>(
  (ref) => BookmarkedGroupsNotifier(),
);

class BookmarkedGroupsNotifier extends StateNotifier<AsyncValue<Set<String>>> {
  BookmarkedGroupsNotifier() : super(const AsyncValue.loading()) {
    _loadBookmarks();
  }

  /// 从服务器加载收藏列表
  Future<void> _loadBookmarks() async {
    final result = await BookmarksManager.getBookmarksSafe();

    if (result.success && result.data != null) {
      final jids = result.data!
          .map((b) => JidHelper.normalizeBareJid(b.jid))
          .toSet();
      state = AsyncValue.data(jids);
    } else {
      state = AsyncValue.error(result.error ?? 'Failed', StackTrace.current);
    }
  }

  /// 添加收藏
  Future<BookmarkOperationResult> addBookmark({
    required String groupBareJid,
    String? groupName,
    String? nickname,
    bool autojoin = false,
  }) async {
    final bookmark = BookmarksManager.conferenceBookmark(
      jid: JidHelper.normalizeBareJid(groupBareJid),
      name: groupName,
      nick: nickname,
      autojoin: autojoin,
    );

    final result = await BookmarksManager.addBookmarkSafe(bookmark);

    if (result.success) {
      // 乐观更新本地状态
      state.whenData((jids) {
        state = AsyncValue.data({...jids, groupBareJid});
      });
      return BookmarkOperationResult.ok();
    }
    return BookmarkOperationResult.fail(result.error ?? 'Add failed');
  }

  /// 移除收藏
  Future<BookmarkOperationResult> removeBookmark(String groupBareJid) async {
    final result = await BookmarksManager.removeBookmarkSafe(groupBareJid);

    if (result.success) {
      state.whenData((jids) {
        final newJids = Set<String>.from(jids)..remove(groupBareJid);
        state = AsyncValue.data(newJids);
      });
      return BookmarkOperationResult.ok();
    }
    return BookmarkOperationResult.fail(result.error ?? 'Remove failed');
  }

  /// 切换收藏状态
  Future<BookmarkOperationResult> toggleBookmark({
    required String groupBareJid,
    String? groupName,
    String? nickname,
  }) async {
    final isBookmarked = state.valueOrNull?.contains(groupBareJid) ?? false;

    if (isBookmarked) {
      return await removeBookmark(groupBareJid);
    } else {
      return await addBookmark(
        groupBareJid: groupBareJid,
        groupName: groupName,
        nickname: nickname,
      );
    }
  }
}

/// 判断指定群是否已收藏
final isGroupBookmarkedProvider = Provider.family<bool, String>((ref, groupBareJid) {
  final bookmarksAsync = ref.watch(bookmarkedGroupsProvider);
  return bookmarksAsync.maybeWhen(
    data: (jids) => jids.contains(JidHelper.normalizeBareJid(groupBareJid)),
    orElse: () => false,
  );
});
```

---

## 4. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **XEP-0048 Private Storage** | ✅ | ✅ | ✅ | 完整 |
| **XEP-0402 Native Bookmarks** | ✅ | ❌ | ❌ | 可改进 |
| **策略自动选择** | ✅ | ❌ | ❌ | 可改进 |
| **获取书签** | ✅ | ✅ | ✅ | 完整 |
| **添加书签** | ✅ | ✅ | ✅ | 完整 |
| **删除书签** | ✅ | ✅ | ✅ | 完整 |
| **PEP 实时推送** | ✅ | ❌ | ❌ | 可改进 |
| **自动加入 (autojoin)** | ✅ | ✅ | ✅ | 完整 |
| **乐观更新** | ❌ | ❌ | ✅ | arise_edx 优势 |
| **错误处理** | ✅ callback | ✅ Result | ✅ Result | 完整 |
| **Riverpod 集成** | - | - | ✅ | Flutter 特有 |

---

## 5. 数据流分析

### 5.1 arise_edx 书签流程

```
用户点击"收藏群组"
    ↓
BookmarkActions.add()
    ↓
BookmarkedGroupsNotifier.addBookmark()
    ↓
BookmarksManager.addBookmarkSafe()
    ↓
1. getBookmarksSafe() - 获取现有书签
    ↓
2. 添加新书签到列表
    ↓
3. setBookmarksSafe() - 保存全部
    ↓
4. 乐观更新本地 state
    ↓
UI 立即反映变化
```

### 5.2 登录时同步

```
用户登录成功
    ↓
DataSyncCoordinator.startSync()
    ↓
BookmarksSender.requestBookmarks()
    ↓
BookmarksManager.getBookmarksSafe()
    ↓
解析服务器返回的书签列表
    ↓
发送 BookmarksSyncCompleted 事件
    ↓
GroupsDao 更新群组元数据
```

---

## 6. 改进建议

### 6.1 支持 XEP-0402 Native Bookmarks

**优势**:
- 实时推送，多设备同步
- 单项操作，不需要全量读写
- 现代服务器推荐

**实现方案**:

```dart
// whixp 层新增
class NativeBookmarksManager {
  static const String namespace = 'urn:xmpp:bookmarks:1';

  // 通过 PEP 发布单个书签
  static Future<BookmarkResult<void>> publishBookmark(
    ConferenceBookmark bookmark,
  ) async {
    // 使用 PEP 发布
  }

  // 通过 PEP 撤回书签
  static Future<BookmarkResult<void>> retractBookmark(String roomJid) async {
    // 使用 PEP 撤回
  }

  // 检查服务器是否支持
  static bool hasFeature() {
    // 检查 disco#info
  }
}

// arise_edx 层智能选择
class BookmarksSender {
  Future<void> addBookmark(ConferenceBookmark bookmark) async {
    if (await NativeBookmarksManager.hasFeature()) {
      await NativeBookmarksManager.publishBookmark(bookmark);
    } else {
      await BookmarksManager.addBookmarkSafe(bookmark);
    }
  }
}
```

### 6.2 处理 PEP 推送

```dart
// 在 IqProcessor 中处理 PEP 事件
void handlePepEvent(IQ iq) {
  final items = iq.get<PubSubItems>().firstOrNull;
  if (items?.node == 'urn:xmpp:bookmarks:1') {
    // 处理书签变更
    for (final item in items.items) {
      final bookmark = ConferenceBookmark.fromPepItem(item);
      _updateLocalBookmark(bookmark);
    }
  }
}
```

---

## 7. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/BookmarkManager.java` | 主管理器 |
| Conversations | `xmpp/manager/NativeBookmarkManager.java` | XEP-0402 |
| Conversations | `xmpp/manager/LegacyBookmarkManager.java` | 传统转换 |
| Conversations | `xmpp/manager/PrivateStorageManager.java` | Private Storage |
| Conversations | `model/Bookmark.java` | 书签实体 |
| whixp | `lib/src/plugins/bookmarks/bookmarks.dart` | 书签管理 |
| arise_edx | `data/coordinators/senders/bookmarks_sender.dart` | 发送器 |
| arise_edx | `presentation/providers/bookmark_provider.dart` | Riverpod Provider |

---

## 8. 总结

| 维度 | 评估 |
|------|------|
| **Conversations** | ✅ 完整实现，支持多协议策略选择 |
| **whixp** | ✅ XEP-0048 Private Storage 实现 |
| **arise_edx** | ✅ 完整业务层，Riverpod 响应式状态 |
| **待改进** | XEP-0402 Native Bookmarks 支持 |
| **亮点** | arise_edx 乐观更新，良好的用户体验 |

**arise_edx 的书签功能已满足生产需求，支持群组收藏的核心功能。可考虑添加 XEP-0402 支持以获得实时推送能力。**

---

**最后更新**: 2026-01-01
