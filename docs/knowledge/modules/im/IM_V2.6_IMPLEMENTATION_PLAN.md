# IM v2.6 数据架构迁移 - 实施方案

> **状态**: 待实施
> **优先级**: P0（高优先级）
> **预计时间**: 3-4 天（含测试）
> **风险等级**: 中等（涉及数据库迁移）

---

## 📋 实施概览

### 核心目标
1. ✅ **数据架构重构**：分离用户详情（ImUserCache）和好友关系（ImRoster）
2. ✅ **渐进式显示**：0.5秒 UI 可用，3秒数据完整
3. ✅ **批量请求优化**：100个用户从100次请求 → 2次批量请求
4. ✅ **占位符策略**：不阻塞 IM 数据，先显示占位符，后渐进刷新

### 实施原则
- **渐进式迁移**：新旧表并存，双写兼容，逐步切换
- **零停机**：数据库迁移不影响线上服务
- **可回滚**：每个阶段独立，支持快速回滚
- **充分测试**：单元测试、集成测试、性能测试

---

## 🎯 分阶段实施计划

### Phase 1: 数据库迁移（Day 1, 4h）⭐ 基础

**目标**：创建新表，保持旧表兼容

#### 1.1 创建数据库迁移文件

**文件**：`lib/features/im_v2/data/database/migrations/migration_v7_to_v8.dart`

```dart
// 迁移步骤
final migration7to8 = MigrationStrategy(
  onUpgrade: (m, from, to) async {
    if (from == 7 && to == 8) {
      // 创建新表
      await m.createTable(imUserCache);
      await m.createTable(imRoster);

      // 迁移旧数据
      await _migrateContactsToImUserCache(m);
      await _migrateImUserProfilesToUserCache(m);

      // 暂时保留旧表（标记为废弃，v2.7 删除）
      // await m.deleteTable('contacts');
      // await m.deleteTable('im_user_profiles');
    }
  },
);
```

#### 1.2 定义新表结构

**文件**：`lib/features/im_v2/data/database/tables.dart`

**新增内容**：
```dart
// ═══════════════════════════════════════════════
// ImUserCache 表（用户详情缓存）
// ═══════════════════════════════════════════════

@DataClassName('ImUserCacheData')
class ImUserCache extends Table {
  TextColumn get bareJid => text()();  // 主键：用户 bareJid
  IntColumn get uid => integer().nullable()();  // 业务 UID
  TextColumn get nickname => text().nullable()();  // 昵称
  TextColumn get avatar => text().nullable()();  // 头像
  TextColumn get gender => text().nullable()();  // 性别
  DateTimeColumn get cachedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {bareJid};
}

// ═══════════════════════════════════════════════
// ImRoster 表（XMPP 好友关系）
// ═══════════════════════════════════════════════

@DataClassName('ImRosterData')
class ImRoster extends Table {
  TextColumn get bareJid => text()();  // 主键：好友 bareJid
  IntColumn get uid => integer().nullable()();  // 业务 UID
  TextColumn get subscription => text().withDefault(const Constant('none'))();
  TextColumn get rosterGroups => text().nullable()();  // JSON 数组
  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bareJid};
}
```

#### 1.3 创建 DAO

**文件**：`lib/features/im_v2/data/database/daos/im_user_cache_dao.dart`

```dart
@DriftAccessor(tables: [ImUserCache])
class ImUserCacheDao extends DatabaseAccessor<AppDatabase> with _$ImUserCacheDaoMixin {
  ImUserCacheDao(AppDatabase db) : super(db);

  // 查询
  Future<ImUserCacheData?> getByBareJid(String bareJid) async {
    final normalized = JidHelper.normalizeBareJid(bareJid);
    return (select(imUserCache)..where((t) => t.bareJid.equals(normalized))).getSingleOrNull();
  }

  Future<ImUserCacheData?> getByUid(int uid) async {
    return (select(imUserCache)..where((t) => t.uid.equals(uid))).getSingleOrNull();
  }

  Future<List<ImUserCacheData>> getByBareJids(List<String> bareJids) async {
    final normalized = bareJids.map(JidHelper.normalizeBareJid).toList();
    return (select(imUserCache)..where((t) => t.bareJid.isIn(normalized))).get();
  }

  // 插入/更新
  Future<void> upsert(ImUserCacheCompanion companion) async {
    await into(imUserCache).insertOnConflictUpdate(companion);
  }

  Future<void> batchUpsert(List<ImUserCacheCompanion> companions) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(imUserCache, companions);
    });
  }

  // 删除
  Future<void> deleteByBareJid(String bareJid) async {
    final normalized = JidHelper.normalizeBareJid(bareJid);
    await (delete(imUserCache)..where((t) => t.bareJid.equals(normalized))).go();
  }
}
```

**文件**：`lib/features/im_v2/data/database/daos/im_roster_dao.dart`

```dart
@DriftAccessor(tables: [ImRoster])
class ImRosterDao extends DatabaseAccessor<AppDatabase> with _$ImRosterDaoMixin {
  ImRosterDao(AppDatabase db) : super(db);

  // 查询好友列表
  Future<List<ImRosterData>> getAllRosterItems() async {
    return select(imRoster).get();
  }

  Future<List<ImRosterData>> getBothSubscribed() async {
    return (select(imRoster)..where((t) => t.subscription.equals('both'))).get();
  }

  Future<List<ImRosterData>> getPendingRequests() async {
    return (select(imRoster)..where((t) => t.subscription.isIn(['from', 'ask']))).get();
  }

  Future<List<ImRosterData>> getByGroup(String groupName) async {
    return (select(imRoster)..where((t) => t.rosterGroups.contains(groupName))).get();
  }

  // 插入/更新
  Future<void> upsert(ImRosterCompanion companion) async {
    await into(imRoster).insertOnConflictUpdate(companion);
  }

  Future<void> batchUpsert(List<ImRosterCompanion> companions) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(imRoster, companions);
    });
  }
}
```

#### 1.4 更新 AppDatabase

**文件**：`lib/features/im_v2/data/database/app_database.dart`

```dart
@DriftDatabase(
  tables: [
    Messages,
    Conversations,
    Groups,
    GroupMembers,
    ImUserCache,  // ⭐ 新增
    ImRoster,     // ⭐ 新增
    Contacts,     // @Deprecated
    ImUserProfiles,  // @Deprecated
  ],
  daos: [
    MessagesDao,
    ConversationsDao,
    GroupsDao,
    ImUserCacheDao,  // ⭐ 新增
    ImRosterDao,     // ⭐ 新增
    ContactsDao,     // @Deprecated
    ImUserProfilesDao,  // @Deprecated
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(QueryExecutor e) : super(e);

  @override
  int get schemaVersion => 8;  // ⭐ 版本升级

  @override
  MigrationStrategy get migration => migration7to8;
}
```

#### 1.5 数据迁移脚本

**目的**：将旧表数据迁移到新表

```dart
Future<void> _migrateContactsToImUserCache(Migrator m) async {
  // Contacts → ImUserCache（仅迁移 uid 和 bareJid）
  await m.issueCustomQuery('''
    INSERT OR IGNORE INTO im_user_cache (bare_jid, uid, cached_at)
    SELECT bare_jid, uid, CURRENT_TIMESTAMP
    FROM contacts;
  ''');
}

Future<void> _migrateImUserProfilesToUserCache(Migrator m) async {
  // ImUserProfiles → ImUserCache（迁移 nickname, avatar, gender）
  await m.issueCustomQuery('''
    INSERT OR REPLACE INTO im_user_cache (bare_jid, uid, nickname, avatar, gender, cached_at)
    SELECT bare_jid, uid, nickname, avatar, gender, CURRENT_TIMESTAMP
    FROM im_user_profiles;
  ''');
}

Future<void> _migrateContactsToImRoster(Migrator m) async {
  // Contacts → ImRoster（迁移订阅关系）
  await m.issueCustomQuery('''
    INSERT OR IGNORE INTO im_roster (bare_jid, uid, subscription, roster_groups, synced_at)
    SELECT bare_jid, uid, subscription, roster_groups, CURRENT_TIMESTAMP
    FROM contacts;
  ''');
}
```

#### 1.6 验收标准

- [ ] 数据库版本升级成功（7 → 8）
- [ ] 新表创建成功（ImUserCache, ImRoster）
- [ ] 旧数据迁移完成（无数据丢失）
- [ ] DAO 方法可用（单元测试通过）
- [ ] 旧表数据保持不变（兼容性）

#### 1.7 风险与应对

| 风险 | 概率 | 影响 | 应对措施 |
|------|------|------|---------|
| 迁移脚本失败 | 低 | 高 | 1. 迁移前备份数据库<br>2. 使用事务<br>3. 失败自动回滚 |
| 数据不一致 | 中 | 中 | 1. 迁移后验证数据完整性<br>2. 双写机制确保一致性 |
| 性能问题 | 低 | 低 | 1. 迁移在后台执行<br>2. 批量操作 |

---

### Phase 2: 渐进式显示优化（Day 2, 6h）⭐ 核心

**目标**：实现占位符 + 渐进刷新策略

#### 2.1 创建占位符显示规则类

**文件**：`lib/features/im_v2/presentation/utils/conversation_display_rules.dart`

**完整代码见迁移方案文档 2.6.1 节**

#### 2.2 重构 DataSyncCoordinator

**文件**：`lib/features/im_v2/data/sync/data_sync_coordinator.dart`

**关键修改点**：

```dart
class DataSyncCoordinator {
  // ═══════════════════════════════════════════════
  // 新增：渐进式同步入口
  // ═══════════════════════════════════════════════

  Future<void> startSync() async {
    try {
      // ═══════════════════════════════════════════════
      // 阶段 0: 立即发送本地数据（0.5秒内）⭐
      // ═══════════════════════════════════════════════
      await _emitLocalDataImmediately();

      // ═══════════════════════════════════════════════
      // 阶段 1-3: 后台获取远程数据并合并（3-4秒）⭐
      // ═══════════════════════════════════════════════
      final dataBundle = await _fetchAllDataSources();
      final mergedData = _mergeAndPrepareData(dataBundle);
      await _batchWriteToDatabase(mergedData);

      // ✅ 发送事件：新会话已准备
      _eventBus.emit(RemoteDataReady());

      // ═══════════════════════════════════════════════
      // 阶段 4-6: 后台非阻塞执行（不等待）⭐
      // ═══════════════════════════════════════════════
      _syncAllGroupMembersBackground();  // 不 await
      _joinBookmarkedRoomsBackground();  // 不 await
      _syncAllMamBackground();           // 不 await

    } catch (e) {
      _logger.error('数据同步失败', error: e);
      _eventBus.emit(DataSyncError(error: e));
    }
  }

  // ═══════════════════════════════════════════════
  // 新增：立即发送本地数据（阶段 0）
  // ═══════════════════════════════════════════════

  Future<void> _emitLocalDataImmediately() async {
    // 1. 读取本地会话（已有的）
    final localConversations = await _conversationsDao.getAll();

    // 2. 读取每个会话的最新 10 条消息
    final messagesMap = <String, List<Message>>{};
    for (final conv in localConversations) {
      final messages = await _messagesDao.getLatestMessages(
        conv.bareJid,
        limit: 10,
      );
      messagesMap[conv.bareJid] = messages;
    }

    // 3. 立即发送事件 → UI 显示本地数据
    _eventBus.emit(LocalDataReady(
      conversations: localConversations,
      messagesMap: messagesMap,
    ));

    _logger.info('本地数据已发送: ${localConversations.length} 个会话');
  }
}
```

#### 2.3 更新事件定义

**文件**：`lib/features/im_v2/domain/events/data_sync_event.dart`

```dart
// 新增事件
class LocalDataReady extends DataSyncEvent {
  final List<Conversation> conversations;
  final Map<String, List<Message>> messagesMap;

  LocalDataReady({
    required this.conversations,
    required this.messagesMap,
  });
}

class RemoteDataReady extends DataSyncEvent {}

class NewConversationReady extends DataSyncEvent {
  final String bareJid;
  final String? title;
  final String? avatar;

  NewConversationReady({
    required this.bareJid,
    this.title,
    this.avatar,
  });
}
```

#### 2.4 更新 UI Provider

**文件**：`lib/features/im_v2/presentation/providers/conversation_provider.dart`

```dart
// 新增：数据同步事件流
final dataSyncEventProvider = StreamProvider<DataSyncEvent>((ref) {
  final eventBus = ref.watch(eventBusProvider);
  return eventBus.on<DataSyncEvent>();
});

// 更新：会话列表 Provider（支持渐进式追加）
final conversationListProvider = StateNotifierProvider<ConversationListNotifier, List<Conversation>>((ref) {
  return ConversationListNotifier(ref);
});

class ConversationListNotifier extends StateNotifier<List<Conversation>> {
  ConversationListNotifier(this.ref) : super([]) {
    // 监听数据同步事件
    ref.listen(dataSyncEventProvider, (prev, event) {
      event.whenOrNull(
        data: (syncEvent) {
          if (syncEvent is LocalDataReady) {
            // 立即显示本地数据
            state = syncEvent.conversations;
          } else if (syncEvent is RemoteDataReady) {
            // 刷新完整列表
            _refreshConversations();
          } else if (syncEvent is NewConversationReady) {
            // 追加新会话
            _addConversation(syncEvent.bareJid, syncEvent.title, syncEvent.avatar);
          }
        },
      );
    });
  }

  final Ref ref;

  Future<void> _refreshConversations() async {
    final dao = ref.read(conversationsDaoProvider);
    final conversations = await dao.getAll();
    state = conversations;
  }

  Future<void> _addConversation(String bareJid, String? title, String? avatar) async {
    // 检查是否已存在
    if (state.any((c) => c.bareJid == bareJid)) return;

    // 追加新会话
    final newConv = Conversation(
      bareJid: bareJid,
      title: title,
      avatar: avatar,
      // ...
    );
    state = [...state, newConv];
  }
}
```

#### 2.5 更新 UI 页面

**文件**：`lib/features/im_v2/presentation/pages/conversation_list_page.dart`

```dart
class ConversationListPage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 监听数据同步事件（可选：显示 SnackBar）
    ref.listen(dataSyncEventProvider, (prev, event) {
      event.whenOrNull(
        data: (syncEvent) {
          if (syncEvent is LocalDataReady) {
            // 可选：显示提示
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${syncEvent.conversations.length} 个会话已加载')),
            );
          }
        },
      );
    });

    // 获取会话列表（自动响应 LocalDataReady/RemoteDataReady）
    final conversations = ref.watch(conversationListProvider);

    return ListView.builder(
      itemCount: conversations.length,
      itemBuilder: (context, index) {
        final conv = conversations[index];

        // ⭐ 使用占位符显示规则
        final displayInfo = ConversationDisplayRules.getDisplayInfo(
          conv: conv,
          members: null,  // 稍后获取
          hasBusinessData: conv.title != null && conv.title!.isNotEmpty,
        );

        return ConversationTile(
          title: displayInfo.title,
          avatar: displayInfo.avatar,
          subtitle: displayInfo.subtitle,
          showPlaceholder: displayInfo.showPlaceholder,  // ⭐ 占位符样式
          isLoading: displayInfo.isLoading,              // ⭐ 加载动画
        );
      },
    );
  }
}
```

#### 2.6 验收标准

- [ ] 0.5秒内 UI 显示本地数据（LocalDataReady 事件）
- [ ] 3-4秒远程数据完整（RemoteDataReady 事件）
- [ ] 新会话渐进式追加（NewConversationReady 事件）
- [ ] 占位符正确显示（"讨论组" + 默认头像）
- [ ] 业务数据到达后自动刷新
- [ ] 无任何标识字段泄露到 UI

---

### Phase 3: 批量请求优化（Day 2, 2h）⭐ 性能

**目标**：减少 API 请求次数，提升性能

#### 3.1 实现批量预热 UserCache

**文件**：`lib/features/im_v2/data/sync/user_cache_preheater.dart`

**完整代码见迁移方案文档 2.7 节**

#### 3.2 新增 API 方法

**文件**：`lib/features/im_v2/data/datasources/user_info_remote_datasource.dart`

```dart
/// 批量获取用户信息（通过 bareJid）
/// POST /api/v1/users/batch-jid
Future<List<UserInfo>> batchGetUsersByJids(List<String> bareJids) async {
  final response = await _httpClient.post(
    '/api/v1/users/batch-jid',
    data: {'bare_jids': bareJids},
  );

  return (response.data['users'] as List)
      .map((json) => UserInfo.fromJson(json))
      .toList();
}
```

#### 3.3 集成到同步流程

**文件**：`lib/features/im_v2/data/sync/data_sync_coordinator.dart`

```dart
Future<void> _fetchAllDataSources() async {
  // ... 现有逻辑 ...

  // ⭐ 新增：批量预热用户缓存
  await Future.wait([
    // 主流程
    _mergeAndWriteData(dataBundle),

    // 后台：批量预热
    _batchPreheatUserCache(
      rosterBareJids: rosterBareJids,
      groupMemberBareJids: groupMemberBareJids,
    ),
  ]);
}
```

#### 3.4 验收标准

- [ ] 智能缓存检查（只请求缺失的）
- [ ] 批量请求（50 个/批次，3 批并发）
- [ ] 渐进式返回（第一批完成立即更新）
- [ ] 容错机制（部分失败不影响）
- [ ] 降级兜底（失败使用 localPart）

---

### Phase 4: Provider 和 UI 更新（Day 3, 3h）

**目标**：迁移 Provider 使用新表

#### 4.1 更新 Provider

**文件**：`lib/features/im_v2/presentation/providers/conversation_provider.dart`

```dart
// ⭐ 使用新 DAO
final imUserCacheDaoProvider = Provider<ImUserCacheDao>((ref) {
  final db = ref.watch(appDatabaseRequiredProvider);
  return db.imUserCacheDao;
});

final imRosterDaoProvider = Provider<ImRosterDao>((ref) {
  final db = ref.watch(appDatabaseRequiredProvider);
  return db.imRosterDao;
});

// ⭐ 新 Provider：用户缓存
final userCacheByJidProvider = FutureProvider.family<ImUserCacheData?, String>((ref, bareJid) async {
  final dao = ref.watch(imUserCacheDaoProvider);
  return await dao.getByBareJid(bareJid);
});

// ⭐ 新 Provider：订阅状态
final rosterSubscriptionProvider = FutureProvider.family<String?, String>((ref, bareJid) async {
  final dao = ref.watch(imRosterDaoProvider);
  final roster = await dao.getByBareJid(bareJid);
  return roster?.subscription;
});

// ⭐ 废弃旧 Provider（保持兼容）
@Deprecated('使用 userCacheByJidProvider 替代')
final userProfileByJidProvider = FutureProvider.family<ImUserProfilesData?, String>((ref, bareJid) async {
  final dao = ref.watch(imUserProfilesDaoProvider);
  return await dao.getByBareJid(bareJid);
});
```

#### 4.2 更新 UI Widget

**文件**：`lib/features/im_v2/presentation/widgets/business/conversation_tile.dart`

```dart
class ConversationTile extends ConsumerWidget {
  final Conversation conversation;
  final bool showPlaceholder;  // ⭐ 新增
  final bool isLoading;        // ⭐ 新增

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ⭐ 使用新 Provider
    final userCache = ref.watch(userCacheByJidProvider(conversation.bareJid));

    return userCache.when(
      data: (cache) {
        final displayInfo = ConversationDisplayRules.getDisplayInfo(
          conv: conversation,
          members: null,
          hasBusinessData: cache != null,
        );

        return ListTile(
          leading: CircleAvatar(
            backgroundImage: displayInfo.avatar != null
                ? NetworkImage(displayInfo.avatar!)
                : null,
            child: displayInfo.avatar == null
                ? Icon(Icons.group)
                : null,
          ),
          title: Text(
            displayInfo.title,
            style: displayInfo.showPlaceholder
                ? TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)
                : null,
          ),
          subtitle: displayInfo.isLoading
              ? Row(children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text('加载中...'),
                ])
              : Text(displayInfo.subtitle),
        );
      },
      loading: () => ListTile(title: Text('加载中...')),
      error: (e, st) => ListTile(title: Text('讨论组')),
    );
  }
}
```

#### 4.3 验收标准

- [ ] 所有 Provider 迁移到新表
- [ ] UI 正常显示（无回归）
- [ ] 占位符样式正确（灰色、斜体、加载动画）
- [ ] 刷新后显示真实数据

---

### Phase 5: 测试与验证（Day 3-4, 8h）

**目标**：全面测试，确保质量

#### 5.1 单元测试

**测试文件结构**：
```
test/features/im_v2/
├── data/
│   ├── daos/
│   │   ├── im_user_cache_dao_test.dart
│   │   └── im_roster_dao_test.dart
│   └── sync/
│       ├── user_cache_preheater_test.dart
│       └── data_sync_coordinator_test.dart
├── domain/
│   └── usecases/
│       └── ...
└── presentation/
    ├── utils/
    │   └── conversation_display_rules_test.dart
    └── providers/
        └── conversation_provider_test.dart
```

**关键测试用例**：

```dart
// test/features/im_v2/data/daos/im_user_cache_dao_test.dart
group('ImUserCacheDao', () {
  test('upsert 应该插入或更新用户缓存', () async {
    // ...
  });

  test('getByBareJids 应该批量查询用户', () async {
    // ...
  });

  test('bareJid 应该规范化为小写', () async {
    // ...
  });
});

// test/features/im_v2/presentation/utils/conversation_display_rules_test.dart
group('ConversationDisplayRules', () {
  test('无业务数据时显示占位符', () {
    final displayInfo = ConversationDisplayRules.getDisplayInfo(
      conv: Conversation(bareJid: 'test@domain'),
      members: null,
      hasBusinessData: false,
    );

    expect(displayInfo.showPlaceholder, isTrue);
    expect(displayInfo.title, equals('讨论组'));
    expect(displayInfo.title, isNot(contains('@')));
  });

  test('有业务数据时显示真实信息', () {
    final displayInfo = ConversationDisplayRules.getDisplayInfo(
      conv: Conversation(bareJid: 'test@domain', title: '张三'),
      members: null,
      hasBusinessData: true,
    );

    expect(displayInfo.showPlaceholder, isFalse);
    expect(displayInfo.title, equals('张三'));
  });

  test('标识字段不应显示', () {
    final testCases = [
      'user123@domain',
      '123',
      'uuid-format',
      'user_abc',
    ];

    for (final identifier in testCases) {
      final displayInfo = ConversationDisplayRules.getDisplayInfo(
        conv: Conversation(bareJid: 'test@domain', title: identifier),
        members: null,
        hasBusinessData: true,
      );

      expect(
        displayInfo.title,
        isNot(equals(identifier)),
        reason: '标识字段不应显示: $identifier',
      );
    }
  });
});
```

#### 5.2 集成测试

**文件**：`integration_test/im_v2/data_sync_integration_test.dart`

```dart
testWidgets('渐进式显示集成测试', (tester) async {
  // 1. 启动应用
  await tester.pumpWidget(MyApp());
  await tester.pumpAndSettle();

  // 2. 触发数据同步
  final coordinator = GetIt.instance<DataSyncCoordinator>();
  await coordinator.startSync();

  // 3. 验证：0.5秒内显示本地数据
  await tester.pump(Duration(milliseconds: 500));
  expect(find.byType(ConversationTile), findsWidgets);

  // 4. 验证：占位符显示
  expect(find.text('讨论组'), findsWidgets);
  expect(find.byType(CircularProgressIndicator), findsWidgets);

  // 5. 等待业务数据
  await tester.pump(Duration(seconds: 3));

  // 6. 验证：真实数据显示
  expect(find.text('讨论组'), findsNothing);  // 占位符消失
  expect(find.text('高一1班'), findsOneWidget);  // 真实数据
});

testWidgets('批量请求优化集成测试', (tester) async {
  // Mock HTTP 客户端
  final mockHttpClient = MockHttpClient();

  // 记录请求次数
  var requestCount = 0;
  when(mockHttpClient.post('/api/v1/users/batch-jid', data: anyNamed('data')))
      .thenAnswer((_) async {
        requestCount++;
        return Response(data: {'users': [...]}); // 50 个用户
      });

  // 触发批量预热
  final preheater = UserCachePreheater(mockHttpClient);
  await preheater.preheat(List.generate(100, (i) => 'user$i@domain'));

  // 验证：只请求 2 次（100 个用户 = 2 批）
  expect(requestCount, equals(2));
});
```

#### 5.3 性能测试

**测试脚本**：`scripts/performance_test.dart`

```dart
void main() async {
  // 1. 启动时间测试
  final startTime = DateTime.now();
  await dataSyncCoordinator.startSync();
  final localDataTime = DateTime.now();

  // 验证：0.5秒内发送本地数据
  final localDataDuration = localDataTime.difference(startTime);
  assert(localDataDuration.inMilliseconds < 500, 'UI 可用时间超过 500ms');

  // 2. 批量请求性能测试
  final batchStartTime = DateTime.now();
  await preheater.preheat(List.generate(100, (i) => 'user$i@domain'));
  final batchEndTime = DateTime.now();

  // 验证：批量请求时间 < 3秒
  final batchDuration = batchEndTime.difference(batchStartTime);
  assert(batchDuration.inSeconds < 3, '批量请求超过 3秒');

  // 3. 数据库查询性能测试
  final queryStartTime = DateTime.now();
  final users = await imUserCacheDao.getByBareJids(List.generate(100, (i) => 'user$i@domain'));
  final queryEndTime = DateTime.now();

  // 验证：批量查询 < 50ms
  final queryDuration = queryEndTime.difference(queryStartTime);
  assert(queryDuration.inMilliseconds < 50, '批量查询超过 50ms');

  print('✅ 性能测试通过');
  print('  - UI 可用时间: ${localDataDuration.inMilliseconds}ms');
  print('  - 批量请求时间: ${batchDuration.inSeconds}s');
  print('  - 批量查询时间: ${queryDuration.inMilliseconds}ms');
}
```

#### 5.4 验收标准

- [ ] 单元测试覆盖率 > 85%
- [ ] 集成测试通过（渐进式显示、批量请求）
- [ ] 性能测试通过（UI < 500ms, 批量请求 < 3s, 查询 < 50ms）
- [ ] UI 手动测试通过（无标识字段泄露）

---

### Phase 6: 发布与监控（Day 4, 2h）

**目标**：安全发布，实时监控

#### 6.1 发布前检查清单

- [ ] 所有测试通过（单元、集成、性能）
- [ ] Code Review 完成
- [ ] 数据库迁移脚本验证
- [ ] 回滚方案准备就绪
- [ ] 监控告警配置完成

#### 6.2 发布流程

1. **灰度发布**（10% 用户，1小时）
   - 监控错误率、崩溃率、性能指标
   - 验证数据库迁移成功率

2. **扩大灰度**（50% 用户，2小时）
   - 持续监控
   - 验证 UI 显示正确性

3. **全量发布**
   - 所有用户
   - 24小时密切监控

#### 6.3 监控指标

| 指标 | 目标值 | 告警阈值 |
|------|--------|---------|
| 数据库迁移成功率 | 100% | < 99% |
| UI 可用时间 | < 500ms | > 1s |
| 批量请求成功率 | > 98% | < 95% |
| 错误率 | < 0.1% | > 1% |
| 崩溃率 | < 0.01% | > 0.1% |

#### 6.4 回滚方案

如果出现严重问题：

```bash
# 1. 停止发布
flutter pub run scripts/stop_rollout.dart

# 2. 回滚代码
git revert <commit-hash>

# 3. 回滚数据库（如果需要）
flutter pub run scripts/rollback_database.dart

# 4. 重新发布旧版本
flutter pub run scripts/release.dart --version=old
```

---

## 📊 时间与资源估算

| 阶段 | 工作量 | 关键路径 | 依赖 |
|------|--------|---------|------|
| Phase 1: 数据库迁移 | 4h | 是 | - |
| Phase 2: 渐进式显示 | 6h | 是 | Phase 1 |
| Phase 3: 批量请求优化 | 2h | 否 | Phase 1 |
| Phase 4: Provider/UI 更新 | 3h | 是 | Phase 1, 2 |
| Phase 5: 测试与验证 | 8h | 是 | Phase 1-4 |
| Phase 6: 发布与监控 | 2h | 是 | Phase 5 |
| **总计** | **25h (~3-4 天)** | - | - |

---

## 🎯 成功指标

### 性能提升

| 指标 | 当前 | 目标 | 实际 |
|------|------|------|------|
| UI 可用时间 | 15-20s | < 0.5s | __ |
| 数据完整时间 | 15-20s | < 4s | __ |
| 用户信息请求次数（100个） | 100次 | 2次 | __ |
| 数据库查询次数 | 4次 | 1次 | __ |

### 用户体验

- [ ] 0.5秒内看到会话列表（本地数据）
- [ ] 3秒内数据完整（远程数据）
- [ ] 无技术 ID 泄露
- [ ] 占位符体验流畅

### 代码质量

- [ ] 测试覆盖率 > 85%
- [ ] 无 lint 警告
- [ ] Code Review 通过

---

## 🛡️ 风险管理

### 高风险点

1. **数据库迁移失败**
   - 概率：低
   - 影响：高
   - 应对：事务 + 回滚 + 备份

2. **性能回退**
   - 概率：中
   - 影响：中
   - 应对：性能测试 + 灰度发布

3. **UI 显示错误**
   - 概率：中
   - 影响：高
   - 应对：充分测试 + 人工审查

### 缓解措施

- **充分测试**：单元、集成、性能、UI 测试
- **灰度发布**：10% → 50% → 100%
- **监控告警**：实时监控关键指标
- **快速回滚**：准备回滚脚本

---

## 📝 检查清单

### 开始前

- [ ] 备份数据库
- [ ] 创建功能分支
- [ ] 确认测试环境就绪
- [ ] 团队成员已对齐方案

### 开发中

- [ ] 每个 Phase 完成后 Code Review
- [ ] 持续运行测试
- [ ] 更新文档

### 发布前

- [ ] 所有测试通过
- [ ] 性能指标达标
- [ ] Code Review 通过
- [ ] 回滚方案准备就绪

### 发布后

- [ ] 监控告警配置
- [ ] 关键指标正常
- [ ] 用户反馈收集
- [ ] 总结文档更新

---

**最后更新**: 2025-12-16
**维护者**: IM 开发组
