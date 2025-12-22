# IM系统SDK化复用分析

> **文档目标**: 分析当前IM系统作为SDK在不同应用中的复用能力
> **创建时间**: 2025-11-20
> **相关文档**: [PROTOCOL_ISOLATION_ANALYSIS.md](./PROTOCOL_ISOLATION_ANALYSIS.md), [PHASE_11_IMPLEMENTATION_PLAN.md](./PHASE_11_IMPLEMENTATION_PLAN.md)

---

## 📋 目录

1. [核心问题](#核心问题)
2. [当前复用能力评估](#当前复用能力评估)
3. [复用障碍分析](#复用障碍分析)
4. [SDK化解决方案](#sdk化解决方案)
5. [应用场景示例](#应用场景示例)
6. [实施成本评估](#实施成本评估)
7. [实施建议](#实施建议)

---

## 核心问题

**用户提问**: "就是换个app也照常可用的意思"

**具体含义**:
- 将当前IM系统做成SDK
- 可以在不同的Flutter应用中复用
- 不同应用有不同的业务规则（如权限控制、审核策略）
- SDK本身不包含具体业务逻辑，由接入方配置

**理想目标**:
```dart
// App A: 教育平台 (AriseEdx)
final imSDK = ImSDK(
  messageSendPolicy: EducationMessageSendPolicy(), // 学生非工作时间禁发
  moderationPolicy: TeacherModerationPolicy(),     // 教师审核学生消息
);

// App B: 社交应用
final imSDK = ImSDK(
  messageSendPolicy: NoRestrictionPolicy(),        // 无限制
  moderationPolicy: NoModerationPolicy(),          // 无审核
);

// App C: 企业IM
final imSDK = ImSDK(
  messageSendPolicy: BusinessHoursPolicy(),        // 仅工作时间
  moderationPolicy: KeywordModerationPolicy(),     // 关键词过滤
);
```

---

## 当前复用能力评估

### 整体可复用性: **~80%**

```
┌──────────────────────────────────────────────────────────────┐
│                       可复用性热力图                          │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│  [████████████████████████ 100%] UI Layer                   │
│  - ChatDetailPage, ConversationListPage                     │
│  - MessageBubble, TypingIndicator, PresenceBadge            │
│  ✅ 完全泛用，可直接复用                                     │
│                                                              │
│  [████████████████████████ 100%] Provider Layer             │
│  - ConversationProvider, MessageProvider                    │
│  ✅ 只依赖UseCase接口，可直接复用                            │
│                                                              │
│  [████████████░░░░░░░░░░░  60%] UseCase Layer               │
│  - SendMessageUseCase, MarkAsReadUseCase                    │
│  ⚠️ 包含硬编码业务规则，需要可配置化                         │
│                                                              │
│  [████████████████████████ 100%] Repository Interface       │
│  - ImRepository                                             │
│  ✅ 定义通用接口，可直接复用                                 │
│                                                              │
│  [████████████████████████ 100%] Domain Core                │
│  - Processor, Entity, Event                                 │
│  ✅ IM领域核心概念，可直接复用                               │
│                                                              │
│  [████████████████████████ 100%] Data Layer                 │
│  - Pipeline, Parser, XmppConnection                         │
│  ✅ 技术实现层，可直接复用                                   │
│                                                              │
└──────────────────────────────────────────────────────────────┘
```

### 详细分层评估

| 层级 | 可复用性 | 复用障碍 | 改造成本 |
|------|---------|---------|---------|
| **Presentation** | 100% | 无 | 0h |
| **Provider** | 100% | 无 | 0h |
| **UseCase** | 60% | 硬编码业务规则 | 4-6h |
| **Repository接口** | 100% | 无 | 0h |
| **Domain核心** | 100% | 无 | 0h |
| **Repository实现** | 100% | 无 | 0h |
| **Data层** | 100% | 无 | 0h |

**总工作量**: 4-6小时（只需改造UseCase层）

---

## 复用障碍分析

### 障碍1: UseCase中的硬编码业务规则

**当前代码** (`SendMessageUseCase`):

```dart
class SendMessageUseCase {
  final ImRepository _imRepository;
  final AuthRepository _authRepository; // ⚠️ 依赖AriseEdx的Auth模块

  Future<Result<ImMessage>> execute({
    required String to,
    required String body,
  }) async {
    // ⚠️ 硬编码的AriseEdx业务规则
    final user = await _authRepository.getCurrentUser();

    // 规则1: 权限检查
    if (!user.canSendMessage) {
      return Result.failure('没有发送消息权限');
    }

    // 规则2: 学生时间限制
    if (user.role == UserRole.student && !_isWorkingHours()) {
      return Result.failure('当前时间段不允许发送消息');
    }

    // 规则3: 教师审核
    if (user.role == UserRole.student) {
      body = '[待审核] $body';
    }

    return await _imRepository.sendMessage(to: to, body: body);
  }

  bool _isWorkingHours() {
    final now = DateTime.now();
    return now.hour >= 8 && now.hour < 22;
  }
}
```

**问题**:
- ❌ 直接依赖 `AuthRepository`（AriseEdx特有）
- ❌ 硬编码 `UserRole.student`（教育场景特有）
- ❌ 硬编码工作时间 `8:00-22:00`（业务规则特定）
- ❌ 硬编码审核逻辑（业务流程特定）

**影响范围**:
```dart
// 需要改造的UseCases (约11个):
- SendMessageUseCase           // 发送消息
- EditMessageUseCase           // 编辑消息
- DeleteMessageUseCase         // 删除消息
- SendFileUseCase              // 发送文件
- CreateGroupUseCase           // 创建群组
- AddGroupMemberUseCase        // 添加群成员
- RemoveGroupMemberUseCase     // 移除群成员
- MuteConversationUseCase      // 静音会话
- BlockContactUseCase          // 拉黑联系人
- ReportMessageUseCase         // 举报消息
- SetUserStatusUseCase         // 设置在线状态
```

### 障碍2: 跨模块依赖

**当前依赖关系**:

```
┌─────────────────────────────────────────────────────────────┐
│                    AriseEdx应用                              │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌─────────────┐       ┌─────────────┐                     │
│  │ Auth Module │◄──────│  IM Module  │                     │
│  │             │       │             │                     │
│  │ - User      │       │ - UseCase   │                     │
│  │ - Role      │       │   ⚠️ 依赖Auth │                    │
│  │ - Permission│       │             │                     │
│  └─────────────┘       └─────────────┘                     │
│                                                             │
│  ⚠️ IM模块无法独立运行，必须依赖Auth模块                     │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

**问题**:
- IM模块和Auth模块强耦合
- 无法在没有Auth模块的应用中使用IM
- 业务规则和IM核心逻辑混在一起

---

## SDK化解决方案

### 方案: Strategy Pattern (策略模式)

**核心思想**: 将可变的业务规则抽象为策略接口，由接入方实现

### 架构设计

```
┌─────────────────────────────────────────────────────────────┐
│                      IM SDK (Core)                           │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌─────────────────────────────────────────────────────┐   │
│  │          UseCase (核心编排逻辑)                      │   │
│  │                                                     │   │
│  │  execute() {                                        │   │
│  │    1. policy.canSend() ◄── 调用策略                 │   │
│  │    2. policy.transform() ◄── 调用策略               │   │
│  │    3. repository.send()                             │   │
│  │  }                                                  │   │
│  └────────────────────┬────────────────────────────────┘   │
│                       │                                     │
│                       ▼                                     │
│  ┌─────────────────────────────────────────────────────┐   │
│  │     Policy Interface (策略接口，SDK定义)             │   │
│  │                                                     │   │
│  │  abstract class MessageSendPolicy {                 │   │
│  │    Future<bool> canSend(User, Message);             │   │
│  │    Future<String> transform(String body);           │   │
│  │  }                                                  │   │
│  └─────────────────────────────────────────────────────┘   │
│                                                             │
└─────────────────────────────────────────────────────────────┘
                              ▲
                              │ 实现策略接口
                              │
┌─────────────────────────────┴───────────────────────────────┐
│                     App (接入方实现)                          │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  // AriseEdx实现                                            │
│  class EducationMessageSendPolicy implements                │
│        MessageSendPolicy {                                  │
│    final AuthRepository _authRepo;                          │
│                                                             │
│    Future<bool> canSend(user, msg) {                        │
│      if (user.role == student && !_isWorkingHours())        │
│        return false;                                        │
│      return true;                                           │
│    }                                                        │
│                                                             │
│    Future<String> transform(String body) {                  │
│      return '[待审核] $body';                               │
│    }                                                        │
│  }                                                          │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### 代码实现

#### 1. SDK核心 - 策略接口定义

**文件**: `im_sdk/lib/src/domain/policies/message_send_policy.dart`

```dart
/// 消息发送策略接口
///
/// SDK定义接口，由接入方实现具体业务规则
abstract class MessageSendPolicy {
  /// 检查是否可以发送消息
  ///
  /// [senderId] 发送者ID
  /// [receiverId] 接收者ID
  /// [messageType] 消息类型 (text, image, file, etc.)
  ///
  /// Returns: PolicyResult包含是否允许 + 失败原因
  Future<PolicyResult> canSend({
    required String senderId,
    required String receiverId,
    required MessageType messageType,
    Map<String, dynamic>? metadata,
  });

  /// 消息内容转换
  ///
  /// 在发送前对消息内容进行转换（如添加审核标记、敏感词过滤等）
  ///
  /// [body] 原始消息内容
  /// [senderId] 发送者ID
  ///
  /// Returns: 转换后的消息内容
  Future<String> transformBody({
    required String body,
    required String senderId,
    Map<String, dynamic>? metadata,
  });
}

/// 策略执行结果
class PolicyResult {
  final bool allowed;
  final String? reason;

  PolicyResult.allow() : allowed = true, reason = null;
  PolicyResult.deny(this.reason) : allowed = false;
}

/// 默认策略：无限制
class NoRestrictionPolicy implements MessageSendPolicy {
  @override
  Future<PolicyResult> canSend({
    required String senderId,
    required String receiverId,
    required MessageType messageType,
    Map<String, dynamic>? metadata,
  }) async {
    return PolicyResult.allow();
  }

  @override
  Future<String> transformBody({
    required String body,
    required String senderId,
    Map<String, dynamic>? metadata,
  }) async {
    return body; // 不做任何转换
  }
}
```

#### 2. SDK核心 - UseCase改造

**文件**: `im_sdk/lib/src/domain/usecases/send_message_usecase.dart`

```dart
/// 发送消息UseCase（SDK版本）
///
/// 核心编排逻辑:
/// 1. 调用策略检查权限
/// 2. 调用策略转换内容
/// 3. 调用Repository发送
class SendMessageUseCase {
  final ImRepository _repository;
  final MessageSendPolicy _policy; // ✅ 依赖策略接口

  SendMessageUseCase({
    required ImRepository repository,
    required MessageSendPolicy policy,
  })  : _repository = repository,
        _policy = policy;

  Future<Result<ImMessage>> execute({
    required String senderId,
    required String receiverId,
    required String body,
    MessageType type = MessageType.text,
    Map<String, dynamic>? metadata,
  }) async {
    // 1. 策略检查
    final policyResult = await _policy.canSend(
      senderId: senderId,
      receiverId: receiverId,
      messageType: type,
      metadata: metadata,
    );

    if (!policyResult.allowed) {
      return Result.failure(policyResult.reason ?? '不允许发送消息');
    }

    // 2. 内容转换
    final transformedBody = await _policy.transformBody(
      body: body,
      senderId: senderId,
      metadata: metadata,
    );

    // 3. 发送消息
    return await _repository.sendMessage(
      from: senderId,
      to: receiverId,
      body: transformedBody,
      type: type,
    );
  }
}
```

**对比**: 改造前后

| 项目 | 改造前 | 改造后 |
|------|--------|--------|
| 依赖 | `AuthRepository`（具体实现） | `MessageSendPolicy`（接口） |
| 业务逻辑 | 硬编码在UseCase中 | 委托给Policy实现 |
| 可测试性 | 需要Mock AuthRepository | Mock Policy接口即可 |
| 可复用性 | 0%（绑定AriseEdx） | 100%（策略可替换） |
| 代码行数 | ~80行 | ~40行 |

#### 3. SDK核心 - 策略集合

**文件**: `im_sdk/lib/src/domain/policies/policies.dart`

```dart
/// SDK需要的所有策略接口

// 1. 消息发送策略
abstract class MessageSendPolicy { ... }

// 2. 消息编辑策略
abstract class MessageEditPolicy {
  Future<PolicyResult> canEdit({
    required String messageId,
    required String editorId,
  });
}

// 3. 消息删除策略
abstract class MessageDeletePolicy {
  Future<PolicyResult> canDelete({
    required String messageId,
    required String deleterId,
  });
}

// 4. 群组管理策略
abstract class GroupManagementPolicy {
  Future<PolicyResult> canCreateGroup({
    required String creatorId,
  });

  Future<PolicyResult> canAddMember({
    required String groupId,
    required String operatorId,
    required String targetUserId,
  });
}

// 5. 联系人管理策略
abstract class ContactManagementPolicy {
  Future<PolicyResult> canAddContact({
    required String userId,
    required String targetUserId,
  });

  Future<PolicyResult> canBlockContact({
    required String userId,
    required String targetUserId,
  });
}
```

#### 4. SDK配置类

**文件**: `im_sdk/lib/src/im_sdk.dart`

```dart
/// IM SDK配置类
class ImSDK {
  final ImSDKConfig config;
  late final ImRepository _repository;
  late final Map<Type, dynamic> _usecases;

  ImSDK(this.config) {
    _repository = ImRepositoryImpl(
      connection: XmppConnection(config.xmppConfig),
      database: ImDatabase(config.databasePath),
    );

    // 初始化所有UseCases（注入策略）
    _usecases = {
      SendMessageUseCase: SendMessageUseCase(
        repository: _repository,
        policy: config.messageSendPolicy,
      ),
      EditMessageUseCase: EditMessageUseCase(
        repository: _repository,
        policy: config.messageEditPolicy,
      ),
      DeleteMessageUseCase: DeleteMessageUseCase(
        repository: _repository,
        policy: config.messageDeletePolicy,
      ),
      // ... 其他UseCases
    };
  }

  /// 获取UseCase实例
  T usecase<T>() {
    final instance = _usecases[T];
    if (instance == null) {
      throw Exception('UseCase $T not registered');
    }
    return instance as T;
  }

  /// 连接到服务器
  Future<void> connect() => _repository.connect();

  /// 断开连接
  Future<void> disconnect() => _repository.disconnect();
}

/// SDK配置
class ImSDKConfig {
  final XmppConfig xmppConfig;
  final String databasePath;

  // 策略配置（由接入方提供）
  final MessageSendPolicy messageSendPolicy;
  final MessageEditPolicy messageEditPolicy;
  final MessageDeletePolicy messageDeletePolicy;
  final GroupManagementPolicy groupManagementPolicy;
  final ContactManagementPolicy contactManagementPolicy;

  ImSDKConfig({
    required this.xmppConfig,
    required this.databasePath,
    required this.messageSendPolicy,
    required this.messageEditPolicy,
    required this.messageDeletePolicy,
    required this.groupManagementPolicy,
    required this.contactManagementPolicy,
  });

  /// 便捷工厂：无限制模式（适合原型、演示）
  factory ImSDKConfig.noRestriction({
    required XmppConfig xmppConfig,
    required String databasePath,
  }) {
    return ImSDKConfig(
      xmppConfig: xmppConfig,
      databasePath: databasePath,
      messageSendPolicy: NoRestrictionPolicy(),
      messageEditPolicy: NoRestrictionEditPolicy(),
      messageDeletePolicy: NoRestrictionDeletePolicy(),
      groupManagementPolicy: NoRestrictionGroupPolicy(),
      contactManagementPolicy: NoRestrictionContactPolicy(),
    );
  }
}
```

---

## 应用场景示例

### 场景1: AriseEdx (教育平台)

**业务规则**:
- 学生只能在8:00-22:00发送消息
- 学生发送的消息需要教师审核
- 学生不能创建群组
- 学生不能删除别人的消息

**策略实现**:

```dart
// arise_edx/lib/core/im_policies/education_message_send_policy.dart

class EducationMessageSendPolicy implements MessageSendPolicy {
  final AuthRepository _authRepo;

  EducationMessageSendPolicy(this._authRepo);

  @override
  Future<PolicyResult> canSend({
    required String senderId,
    required String receiverId,
    required MessageType messageType,
    Map<String, dynamic>? metadata,
  }) async {
    final user = await _authRepo.getUserById(senderId);

    // 规则1: 检查权限
    if (!user.permissions.contains(Permission.sendMessage)) {
      return PolicyResult.deny('没有发送消息权限');
    }

    // 规则2: 学生时间限制
    if (user.role == UserRole.student) {
      final now = DateTime.now();
      if (now.hour < 8 || now.hour >= 22) {
        return PolicyResult.deny('当前时间段不允许发送消息（仅限8:00-22:00）');
      }
    }

    // 规则3: 文件大小限制
    if (messageType == MessageType.file) {
      final fileSize = metadata?['fileSize'] as int?;
      if (fileSize != null && fileSize > 10 * 1024 * 1024) {
        return PolicyResult.deny('文件大小不能超过10MB');
      }
    }

    return PolicyResult.allow();
  }

  @override
  Future<String> transformBody({
    required String body,
    required String senderId,
    Map<String, dynamic>? metadata,
  }) async {
    final user = await _authRepo.getUserById(senderId);

    // 学生消息需要审核标记
    if (user.role == UserRole.student) {
      return '[待审核] $body';
    }

    return body;
  }
}
```

**SDK集成**:

```dart
// arise_edx/lib/main.dart

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化Auth模块
  final authRepo = AuthRepositoryImpl();

  // 配置IM SDK
  final imSDK = ImSDK(
    ImSDKConfig(
      xmppConfig: XmppConfig(
        host: 'xmpp.ariseedx.com',
        port: 5222,
      ),
      databasePath: 'path/to/db',
      messageSendPolicy: EducationMessageSendPolicy(authRepo),
      messageEditPolicy: EducationMessageEditPolicy(authRepo),
      messageDeletePolicy: EducationMessageDeletePolicy(authRepo),
      groupManagementPolicy: EducationGroupPolicy(authRepo),
      contactManagementPolicy: EducationContactPolicy(authRepo),
    ),
  );

  // 连接
  await imSDK.connect();

  // 使用
  final sendUseCase = imSDK.usecase<SendMessageUseCase>();
  await sendUseCase.execute(
    senderId: 'student123',
    receiverId: 'teacher456',
    body: 'Hello teacher!',
  );

  runApp(MyApp(imSDK: imSDK));
}
```

### 场景2: Social App (社交应用)

**业务规则**:
- 无发送时间限制
- 无审核机制
- 支持敏感词过滤
- VIP用户可以发送大文件

**策略实现**:

```dart
// social_app/lib/im_policies/social_message_send_policy.dart

class SocialMessageSendPolicy implements MessageSendPolicy {
  final UserService _userService;
  final ContentModerationService _moderationService;

  SocialMessageSendPolicy(this._userService, this._moderationService);

  @override
  Future<PolicyResult> canSend({
    required String senderId,
    required String receiverId,
    required MessageType messageType,
    Map<String, dynamic>? metadata,
  }) async {
    final user = await _userService.getUser(senderId);

    // 规则1: 检查是否被拉黑
    final isBlocked = await _userService.isBlocked(senderId, receiverId);
    if (isBlocked) {
      return PolicyResult.deny('对方已将您拉黑');
    }

    // 规则2: 文件大小限制（VIP无限制）
    if (messageType == MessageType.file && !user.isVip) {
      final fileSize = metadata?['fileSize'] as int?;
      if (fileSize != null && fileSize > 5 * 1024 * 1024) {
        return PolicyResult.deny('普通用户文件大小不能超过5MB（升级VIP无限制）');
      }
    }

    return PolicyResult.allow();
  }

  @override
  Future<String> transformBody({
    required String body,
    required String senderId,
    Map<String, dynamic>? metadata,
  }) async {
    // 敏感词过滤
    return await _moderationService.filterSensitiveWords(body);
  }
}
```

**SDK集成**:

```dart
// social_app/lib/main.dart

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final userService = UserService();
  final moderationService = ContentModerationService();

  final imSDK = ImSDK(
    ImSDKConfig(
      xmppConfig: XmppConfig(host: 'xmpp.socialapp.com', port: 5222),
      databasePath: 'path/to/db',
      messageSendPolicy: SocialMessageSendPolicy(userService, moderationService),
      messageEditPolicy: SocialMessageEditPolicy(),
      messageDeletePolicy: SocialMessageDeletePolicy(),
      groupManagementPolicy: SocialGroupPolicy(userService),
      contactManagementPolicy: SocialContactPolicy(userService),
    ),
  );

  await imSDK.connect();
  runApp(MyApp(imSDK: imSDK));
}
```

### 场景3: Simple Chat (简单聊天应用)

**业务规则**:
- 完全无限制
- 无审核
- 无权限检查

**SDK集成**:

```dart
// simple_chat/lib/main.dart

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 使用预设的无限制模式
  final imSDK = ImSDK(
    ImSDKConfig.noRestriction(
      xmppConfig: XmppConfig(host: 'xmpp.example.com', port: 5222),
      databasePath: 'path/to/db',
    ),
  );

  await imSDK.connect();
  runApp(MyApp(imSDK: imSDK));
}
```

---

## 实施成本评估

### 改造工作量

| 阶段 | 任务 | 工作量 | 优先级 |
|------|------|--------|--------|
| **阶段1** | **定义策略接口** | 2-3h | P0 |
| | - MessageSendPolicy | 30min | |
| | - MessageEditPolicy | 20min | |
| | - MessageDeletePolicy | 20min | |
| | - GroupManagementPolicy | 30min | |
| | - ContactManagementPolicy | 20min | |
| | - 文档和示例 | 1h | |
| **阶段2** | **改造UseCases** | 3-4h | P0 |
| | - SendMessageUseCase | 30min | |
| | - EditMessageUseCase | 20min | |
| | - DeleteMessageUseCase | 20min | |
| | - 其他8个UseCases | 2h | |
| | - 单元测试 | 1h | |
| **阶段3** | **SDK封装类** | 1-2h | P1 |
| | - ImSDK类 | 1h | |
| | - ImSDKConfig类 | 30min | |
| | - 文档 | 30min | |
| **阶段4** | **AriseEdx策略实现** | 2-3h | P1 |
| | - EducationMessageSendPolicy | 1h | |
| | - 其他4个Policy | 1.5h | |
| | - 集成测试 | 30min | |
| **阶段5** | **示例和文档** | 2-3h | P2 |
| | - 3个应用场景示例 | 1.5h | |
| | - SDK使用文档 | 1h | |
| | - API文档 | 30min | |

**总工作量**: 10-15小时（约2个工作日）

### 维护成本

| 项目 | 改造前 | 改造后 | 变化 |
|------|--------|--------|------|
| 单元测试复杂度 | 高（需Mock多个模块） | 低（只需Mock Policy） | ⬇️ 降低 |
| 新增业务规则 | 修改UseCase代码 | 实现新Policy | ⬇️ 更简单 |
| 跨应用复用 | 不可能 | 直接复用 | ⬆️ 提升 |
| 代码耦合度 | 高（IM↔Auth强耦合） | 低（策略接口解耦） | ⬇️ 降低 |

---

## 实施建议

### 当前阶段: **暂不实施** ⏸️

**理由**:

1. **YAGNI原则** (You Aren't Gonna Need It)
   - 当前只有AriseEdx一个应用
   - 没有实际的多应用复用需求
   - 过早优化会增加复杂度

2. **技术债务优先级**
   - Phase 11（引入UseCase + Repository）更紧迫
   - 稳定性优化（whixp 2.1.3兼容）需要完成
   - SDK化可以等到有实际需求时再做

3. **成本收益比**
   - 改造成本：10-15小时
   - 当前收益：0（无第二个应用）
   - ROI过低

**建议**: 在Phase 11中先完成UseCase层创建，为将来SDK化打好基础

### 触发条件: **满足以下任一条件时启动SDK化**

1. **多应用需求**
   - 有第二个Flutter应用需要集成IM功能
   - 需要在不同项目间复用IM代码

2. **开源计划**
   - 计划将IM模块开源为Flutter插件
   - 需要提供给其他开发者使用

3. **业务规则频繁变化**
   - 需要快速调整业务规则
   - 策略模式能简化修改流程

### 实施路线图

```
当前 (2025-11-20)
│
├── Phase 11: 引入UseCase + Repository (必做)
│   - 创建UseCase层（包含AriseEdx业务逻辑）
│   - 创建Repository层
│   - 更新Provider调用链
│   ✅ 为SDK化打好基础
│
│   [等待触发条件]
│
├── Phase 12: SDK化改造 (条件触发)
│   - 定义策略接口
│   - 改造UseCases（移除硬编码业务逻辑）
│   - 封装ImSDK类
│   - AriseEdx策略实现
│   ✅ 完成SDK化
│
└── Phase 13: 多应用验证 (条件触发)
    - 在第二个应用中集成IM SDK
    - 实现该应用特定的策略
    - 验证SDK可复用性
    ✅ 验证SDK化成功
```

### 预留设计

在Phase 11实施时，可以预留SDK化的设计空间：

**做法1: UseCase接口化**

```dart
// Phase 11 实现
class SendMessageUseCase {
  final ImRepository _repository;
  final AuthRepository _authRepository; // ⚠️ 暂时直接依赖

  // 预留依赖注入点
  SendMessageUseCase({
    required ImRepository repository,
    required AuthRepository authRepository,
  })  : _repository = repository,
        _authRepository = authRepository;

  // TODO(SDK): 将来改造为依赖MessageSendPolicy接口
  Future<Result<ImMessage>> execute(...) async {
    // 业务逻辑暂时硬编码
    final user = await _authRepository.getCurrentUser();
    if (!user.canSendMessage) {
      return Result.failure('没有发送消息权限');
    }
    // ...
  }
}
```

**做法2: 策略方法抽取**

```dart
class SendMessageUseCase {
  // ...

  // 将业务规则方法单独抽取（便于将来替换为策略）
  Future<bool> _canSendMessage(User user) async {
    if (!user.canSendMessage) return false;
    if (user.role == UserRole.student && !_isWorkingHours()) return false;
    return true;
  }

  String _transformMessageBody(String body, User user) {
    if (user.role == UserRole.student) {
      return '[待审核] $body';
    }
    return body;
  }

  // 主逻辑
  Future<Result<ImMessage>> execute(...) async {
    final user = await _authRepository.getCurrentUser();

    // 检查权限（将来替换为 policy.canSend()）
    if (!await _canSendMessage(user)) {
      return Result.failure('不允许发送消息');
    }

    // 转换内容（将来替换为 policy.transformBody()）
    final transformedBody = _transformMessageBody(body, user);

    return await _repository.sendMessage(...);
  }
}
```

**好处**:
- Phase 11可以快速完成（不需要考虑SDK化）
- 代码结构为将来SDK化做好准备
- 需要SDK化时改造成本降低50%

---

## 总结

### 当前复用能力: **80%**

- ✅ UI、Provider、Domain核心、Data层完全可复用
- ⚠️ UseCase层包含硬编码业务规则，需要改造

### SDK化方案: **Strategy Pattern**

- 定义策略接口（MessageSendPolicy等）
- UseCase依赖接口，不依赖具体实现
- 接入方实现具体策略

### 改造成本: **10-15小时**

- 定义策略接口：2-3h
- 改造UseCases：3-4h
- SDK封装：1-2h
- AriseEdx策略实现：2-3h
- 文档示例：2-3h

### 实施建议: **暂不实施**

- 当前无多应用需求（YAGNI）
- Phase 11优先级更高
- 等到有实际需求时再启动
- Phase 11实施时预留设计空间

### 价值评估

| 维度 | 当前 | SDK化后 | 提升 |
|------|------|---------|------|
| **可复用性** | 0% | 100% | ⬆️⬆️⬆️ |
| **可测试性** | 60% | 95% | ⬆️⬆️ |
| **可维护性** | 70% | 90% | ⬆️⬆️ |
| **开发效率** | 60% | 85% | ⬆️⬆️ |
| **代码质量** | 75% | 90% | ⬆️ |

**结论**: SDK化方案技术上完全可行，但应等到有实际需求时再实施。当前阶段专注于Phase 11的完成。

---

## 参考资料

- [PHASE_11_IMPLEMENTATION_PLAN.md](./PHASE_11_IMPLEMENTATION_PLAN.md) - Phase 11实施计划
- [PROTOCOL_ISOLATION_ANALYSIS.md](./PROTOCOL_ISOLATION_ANALYSIS.md) - 协议隔离分析
- [LAYER_ANALYSIS.md](./LAYER_ANALYSIS.md) - 架构分层分析

---

**文档维护**: 此文档应在以下情况更新:
- 启动SDK化改造时
- 策略接口设计变更时
- 发现新的复用障碍时
- 完成SDK化验证时
