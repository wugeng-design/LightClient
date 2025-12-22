# IM模块单元测试计划

**创建日期**: 2025-11-13
**目标**: 从下到上，系统性地为IM模块编写完整的单元测试
**原则**: 测试质量 > 增加日志 > 补充注释

---

## 📊 当前测试现状

### 已完成的测试（约50%覆盖率）

✅ **Domain层** - 100%覆盖
- 所有Entity测试完成
- 所有UseCase测试完成

✅ **Data层 - DAO** - 100%覆盖
- MessagesDao测试完成
- ContactsDao测试完成
- ConversationsDao测试完成

✅ **Data层 - 部分Mapper**
- DriftMessageMapper测试完成
- 部分工具类测试完成

### 需要补充的测试（约50%）

❌ **Data层 - DataSource** - 0%覆盖
- XmppDataSourceNative (1420行) - **核心，需要mock**
- XmppDataSourceWeb (1968行) - **核心，需要mock**
- LocalDataSource - 已有测试，需验证

❌ **Data层 - Repository** - 0%覆盖
- ImRepositoryImpl (1000+行) - **核心业务逻辑**

❌ **Presentation层 - Provider** - 20%覆盖
- ImProvider (1200+行) - **状态管理核心**
- ConnectionState - 已测试
- MessageState - 已测试
- ContactsState - 已测试
- PresenceState - **未测试**

❌ **辅助类** - 部分覆盖
- MessageFormatParser - 未测试
- 其他工具类

---

## 🎯 测试计划（从下到上）

### 阶段1: Data层 - DAO测试验证和补充

**时间**: 0.5天
**状态**: ✅ 已完成，需验证

#### 任务清单
- [x] 验证MessagesDao测试的完整性
- [x] 验证ContactsDao测试的完整性
- [x] 验证ConversationsDao测试的完整性
- [ ] 补充边界条件测试
- [ ] 添加性能测试（大数据量）

#### 已有测试文件
```
test/features/im/data/daos/messages_dao_test.dart
test/features/im/data/daos/contacts_dao_test.dart
test/features/im/data/daos/conversations_dao_test.dart
```

#### 测试重点
1. ✅ CRUD操作的正确性
2. ⏳ 复杂查询（分页、过滤、排序）
3. ⏳ 边界条件（空数据、大数据量）
4. ⏳ 并发操作
5. ⏳ 事务处理

---

### 阶段2: Data层 - Mapper测试

**时间**: 1天
**优先级**: 高

#### 任务清单
- [ ] 测试DriftMessageMapper - 已有，需验证
- [ ] 测试DriftContactMapper - **缺失**
- [ ] 测试DriftConversationMapper - **缺失**
- [ ] 测试消息格式转换
- [ ] 测试字段映射的正确性
- [ ] 测试空值和默认值处理

#### 需要创建的测试文件
```
test/features/im/data/mappers/drift_contact_mapper_test.dart (新建)
test/features/im/data/mappers/drift_conversation_mapper_test.dart (新建)
test/features/im/data/mappers/message_format_mapper_test.dart (新建)
```

#### 测试重点
1. Entity <-> DTO转换的正确性
2. 特殊字符和emoji处理
3. 时间格式转换
4. 空值和null处理
5. 消息体格式化（@提及、表情等）

---

### 阶段3: Data层 - DataSource测试 ⭐⭐⭐

**时间**: 3-4天
**优先级**: 最高
**难点**: XMPP交互需要mock，逻辑复杂

#### 3.1 LocalDataSource测试

**时间**: 0.5天

- [ ] 验证现有测试
- [ ] 补充缺失的测试用例

```
test/features/im/data/datasources/local_datasource_test.dart (已存在)
```

#### 3.2 XmppDataSource测试 ⭐⭐⭐

**时间**: 2.5-3天
**难点**: 需要mock Whixp库的XMPP交互

##### Native平台测试

**文件**: `test/features/im/data/datasources/xmpp_datasource_native_test.dart` (新建)

**源代码**: `lib/features/im/data/datasources/xmpp_datasource_native.dart` (1420行)

**测试策略**:
1. **Mock Whixp客户端** - 使用Mockito
2. **测试连接流程**
   - 初始化配置
   - 连接建立
   - 认证流程
   - 断线重连
   - 错误处理
3. **测试消息收发**
   - 发送文本消息
   - 发送带@的消息
   - 接收消息
   - 消息状态更新
   - 错误处理
4. **测试Presence**
   - 发送在线状态
   - 接收好友状态
   - 订阅管理
5. **测试Roster**
   - 获取好友列表
   - 添加好友
   - 删除好友
   - 好友更新

**Mock策略**:
```dart
// 1. Mock Whixp类
class MockWhixp extends Mock implements Whixp {}

// 2. Mock事件处理
void setupMockWhixp(MockWhixp mock) {
  when(mock.connect()).thenAnswer((_) async {
    // 触发streamNegotiated事件
  });

  when(mock.sendMessage(any)).thenReturn(null);

  // Mock事件注册
  when(mock.addEventHandler(any, any)).thenAnswer((invocation) {
    final eventName = invocation.positionalArguments[0] as String;
    final handler = invocation.positionalArguments[1] as Function;
    // 保存handler供后续触发
  });
}

// 3. 测试用例示例
test('连接成功后应该触发onConnected回调', () async {
  // Arrange
  final mockWhixp = MockWhixp();
  setupMockWhixp(mockWhixp);
  final dataSource = XmppDataSourceNative(config);
  var connected = false;

  // Act
  await dataSource.connect(
    onConnected: () => connected = true,
  );

  // Assert
  expect(connected, true);
  verify(mockWhixp.connect()).called(1);
});
```

##### Web平台测试

**文件**: `test/features/im/data/datasources/xmpp_datasource_web_test.dart` (新建)

**源代码**: `lib/features/im/data/datasources/xmpp_datasource_web.dart` (1968行)

**测试策略**: 与Native类似，但需要mock WebSocket和strophe.js交互

#### 测试清单

**连接管理** (10个测试)
- [ ] 测试初始化配置
- [ ] 测试连接成功
- [ ] 测试连接失败（网络错误）
- [ ] 测试连接失败（认证错误）
- [ ] 测试断线重连
- [ ] 测试主动断开
- [ ] 测试连接超时
- [ ] 测试多次连接（防止重复连接）
- [ ] 测试连接状态转换
- [ ] 测试连接回调

**消息收发** (15个测试)
- [ ] 测试发送文本消息
- [ ] 测试发送带@提及的消息
- [ ] 测试发送带emoji的消息
- [ ] 测试发送空消息（应失败）
- [ ] 测试接收文本消息
- [ ] 测试接收群聊消息
- [ ] 测试接收系统消息
- [ ] 测试消息ID生成
- [ ] 测试消息去重
- [ ] 测试消息状态更新
- [ ] 测试消息发送失败重试
- [ ] 测试消息回执
- [ ] 测试离线消息
- [ ] 测试消息顺序
- [ ] 测试大消息处理

**Presence管理** (8个测试)
- [ ] 测试发送在线状态
- [ ] 测试发送离线状态
- [ ] 测试发送忙碌状态
- [ ] 测试接收好友在线状态
- [ ] 测试接收好友离线状态
- [ ] 测试订阅请求
- [ ] 测试订阅响应
- [ ] 测试批量状态更新

**Roster管理** (6个测试)
- [ ] 测试获取好友列表
- [ ] 测试添加好友
- [ ] 测试删除好友
- [ ] 测试更新好友信息
- [ ] 测试好友分组
- [ ] 测试好友列表同步

**MAM历史消息** (5个测试)
- [ ] 测试查询历史消息
- [ ] 测试分页查询
- [ ] 测试时间范围查询
- [ ] 测试查询失败处理
- [ ] 测试查询结果解析

**错误处理** (5个测试)
- [ ] 测试网络错误处理
- [ ] 测试超时处理
- [ ] 测试XML解析错误
- [ ] 测试异常捕获
- [ ] 测试错误回调

---

### 阶段4: Data层 - Repository实现测试 ⭐⭐⭐

**时间**: 2-3天
**优先级**: 最高
**难点**: 需要mock多个数据源，协调逻辑复杂

#### 任务清单

**文件**: `test/features/im/data/repositories/im_repository_impl_test.dart` (新建)

**源代码**: `lib/features/im/data/repositories/im_repository_impl.dart` (1000+行)

**测试策略**:
1. Mock XmppDataSource (Native/Web)
2. Mock LocalDataSource
3. 测试数据协调逻辑

#### 测试分类

**连接管理** (8个测试)
- [ ] 测试connect() - 成功连接
- [ ] 测试connect() - 连接失败
- [ ] 测试disconnect()
- [ ] 测试reconnect()
- [ ] 测试连接状态流
- [ ] 测试多平台切换
- [ ] 测试连接配置
- [ ] 测试连接回调

**消息管理** (20个测试)
- [ ] 测试sendMessage() - 成功发送
- [ ] 测试sendMessage() - 发送失败
- [ ] 测试sendMessage() - 本地存储
- [ ] 测试sendMessage() - 远程发送
- [ ] 测试receiveMessage() - 存储到本地
- [ ] 测试getMessages() - 从本地读取
- [ ] 测试getMessages() - 从MAM读取
- [ ] 测试getMessages() - 混合数据源
- [ ] 测试updateMessageStatus()
- [ ] 测试deleteMessage() - 本地删除
- [ ] 测试deleteMessage() - 远程删除（如果支持）
- [ ] 测试消息去重
- [ ] 测试消息排序
- [ ] 测试消息分页
- [ ] 测试消息搜索
- [ ] 测试草稿保存
- [ ] 测试草稿恢复
- [ ] 测试消息流（实时更新）
- [ ] 测试离线消息同步
- [ ] 测试消息状态同步

**联系人管理** (10个测试)
- [ ] 测试getContacts() - 从本地读取
- [ ] 测试getContacts() - 从服务器同步
- [ ] 测试addContact()
- [ ] 测试deleteContact()
- [ ] 测试updateContact()
- [ ] 测试searchContacts()
- [ ] 测试联系人流
- [ ] 测试联系人同步
- [ ] 测试联系人分组
- [ ] 测试联系人排序

**Presence管理** (8个测试)
- [ ] 测试getPresences()
- [ ] 测试updatePresence()
- [ ] 测试presence流
- [ ] 测试订阅管理
- [ ] 测试批量状态更新
- [ ] 测试状态缓存
- [ ] 测试状态同步
- [ ] 测试状态过期

**会话管理** (6个测试)
- [ ] 测试getConversations()
- [ ] 测试updateConversation()
- [ ] 测试deleteConversation()
- [ ] 测试标记已读
- [ ] 测试置顶会话
- [ ] 测试会话排序

**数据同步** (8个测试)
- [ ] 测试初始同步
- [ ] 测试增量同步
- [ ] 测试同步冲突解决
- [ ] 测试同步失败重试
- [ ] 测试同步状态
- [ ] 测试离线同步
- [ ] 测试双向同步
- [ ] 测试同步优化（批量操作）

---

### 阶段5: Domain层 - UseCase测试验证

**时间**: 0.5天
**状态**: ✅ 已完成，需验证

#### 任务清单
- [ ] 验证所有UseCase测试的完整性
- [ ] 检查测试覆盖率
- [ ] 补充缺失的边界条件测试

#### 已有测试文件
```
test/features/im/domain/usecases/connect_usecase_test.dart
test/features/im/domain/usecases/disconnect_usecase_test.dart
test/features/im/domain/usecases/get_contacts_usecase_test.dart
test/features/im/domain/usecases/get_messages_usecase_test.dart
test/features/im/domain/usecases/send_message_usecase_test.dart
test/features/im/domain/usecases/update_presence_usecase_test.dart
... (其他UseCase测试)
```

#### 验证清单
- [ ] 所有UseCase都有对应的测试文件
- [ ] 测试覆盖正常流程
- [ ] 测试覆盖错误流程
- [ ] 测试覆盖边界条件
- [ ] Mock Repository正确
- [ ] 断言完整

---

### 阶段6: Presentation层 - Provider测试 ⭐⭐

**时间**: 2-3天
**优先级**: 高
**难点**: 状态管理逻辑复杂，需要测试异步状态更新

#### 6.1 State类测试

**时间**: 1天

##### 已完成的State测试（验证）
- [x] ConnectionState测试
- [x] MessageState测试
- [x] ContactsState测试

##### 需要补充的State测试
**文件**: `test/features/im/presentation/providers/state/presence_state_test.dart` (新建)

**源代码**: `lib/features/im/presentation/providers/state/presence_state.dart`

**测试内容**:
- [ ] 测试初始状态
- [ ] 测试状态更新
- [ ] 测试状态合并
- [ ] 测试状态流
- [ ] 测试copyWith方法
- [ ] 测试相等性比较

#### 6.2 ImProvider测试

**时间**: 1-2天

**文件**: `test/features/im/presentation/providers/im_provider_test.dart` (新建)

**源代码**: `lib/features/im/presentation/providers/im_provider.dart` (1200+行)

**测试策略**:
1. Mock所有UseCase
2. 使用ProviderContainer测试
3. 测试状态管理逻辑
4. 测试异步操作

**测试分类**:

**初始化和配置** (5个测试)
- [ ] 测试Provider初始化
- [ ] 测试配置加载
- [ ] 测试初始状态
- [ ] 测试依赖注入
- [ ] 测试生命周期

**连接管理** (8个测试)
- [ ] 测试connect() - 更新连接状态
- [ ] 测试connect() - 失败处理
- [ ] 测试disconnect()
- [ ] 测试reconnect()
- [ ] 测试connectionState流
- [ ] 测试连接错误处理
- [ ] 测试连接超时
- [ ] 测试自动重连

**消息管理** (15个测试)
- [ ] 测试sendMessage() - 更新消息状态
- [ ] 测试sendMessage() - 失败处理
- [ ] 测试loadMessages() - 更新消息列表
- [ ] 测试loadMoreMessages() - 分页加载
- [ ] 测试messageState流
- [ ] 测试消息排序
- [ ] 测试消息去重
- [ ] 测试消息筛选
- [ ] 测试消息搜索
- [ ] 测试未读消息计数
- [ ] 测试消息标记已读
- [ ] 测试草稿保存
- [ ] 测试消息删除
- [ ] 测试消息重发
- [ ] 测试消息状态同步

**联系人管理** (8个测试)
- [ ] 测试loadContacts()
- [ ] 测试addContact()
- [ ] 测试deleteContact()
- [ ] 测试updateContact()
- [ ] 测试contactsState流
- [ ] 测试联系人搜索
- [ ] 测试联系人排序
- [ ] 测试联系人同步

**Presence管理** (6个测试)
- [ ] 测试loadPresences()
- [ ] 测试updatePresence()
- [ ] 测试presenceState流
- [ ] 测试批量状态更新
- [ ] 测试在线状态筛选
- [ ] 测试状态变更通知

**错误处理** (5个测试)
- [ ] 测试全局错误处理
- [ ] 测试网络错误
- [ ] 测试超时错误
- [ ] 测试业务逻辑错误
- [ ] 测试错误恢复

**状态协调** (6个测试)
- [ ] 测试多个状态同时更新
- [ ] 测试状态依赖
- [ ] 测试状态冲突解决
- [ ] 测试状态回滚
- [ ] 测试状态持久化
- [ ] 测试状态恢复

---

### 阶段7: 辅助类测试

**时间**: 1天
**优先级**: 中

#### MessageFormatParser测试

**文件**: `test/features/im/data/utils/message_format_parser_test.dart` (新建)

**测试内容**:
- [ ] 测试@提及解析
- [ ] 测试emoji解析
- [ ] 测试URL解析
- [ ] 测试特殊字符转义
- [ ] 测试Markdown格式
- [ ] 测试混合格式
- [ ] 测试边界条件

#### 其他工具类测试

根据实际情况补充

---

## 🎨 测试质量要求

### 代码质量

1. **测试覆盖率**: 目标达到 **80%以上**
2. **测试命名**: 使用描述性命名，清晰表达测试意图
   ```dart
   test('当发送消息成功时，应该更新本地数据库并返回消息ID', () {
     // ...
   });
   ```
3. **AAA模式**: Arrange-Act-Assert
   ```dart
   test('示例', () {
     // Arrange - 准备测试数据和mock
     final mockRepo = MockImRepository();
     when(mockRepo.sendMessage(any)).thenAnswer((_) async => 'msg-123');

     // Act - 执行被测试的操作
     final result = await useCase(message);

     // Assert - 验证结果
     expect(result, 'msg-123');
     verify(mockRepo.sendMessage(message)).called(1);
   });
   ```

### 日志输出

在测试中添加详细的日志，方便调试：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';

void main() {
  // 配置日志
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    print('${record.level.name}: ${record.time}: ${record.message}');
  });

  final log = Logger('MessagesDaoTest');

  group('MessagesDao', () {
    setUp(() {
      log.info('设置测试环境');
    });

    test('插入消息应该成功', () async {
      log.info('开始测试: 插入消息');

      // Arrange
      final message = createTestMessage();
      log.fine('测试消息: ${message.id}');

      // Act
      final result = await dao.insertMessage(message);
      log.fine('插入结果: $result');

      // Assert
      expect(result, isNotNull);
      log.info('测试通过');
    });
  });
}
```

### 代码注释

为每个测试类添加详细的文档注释：

```dart
/// MessagesDao的单元测试
///
/// 测试范围：
/// - CRUD操作
/// - 复杂查询（分页、过滤、排序）
/// - 边界条件
/// - 并发操作
/// - 错误处理
///
/// 依赖：
/// - Drift数据库（内存模式）
/// - TestDatabase（测试数据库实例）
///
/// Mock：
/// - 无需mock，使用真实的数据库实例
///
/// 注意事项：
/// - 每个测试使用独立的数据库实例
/// - 测试后自动清理数据
@TestOn('vm')
class MessagesDaoTest {
  // ...
}
```

为关键的测试方法添加注释：

```dart
/// 测试分页查询功能
///
/// 场景：
/// 1. 插入100条消息
/// 2. 分页查询，每页20条
/// 3. 验证每页的消息数量和顺序
///
/// 预期：
/// - 第1页返回20条消息
/// - 第5页返回20条消息
/// - 第6页返回0条消息（超出范围）
/// - 消息按时间倒序排列
test('分页查询应该返回正确的消息数量和顺序', () async {
  // ...
});
```

---

## 📝 测试文件组织

### 目录结构

```
test/features/im/
├── data/
│   ├── daos/                    # DAO测试（已完成）
│   │   ├── messages_dao_test.dart
│   │   ├── contacts_dao_test.dart
│   │   └── conversations_dao_test.dart
│   ├── mappers/                 # Mapper测试
│   │   ├── drift_message_mapper_test.dart (已有)
│   │   ├── drift_contact_mapper_test.dart (新建)
│   │   ├── drift_conversation_mapper_test.dart (新建)
│   │   └── message_format_mapper_test.dart (新建)
│   ├── datasources/             # DataSource测试（重点）
│   │   ├── local_datasource_test.dart (已有)
│   │   ├── xmpp_datasource_native_test.dart (新建，复杂)
│   │   └── xmpp_datasource_web_test.dart (新建，复杂)
│   └── repositories/            # Repository测试（重点）
│       └── im_repository_impl_test.dart (新建，复杂)
├── domain/
│   ├── entities/                # Entity测试（已完成）
│   └── usecases/                # UseCase测试（已完成）
├── presentation/
│   └── providers/               # Provider测试
│       ├── state/
│       │   └── presence_state_test.dart (新建)
│       └── im_provider_test.dart (新建，复杂)
└── utils/                       # 工具类测试
    └── message_format_parser_test.dart (新建)
```

---

## 🔧 测试工具和依赖

### 必要的依赖

```yaml
dev_dependencies:
  flutter_test:
    sdk: flutter
  mockito: ^5.4.0
  build_runner: ^2.4.0
  test: ^1.24.0
  fake_async: ^1.3.1

  # 用于测试Riverpod
  flutter_riverpod: ^2.x.x

  # 用于测试Drift
  drift_dev: ^2.x.x
  sqlite3_flutter_libs: ^0.5.0
```

### Mock生成

使用Mockito生成Mock类：

```dart
// 在测试文件中
import 'package:mockito/annotations.dart';

@GenerateMocks([
  ImRepository,
  XmppDataSource,
  LocalDataSource,
  Whixp,
])
void main() {
  // 测试代码
}
```

然后运行：
```bash
flutter pub run build_runner build
```

---

## 📊 测试执行和报告

### 运行测试

```bash
# 运行所有IM模块测试
flutter test test/features/im/

# 运行特定阶段的测试
flutter test test/features/im/data/daos/
flutter test test/features/im/data/repositories/
flutter test test/features/im/presentation/providers/

# 运行单个测试文件
flutter test test/features/im/data/repositories/im_repository_impl_test.dart

# 生成覆盖率报告
flutter test --coverage
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html
```

### 持续集成

在CI中添加测试步骤：

```yaml
# .github/workflows/test.yml
- name: Run IM unit tests
  run: flutter test test/features/im/ --coverage

- name: Upload coverage
  uses: codecov/codecov-action@v3
  with:
    files: ./coverage/lcov.info
```

---

## 📈 进度跟踪

### 测试进度表

| 阶段 | 测试数量 | 预计时间 | 完成时间 | 状态 |
|------|---------|---------|---------|------|
| 阶段1: DAO测试验证 | ~15 | 0.5天 | - | ⏳ 待开始 |
| 阶段2: Mapper测试 | ~20 | 1天 | - | ⏳ 待开始 |
| 阶段3: DataSource测试 | ~60 | 3-4天 | - | ⏳ 待开始 |
| 阶段4: Repository测试 | ~60 | 2-3天 | - | ⏳ 待开始 |
| 阶段5: UseCase测试验证 | ~10 | 0.5天 | - | ⏳ 待开始 |
| 阶段6: Provider测试 | ~50 | 2-3天 | - | ⏳ 待开始 |
| 阶段7: 辅助类测试 | ~15 | 1天 | - | ⏳ 待开始 |
| **总计** | **~230** | **10-13天** | - | - |

### 覆盖率目标

| 层次 | 当前覆盖率 | 目标覆盖率 | 状态 |
|------|-----------|-----------|------|
| Data层 - DAO | 100% | 100% | ✅ |
| Data层 - Mapper | 30% | 80% | ⏳ |
| Data层 - DataSource | 5% | 70% | ⏳ |
| Data层 - Repository | 0% | 80% | ⏳ |
| Domain层 | 100% | 100% | ✅ |
| Presentation层 | 20% | 70% | ⏳ |
| **总体** | **50%** | **80%** | ⏳ |

---

## 🎯 优先级和里程碑

### 里程碑1: 核心数据层测试（高优先级）

**目标**: 完成Data层的核心测试
**时间**: 5-6天
**内容**:
- ✅ 阶段1: DAO测试验证
- 🔄 阶段2: Mapper测试
- 🔥 阶段3: DataSource测试（最重要）
- 🔥 阶段4: Repository测试（最重要）

**成功标准**:
- Data层覆盖率达到70%以上
- 所有核心业务逻辑有测试覆盖
- 所有测试通过

### 里程碑2: 完整测试体系（中优先级）

**目标**: 完成所有层次的测试
**时间**: 10-13天
**内容**:
- ✅ 阶段5: UseCase测试验证
- 🔄 阶段6: Provider测试
- 🔄 阶段7: 辅助类测试

**成功标准**:
- 整体覆盖率达到80%以上
- 所有公共API有测试覆盖
- CI集成完成

---

## 📚 参考资源

### 测试最佳实践
- [Flutter测试文档](https://docs.flutter.dev/testing)
- [Effective Dart: Testing](https://dart.dev/guides/language/effective-dart/testing)
- [Mockito使用指南](https://pub.dev/packages/mockito)
- [Riverpod测试指南](https://riverpod.dev/docs/essentials/testing)

### 相关文档
- `test/features/im/TEST_COVERAGE_ANALYSIS.md` - 测试覆盖率分析
- `test/features/im/NEW_TESTS_SUMMARY.md` - 新测试总结
- `lib/features/im/README.md` - IM模块架构文档

---

**维护说明**:
- 每完成一个阶段更新进度
- 记录遇到的问题和解决方案
- 更新覆盖率数据
- 补充测试用例

**最后更新**: 2025-11-13
