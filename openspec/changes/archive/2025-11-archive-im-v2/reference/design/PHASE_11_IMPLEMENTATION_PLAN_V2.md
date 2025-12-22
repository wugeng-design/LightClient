# Phase 11 实施计划（优化版）

> **版本**: v2.0
> **创建时间**: 2025-11-20
> **优化重点**: 明确依赖关系、风险优先、测试驱动

---

## 📊 总览

### 工作量预估（修正）

| 阶段 | 任务 | 工时 | 优先级 | 风险 | 依赖 |
|------|------|------|--------|------|------|
| **11.0** | **架构重构** | 2-3h | ⭐ P0 | 🔴 中 | - |
| 11.1 | Repository层 | 1-2h | P1 | 🟡 低 | 11.0 |
| 11.2 | UseCase层 | 2-3h | P1 | 🟡 低 | 11.1 |
| 11.3 | Provider层 | 1-2h | P1 | 🟢 低 | 11.2 |
| 11.4 | UI适配 | 2-3h | P1 | 🟢 低 | 11.3 |
| 11.5 | 集成测试 | 2-3h | P1 | 🟡 低 | 11.4 |
| **总计** | - | **11-17h** | - | - | - |

### 关键变化

**增加**:
- ✅ **Phase 11.0**：架构重构（移动Processor和ParsedMessage到Data层）
- ✅ 明确测试策略（每阶段完成后测试）
- ✅ 添加风险评估和回滚点

**调整**:
- ⚠️ "移动ParsedMessage"从"可选"改为"必须"
- ⚠️ 工作量从9-14h增加到11-17h
- ⚠️ 测试从最后阶段改为贯穿全程

---

## Phase 11.0: 架构重构 ⭐ 必须先做

### 目标

完成架构修正：将Processor和ParsedMessage移到Data层，确保Domain层100%协议无关。

### 为什么必须先做？

1. **依赖关系**：UseCase层会使用Event（Processor的输出），Processor必须先放对位置
2. **减少返工**：如果后面再移动，需要更新更多代码
3. **风险隔离**：单独完成重构，便于回滚

### 任务清单

#### 任务0.1: 移动Processor到Data层 (1-1.5h)

**当前位置**:
```
arise_edx/lib/features/im_v2/
└── domain/processors/
    ├── message_processor.dart
    ├── presence_processor.dart
    ├── iq_processor.dart
    └── processor_registry.dart
```

**目标位置**:
```
arise_edx/lib/features/im_v2/
└── data/processors/
    ├── message_processor.dart
    ├── presence_processor.dart
    ├── iq_processor.dart
    └── processor_registry.dart
```

**步骤**:
```bash
# 1. 创建目标目录
mkdir -p arise_edx/lib/features/im_v2/data/processors

# 2. 移动文件
mv arise_edx/lib/features/im_v2/domain/processors/*.dart \
   arise_edx/lib/features/im_v2/data/processors/

# 3. 删除空目录
rmdir arise_edx/lib/features/im_v2/domain/processors
```

**影响范围**:
- 需要更新约8-10个文件的import语句
- Pipeline、ProcessorRegistry等

**检查清单**:
- [ ] 移动4个processor文件
- [ ] 更新Pipeline的import
- [ ] 更新测试文件的import
- [ ] 运行测试：`flutter test test/features/im_v2/domain/processors/` → 应该全部通过
- [ ] Git提交：`git commit -m "refactor(im_v2): move Processor to Data layer"`

#### 任务0.2: 移动ParsedMessage到Data层 (1-1.5h)

**当前位置**:
```
arise_edx/lib/features/im_v2/
└── domain/stanzas/
    └── parsed_xmpp_stanza.dart  # 包含ParsedMessage等
```

**目标位置**:
```
arise_edx/lib/features/im_v2/
└── data/dto/
    ├── parsed_message.dart
    ├── parsed_presence.dart
    └── parsed_iq.dart
```

**步骤**:
```bash
# 1. 创建目标目录
mkdir -p arise_edx/lib/features/im_v2/data/dto

# 2. 拆分文件（parsed_xmpp_stanza.dart 包含多个类）
# 手动拆分为3个文件：
#   - parsed_message.dart
#   - parsed_presence.dart
#   - parsed_iq.dart

# 3. 删除旧文件
rm arise_edx/lib/features/im_v2/domain/stanzas/parsed_xmpp_stanza.dart
rmdir arise_edx/lib/features/im_v2/domain/stanzas
```

**影响范围**:
- 需要更新约30-40个文件的import语句
- Parser、Processor、Pipeline、测试等

**检查清单**:
- [ ] 创建3个DTO文件
- [ ] 更新Parser的import（3个文件）
- [ ] 更新Processor的import（4个文件）
- [ ] 更新Pipeline的import（2个文件）
- [ ] 更新测试文件的import（约20个文件）
- [ ] 运行所有测试：`flutter test` → 应该全部通过
- [ ] Git提交：`git commit -m "refactor(im_v2): move ParsedMessage to Data DTO layer"`

#### 任务0.3: 验证架构修正 (30min)

**验证清单**:
- [ ] 运行全部测试：`flutter test`
- [ ] 检查import路径：`grep -r "domain/processors" arise_edx/lib/features/im_v2/` → 应该无结果
- [ ] 检查import路径：`grep -r "domain/stanzas" arise_edx/lib/features/im_v2/` → 应该无结果
- [ ] 代码分析：`flutter analyze` → 无错误
- [ ] 确认目录结构：
  ```
  arise_edx/lib/features/im_v2/
  ├── domain/        # ✅ 只包含: entities, events, actions（100%协议无关）
  └── data/
      ├── processors/  # ⭐ 新位置（协议适配器）
      └── dto/         # ⭐ 新位置（XMPP DTO）
  ```

### 回滚点

如果出现问题，回滚到上一次提交：
```bash
git log --oneline -3  # 查看最近提交
git reset --hard <commit-hash>  # 回滚到指定提交
```

### 完成标准

- ✅ 所有测试通过（501个测试）
- ✅ 无编译错误和警告
- ✅ Domain层不再包含Processor和ParsedMessage
- ✅ 提交记录清晰（2个独立提交）

---

## Phase 11.1: 创建Repository层 (1-2h)

### 前置条件

- ✅ Phase 11.0完成（架构重构）

### 目标

创建ImRepository接口（Domain层）和实现（Data层），封装数据访问。

### 任务清单

#### 任务1.1: 创建Repository接口 (30min)

**文件**: `arise_edx/lib/features/im_v2/domain/repositories/im_repository.dart`

```dart
/// IM Repository接口
///
/// 定义通用的IM操作，不包含协议细节
abstract class ImRepository {
  // 连接管理
  Future<Result<void>> connect({
    required String jid,
    required String password,
  });
  Future<void> disconnect();
  Stream<ConnectionState> watchConnectionState();

  // 消息操作
  Future<Result<ImMessage>> sendMessage({
    required String to,
    required String body,
    String? replyToId,
  });
  Future<Result<void>> retractMessage(String messageId);
  Future<void> markAsRead(String messageId);

  // 消息查询
  Stream<List<ImMessage>> watchConversationMessages(String conversationJid);
  Future<List<ImMessage>> loadHistoryMessages({
    required String conversationJid,
    DateTime? before,
    int limit = 50,
  });

  // 在线状态
  Future<void> sendPresence({required PresenceType type, String? status});
  Stream<Map<String, ImPresence>> watchPresences();

  // 联系人
  Future<List<ImContact>> getRoster();
  Future<void> addContact(String jid);

  // 群聊
  Future<Result<void>> joinGroup(String groupJid);
  Future<void> leaveGroup(String groupJid);
}
```

**检查清单**:
- [ ] 方法签名都是协议无关的
- [ ] 返回类型使用Domain实体（ImMessage、ImContact等）
- [ ] 使用Result类型处理错误

#### 任务1.2: 创建Repository实现 (1-1.5h)

**文件**: `arise_edx/lib/features/im_v2/data/repositories/im_repository_impl.dart`

```dart
class ImRepositoryImpl implements ImRepository {
  final XmppConnection _connection;
  final OutboundPipeline _outboundPipeline;
  final MessagesDao _messagesDao;
  final ConversationsDao _conversationsDao;

  ImRepositoryImpl({
    required XmppConnection connection,
    required OutboundPipeline outboundPipeline,
    required MessagesDao messagesDao,
    required ConversationsDao conversationsDao,
  })  : _connection = connection,
        _outboundPipeline = outboundPipeline,
        _messagesDao = messagesDao,
        _conversationsDao = conversationsDao;

  @override
  Future<Result<ImMessage>> sendMessage({
    required String to,
    required String body,
    String? replyToId,
  }) async {
    try {
      // 调用OutboundPipeline发送
      await _outboundPipeline.sendMessage(
        to: to,
        body: body,
        replyToId: replyToId,
      );

      // 返回成功（实际消息会通过Drift watch更新UI）
      return Result.success(/* 临时消息对象 */);
    } catch (e) {
      return Result.failure('发送失败: $e');
    }
  }

  @override
  Stream<List<ImMessage>> watchConversationMessages(String conversationJid) {
    return _messagesDao.watchMessagesInConversation(conversationJid);
  }

  // ... 实现其他方法
}
```

**检查清单**:
- [ ] 实现所有接口方法
- [ ] 错误处理（try-catch + Result类型）
- [ ] 依赖注入（构造函数）

#### 任务1.3: 创建Provider (15min)

**文件**: `arise_edx/lib/features/im_v2/presentation/providers/repositories_provider.dart`

```dart
@Riverpod(keepAlive: true)
ImRepository imRepository(ImRepositoryRef ref) {
  final connection = ref.watch(xmppConnectionProvider);
  final outbound = ref.watch(outboundPipelineProvider);
  final db = ref.watch(imDatabaseProvider);

  return ImRepositoryImpl(
    connection: connection,
    outboundPipeline: outbound,
    messagesDao: db.messagesDao,
    conversationsDao: db.conversationsDao,
  );
}
```

#### 任务1.4: 单元测试 (30min)

**文件**: `test/features/im_v2/data/repositories/im_repository_impl_test.dart`

```dart
void main() {
  late ImRepositoryImpl repository;
  late MockXmppConnection mockConnection;
  late MockOutboundPipeline mockOutbound;
  late MockMessagesDao mockMessagesDao;

  setUp(() {
    mockConnection = MockXmppConnection();
    mockOutbound = MockOutboundPipeline();
    mockMessagesDao = MockMessagesDao();

    repository = ImRepositoryImpl(
      connection: mockConnection,
      outboundPipeline: mockOutbound,
      messagesDao: mockMessagesDao,
      conversationsDao: mockConversationsDao,
    );
  });

  group('sendMessage', () {
    test('成功发送消息', () async {
      // Arrange
      when(mockOutbound.sendMessage(any, any, any))
          .thenAnswer((_) async => {});

      // Act
      final result = await repository.sendMessage(
        to: 'user@example.com',
        body: 'Hello',
      );

      // Assert
      expect(result.isSuccess, true);
      verify(mockOutbound.sendMessage(any, any, any)).called(1);
    });

    test('发送失败返回错误', () async {
      // Arrange
      when(mockOutbound.sendMessage(any, any, any))
          .thenThrow(Exception('Network error'));

      // Act
      final result = await repository.sendMessage(
        to: 'user@example.com',
        body: 'Hello',
      );

      // Assert
      expect(result.isSuccess, false);
      expect(result.error, contains('Network error'));
    });
  });

  group('watchConversationMessages', () {
    test('返回消息流', () async {
      // Arrange
      final messages = [/* mock messages */];
      when(mockMessagesDao.watchMessagesInConversation(any))
          .thenAnswer((_) => Stream.value(messages));

      // Act
      final stream = repository.watchConversationMessages('jid');

      // Assert
      expect(await stream.first, equals(messages));
    });
  });
}
```

**检查清单**:
- [ ] sendMessage成功/失败测试
- [ ] watchMessages测试
- [ ] connect/disconnect测试
- [ ] 测试覆盖率 > 90%

### 完成标准

- ✅ Repository接口和实现创建完成
- ✅ Provider配置正确
- ✅ 单元测试通过（覆盖率>90%）
- ✅ Git提交：`git commit -m "feat(im_v2): implement Repository layer (Phase 11.1)"`

---

## Phase 11.2: 创建UseCase层 (2-3h)

### 前置条件

- ✅ Phase 11.1完成（Repository层）

### 目标

创建核心UseCases，集成业务逻辑和权限控制。

### 优先级排序

| UseCase | 优先级 | 原因 | 工时 |
|---------|--------|------|------|
| `SendMessageUseCase` | ⭐ P0 | 核心功能 + 权限检查 | 1h |
| `CheckCanStartConversationUseCase` | ⭐ P0 | 权限控制基础 | 30min |
| `ConnectUseCase` | P1 | 连接必需 | 30min |
| `MarkMessageAsReadUseCase` | P1 | 基础功能 | 20min |
| `DisconnectUseCase` | P2 | 简单逻辑 | 15min |
| `RetractMessageUseCase` | P2 | 非必需 | 30min |

### 任务清单

#### 任务2.1: 创建CheckCanStartConversationUseCase (30min) ⭐

**为什么先做这个？**
- SendMessageUseCase需要调用它
- 包含核心的权限逻辑（RBAC）

**文件**: `arise_edx/lib/features/im_v2/domain/usecases/check_can_start_conversation_usecase.dart`

```dart
/// 检查是否可以发起新会话
///
/// 权限规则:
/// - 学生: 不能发起任何会话
/// - 教师: 只能和管理员聊天
/// - 管理员: 可以和任何人聊天
class CheckCanStartConversationUseCase {
  final AuthRepository _authRepository;

  CheckCanStartConversationUseCase(this._authRepository);

  Future<Result<bool>> execute({
    required int initiatorId,
    required int targetId,
  }) async {
    final initiator = await _authRepository.getUserById(initiatorId);
    final target = await _authRepository.getUserById(targetId);

    // 规则1: 学生不能主动发起聊天
    if (initiator.isStudent) {
      return Result.failure('学生不能主动发起聊天');
    }

    // 规则2: 教师只能和管理员聊天
    if (initiator.isTeacher) {
      if (!target.isAdmin) {
        return Result.failure('教师只能和管理员聊天');
      }
      return Result.success(true);
    }

    // 规则3: 管理员可以和任何人聊天
    if (initiator.isAdmin) {
      return Result.success(true);
    }

    return Result.failure('无权限发起聊天');
  }
}
```

**单元测试** (15min):
```dart
group('CheckCanStartConversationUseCase', () {
  test('学生发起会话 → 拒绝', () async { /* ... */ });
  test('教师 → 学生聊天 → 拒绝', () async { /* ... */ });
  test('教师 → 管理员聊天 → 允许', () async { /* ... */ });
  test('管理员 → 任何人聊天 → 允许', () async { /* ... */ });
});
```

#### 任务2.2: 创建SendMessageUseCase (1h) ⭐

**文件**: `arise_edx/lib/features/im_v2/domain/usecases/send_message_usecase.dart`

```dart
class SendMessageUseCase {
  final ImRepository _imRepository;
  final AuthRepository _authRepository;
  final CheckCanStartConversationUseCase _checkCanStartConversation;

  Future<Result<ImMessage>> execute({
    required int senderId,
    required int receiverId,
    required String body,
    String? replyToId,
  }) async {
    // 1. 检查会话是否存在
    final conversation = await _imRepository.getConversation(
      conversationJid: ImConfig.buildJid(receiverId),
    );

    // 2. 如果会话不存在，检查发起权限
    if (conversation == null) {
      final canStart = await _checkCanStartConversation.execute(
        initiatorId: senderId,
        targetId: receiverId,
      );

      if (!canStart.isSuccess) {
        return Result.failure(canStart.error!);
      }
    }

    // 3. 内容验证
    if (body.trim().isEmpty) {
      return Result.failure('消息内容不能为空');
    }

    if (body.length > 5000) {
      return Result.failure('消息长度不能超过5000字符');
    }

    // 4. 发送消息
    return await _imRepository.sendMessage(
      to: ImConfig.buildJid(receiverId),
      body: body,
      replyToId: replyToId,
    );
  }
}
```

**单元测试** (20min):
```dart
group('SendMessageUseCase', () {
  test('会话存在 → 直接发送', () async { /* ... */ });
  test('会话不存在 + 有权限 → 创建会话并发送', () async { /* ... */ });
  test('会话不存在 + 无权限 → 拒绝', () async { /* ... */ });
  test('空消息 → 拒绝', () async { /* ... */ });
  test('超长消息 → 拒绝', () async { /* ... */ });
});
```

#### 任务2.3: 创建其他UseCases (1h)

**文件列表**:
- `connect_usecase.dart` (30min)
- `mark_message_as_read_usecase.dart` (15min)
- `disconnect_usecase.dart` (15min)

#### 任务2.4: 创建UseCase Providers (15min)

**文件**: `arise_edx/lib/features/im_v2/presentation/providers/usecases_provider.dart`

```dart
@riverpod
CheckCanStartConversationUseCase checkCanStartConversationUseCase(
  CheckCanStartConversationUseCaseRef ref,
) {
  return CheckCanStartConversationUseCase(
    ref.watch(authRepositoryProvider),
  );
}

@riverpod
SendMessageUseCase sendMessageUseCase(SendMessageUseCaseRef ref) {
  return SendMessageUseCase(
    ref.watch(imRepositoryProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(checkCanStartConversationUseCaseProvider),
  );
}
```

### 完成标准

- ✅ 5个核心UseCases创建完成
- ✅ 权限逻辑正确实现
- ✅ 单元测试通过（覆盖率100%）
- ✅ Git提交：`git commit -m "feat(im_v2): implement UseCase layer with RBAC (Phase 11.2)"`

---

## Phase 11.3: 更新Provider层 (1-2h)

### 前置条件

- ✅ Phase 11.2完成（UseCase层）

### 目标

更新Providers调用UseCase，而非直接调用DataSource。

### 任务清单

#### 任务3.1: 更新MessagesNotifier (30min)

**当前代码**:
```dart
// ❌ 直接调用DataSource
class MessagesNotifier extends _$MessagesNotifier {
  Future<void> sendMessage(String body) async {
    final dataSource = ref.read(xmppDataSourceProvider);
    await dataSource.sendMessage(to: conversationJid, body: body);
  }
}
```

**修改后**:
```dart
// ✅ 调用UseCase
class MessagesNotifier extends _$MessagesNotifier {
  Future<void> sendMessage(String body) async {
    final sendUseCase = ref.read(sendMessageUseCaseProvider);

    final currentUser = ref.read(currentUserProvider);
    final receiverId = ImConfig.parseUserId(conversationJid);

    final result = await sendUseCase.execute(
      senderId: currentUser.id,
      receiverId: receiverId!,
      body: body,
    );

    if (!result.isSuccess) {
      // 显示错误提示
      state = AsyncError(result.error!, StackTrace.current);
    }
  }
}
```

**检查清单**:
- [ ] 移除DataSource依赖
- [ ] 调用UseCase
- [ ] 错误处理

#### 任务3.2: 更新ConversationsNotifier (20min)

#### 任务3.3: 更新ConnectionNotifier (20min)

#### 任务3.4: 集成测试 (30min)

**文件**: `test/features/im_v2/presentation/providers/messages_notifier_test.dart`

```dart
group('MessagesNotifier (集成测试)', () {
  test('sendMessage调用UseCase', () async {
    // Arrange
    final container = ProviderContainer(
      overrides: [
        sendMessageUseCaseProvider.overrideWithValue(mockSendUseCase),
      ],
    );

    // Act
    final notifier = container.read(messagesNotifierProvider(jid).notifier);
    await notifier.sendMessage('Hello');

    // Assert
    verify(mockSendUseCase.execute(any)).called(1);
  });
});
```

### 完成标准

- ✅ Providers不再直接调用DataSource
- ✅ 调用UseCase获取数据
- ✅ 集成测试通过
- ✅ Git提交：`git commit -m "refactor(im_v2): update Providers to use UseCases (Phase 11.3)"`

---

## Phase 11.4: UI页面适配 (2-3h)

### 前置条件

- ✅ Phase 11.3完成（Provider层）

### 目标

适配UI页面使用新的Providers，完成端到端功能。

### 任务清单

#### 任务4.1: 适配ChatDetailPage (1h)

**变更点**:
- 使用新的MessagesNotifier
- 添加错误提示（发送失败时）
- 权限检查UI反馈

#### 任务4.2: 适配ConversationListPage (30min)

#### 任务4.3: 适配Profile页（"去聊天"按钮）(30min)

**新增逻辑**:
```dart
bool _canStartChat(User initiator, User target) {
  if (initiator.isStudent) return false;
  if (initiator.isTeacher) return target.isAdmin;
  if (initiator.isAdmin) return true;
  return false;
}
```

#### 任务4.4: E2E测试 (1h)

**文件**: `integration_test/im_flow_test.dart`

```dart
testWidgets('完整发送消息流程', (tester) async {
  // 1. 登录
  await tester.pumpWidget(MyApp());
  await login(tester, 'admin@example.com', 'password');

  // 2. 打开会话
  await tester.tap(find.text('测试用户'));
  await tester.pumpAndSettle();

  // 3. 发送消息
  await tester.enterText(find.byType(TextField), 'Hello from E2E test');
  await tester.tap(find.byIcon(Icons.send));
  await tester.pumpAndSettle();

  // 4. 验证消息显示
  expect(find.text('Hello from E2E test'), findsOneWidget);
  expect(find.text('发送中'), findsNothing);  // 应该已变为"已发送"
});
```

### 完成标准

- ✅ 所有UI页面适配完成
- ✅ 权限检查在UI正确反映
- ✅ E2E测试通过
- ✅ Git提交：`git commit -m "feat(im_v2): complete UI integration (Phase 11.4)"`

---

## Phase 11.5: 集成测试与验收 (2-3h)

### 目标

全面测试系统集成，确保功能正确。

### 测试清单

#### 功能测试

- [ ] **连接流程**: 登录 → 连接XMPP → 上线
- [ ] **发送消息**: 输入 → 发送 → 显示"发送中" → 变为"已发送"
- [ ] **接收消息**: 对方发送 → 推送到达 → UI显示
- [ ] **权限控制**:
  - [ ] 学生看管理员profile → 无"去聊天"按钮
  - [ ] 教师看学生profile → 无"去聊天"按钮
  - [ ] 管理员看任何人profile → 有"去聊天"按钮
- [ ] **已有会话回复**: 学生可以回复管理员发起的会话

#### 非功能测试

- [ ] **性能**: 发送消息响应时间 < 500ms
- [ ] **稳定性**: 100次发送无失败
- [ ] **内存**: 无内存泄漏

#### 文档验收

- [ ] **代码注释**: 关键类和方法有注释
- [ ] **DEVLOG更新**: 记录Phase 11完成
- [ ] **TECH_DEBT更新**: 关闭#13债务项

### 完成标准

- ✅ 所有功能测试通过
- ✅ 非功能指标达标
- ✅ 文档更新完成
- ✅ Git提交：`git commit -m "test(im_v2): complete Phase 11 integration tests"`

---

## 实施建议

### 最佳实践

1. **每阶段提交**：完成一个Phase立即提交，便于回滚
2. **测试驱动**：先写测试，再写实现
3. **增量开发**：每个UseCase完成后立即测试
4. **及时文档**：关键决策记录在代码注释中

### 风险应对

| 风险 | 应对措施 |
|------|---------|
| 架构重构影响大 | Phase 11.0独立完成，设回滚点 |
| 权限逻辑复杂 | 先实现CheckCanStartConversation，单独测试 |
| 跨模块依赖 | 使用接口隔离（AuthRepository） |
| 测试覆盖不足 | 每Phase完成后立即测试 |

### 进度追踪

建议使用Todo工具追踪进度：
```
- [ ] Phase 11.0: 架构重构 (2-3h)
- [ ] Phase 11.1: Repository层 (1-2h)
- [ ] Phase 11.2: UseCase层 (2-3h)
- [ ] Phase 11.3: Provider层 (1-2h)
- [ ] Phase 11.4: UI适配 (2-3h)
- [ ] Phase 11.5: 集成测试 (2-3h)
```

---

## 总结

### 关键改进

1. ⭐ **新增Phase 11.0**：架构重构必须先做
2. ✅ **明确依赖关系**：每阶段列出前置条件
3. ✅ **风险评估**：标注每阶段风险等级
4. ✅ **测试策略**：每阶段完成后立即测试
5. ✅ **回滚机制**：明确回滚点和方法

### 预期成果

完成Phase 11后:
- ✅ Domain层100%协议无关
- ✅ UseCase层包含所有业务逻辑和权限控制
- ✅ Repository层提供统一数据访问接口
- ✅ UI层完全隔离技术实现
- ✅ 测试覆盖率>90%

### 下一步

Phase 11完成后，可以继续：
- Phase 12: 集成其他功能（MAM历史同步、群聊等）
- Phase 13: 性能优化
- Phase 14: 生产环境部署

---

**文档版本**: v2.0
**最后更新**: 2025-11-20
