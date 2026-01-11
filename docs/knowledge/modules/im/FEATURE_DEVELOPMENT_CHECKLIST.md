# IM 功能开发清单

> 本文档提供 IM 模块新功能开发的标准化流程和检查清单，确保功能完整、一致、可维护。

---

## 目录

1. [开发流程概览](#1-开发流程概览)
2. [需求分析阶段](#2-需求分析阶段)
3. [协议层开发](#3-协议层开发)
4. [数据层开发](#4-数据层开发)
5. [领域层开发](#5-领域层开发)
6. [表现层开发](#6-表现层开发)
7. [测试阶段](#7-测试阶段)
8. [文档与提交](#8-文档与提交)
9. [功能模板](#9-功能模板)

---

## 1. 开发流程概览

### 1.1 标准开发流程

```
┌─────────────────────────────────────────────────────────────┐
│                      功能开发流程                            │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  1. 需求分析                                                 │
│     └─ 确认功能范围、协议支持、影响范围                        │
│                                                              │
│  2. 协议层（如涉及 XMPP）                                     │
│     ├─ Parser（解析入站消息）                                 │
│     ├─ Processor（处理消息，生成 Event/Action）               │
│     └─ Serializer（序列化出站消息）                           │
│                                                              │
│  3. 数据层                                                   │
│     ├─ Table（表结构定义）                                    │
│     ├─ DAO（数据访问对象）                                    │
│     └─ Repository 实现                                       │
│                                                              │
│  4. 领域层                                                   │
│     ├─ Entity（领域实体）                                     │
│     ├─ Repository 接口                                       │
│     └─ UseCase（业务用例）                                    │
│                                                              │
│  5. 表现层                                                   │
│     ├─ Provider（状态管理）                                   │
│     ├─ Widget（UI 组件）                                      │
│     └─ Page（页面集成）                                       │
│                                                              │
│  6. 测试                                                     │
│     ├─ 单元测试                                               │
│     ├─ 集成测试                                               │
│     └─ 手动测试                                               │
│                                                              │
│  7. 文档与提交                                               │
│     ├─ 更新相关文档                                           │
│     └─ Git 提交                                              │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

### 1.2 层级依赖关系

```
Presentation（表现层）
     │
     ▼ 依赖
Domain（领域层）
     │
     ▼ 依赖
Data（数据层）
     │
     ▼ 依赖
Infrastructure（基础设施：Database, XMPP）
```

**开发顺序建议**：自下而上（Infrastructure → Data → Domain → Presentation）

---

## 2. 需求分析阶段

### 2.1 功能范围确认

- [ ] **功能描述**：明确功能的核心目标和边界
- [ ] **用户故事**：作为 [角色]，我想要 [功能]，以便 [价值]
- [ ] **涉及场景**：
  - [ ] 单聊
  - [ ] 群聊
  - [ ] 离线场景
  - [ ] 多端同步

### 2.2 协议支持确认

- [ ] **是否涉及 XMPP 协议**：
  - [ ] 使用现有 XEP（记录 XEP 编号）
  - [ ] 需要新增 XEP 支持
  - [ ] 纯本地功能（无协议交互）
- [ ] **检查 whixp 库**：
  - [ ] 功能是否已在 whixp 中实现
  - [ ] 是否需要修改 whixp

### 2.3 影响范围评估

- [ ] **数据库变更**：
  - [ ] 新增表
  - [ ] 修改现有表（需要迁移）
  - [ ] 新增索引
- [ ] **现有功能影响**：
  - [ ] 消息流程
  - [ ] 会话列表
  - [ ] 同步机制
- [ ] **UI 变更**：
  - [ ] 新增页面
  - [ ] 新增组件
  - [ ] 修改现有组件

### 2.4 技术方案确认

- [ ] **方案文档**（复杂功能）：
  - [ ] 创建 OpenSpec proposal
  - [ ] 确认实现方案
  - [ ] 评审通过

---

## 3. 协议层开发

> 仅当功能涉及 XMPP 协议时需要

### 3.1 Parser 开发

**位置**：`lib/features/im_v2/data/protocol/parsers/`

- [ ] **创建 Parser 类**：
  ```dart
  class MyFeatureParser extends BaseStanzaParser {
    @override
    bool canParse(Stanza stanza) {
      // 判断是否能解析此 stanza
    }

    @override
    ParsedMessage? parse(Stanza stanza) {
      // 解析逻辑，返回 ParsedMessage
    }
  }
  ```

- [ ] **注册 Parser**：
  - [ ] 添加到 `StanzaProcessor` 的 parser 列表
  - [ ] 确认解析优先级

- [ ] **Parser 检查清单**：
  - [ ] 处理空值和异常情况
  - [ ] 日志记录关键信息
  - [ ] 单元测试覆盖

### 3.2 Processor 开发

**位置**：`lib/features/im_v2/data/protocol/processors/`

- [ ] **创建 Processor 类**：
  ```dart
  class MyFeatureProcessor extends BaseProcessor {
    @override
    bool canProcess(ParsedMessage message) {
      // 判断是否能处理此消息
    }

    @override
    Future<ProcessResult> process(ParsedMessage message, ProcessContext context) async {
      // 处理逻辑，返回 ProcessResult
      return ProcessResult(
        events: [MyFeatureEvent(...)],
        actions: [SaveMessage(...), UpdateConversationMetadata(...)],
      );
    }
  }
  ```

- [ ] **注册 Processor**：
  - [ ] 添加到 `MessageProcessor` 的 processor 列表

- [ ] **Processor 检查清单**：
  - [ ] 返回正确的 `PersistenceAction`
  - [ ] 返回正确的 `IMEvent`（如需 UI 更新）
  - [ ] 处理去重逻辑
  - [ ] 处理会话元数据更新

### 3.3 Serializer 开发

**位置**：`lib/features/im_v2/data/protocol/serializers/`

- [ ] **创建 Serializer 类**（如需发送消息）：
  ```dart
  class MyFeatureSerializer {
    Stanza serialize(MyFeatureRequest request) {
      // 序列化为 XMPP stanza
    }
  }
  ```

- [ ] **Serializer 检查清单**：
  - [ ] 符合 XEP 规范
  - [ ] 包含必要的命名空间
  - [ ] 处理可选字段

### 3.4 协议层集成

- [ ] **MessageReceiver 集成**：
  - [ ] 确认消息流程正确
  - [ ] 确认 Action 被正确执行
- [ ] **EventBus 集成**：
  - [ ] 确认 Event 被正确发送
  - [ ] 确认 UI 能接收到 Event

---

## 4. 数据层开发

### 4.1 表结构定义

**位置**：`lib/features/im_v2/data/infrastructure/database/tables.dart`

- [ ] **新增/修改表定义**：
  ```dart
  class MyFeatureTable extends Table {
    TextColumn get id => text()();
    // 其他字段...

    @override
    Set<Column> get primaryKey => {id};
  }
  ```

- [ ] **表设计检查清单**：
  - [ ] 主键设计合理
  - [ ] 字段类型正确（TextColumn, IntColumn, BoolColumn...）
  - [ ] 可选字段使用 `.nullable()`
  - [ ] 默认值使用 `.withDefault()`
  - [ ] 添加详细注释

### 4.2 数据库注册

**位置**：`lib/features/im_v2/data/infrastructure/database/app_database.dart`

- [ ] **注册表到 @DriftDatabase**：
  ```dart
  @DriftDatabase(tables: [
    // 现有表...
    MyFeatureTable,  // 新增
  ])
  ```

- [ ] **递增 schemaVersion**
- [ ] **添加索引**（如需要）：
  ```dart
  Future<void> _createIndexes() async {
    // 新增索引
    await executor.runCustom(
      'CREATE INDEX IF NOT EXISTS idx_my_feature_xxx ON my_feature_table(xxx)',
    );
  }
  ```

### 4.3 DAO 开发

**位置**：`lib/features/im_v2/data/infrastructure/database/daos/`

- [ ] **创建 DAO 类**：
  ```dart
  @DriftAccessor(tables: [MyFeatureTable])
  class MyFeatureDao extends DatabaseAccessor<AppDatabase>
      with _$MyFeatureDaoMixin {
    MyFeatureDao(super.db);

    // CRUD 方法
    Future<void> insert(MyFeatureTableCompanion data) async { ... }
    Future<MyFeatureTableData?> getById(String id) async { ... }
    Stream<List<MyFeatureTableData>> watchAll() { ... }
  }
  ```

- [ ] **DAO 检查清单**：
  - [ ] JID 入口处规范化（`JidHelper.normalizeBareJid`）
  - [ ] 使用 `InsertMode.insertOrIgnore` 或 UPSERT 处理幂等
  - [ ] `customStatement` 后调用 `db.notifyUpdates`
  - [ ] 提供 watch 方法（响应式查询）

### 4.4 Repository 实现

**位置**：`lib/features/im_v2/data/repositories/`

- [ ] **创建 Repository 实现类**：
  ```dart
  class MyFeatureRepositoryImpl implements MyFeatureRepository {
    final MyFeatureDao _dao;

    MyFeatureRepositoryImpl(this._dao);

    @override
    Future<void> save(MyFeature entity) async {
      await _dao.insert(_toCompanion(entity));
    }

    // 实体与数据库模型转换
    MyFeatureTableCompanion _toCompanion(MyFeature entity) { ... }
    MyFeature _toEntity(MyFeatureTableData data) { ... }
  }
  ```

### 4.5 代码生成

- [ ] **运行 build_runner**：
  ```bash
  flutter pub run build_runner build --delete-conflicting-outputs
  ```
- [ ] **检查生成的文件**：
  - [ ] `app_database.g.dart` 更新
  - [ ] `*_dao.g.dart` 生成

---

## 5. 领域层开发

### 5.1 Entity 定义

**位置**：`lib/features/im_v2/domain/entities/`

- [ ] **创建 Entity 类**：
  ```dart
  class MyFeature {
    final String id;
    final String name;
    // 其他属性...

    const MyFeature({
      required this.id,
      required this.name,
    });
  }
  ```

- [ ] **Entity 检查清单**：
  - [ ] 不可变类（所有字段 final）
  - [ ] 提供 const 构造函数
  - [ ] 实现 `==` 和 `hashCode`（如需要）
  - [ ] 添加详细文档注释

### 5.2 Repository 接口

**位置**：`lib/features/im_v2/domain/repositories/`

- [ ] **创建 Repository 接口**：
  ```dart
  abstract class MyFeatureRepository {
    Future<void> save(MyFeature entity);
    Future<MyFeature?> getById(String id);
    Stream<List<MyFeature>> watchAll();
  }
  ```

### 5.3 UseCase 开发

**位置**：`lib/features/im_v2/domain/usecases/`

- [ ] **创建 UseCase 类**：
  ```dart
  class MyFeatureUseCase {
    final MyFeatureRepository _repository;
    final XmppService _xmppService;  // 如需协议交互

    MyFeatureUseCase({
      required MyFeatureRepository repository,
      required XmppService xmppService,
    }) : _repository = repository,
         _xmppService = xmppService;

    Future<Result<MyFeature>> execute(MyFeatureRequest request) async {
      try {
        // 1. 验证请求
        _validate(request);

        // 2. 执行业务逻辑
        final entity = await _doSomething(request);

        // 3. 持久化（如需要）
        await _repository.save(entity);

        // 4. 发送 XMPP 消息（如需要）
        await _xmppService.send(...);

        return Result.success(entity);
      } catch (e) {
        return Result.failure(e);
      }
    }
  }
  ```

- [ ] **UseCase 检查清单**：
  - [ ] 单一职责（一个 UseCase 一个用例）
  - [ ] 返回 `Result<T>` 类型
  - [ ] 处理所有异常
  - [ ] 日志记录关键步骤

### 5.4 Provider 注册

**位置**：`lib/features/im_v2/presentation/providers/usecase_providers.dart`

- [ ] **注册 Repository Provider**：
  ```dart
  final myFeatureRepositoryProvider = Provider<MyFeatureRepository>((ref) {
    final dao = ref.watch(myFeatureDaoProvider);
    return MyFeatureRepositoryImpl(dao);
  });
  ```

- [ ] **注册 UseCase Provider**：
  ```dart
  final myFeatureUseCaseProvider = Provider<MyFeatureUseCase>((ref) {
    return MyFeatureUseCase(
      repository: ref.watch(myFeatureRepositoryProvider),
      xmppService: ref.watch(xmppServiceProvider),
    );
  });
  ```

---

## 6. 表现层开发

### 6.1 Provider 开发

**位置**：`lib/features/im_v2/presentation/providers/`

- [ ] **创建状态 Provider**：
  ```dart
  /// 监听数据变化
  final myFeatureProvider = StreamProvider<List<MyFeature>>((ref) {
    final repository = ref.watch(myFeatureRepositoryProvider);
    return repository.watchAll();
  });

  /// 操作 Provider
  final myFeatureActionsProvider = Provider<MyFeatureActions>((ref) {
    return MyFeatureActions(ref);
  });

  class MyFeatureActions {
    final Ref _ref;

    MyFeatureActions(this._ref);

    Future<void> doSomething(MyFeatureRequest request) async {
      final useCase = _ref.read(myFeatureUseCaseProvider);
      final result = await useCase.execute(request);
      // 处理结果...
    }
  }
  ```

- [ ] **Provider 检查清单**：
  - [ ] 使用正确的 Provider 类型
  - [ ] 声明 `dependencies`
  - [ ] 使用 `.autoDispose`（如适用）
  - [ ] 使用 `.family`（如需参数化）

### 6.2 Widget 开发

**位置**：`lib/features/im_v2/presentation/widgets/`

- [ ] **创建 Widget**：
  ```dart
  class MyFeatureWidget extends ConsumerWidget {
    const MyFeatureWidget({super.key, required this.data});

    final MyFeature data;

    @override
    Widget build(BuildContext context, WidgetRef ref) {
      final colors = ImDesignTokens.colorSchemeOf(context);

      return Container(
        padding: EdgeInsets.all(ImDesignTokens.spacing16),
        // UI 实现...
      );
    }
  }
  ```

- [ ] **Widget 检查清单**：
  - [ ] 使用 `ImDesignTokens` 获取颜色/间距/字体
  - [ ] 支持 Light/Dark 主题
  - [ ] 使用 `ConsumerWidget`（如需 Provider）
  - [ ] 使用命名构造函数（如有多种样式）
  - [ ] 添加 `const` 构造函数

### 6.3 Page 集成

**位置**：`lib/features/im_v2/presentation/pages/`

- [ ] **集成到现有页面**或创建新页面
- [ ] **Page 检查清单**：
  - [ ] 生命周期管理正确
  - [ ] 资源释放（dispose）
  - [ ] 错误处理和 Loading 状态
  - [ ] 导航逻辑正确

### 6.4 路由配置

- [ ] **添加路由**（如新增页面）：
  - [ ] 定义路由路径
  - [ ] 添加到 GoRouter 配置

---

## 7. 测试阶段

### 7.1 单元测试

- [ ] **UseCase 测试**：
  - [ ] 正常场景
  - [ ] 边界条件
  - [ ] 异常处理
- [ ] **Repository 测试**：
  - [ ] CRUD 操作
  - [ ] 数据转换
- [ ] **Parser/Processor 测试**：
  - [ ] 解析正确性
  - [ ] 处理结果正确性

### 7.2 集成测试

- [ ] **数据库测试**：
  - [ ] 表创建/迁移
  - [ ] 索引有效性
- [ ] **端到端测试**：
  - [ ] 发送 → 接收流程
  - [ ] UI 更新正确

### 7.3 手动测试场景

- [ ] **基本功能**：
  - [ ] 功能正常工作
  - [ ] UI 显示正确
- [ ] **边界场景**：
  - [ ] 空数据
  - [ ] 大量数据
  - [ ] 特殊字符
- [ ] **网络场景**：
  - [ ] 在线状态
  - [ ] 离线状态
  - [ ] 网络切换
- [ ] **多端同步**：
  - [ ] 多设备同步
  - [ ] 数据一致性

---

## 8. 文档与提交

### 8.1 文档更新

- [ ] **代码注释**：
  - [ ] 类和公共方法有文档注释
  - [ ] 复杂逻辑有行内注释
- [ ] **知识库文档**（如重大功能）：
  - [ ] 更新相关指南文档
  - [ ] 添加架构说明

### 8.2 Git 提交

- [ ] **提交检查**：
  - [ ] 代码格式化（`dart format`）
  - [ ] 静态分析通过（`dart analyze`）
  - [ ] 测试通过
- [ ] **提交信息**：
  ```
  feat(im): 添加 XXX 功能

  - 新增 YYY 表
  - 实现 ZZZ UseCase
  - 添加 UI 组件

  Co-Authored-By: Claude <noreply@anthropic.com>
  ```

### 8.3 OpenSpec 归档

- [ ] **功能完成后**：
  - [ ] 运行 `/openspec:archive <id>`
  - [ ] 确认 spec 更新

---

## 9. 功能模板

### 9.1 消息操作功能模板

适用于：编辑消息、撤回消息、转发消息等

```
1. 协议层
   └─ Serializer（发送操作请求）
   └─ Parser（解析操作响应/通知）
   └─ Processor（处理操作，更新数据库）

2. 数据层
   └─ MessagesDao 添加更新方法

3. 领域层
   └─ MessageOperation 定义（sealed class）
   └─ XxxMessageUseCase
   └─ ConversationSyncHandler 集成

4. 表现层
   └─ messageActionsProvider 添加方法
   └─ ChatMessageActionsMixin 集成
   └─ UI 反馈（Toast/动画）

5. 测试
   └─ 自己操作
   └─ 收到对方操作
   └─ 离线后同步
```

### 9.2 新消息类型模板

适用于：图片消息、文件消息、语音消息等

```
1. 协议层
   └─ Parser 支持新类型
   └─ Serializer 支持新类型

2. 数据层
   └─ Messages 表字段扩展（如需要）
   └─ 媒体上传相关（UploadTasks）

3. 领域层
   └─ MessageContentType 枚举扩展
   └─ SendXxxMessageUseCase
   └─ MediaMessageSender（如媒体消息）

4. 表现层
   └─ XxxMessageBubble 组件
   └─ MessageInputArea 支持新类型
   └─ 预览页面（如需要）

5. 测试
   └─ 发送流程
   └─ 接收显示
   └─ 乐观更新
   └─ 上传失败重试
```

### 9.3 群功能模板

适用于：群设置、群成员管理、群公告等

```
1. 协议层
   └─ MUC 相关 Parser
   └─ MUC 相关 Processor
   └─ Admin IQ Serializer

2. 数据层
   └─ Groups/GroupMembers 表更新
   └─ ApiGroups/ApiGroupMembers 表更新

3. 领域层
   └─ GroupXxxUseCase
   └─ 权限检查逻辑

4. 表现层
   └─ 群设置页面
   └─ 成员管理组件
   └─ 权限相关 UI

5. 测试
   └─ 权限验证
   └─ 多端同步
   └─ 实时更新
```

### 9.4 同步功能模板

适用于：MAM 同步、联系人同步、Roster 同步等

```
1. 协议层
   └─ IQ 请求 Serializer
   └─ 响应 Parser
   └─ 批量数据 Processor

2. 数据层
   └─ 同步元数据表（ConversationSyncMeta 等）
   └─ 批量插入优化
   └─ 去重逻辑

3. 领域层
   └─ SyncXxxUseCase
   └─ 中断恢复逻辑
   └─ 进度追踪

4. 表现层
   └─ 同步状态 Provider
   └─ 进度指示器
   └─ 同步失败处理

5. 测试
   └─ 增量同步
   └─ 中断恢复
   └─ 大量数据
```

---

## 附录 A：常见问题检查

### A.1 消息不显示

- [ ] Parser 是否正确解析
- [ ] Processor 是否返回 SaveMessage Action
- [ ] 消息类型是否正确（chat/groupchat）
- [ ] toJid/fromJid 是否正确
- [ ] 会话 JID 是否规范化

### A.2 会话列表不更新

- [ ] 是否调用了 UpdateConversationMetadata Action
- [ ] lastMessageTimestamp 是否正确
- [ ] 是否有更新的消息覆盖了旧消息
- [ ] customStatement 后是否调用了 notifyUpdates

### A.3 未读数不正确

- [ ] incrementUnreadCount 是否被调用
- [ ] 消息是否被标记为 isRead
- [ ] 是否有重复消息导致重复计数
- [ ] 自己发送的消息是否被排除

### A.4 发送失败

- [ ] 连接状态是否正常
- [ ] Serializer 是否正确生成 stanza
- [ ] 消息状态是否正确更新
- [ ] 错误信息是否记录

### A.5 同步问题

- [ ] stanzaId 是否正确保存
- [ ] 去重逻辑是否正确
- [ ] 同步锚点是否正确更新
- [ ] 是否有重复消息

---

## 附录 B：代码规范速查

### B.1 命名规范

| 类型 | 规范 | 示例 |
|------|------|------|
| 文件 | snake_case | `my_feature_usecase.dart` |
| 类 | PascalCase | `MyFeatureUseCase` |
| Provider | camelCase + Provider | `myFeatureProvider` |
| 方法 | camelCase | `doSomething` |
| 常量 | camelCase 或 SCREAMING_CASE | `maxRetryCount` |

### B.2 目录规范

| 层级 | 目录 |
|------|------|
| 协议层 | `data/protocol/` |
| 数据层 | `data/infrastructure/database/` |
| Repository 实现 | `data/repositories/` |
| 领域层 | `domain/entities/`, `domain/usecases/` |
| Repository 接口 | `domain/repositories/` |
| 表现层 | `presentation/` |

### B.3 日志规范

```dart
// 使用 ImLogger
imLog('普通日志', tag: 'MyFeature');
imLogInfo('信息日志', tag: 'MyFeature');
imLogWarn('警告日志', tag: 'MyFeature', error: e);
imLogError('错误日志', tag: 'MyFeature', error: e, stackTrace: stack);
imLogSuccess('成功日志', tag: 'MyFeature');
```

---

## 附录 C：快速参考命令

```bash
# 代码生成
flutter pub run build_runner build --delete-conflicting-outputs

# 格式化
dart format lib/features/im_v2/

# 静态分析
dart analyze lib/features/im_v2/

# 运行测试
flutter test test/features/im_v2/

# 查看数据库
sqlite3 "path/to/im.db" "SELECT * FROM messages LIMIT 10;"
```

---

**文档版本**: 1.0
**最后更新**: 2026-01-11
**相关文档**:
- [ARCHITECTURE_OVERVIEW.md](./ARCHITECTURE_OVERVIEW.md) - 整体架构
- [PROTOCOL_GUIDE.md](./PROTOCOL_GUIDE.md) - 协议处理
- [DATABASE_GUIDE.md](./DATABASE_GUIDE.md) - 数据库
- [PRESENTATION_GUIDE.md](./PRESENTATION_GUIDE.md) - 表现层
