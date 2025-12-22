# AriseEdx 聊天权限规则

> **文档目标**: 定义AriseEdx的聊天权限业务规则
> **创建时间**: 2025-11-20
> **产品确认**: ✅ 2025-11-25 已确认
> **状态**: 最终确认版本

## 已确认规则

| 问题 | 结论 |
|------|------|
| 班长是否有特殊权限? | ❌ IM模块下没有 |
| 教师之间能否聊天? | ❌ 当前禁止 |
| 是否有时间限制? | ❌ 无 |
| 消息审核? | ❌ 无（如有则在服务器侧） |

---

## 📋 目录

1. [核心规则](#核心规则)
2. [权限控制两层模型](#权限控制两层模型)
3. [UseCase设计](#usecase设计)
4. [UI权限控制](#ui权限控制)
5. [典型场景](#典型场景)
6. [测试用例](#测试用例)

---

## 核心规则

### 角色定义

AriseEdx有以下用户角色（定义在 `UserRole` 枚举）:

| 角色 | 枚举值 | 说明 |
|------|--------|------|
| 学生 | `student` | 普通学生 |
| 班长 | `classMonitor` | 学生班长（权限同学生） |
| 教师 | `teacher` | 普通教师 |
| 高级教师 | `seniorTeacher` | 高级教师（权限同教师） |
| 管理员 | `admin` | 平台管理员 |
| 超级管理员 | `superAdmin` | 超级管理员（权限同管理员） |

**角色检查辅助方法** (`User` 实体):
```dart
bool get isStudent => hasRole(UserRole.student);
bool get isTeacher => hasRole(UserRole.teacher) || hasRole(UserRole.seniorTeacher);
bool get isAdmin => hasRole(UserRole.admin) || hasRole(UserRole.superAdmin);
```

### 聊天权限矩阵

**谁可以和谁聊天**：

|            | 学生 | 教师 | 管理员 |
|------------|------|------|--------|
| **学生**   | ❌   | ❌   | ⚠️¹    |
| **教师**   | ❌   | ❌   | ✅     |
| **管理员** | ✅   | ✅   | ✅     |

**注释**:
- ✅ = 可以主动发起聊天
- ❌ = 不能主动发起聊天
- ⚠️¹ = 不能主动发起，但可以回复管理员发起的会话

### 群管理权限

| 操作 | 学生 | 教师 | 管理员 |
|------|------|------|--------|
| 创建群聊 | ❌ | ❌ | ✅ |
| 添加成员 | ❌ | ❌ | ✅ |
| 移除成员 | ❌ | ❌ | ✅ |
| 解散群聊 | ❌ | ❌ | ✅ |

---

## 权限控制两层模型

### 第一层：发起新会话权限

**控制点**: Profile页的"去聊天"按钮

**规则**:
```
学生 看 任何人 → 不能发起（无按钮）
教师 看 学生   → 不能发起（无按钮）
教师 看 教师   → 不能发起（无按钮）
教师 看 管理员 → 可以发起（有按钮）
管理员 看 任何人 → 可以发起（有按钮）
```

**UseCase**: `CheckCanStartConversationUseCase`

```dart
class CheckCanStartConversationUseCase {
  final AuthRepository _authRepo;

  /// 检查用户是否可以发起和目标用户的新会话
  ///
  /// [initiatorId] 发起者userId
  /// [targetId] 目标用户userId
  ///
  /// Returns: Result<bool> - 是否允许发起
  Future<Result<bool>> execute({
    required int initiatorId,
    required int targetId,
  }) async {
    final initiator = await _authRepo.getUserById(initiatorId);
    final target = await _authRepo.getUserById(targetId);

    // 规则1: 学生不能主动发起任何聊天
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

    // 默认拒绝
    return Result.failure('无权限发起聊天');
  }
}
```

### 第二层：发送消息权限

**控制点**: 会话内发送消息

**规则**:
```
如果会话不存在：
  → 检查发起权限（使用 CheckCanStartConversationUseCase）
  → 不允许则拒绝

如果会话已存在：
  → ✅ 允许发送（回复）
  → 不再检查角色限制
```

**UseCase**: `SendMessageUseCase`

```dart
class SendMessageUseCase {
  final ImRepository _imRepository;
  final AuthRepository _authRepository;
  final CheckCanStartConversationUseCase _checkCanStartConversation;

  /// 发送消息
  ///
  /// [senderId] 发送者userId
  /// [receiverId] 接收者userId
  /// [body] 消息内容
  ///
  /// Returns: Result<ImMessage>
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

    // 3. 发送消息
    // 注意：如果会话已存在，说明之前被允许过（管理员发起），可以继续发送
    return await _imRepository.sendMessage(
      to: ImConfig.buildJid(receiverId),
      body: body,
      replyToId: replyToId,
    );
  }
}
```

### 设计要点

**为什么会话存在时不检查角色？**

场景：管理员主动给学生发消息，创建了会话
- 会话创建时：管理员有权限 ✅
- 之后学生回复：不应再检查角色（否则学生无法回复）

**原则**:
- **发起会话** = 创建新的聊天关系 → 需要权限检查
- **继续会话** = 维持已有的聊天关系 → 不需要权限检查

**数据库层面**:
```sql
-- conversations表
CREATE TABLE conversations (
  id TEXT PRIMARY KEY,
  conversation_jid TEXT NOT NULL,  -- 对方的JID
  initiated_by_me BOOLEAN,         -- 是否我发起的
  created_at INTEGER,
  -- ...
);

-- 判断会话是否存在
SELECT * FROM conversations
WHERE conversation_jid = '1002@chat.ariseedx.com';

-- 存在 → 允许发送
-- 不存在 → 检查发起权限
```

---

## UseCase设计

### UseCase清单

| UseCase | 职责 | 权限检查 |
|---------|------|---------|
| `CheckCanStartConversationUseCase` | 检查是否可以发起新会话 | ✅ 角色检查 |
| `SendMessageUseCase` | 发送消息 | ✅ 会话检查 + 角色检查 |
| `CreateGroupUseCase` | 创建群聊 | ✅ 只允许管理员 |
| `AddGroupMemberUseCase` | 添加群成员 | ✅ 只允许管理员 |
| `RemoveGroupMemberUseCase` | 移除群成员 | ✅ 只允许管理员 |
| `MarkMessageAsReadUseCase` | 标记已读 | ❌ 无权限检查 |
| `RetractMessageUseCase` | 撤回消息 | ✅ 只能撤回自己的消息 |

### CreateGroupUseCase 示例

```dart
class CreateGroupUseCase {
  final ImRepository _imRepository;
  final AuthRepository _authRepository;

  Future<Result<ImGroup>> execute({
    required int creatorId,
    required String groupName,
    required List<int> memberIds,
  }) async {
    final creator = await _authRepository.getUserById(creatorId);

    // 权限检查：只有管理员可以创建群聊
    if (!creator.isAdmin) {
      return Result.failure('只有管理员可以创建群聊');
    }

    return await _imRepository.createGroup(
      name: groupName,
      memberIds: memberIds,
    );
  }
}
```

---

## UI权限控制

### Profile页 - "去聊天"按钮

**场景**: 用户在群聊中点击其他成员头像，打开Profile页

**代码示例**:

```dart
// lib/features/profile/presentation/pages/user_profile_page.dart

class UserProfilePage extends ConsumerWidget {
  final int targetUserId;  // 被查看者的userId

  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(currentUserProvider);
    final targetUser = ref.watch(userProvider(targetUserId));

    // 检查是否可以发起聊天
    final canStartChat = _canStartConversation(
      initiator: currentUser,
      target: targetUser,
    );

    return Scaffold(
      // ...
      floatingActionButton: canStartChat
          ? FloatingActionButton(
              onPressed: () => _startChat(context, targetUserId),
              child: Icon(Icons.chat),
            )
          : null,  // 无权限时不显示按钮
    );
  }

  /// 检查是否可以发起聊天（本地快速检查）
  bool _canStartConversation({
    required User initiator,
    required User target,
  }) {
    // 学生不能发起任何聊天
    if (initiator.isStudent) return false;

    // 教师只能和管理员聊天
    if (initiator.isTeacher) {
      return target.isAdmin;
    }

    // 管理员可以和任何人聊天
    if (initiator.isAdmin) return true;

    return false;
  }

  Future<void> _startChat(BuildContext context, int targetUserId) async {
    // 导航到聊天页面（会创建新会话）
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatDetailPage(
          conversationJid: ImConfig.buildJid(targetUserId),
          isNewConversation: true,  // 标记为新会话
        ),
      ),
    );
  }
}
```

### 会话列表页 - 显示所有会话

**特点**:
- 显示所有会话（包括被动接收的）
- 不判断发起权限（已有会话）
- 学生可以看到管理员发起的会话

**代码示例**:

```dart
// lib/features/im_v2/presentation/pages/conversation_list_page.dart

class ConversationListPage extends ConsumerWidget {
  Widget build(BuildContext context, WidgetRef ref) {
    // 从数据库读取所有会话（无权限过滤）
    final conversations = ref.watch(conversationsProvider);

    return ListView.builder(
      itemCount: conversations.length,
      itemBuilder: (context, index) {
        final conv = conversations[index];
        return ConversationListItem(
          conversation: conv,
          onTap: () {
            // 直接进入会话（不检查发起权限）
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatDetailPage(
                  conversationJid: conv.conversationJid,
                  isNewConversation: false,  // 已有会话
                ),
              ),
            );
          },
        );
      },
    );
  }
}
```

### 聊天详情页 - 发送消息

**处理新会话 vs 已有会话**:

```dart
// lib/features/im_v2/presentation/pages/chat_detail_page.dart

class ChatDetailPage extends ConsumerWidget {
  final String conversationJid;
  final bool isNewConversation;  // 是否新会话

  Future<void> _sendMessage(WidgetRef ref, String body) async {
    final sendMessageUseCase = ref.read(sendMessageUseCaseProvider);

    final receiverId = ImConfig.parseUserId(conversationJid);
    if (receiverId == null) return;

    final currentUser = ref.read(currentUserProvider);

    // SendMessageUseCase内部会检查：
    // - 如果会话不存在 → 检查发起权限
    // - 如果会话已存在 → 直接发送
    final result = await sendMessageUseCase.execute(
      senderId: currentUser.id,
      receiverId: receiverId,
      body: body,
    );

    if (!result.isSuccess) {
      // 显示错误提示
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.error!)),
      );
    }
  }
}
```

---

## 典型场景

### 场景1: 学生和管理员聊天

**步骤**:

```
1. 👨‍🎓 学生在群聊中看到 👨‍💼 管理员
   - 点击管理员头像 → 打开Profile页
   - Profile页：无"去聊天"按钮（学生不能发起）

2. 👨‍💼 管理员主动给学生发消息
   - 管理员点击学生头像 → Profile页
   - Profile页：有"去聊天"按钮（管理员可以发起）
   - 点击按钮 → 打开聊天页面
   - 发送消息 → ✅ 成功（创建新会话）

3. 👨‍🎓 学生收到消息
   - 会话列表出现新会话
   - 点击会话 → 进入聊天页面
   - 发送回复 → ✅ 成功（会话已存在，允许回复）
```

**权限检查流程**:

```
管理员发送第一条消息:
SendMessageUseCase.execute(senderId: 管理员, receiverId: 学生)
  → 检查会话: 不存在
  → CheckCanStartConversation(管理员, 学生)
    → 管理员.isAdmin = true
    → 返回: ✅ 允许
  → 创建会话
  → 发送消息

学生回复:
SendMessageUseCase.execute(senderId: 学生, receiverId: 管理员)
  → 检查会话: 存在
  → 跳过权限检查（会话已存在）
  → 发送消息 ✅
```

### 场景2: 教师尝试和学生聊天

**步骤**:

```
1. 👨‍🏫 教师看 👨‍🎓 学生的Profile页
   - 无"去聊天"按钮（教师不能和学生聊）

2. 👨‍🏫 教师尝试在代码层面绕过UI发送消息
   - SendMessageUseCase.execute(senderId: 教师, receiverId: 学生)
   → 检查会话: 不存在
   → CheckCanStartConversation(教师, 学生)
     → 教师.isTeacher = true
     → 学生.isAdmin = false
     → 返回: ❌ "教师只能和管理员聊天"
   → 发送失败
```

### 场景3: 教师和管理员聊天

**步骤**:

```
1. 👨‍🏫 教师看 👨‍💼 管理员的Profile页
   - 有"去聊天"按钮（教师可以和管理员聊）

2. 👨‍🏫 教师点击"去聊天"
   - 打开聊天页面
   - 发送消息 → ✅ 成功

3. 👨‍💼 管理员收到消息
   - 会话列表出现新会话
   - 回复 → ✅ 成功
```

### 场景4: 管理员创建包含教师和学生的群聊

**步骤**:

```
1. 👨‍💼 管理员创建群聊
   - CreateGroupUseCase.execute(creatorId: 管理员, members: [学生1, 学生2, 教师1])
   → 管理员.isAdmin = true
   → ✅ 创建成功

2. 群聊中所有人都可以发消息
   - 群聊消息不受1对1聊天权限限制
   - 学生可以在群内发言
   - 教师可以在群内发言
   - 管理员可以在群内发言

3. 👨‍🎓 学生点击 👨‍🏫 教师头像
   - Profile页：无"去聊天"按钮（学生不能发起私聊）

4. 👨‍🏫 教师点击 👨‍🎓 学生头像
   - Profile页：无"去聊天"按钮（教师不能和学生私聊）
```

**注意**: 群聊和1对1聊天的权限是独立的
- 群聊内：所有成员都可以发言
- 私聊：受角色权限限制

---

## 测试用例

### 单元测试: CheckCanStartConversationUseCase

```dart
// test/features/im_v2/domain/usecases/check_can_start_conversation_usecase_test.dart

group('CheckCanStartConversationUseCase', () {
  late MockAuthRepository mockAuthRepo;
  late CheckCanStartConversationUseCase usecase;

  setUp(() {
    mockAuthRepo = MockAuthRepository();
    usecase = CheckCanStartConversationUseCase(mockAuthRepo);
  });

  test('学生发起聊天 → 拒绝', () async {
    // Arrange
    final student = User(id: 1, roles: [UserRole.student]);
    final admin = User(id: 2, roles: [UserRole.admin]);
    when(mockAuthRepo.getUserById(1)).thenAnswer((_) async => student);
    when(mockAuthRepo.getUserById(2)).thenAnswer((_) async => admin);

    // Act
    final result = await usecase.execute(initiatorId: 1, targetId: 2);

    // Assert
    expect(result.isSuccess, false);
    expect(result.error, '学生不能主动发起聊天');
  });

  test('教师 → 学生聊天 → 拒绝', () async {
    // Arrange
    final teacher = User(id: 1, roles: [UserRole.teacher]);
    final student = User(id: 2, roles: [UserRole.student]);
    when(mockAuthRepo.getUserById(1)).thenAnswer((_) async => teacher);
    when(mockAuthRepo.getUserById(2)).thenAnswer((_) async => student);

    // Act
    final result = await usecase.execute(initiatorId: 1, targetId: 2);

    // Assert
    expect(result.isSuccess, false);
    expect(result.error, '教师只能和管理员聊天');
  });

  test('教师 → 管理员聊天 → 允许', () async {
    // Arrange
    final teacher = User(id: 1, roles: [UserRole.teacher]);
    final admin = User(id: 2, roles: [UserRole.admin]);
    when(mockAuthRepo.getUserById(1)).thenAnswer((_) async => teacher);
    when(mockAuthRepo.getUserById(2)).thenAnswer((_) async => admin);

    // Act
    final result = await usecase.execute(initiatorId: 1, targetId: 2);

    // Assert
    expect(result.isSuccess, true);
  });

  test('管理员 → 任何人聊天 → 允许', () async {
    // Arrange
    final admin = User(id: 1, roles: [UserRole.admin]);
    final student = User(id: 2, roles: [UserRole.student]);
    when(mockAuthRepo.getUserById(1)).thenAnswer((_) async => admin);
    when(mockAuthRepo.getUserById(2)).thenAnswer((_) async => student);

    // Act
    final result = await usecase.execute(initiatorId: 1, targetId: 2);

    // Assert
    expect(result.isSuccess, true);
  });
});
```

### 单元测试: SendMessageUseCase

```dart
// test/features/im_v2/domain/usecases/send_message_usecase_test.dart

group('SendMessageUseCase', () {
  late MockImRepository mockImRepo;
  late MockAuthRepository mockAuthRepo;
  late MockCheckCanStartConversationUseCase mockCheckCanStart;
  late SendMessageUseCase usecase;

  setUp(() {
    mockImRepo = MockImRepository();
    mockAuthRepo = MockAuthRepository();
    mockCheckCanStart = MockCheckCanStartConversationUseCase();
    usecase = SendMessageUseCase(
      mockImRepo,
      mockAuthRepo,
      mockCheckCanStart,
    );
  });

  test('会话存在 → 直接发送（不检查权限）', () async {
    // Arrange
    final existingConv = ImConversation(
      id: '1',
      conversationJid: '2@chat.ariseedx.com',
    );
    when(mockImRepo.getConversation('2@chat.ariseedx.com'))
        .thenAnswer((_) async => existingConv);
    when(mockImRepo.sendMessage(any))
        .thenAnswer((_) async => Result.success(mockMessage));

    // Act
    final result = await usecase.execute(
      senderId: 1,
      receiverId: 2,
      body: 'Hello',
    );

    // Assert
    expect(result.isSuccess, true);
    verifyNever(mockCheckCanStart.execute(any)); // 不应该调用权限检查
  });

  test('会话不存在 + 有发起权限 → 创建会话并发送', () async {
    // Arrange
    when(mockImRepo.getConversation(any)).thenAnswer((_) async => null);
    when(mockCheckCanStart.execute(initiatorId: 1, targetId: 2))
        .thenAnswer((_) async => Result.success(true));
    when(mockImRepo.sendMessage(any))
        .thenAnswer((_) async => Result.success(mockMessage));

    // Act
    final result = await usecase.execute(
      senderId: 1,
      receiverId: 2,
      body: 'Hello',
    );

    // Assert
    expect(result.isSuccess, true);
    verify(mockCheckCanStart.execute(initiatorId: 1, targetId: 2)).called(1);
  });

  test('会话不存在 + 无发起权限 → 拒绝', () async {
    // Arrange
    when(mockImRepo.getConversation(any)).thenAnswer((_) async => null);
    when(mockCheckCanStart.execute(initiatorId: 1, targetId: 2))
        .thenAnswer((_) async => Result.failure('学生不能主动发起聊天'));

    // Act
    final result = await usecase.execute(
      senderId: 1,
      receiverId: 2,
      body: 'Hello',
    );

    // Assert
    expect(result.isSuccess, false);
    expect(result.error, '学生不能主动发起聊天');
    verifyNever(mockImRepo.sendMessage(any)); // 不应该调用发送
  });
});
```

### 集成测试: 完整场景

```dart
// integration_test/chat_permission_test.dart

testWidgets('场景: 管理员发起 → 学生回复', (tester) async {
  // 1. 管理员登录
  await loginAsAdmin(tester);

  // 2. 打开学生Profile页
  await tester.tap(find.byKey(Key('student_profile_1')));
  await tester.pumpAndSettle();

  // 3. 验证有"去聊天"按钮
  expect(find.byIcon(Icons.chat), findsOneWidget);

  // 4. 点击"去聊天"，发送消息
  await tester.tap(find.byIcon(Icons.chat));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'Hello student');
  await tester.tap(find.byIcon(Icons.send));
  await tester.pumpAndSettle();

  // 5. 验证消息发送成功
  expect(find.text('Hello student'), findsOneWidget);

  // 6. 登出，学生登录
  await logout(tester);
  await loginAsStudent(tester);

  // 7. 进入会话列表，验证有新会话
  await tester.tap(find.byIcon(Icons.chat_bubble));
  await tester.pumpAndSettle();
  expect(find.text('管理员'), findsOneWidget);

  // 8. 进入会话，回复消息
  await tester.tap(find.text('管理员'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'Thanks admin');
  await tester.tap(find.byIcon(Icons.send));
  await tester.pumpAndSettle();

  // 9. 验证学生可以回复
  expect(find.text('Thanks admin'), findsOneWidget);

  // 10. 打开管理员Profile页，验证无"去聊天"按钮
  await tester.tap(find.byKey(Key('admin_avatar')));
  await tester.pumpAndSettle();
  expect(find.byIcon(Icons.chat), findsNothing);
});
```

---

## 总结

### 权限规则要点

1. **发起新会话**：严格角色检查
   - 学生：不能发起任何聊天
   - 教师：只能和管理员聊天
   - 管理员：可以和任何人聊天

2. **继续已有会话**：无角色限制
   - 会话存在 = 之前被允许
   - 允许回复（包括学生）

3. **群管理**：只有管理员
   - 创建、添加、移除、解散

4. **UI控制**：
   - Profile页"去聊天"按钮 = 发起权限
   - 会话列表显示所有会话
   - 会话内可以发送消息（如果会话存在）

### 实现清单

- [ ] **UseCase实现**
  - [ ] `CheckCanStartConversationUseCase`
  - [ ] `SendMessageUseCase`（集成权限检查）
  - [ ] `CreateGroupUseCase`
  - [ ] `AddGroupMemberUseCase`
  - [ ] `RemoveGroupMemberUseCase`

- [ ] **UI权限控制**
  - [ ] Profile页 - "去聊天"按钮显示逻辑
  - [ ] 会话列表 - 显示所有会话（无过滤）
  - [ ] 聊天页面 - 发送失败提示

- [ ] **单元测试**
  - [ ] `CheckCanStartConversationUseCase` - 12个用例
  - [ ] `SendMessageUseCase` - 3个用例
  - [ ] 群管理UseCases - 各3个用例

- [ ] **集成测试**
  - [ ] 管理员发起 → 学生回复
  - [ ] 教师 → 管理员聊天
  - [ ] 教师尝试 → 学生聊天（失败）
  - [ ] 群聊场景

---

**文档状态**: ✅ 最终确认版本

**相关文档**:
- [PHASE_11_IMPLEMENTATION_PLAN.md](./PHASE_11_IMPLEMENTATION_PLAN.md) - 实施计划
- [SDK_REUSABILITY_ANALYSIS.md](./SDK_REUSABILITY_ANALYSIS.md) - SDK复用分析
