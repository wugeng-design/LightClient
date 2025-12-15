# UI测试目录说明

本目录包含所有UI相关的自动化测试，包括Widget测试和Golden测试。

## 📁 目录结构

```
test/ui/
├── UI_TESTS_README.md          # 本文件
├── widgets/                     # Widget测试
│   └── message_input_widget_test.dart
└── goldens/                     # Golden测试（视觉回归测试）
    └── message_bubble_golden_test.dart

integration_test/                # Patrol集成测试（项目根目录）
└── im_chat_flow_test.dart
```

## 🎯 测试类型

### 1. Widget测试 (`test/ui/widgets/`)
- **特点**: 快速、隔离、专注于单个组件
- **用途**: 测试单个Widget的行为和状态
- **运行**: `flutter test test/ui/widgets/`

### 2. Golden测试 (`test/ui/goldens/`)
- **特点**: 视觉回归测试、像素级比较
- **用途**: 确保UI在视觉上保持一致
- **运行**: `flutter test test/ui/goldens/`

### 3. Patrol集成测试 (`integration_test/`)
- **特点**: 真实环境、完整流程、用户视角
- **用途**: 测试完整的用户交互流程
- **运行**: `patrol test integration_test/`

## 🚀 快速开始

### 安装Patrol CLI（首次使用）

```bash
# 全局安装Patrol CLI
dart pub global activate patrol_cli

# 验证安装
patrol --version
```

### 运行测试

```bash
# 运行所有Widget测试
flutter test test/ui/widgets/

# 运行单个Widget测试
flutter test test/ui/widgets/message_input_widget_test.dart

# 运行所有Golden测试
flutter test test/ui/goldens/

# 更新Golden基准图像
flutter test --update-goldens test/ui/goldens/

# 运行Patrol集成测试
patrol test integration_test/

# 运行特定的Patrol测试
patrol test integration_test/im_chat_flow_test.dart

# 在特定平台运行Patrol测试
patrol test --target integration_test/im_chat_flow_test.dart --platform android
patrol test --target integration_test/im_chat_flow_test.dart --platform ios
```

### 运行测试并生成覆盖率报告

```bash
# Widget测试覆盖率
flutter test --coverage test/ui/widgets/

# 查看覆盖率报告（需要安装lcov）
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html
```

## 📝 示例测试文件说明

### Widget测试示例

**文件**: `widgets/message_input_widget_test.dart`

测试内容：
- ✅ 基础UI渲染（输入框、发送按钮）
- ✅ 交互行为（输入、发送、清空）
- ✅ 状态管理（按钮启用/禁用）
- ✅ 边界情况（空消息、空格）
- ✅ 可访问性
- ✅ 性能测试

关键学习点：
```dart
// 1. 构建测试Widget
await tester.pumpWidget(const MaterialApp(home: MyWidget()));

// 2. 查找Widget
find.byType(TextField)
find.byIcon(Icons.send)
find.text('消息')

// 3. 交互操作
await tester.enterText(find.byType(TextField), 'Hello');
await tester.tap(find.byIcon(Icons.send));
await tester.pump(); // 触发一次重建

// 4. 断言验证
expect(find.text('Hello'), findsOneWidget);
expect(sentMessage, equals('Hello'));
```

### Golden测试示例

**文件**: `goldens/message_bubble_golden_test.dart`

测试内容：
- ✅ 发送/接收消息气泡
- ✅ 浅色/深色主题
- ✅ 消息状态（发送中、已送达、已读、失败）
- ✅ 长文本消息
- ✅ 不同屏幕尺寸

关键学习点：
```dart
// 1. 首次生成Golden文件
flutter test --update-goldens test/ui/goldens/message_bubble_golden_test.dart

// 2. Golden测试结构
testWidgets('Widget描述', (WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(home: MyWidget()));

  await expectLater(
    find.byType(MyWidget),
    matchesGoldenFile('goldens/my_widget.png'),
  );
});

// 3. 设置测试视图大小
tester.view.physicalSize = const Size(375, 667);
tester.view.devicePixelRatio = 2.0;
```

### Patrol集成测试示例

**文件**: `../integration_test/im_chat_flow_test.dart`

测试内容：
- ✅ 完整IM聊天流程
- ✅ 连接/断开连接
- ✅ 发送/接收消息
- ✅ 历史消息加载
- ✅ 在线状态切换
- ✅ 边界情况测试

关键学习点：
```dart
// 1. Patrol测试结构
patrolTest('测试描述', ($) async {
  app.main();
  await $.pumpAndSettle();

  // 2. 查找并交互
  await $('按钮文本').tap();
  await $(#widgetKey).tap();
  await $(Icons.send).tap();

  // 3. 输入文本
  await $(TextField).enterText('Hello');

  // 4. 等待Widget出现
  await $.waitUntilVisible(
    find.text('成功'),
    timeout: Duration(seconds: 30),
  );

  // 5. Native操作（需要Premium）
  await $.native.swipeDown();
  await $.native.pressHome();
});
```

## 🎨 编写新测试的最佳实践

### 1. 选择正确的测试类型

| 场景 | 推荐测试类型 |
|------|------------|
| 测试单个组件的逻辑 | Widget测试 |
| 验证UI视觉一致性 | Golden测试 |
| 测试完整用户流程 | Patrol集成测试 |
| 测试跨页面导航 | Patrol集成测试 |
| 测试与系统交互 | Patrol集成测试 |

### 2. 测试命名规范

```dart
// Widget测试
testWidgets('应该正确渲染输入框', (tester) async { ... });
testWidgets('点击发送按钮应该触发回调', (tester) async { ... });

// Golden测试
testWidgets('消息气泡 - 浅色主题', (tester) async { ... });
testWidgets('消息气泡 - 深色主题', (tester) async { ... });

// Patrol测试
patrolTest('IM聊天完整流程', ($) async { ... });
patrolTest('用户登录并发送消息', ($) async { ... });
```

### 3. 使用测试分组

```dart
group('MessageInputWidget - 基础功能', () {
  testWidgets('测试1', (tester) async { ... });
  testWidgets('测试2', (tester) async { ... });
});

group('MessageInputWidget - 边界情况', () {
  testWidgets('测试3', (tester) async { ... });
  testWidgets('测试4', (tester) async { ... });
});
```

### 4. 使用setUp和tearDown

```dart
group('测试组', () {
  late MyController controller;

  setUp(() {
    // 每个测试前执行
    controller = MyController();
  });

  tearDown(() {
    // 每个测试后执行
    controller.dispose();
  });

  testWidgets('测试1', (tester) async {
    // 使用controller
  });
});
```

### 5. Mock外部依赖

```dart
// 使用mockito或mocktail
import 'package:mocktail/mocktail.dart';

class MockRepository extends Mock implements ImRepository {}

testWidgets('测试发送消息', (tester) async {
  final mockRepo = MockRepository();
  when(() => mockRepo.sendMessage(any())).thenAnswer((_) async => true);

  await tester.pumpWidget(
    MyApp(repository: mockRepo),
  );

  // 测试逻辑
});
```

## 🔍 调试测试

### 1. 打印Widget树

```dart
testWidgets('调试测试', (tester) async {
  await tester.pumpWidget(MyWidget());

  // 打印Widget树结构
  debugDumpApp();

  // 打印渲染树
  debugDumpRenderTree();

  // 打印层级树
  debugDumpLayerTree();
});
```

### 2. 使用debugger

```dart
import 'dart:developer';

testWidgets('调试测试', (tester) async {
  await tester.pumpWidget(MyWidget());

  // 设置断点
  debugger();

  await tester.tap(find.byIcon(Icons.send));
});
```

### 3. Patrol调试模式

```bash
# 以调试模式运行Patrol测试
patrol test --verbose integration_test/im_chat_flow_test.dart
```

## 📊 持续集成（CI/CD）

### GitHub Actions示例

```yaml
name: UI Tests

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3

      - name: Setup Flutter
        uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.24.0'

      - name: Install dependencies
        run: flutter pub get

      - name: Run Widget tests
        run: flutter test test/ui/widgets/

      - name: Run Golden tests
        run: flutter test test/ui/goldens/

      - name: Setup Patrol
        run: dart pub global activate patrol_cli

      - name: Run Patrol tests
        run: patrol test --platform android integration_test/
```

## 📚 相关文档

- [完整UI测试指南](../UI_TEST_GUIDE.md) - 详细的UI测试教程
- [IM功能测试覆盖率分析](../features/im/TEST_COVERAGE_ANALYSIS.md) - 测试覆盖率报告
- [Flutter测试文档](https://docs.flutter.dev/testing) - Flutter官方测试文档
- [Patrol文档](https://patrol.leancode.co) - Patrol框架文档

## ❓ 常见问题

### Q1: Golden测试失败怎么办？

```bash
# 1. 查看差异
flutter test test/ui/goldens/message_bubble_golden_test.dart

# 2. 如果UI更改是预期的，更新Golden文件
flutter test --update-goldens test/ui/goldens/message_bubble_golden_test.dart

# 3. 重新运行测试验证
flutter test test/ui/goldens/message_bubble_golden_test.dart
```

### Q2: Patrol测试超时怎么办？

```dart
// 增加超时时间
patrolTest(
  '测试',
  ($) async { ... },
  config: PatrolTesterConfig(
    existsTimeout: Duration(seconds: 30),
    visibleTimeout: Duration(seconds: 30),
  ),
);
```

### Q3: 如何在CI环境中运行Golden测试？

```yaml
# 使用--update-goldens生成基准图像并提交到仓库
# 然后在CI中正常运行测试
- name: Run Golden tests
  run: flutter test test/ui/goldens/
```

### Q4: 如何测试需要网络请求的Widget？

```dart
// 使用Mock
import 'package:mocktail/mocktail.dart';

testWidgets('测试网络请求', (tester) async {
  final mockClient = MockHttpClient();
  when(() => mockClient.get(any())).thenAnswer(
    (_) async => Response('{"data": "test"}', 200),
  );

  await tester.pumpWidget(
    MyApp(httpClient: mockClient),
  );
});
```

## 🎯 下一步

1. **运行示例测试**: 熟悉每种测试类型
   ```bash
   flutter test test/ui/widgets/message_input_widget_test.dart
   flutter test test/ui/goldens/message_bubble_golden_test.dart
   patrol test integration_test/im_chat_flow_test.dart
   ```

2. **创建实际测试**: 为项目中的真实Widget创建测试
   - 参考示例测试的结构
   - 使用真实的Widget而不是示例Widget
   - 逐步提高测试覆盖率

3. **集成到CI/CD**: 在持续集成流程中运行测试

4. **定期维护**:
   - 当UI更改时，更新Golden测试
   - 当功能变化时，更新Patrol测试
   - 保持测试代码的可维护性

---

**创建日期**: 2025-01-13
**最后更新**: 2025-01-13
**维护者**: 开发团队
