# AriseEdx 测试指南

> 版本: v1.0
> 更新: 2025-12-23
> 适用: Flutter 测试 + IM 模块务实测试策略

---

## 目录

1. [测试策略总览](#测试策略总览)
2. [单元测试 (Unit Tests)](#单元测试-unit-tests)
3. [Widget 测试](#widget-测试)
4. [集成测试 (Integration Tests)](#集成测试-integration-tests)
5. [IM 模块测试策略](#im-模块测试策略)
6. [测试命名规范](#测试命名规范)
7. [覆盖率要求](#覆盖率要求)
8. [CI/CD 集成](#cicd-集成)

---

## 测试策略总览

### 测试金字塔

```
        ┌─────────────┐
        │   E2E (5%)  │  手工测试 / patrol
        ├─────────────┤
        │ Integration │  Widget 测试 + Mock API
        │   (25%)     │
        ├─────────────┤
        │    Unit     │  业务逻辑 + 数据层
        │   (70%)     │
        └─────────────┘
```

### 覆盖率目标

| 层级 | 覆盖率目标 | 说明 |
|------|-----------|------|
| **Domain 层** | ≥ 90% | UseCase、实体、业务逻辑 |
| **Data 层** | ≥ 85% | Repository、数据源、映射器 |
| **Presentation 层** | ≥ 70% | Provider、ViewModel、Widget |
| **整体项目** | 60-80% | 结合实际情况调整 |

---

## 单元测试 (Unit Tests)

### 1. 基本结构

```dart
// test/features/im_v2/unit/domain/usecases/send_message_usecase_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';

// 待测试的类
import 'package:arise_edx/features/im_v2/domain/usecases/send_message_usecase.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/message_repository.dart';

// 生成 Mock 类
@GenerateMocks([MessageRepository])
import 'send_message_usecase_test.mocks.dart';

void main() {
  late SendMessageUseCase useCase;
  late MockMessageRepository mockRepository;

  setUp(() {
    mockRepository = MockMessageRepository();
    useCase = SendMessageUseCase(repository: mockRepository);
  });

  group('SendMessageUseCase', () {
    test('应成功发送文本消息', () async {
      // Arrange
      const messageId = 'msg-123';
      const content = 'Hello World';

      when(mockRepository.sendMessage(any))
          .thenAnswer((_) async => messageId);

      // Act
      final result = await useCase.execute(content: content);

      // Assert
      expect(result, messageId);
      verify(mockRepository.sendMessage(any)).called(1);
    });

    test('发送失败时应抛出异常', () async {
      // Arrange
      when(mockRepository.sendMessage(any))
          .thenThrow(Exception('Network error'));

      // Act & Assert
      expect(
        () => useCase.execute(content: 'test'),
        throwsException,
      );
    });
  });
}
```

### 2. Mock 对象生成

#### 安装依赖

```yaml
# pubspec.yaml
dev_dependencies:
  mockito: ^5.4.0
  build_runner: ^2.4.0
```

#### 生成 Mock

```bash
# 生成所有 Mock 类
flutter pub run build_runner build --delete-conflicting-outputs

# 监听模式（开发时使用）
flutter pub run build_runner watch
```

### 3. 常见测试场景

#### 测试 UseCase (Domain 层)

```dart
group('GetConversationsUseCase', () {
  test('应按时间倒序返回会话列表', () async {
    // Arrange
    final mockConversations = [
      Conversation(id: '1', lastMessageTime: DateTime(2024, 1, 2)),
      Conversation(id: '2', lastMessageTime: DateTime(2024, 1, 1)),
    ];
    when(mockRepository.getConversations())
        .thenAnswer((_) async => mockConversations);

    // Act
    final result = await useCase.execute();

    // Assert
    expect(result.length, 2);
    expect(result.first.id, '1'); // 最新的在前
  });

  test('应正确处理置顶会话', () async {
    // Arrange
    final conversations = [
      Conversation(id: '1', isPinned: false, lastMessageTime: DateTime(2024, 1, 3)),
      Conversation(id: '2', isPinned: true, lastMessageTime: DateTime(2024, 1, 1)),
    ];
    when(mockRepository.getConversations())
        .thenAnswer((_) async => conversations);

    // Act
    final result = await useCase.execute();

    // Assert
    expect(result.first.id, '2'); // 置顶会话优先
    expect(result.first.isPinned, true);
  });
});
```

#### 测试 Repository (Data 层)

```dart
group('MessageRepositoryImpl', () {
  late MessageRepositoryImpl repository;
  late MockLocalDataSource mockLocalDataSource;
  late MockXmppDataSource mockXmppDataSource;

  setUp(() {
    mockLocalDataSource = MockLocalDataSource();
    mockXmppDataSource = MockXmppDataSource();
    repository = MessageRepositoryImpl(
      localDataSource: mockLocalDataSource,
      xmppDataSource: mockXmppDataSource,
    );
  });

  test('发送消息时应先保存本地再发送到服务器', () async {
    // Arrange
    const message = MessageModel(id: 'msg-1', content: 'test');
    when(mockLocalDataSource.saveMessage(message))
        .thenAnswer((_) async => true);
    when(mockXmppDataSource.sendMessage(message))
        .thenAnswer((_) async => 'server-id');

    // Act
    await repository.sendMessage(message);

    // Assert
    verifyInOrder([
      mockLocalDataSource.saveMessage(message),
      mockXmppDataSource.sendMessage(message),
    ]);
  });
});
```

#### 测试数据映射器 (Mapper)

```dart
group('MessageMapper', () {
  test('应正确将 Model 转换为 Entity', () {
    // Arrange
    final model = MessageModel(
      id: 'msg-1',
      content: 'Hello',
      timestamp: '2024-01-01T10:00:00Z',
    );

    // Act
    final entity = MessageMapper.toEntity(model);

    // Assert
    expect(entity.id, 'msg-1');
    expect(entity.content, 'Hello');
    expect(entity.timestamp, isA<DateTime>());
  });

  test('应处理空值情况', () {
    final model = MessageModel(id: 'msg-1', content: null);
    final entity = MessageMapper.toEntity(model);
    expect(entity.content, ''); // 默认值
  });
});
```

---

## Widget 测试

### 1. 基本 Widget 测试

```dart
// test/features/im_v2/presentation/widgets/message_bubble_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:arise_edx/features/im_v2/presentation/widgets/message_bubble.dart';

void main() {
  testWidgets('应显示消息内容', (WidgetTester tester) async {
    // Arrange
    const messageText = 'Hello World';

    // Act
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageBubble(content: messageText),
        ),
      ),
    );

    // Assert
    expect(find.text(messageText), findsOneWidget);
  });

  testWidgets('发送者和接收者消息气泡颜色不同', (WidgetTester tester) async {
    // Act - 发送者消息
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageBubble(content: 'test', isSender: true),
        ),
      ),
    );

    // Assert
    final senderBubble = tester.widget<Container>(find.byType(Container));
    expect((senderBubble.decoration as BoxDecoration).color, Colors.blue);

    // Act - 接收者消息
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageBubble(content: 'test', isSender: false),
        ),
      ),
    );

    // Assert
    final receiverBubble = tester.widget<Container>(find.byType(Container));
    expect((receiverBubble.decoration as BoxDecoration).color, Colors.grey);
  });
}
```

### 2. Provider 状态测试

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('会话列表 Provider 应正确更新状态', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    // 初始状态
    expect(
      container.read(conversationListProvider),
      const AsyncValue<List<Conversation>>.loading(),
    );

    // 等待数据加载
    await container.read(conversationListProvider.future);

    // 验证数据
    final state = container.read(conversationListProvider);
    expect(state.hasValue, true);
    expect(state.value?.length, greaterThan(0));
  });
}
```

---

## 集成测试 (Integration Tests)

### 1. Widget 集成测试 (Mock API)

```dart
// integration_test/im_flow_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late DioAdapter dioAdapter;

  setUp(() {
    dioAdapter = DioAdapter(dio: dio);
  });

  testWidgets('完整聊天流程测试', (WidgetTester tester) async {
    // Mock API 响应
    dioAdapter.onGet('/api/conversations').reply(200, [
      {'id': '1', 'name': 'Alice'},
      {'id': '2', 'name': 'Bob'},
    ]);

    dioAdapter.onPost('/api/messages').reply(200, {
      'id': 'msg-123',
      'status': 'sent',
    });

    // 启动应用
    await tester.pumpWidget(MyApp());

    // 1. 验证会话列表加载
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);

    // 2. 点击进入聊天页
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();

    // 3. 发送消息
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();

    // 4. 验证消息显示
    expect(find.text('Hello'), findsOneWidget);
  });
}
```

### 2. 数据库集成测试

```dart
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('应保存并检索消息', () async {
    // 保存消息
    final messageId = await database.saveMessage(
      MessageCompanion.insert(
        content: 'test message',
        timestamp: DateTime.now(),
      ),
    );

    // 检索消息
    final messages = await database.getMessages().get();

    expect(messages.length, 1);
    expect(messages.first.id, messageId);
    expect(messages.first.content, 'test message');
  });
}
```

---

## IM 模块测试策略

### 务实的 4 级测试策略

#### Level 1: 单元测试 (⭐ 必做，2天)

**无需 XMPP 服务器，纯逻辑测试**

```dart
// ✅ 测试消息状态管理
test('消息状态从 sending → sent → delivered', () {
  var message = Message(id: '1', status: MessageStatus.sending);
  expect(message.status, MessageStatus.sending);

  message = message.copyWith(status: MessageStatus.sent);
  expect(message.status, MessageStatus.sent);

  message = message.copyWith(status: MessageStatus.delivered);
  expect(message.status, MessageStatus.delivered);
});

// ✅ 测试会话排序逻辑
test('置顶会话排在最前', () {
  final conversations = [
    Conversation(id: '1', isPinned: false, lastMessageTime: DateTime(2024, 1, 3)),
    Conversation(id: '2', isPinned: true, lastMessageTime: DateTime(2024, 1, 1)),
  ];

  final sorted = sortConversations(conversations);
  expect(sorted.first.id, '2'); // 置顶优先
});

// ✅ 测试未读数计算
test('未读数正确累加', () {
  final conversation = Conversation(id: '1', unreadCount: 5);
  final updated = conversation.incrementUnread();
  expect(updated.unreadCount, 6);
});
```

**核心测试文件**:
- `test/features/im_v2/unit/domain/entities/message_test.dart`
- `test/features/im_v2/unit/domain/usecases/conversation_usecases_test.dart`
- `test/features/im_v2/unit/data/repositories/message_repository_test.dart`
- `test/features/im_v2/unit/data/mappers/message_mapper_test.dart`
- `test/features/im_v2/unit/data/datasources/local_datasource_test.dart`

#### Level 2: Mock 集成测试 (⭐⭐ 推荐，1周)

**使用 mockito 模拟 XMPP 响应**

```dart
// Mock XMPP 连接
class MockXmppConnection extends Mock implements XmppConnection {}

test('发送消息流程 - Mock XMPP', () async {
  // Arrange
  final mockConnection = MockXmppConnection();
  when(mockConnection.send(any)).thenAnswer((_) async => true);

  final useCase = SendMessageUseCase(connection: mockConnection);

  // Act
  await useCase.execute(content: 'Hello');

  // Assert
  verify(mockConnection.send(any)).called(1);
});
```

**配置 mockito**:
```bash
flutter pub add mockito --dev
flutter pub add build_runner --dev
flutter pub run build_runner build
```

#### Level 3: 真实 XMPP 服务器测试 (⭐⭐⭐⭐ 不推荐，4周)

**成本太高，不建议小团队使用**

需要:
- 搭建 ejabberd/Prosody XMPP 服务器
- 配置测试账号
- 处理网络延迟和并发问题
- 维护服务器稳定性

**结论**: ❌ 暂不实施

#### Level 4: 手工测试清单 (⭐ 必做，短期可行)

**参考**: `docs/testing/IM_MANUAL_TEST.md`

手工测试场景:
- [ ] 发送/接收文本消息
- [ ] 发送/接收图片
- [ ] 置顶/取消置顶会话
- [ ] 网络断开/重连
- [ ] 前后台切换
- [ ] 消息未读数
- [ ] 会话列表排序

### IM 测试文件组织

```
test/
├── features/
│   └── im_v2/
│       ├── unit/                     # Level 1: 单元测试
│       │   ├── domain/
│       │   │   ├── entities/
│       │   │   ├── usecases/
│       │   │   └── repositories/
│       │   ├── data/
│       │   │   ├── repositories/
│       │   │   ├── datasources/
│       │   │   └── mappers/
│       │   └── presentation/
│       │       └── providers/
│       ├── widget/                   # Widget 测试
│       │   └── widgets/
│       └── integration/              # Level 2: Mock 集成
│           ├── mock/
│           │   └── xmpp_mock_test.dart
│           └── database/
│               └── drift_integration_test.dart
└── vendor/
    └── whixp/
        └── functional/              # Level 3: 真实 XMPP (暂不实施)
```

---

## 测试命名规范

### 文件命名

```
test/{层级}/{模块}/{类型}/{子目录}/{源文件名}_test.dart
```

示例:
- `test/features/im_v2/unit/domain/usecases/send_message_usecase_test.dart`
- `test/features/im_v2/widget/widgets/message_bubble_test.dart`
- `test/features/im_v2/integration/mock/xmpp_connection_test.dart`

### 测试用例命名

#### 中文命名 (推荐)

```dart
test('应成功发送文本消息', () { });
test('网络错误时应抛出异常', () { });
test('置顶会话应排在最前', () { });
```

#### 英文命名 (可选)

```dart
test('should send text message successfully', () { });
test('should throw exception when network error', () { });
test('should sort pinned conversations first', () { });
```

### Group 组织

```dart
group('SendMessageUseCase', () {
  group('发送文本消息', () {
    test('应成功发送', () { });
    test('应保存到本地数据库', () { });
  });

  group('错误处理', () {
    test('网络错误时应标记为失败', () { });
    test('服务器错误时应重试', () { });
  });
});
```

---

## 覆盖率要求

### 运行覆盖率测试

```bash
# 生成覆盖率报告
flutter test --coverage

# 查看 HTML 报告 (需要安装 lcov)
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html
```

### 覆盖率门禁

#### 本地验证

```bash
# 检查总体覆盖率 ≥ 60%
flutter test --coverage
lcov --summary coverage/lcov.info | grep "lines"
```

#### CI 自动检查

```yaml
# .github/workflows/test.yml
- name: Check Coverage
  run: |
    flutter test --coverage
    COVERAGE=$(lcov --summary coverage/lcov.info | grep "lines" | awk '{print $2}' | sed 's/%//')
    if (( $(echo "$COVERAGE < 60" | bc -l) )); then
      echo "Coverage $COVERAGE% is below 60%"
      exit 1
    fi
```

### 分层覆盖率检查

```bash
# Domain 层覆盖率 ≥ 90%
lcov --extract coverage/lcov.info '*/lib/features/*/domain/*' --output-file coverage/domain.info
lcov --summary coverage/domain.info

# Data 层覆盖率 ≥ 85%
lcov --extract coverage/lcov.info '*/lib/features/*/data/*' --output-file coverage/data.info
lcov --summary coverage/data.info
```

---

## CI/CD 集成

### GitHub Actions 示例

```yaml
# .github/workflows/test.yml
name: Tests

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main, develop ]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3

      - name: Setup Flutter
        uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.24.0'

      - name: Install Dependencies
        run: flutter pub get

      - name: Run Tests
        run: flutter test --coverage

      - name: Upload Coverage
        uses: codecov/codecov-action@v3
        with:
          file: ./coverage/lcov.info

      - name: Check Coverage Threshold
        run: |
          COVERAGE=$(lcov --summary coverage/lcov.info | grep "lines" | awk '{print $2}' | sed 's/%//')
          echo "Coverage: $COVERAGE%"
          if (( $(echo "$COVERAGE < 60" | bc -l) )); then
            echo "❌ Coverage $COVERAGE% is below 60%"
            exit 1
          fi
          echo "✅ Coverage $COVERAGE% meets requirement"
```

### 分支保护规则

在 GitHub 仓库设置中:
1. Settings → Branches → Branch protection rules
2. Add rule for `main` and `develop`
3. ✅ Require status checks to pass before merging
4. ✅ Require tests to pass
5. ✅ Require coverage ≥ 60%

---

## 最佳实践

### 1. AAA 模式 (Arrange-Act-Assert)

```dart
test('示例', () {
  // Arrange - 准备测试数据
  final input = 'test';

  // Act - 执行待测试的操作
  final result = processInput(input);

  // Assert - 验证结果
  expect(result, 'expected');
});
```

### 2. 每个测试只验证一个行为

❌ 不好:
```dart
test('用户登录和发送消息', () {
  login(user);
  sendMessage('hello');
  expect(messageList.length, 1);
  expect(user.isLoggedIn, true);
});
```

✅ 好:
```dart
test('登录后用户状态为已登录', () {
  login(user);
  expect(user.isLoggedIn, true);
});

test('发送消息后消息列表增加', () {
  sendMessage('hello');
  expect(messageList.length, 1);
});
```

### 3. 使用 setUp 和 tearDown

```dart
group('MessageRepository', () {
  late MessageRepository repository;
  late Database db;

  setUp(() {
    db = Database.memory();
    repository = MessageRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('...', () { });
});
```

### 4. 避免测试实现细节

❌ 不好 - 测试内部实现:
```dart
test('应调用内部方法 _processData', () {
  verify(service._processData()).called(1);
});
```

✅ 好 - 测试公共行为:
```dart
test('应返回处理后的数据', () {
  final result = service.process(input);
  expect(result, expectedOutput);
});
```

### 5. 使用有意义的测试数据

❌ 不好:
```dart
final user = User(id: '1', name: 'a');
```

✅ 好:
```dart
final user = User(id: 'user-123', name: 'Alice Smith');
```

---

## 常见问题

### Q1: 如何测试异步代码?

```dart
test('异步操作', () async {
  final result = await fetchData();
  expect(result, isNotNull);
});

// 或使用 expectLater
test('Stream 测试', () {
  expectLater(
    stream,
    emitsInOrder([1, 2, 3, emitsDone]),
  );
});
```

### Q2: 如何测试私有方法?

**答**: 不要直接测试私有方法，通过公共 API 测试覆盖它们。

### Q3: Mock 生成失败怎么办?

```bash
# 清理缓存
flutter clean
flutter pub get

# 删除旧的 Mock 文件
rm -rf **/*.mocks.dart

# 重新生成
flutter pub run build_runner build --delete-conflicting-outputs
```

### Q4: 如何跳过某些测试?

```dart
test('暂时跳过', () { }, skip: '等待后端 API 就绪');

// 或
@Skip('功能未完成')
test('未实现的测试', () { });
```

### Q5: 如何测试 Widget 交互?

```dart
testWidgets('点击按钮触发回调', (WidgetTester tester) async {
  var pressed = false;

  await tester.pumpWidget(
    MaterialApp(
      home: ElevatedButton(
        onPressed: () => pressed = true,
        child: Text('Click'),
      ),
    ),
  );

  await tester.tap(find.text('Click'));
  expect(pressed, true);
});
```

---

## 参考资源

- [Flutter Testing 官方文档](https://docs.flutter.dev/testing)
- [Mockito 文档](https://pub.dev/packages/mockito)
- [Integration Testing](https://docs.flutter.dev/testing/integration-tests)
- [Testing Quality Spec](../openspec/specs/testing-quality/spec.md)
- [IM Manual Test](./IM_MANUAL_TEST.md)

---

## 更新日志

| 版本 | 日期 | 变更 |
|------|------|------|
| v1.0 | 2025-12-23 | 初始版本，包含 IM 务实测试策略 |
