# IM 模块架构重构 - 任务清单

> 更新: 2025-12-26
> 范围: 纯前端
> Deadline: 2025-01-15 (21 天)

---

## 重构目标

**一期 (本次)**: 技术重构 - 拆分 Coordinator，创建 UseCase 层
**二期 (待讨论)**: 业务 API 集成 - 会话/群成员/群管理 由业务层提供

```
一期完成后的架构:
┌─────────────────────────────────────────────────────────┐
│  Provider 层                                             │
│     ↓                                                    │
│  UseCase 层 (新增)                                        │
│     ↓                                                    │
│  ┌─────────────────────────────────────────────────┐    │
│  │ DataSource 接口 (新增)                            │    │
│  │   ├─ XmppDataSource (当前实现)                   │    │
│  │   └─ BusinessDataSource (二期实现)  ← 预留接口    │    │
│  └─────────────────────────────────────────────────┘    │
│     ↓                                                    │
│  Repository → XMPP/Database                              │
└─────────────────────────────────────────────────────────┘
```

---

## 详细计划文档

| 文档 | 用途 | 阅读时间 |
|------|------|---------|
| `im-module-comprehensive-refactoring.md` | 总体方案、32个UseCase清单 | 30分钟 |
| `im-refactoring-parallel-plan.md` | 双人并行策略 | 20分钟 |
| `im-refactoring-task-board.md` | 每日任务清单 | 每天5分钟 |

---

## Phase 1: 基础设施 (Day 1-2) ✅ 已完成

### 1.1 设计 Result<T> 接口 ✅
- [x] 创建 `lib/features/im_v2/domain/core/result.dart`
- [x] 实现 `Result<T>` sealed class (Success/Failure)
- [x] 实现常用扩展方法: `map`, `mapError`, `fold`, `getOrElse`

**验收标准**:
```dart
// 支持以下用法:
final result = await useCase.execute(params);
result.fold(
  onSuccess: (data) => print(data),
  onFailure: (error) => print(error),
);
final value = result.getOrElse(defaultValue);
final mapped = result.map((data) => data.toString());
```

### 1.2 编写 Result<T> 单元测试 ✅
- [x] 创建 `test/features/im_v2/unit/domain/core/result_test.dart`
- [x] 测试 Success 状态
- [x] 测试 Failure 状态
- [x] 测试 map/fold/getOrElse 方法
- [x] 覆盖率 100% (41 tests)

**验收标准**: `flutter test test/features/im_v2/unit/domain/core/result_test.dart` 全部通过 ✅

### 1.3 创建 UseCase 基类模板 ✅
- [x] 创建 `lib/features/im_v2/domain/core/use_case.dart`
- [x] 定义 `UseCase<Params, T>` 抽象类
- [x] 定义 `NoParams` 类（无参数场景）
- [x] 额外: `StreamUseCase`, `SyncUseCase`, `ValidatedUseCase` (16 tests)

**验收标准**:
```dart
// UseCase 基类定义
abstract class UseCase<Params, T> {
  Future<Result<T>> execute(Params params);
}

// 无参数 UseCase 示例
class GetConnectionStatusUseCase extends UseCase<NoParams, ConnectionStatus> {
  @override
  Future<Result<ConnectionStatus>> execute(NoParams params) async { ... }
}
```

### 1.4 CI/CD 配置 (可选，非阻塞)
- [ ] 配置 GitHub Actions
- [ ] 集成覆盖率门禁 (>90%)

---

## Phase 2: 会话管理 UseCase (Day 3-9)

### 2.1 PinConversationUseCase ✅
- [x] 创建 `lib/features/im_v2/domain/usecases/conversation/pin_conversation_use_case.dart`
- [x] 实现 PinConversationUseCase（幂等操作）
- [x] 实现 UnpinConversationUseCase（幂等操作）
- [x] 实现 TogglePinConversationUseCase（返回新状态）
- [x] 编写单元测试 (10 tests)

**输入**: `PinConversationParams(roomBareJid: String)`
**输出**: `Result<void>` / `Result<bool>`
**验收**: 置顶后会话列表排序正确 ✅

### 2.2 UnpinConversationUseCase ✅
- [x] 与 Pin 共用文件和测试

### 2.3 ToggleMuteConversationUseCase ✅
- [x] 创建 `toggle_mute_conversation_use_case.dart`
- [x] 实现 ToggleMuteConversationUseCase
- [x] 实现 MuteConversationUseCase（便捷版）
- [x] 实现 UnmuteConversationUseCase（便捷版）
- [x] 编写单元测试 (13 tests)

**输入**: `ToggleMuteParams(roomBareJid: String, muted: bool)`
**输出**: `Result<void>`
**验收**: 免打扰状态正确切换 ✅

### 2.4 HandleNewMessageInConversationUseCase ✅
- [x] 创建 `handle_new_message_use_case.dart`
- [x] 提取 `ReceiveCoordinator` 中的会话更新逻辑:
  - 更新 lastMessage
  - 更新 unreadCount
  - 触发会话列表重排序
- [x] 编写单元测试（多场景, 15 tests）

**输入**: `NewMessageParams(message: ImMessage, conversation: Conversation)`
**输出**: `Result<Conversation>` (更新后的会话)
**验收**: 新消息到达后会话列表正确更新 ✅

### 2.5 MarkConversationAsReadUseCase ✅
- [x] 创建对应文件
- [x] 处理 XMPP 已读回执发送
- [x] 编写单元测试 (12 tests)

### 2.6 DeleteConversationUseCase ✅
- [x] 创建对应文件
- [x] 编写单元测试 (8 tests)

**验收**: 删除后会话从列表消失，消息可选保留 ✅

---

## Phase 3: 媒体上传 UseCase (Day 3-16) ✅

### 3.1 ValidateMediaFileUseCase ✅
- [x] 创建 `lib/features/im_v2/domain/usecases/media/validate_media_use_case.dart`
- [x] 从 `MediaMessageSender.validateImage()` 提取逻辑
- [x] 支持图片/视频/文件类型校验
- [x] 编写单元测试 (18 tests)

**输入**: `ValidateMediaParams(file: File, mediaType: MediaType)`
**输出**: `Result<ValidatedMedia>` 包含文件信息
**验收**: 超大文件/不支持格式返回 Failure ✅

### 3.2 CompressImageUseCase ✅
- [x] 创建 `compress_image_use_case.dart`
- [x] 从 `ImageProcessor.compress()` 提取逻辑
- [x] 支持压缩质量配置
- [x] 编写单元测试 (15 tests)

**输入**: `CompressImageParams(file: File, quality: int, maxWidth: int)`
**输出**: `Result<File>` 压缩后的文件
**验收**: 压缩后文件大小减小，质量可接受 ✅

### 3.3 GenerateThumbnailUseCase ✅
- [x] 创建 `generate_thumbnail_use_case.dart` (合并到 compress_image_use_case.dart)
- [x] 支持图片和视频缩略图
- [x] 编写单元测试 (含在压缩测试中)

**输入**: `ThumbnailParams(file: File, size: Size)`
**输出**: `Result<File>` 缩略图文件
**验收**: 缩略图尺寸正确 ✅

### 3.4 UploadMediaWithRetryUseCase ✅
- [x] 创建 `upload_media_use_case.dart`
- [x] 从 `MediaUploadQueue` 提取上传逻辑
- [x] 实现重试机制 (指数退避)
- [x] 支持进度回调
- [x] 编写单元测试 (20 tests)

**输入**: `UploadMediaParams(file: File, onProgress: Function)`
**输出**: `Result<UploadResult>` 包含 URL
**验收**:
- 上传成功返回 URL ✅
- 网络失败自动重试 (最多3次) ✅
- 进度回调正确触发 ✅

### 3.5 RetryFailedUploadUseCase ✅
- [x] 创建 `retry_failed_upload_use_case.dart` (合并到 upload_media_use_case.dart)
- [x] 从队列中获取失败任务重试
- [x] 编写单元测试 (含在上传测试中)

**输入**: `RetryUploadParams(taskId: String)`
**输出**: `Result<UploadResult>`
**验收**: 失败任务可以手动重试 ✅

### 3.6 CancelUploadUseCase ✅
- [x] 创建 `cancel_upload_use_case.dart` (合并到 upload_media_use_case.dart)
- [x] 取消进行中的上传任务
- [x] 编写单元测试 (含在上传测试中)

**输入**: `CancelUploadParams(taskId: String)`
**输出**: `Result<void>`
**验收**: 取消后任务停止，资源释放 ✅

---

## Phase 4: Provider 重构 (Day 10-16) ✅ 已完成

### 4.1 Adapters 桥接层 ✅
- [x] 创建 `lib/features/im_v2/data/adapters/` 目录
- [x] MediaValidatorAdapter: MediaValidationService ← MediaValidator
- [x] ImageProcessorAdapter: ImageProcessingService ← ImageProcessor
- [x] MediaUploadQueueAdapter: MediaUploadService ← MediaUploadQueue
- [x] 编写单元测试 (25 tests)

### 4.2 Media UseCase Providers ✅
- [x] 创建 `media_usecase_providers.dart`
- [x] Service providers 封装 Adapters
- [x] UseCase providers 依赖 Service providers
- [x] 更新 `usecase_providers.dart` 导出

### 4.3 测试修复 ✅
- [x] 修复 12 个预先存在的测试失败
  - roomJid → roomBareJid (2 tests)
  - isOnline 逻辑基于 type 字段 (4 tests)
  - ContactsDao → ImRosterDao (1 test)
  - Processor 行为变更 (5 tests)
- [x] 所有 682 个测试通过

### 4.4 Provider 瘦身 ✅
- [x] 创建 `conversation_usecase_providers.dart` - UseCase 依赖注入
- [x] 重构 `ConversationOperations` - 使用 UseCase 替代直接 Repository 调用
  - togglePin → TogglePinConversationUseCase (需 PinConversationParams)
  - delete → DeleteConversationUseCase (接受 String)
  - setMuted → MuteConversationUseCase / UnmuteConversationUseCase (接受 String)
  - resetUnreadCount → MarkConversationAsReadUseCase (接受 String)
  - saveDraft/clearDraft → 保留直接调用 Repository（草稿非核心业务）
- [x] 分析 `upload_providers.dart` - 确认架构已合理
  - UploadTasksNotifier: 状态管理（适合 StateNotifier）
  - 业务逻辑已下沉到 Data 层 Service:
    - MediaValidator, MediaUploader, MediaUploadQueue, MediaMessageSender
  - 文件上传属于基础设施层，Service 模式比 UseCase 更合适
- [ ] 集成测试（待 Phase 7）

---

## Phase 5: 连接 & 通知 UseCase (Day 17-21)

### 连接管理
- [ ] CheckConnectionStatusUseCase
- [ ] ReconnectUseCase
- [ ] HandleNetworkChangeUseCase
- [ ] HandleAppLifecycleUseCase

### 通知管理
- [ ] ShowLocalNotificationUseCase
- [ ] HandlePushNotificationUseCase
- [ ] UpdateBadgeCountUseCase
- [ ] ToggleNotificationSettingUseCase

---

## Phase 6: Deadline 后 (后续9周)

### 同步管理 (8个)
- [ ] TriggerManualSyncUseCase
- [ ] CheckSyncStatusUseCase
- [ ] RequestConversationHistoryUseCase
- [ ] TriggerMamGapDetectionUseCase ⭐
- [ ] CreateMamSyncTaskUseCase
- [ ] ResumeMamSyncTaskUseCase
- [ ] CancelMamSyncTaskUseCase
- [ ] SyncRosterUseCase

### 用户信息 (4个)
- [ ] GetUserProfileUseCase
- [ ] UpdateUserProfileUseCase
- [ ] GetUserPresenceUseCase
- [ ] SearchUsersUseCase

---

## 验收标准

| 指标 | 目标 |
|------|------|
| 测试覆盖率 | >90% |
| Coordinator 代码量 | ↓50% |
| 开发效率 | ↑30% |
| Bug 率 | ↓40% |

---

## Dependencies (非我方任务)

无外部依赖

---

## Phase 7: 测试覆盖 (必须完成才能归档)

> **重要**: 此 Change 归档前必须完成所有测试任务，确保重构未引入Bug且覆盖率达标。

### 7.1 单元测试 - UseCase 层

- [ ] 7.1.1 测试 Result<T> 类型
  - File: `test/features/im_v2/unit/domain/result_test.dart`
  - Coverage: Success/Failure 状态、数据转换、错误处理

- [ ] 7.1.2 测试会话管理 UseCase
  - File: `test/features/im_v2/unit/domain/usecases/conversation_usecases_test.dart`
  - Coverage:
    - PinConversationUseCase - 置顶逻辑
    - ToggleMuteConversationUseCase - 免打扰逻辑
    - HandleNewMessageInConversationUseCase - 新消息处理
    - MarkConversationAsReadUseCase - 已读标记
    - DeleteConversationUseCase - 删除会话

- [ ] 7.1.3 测试媒体上传 UseCase
  - File: `test/features/im_v2/unit/domain/usecases/media_upload_usecases_test.dart`
  - Coverage:
    - ValidateMediaFileUseCase - 文件验证 (大小、格式)
    - CompressImageUseCase - 图片压缩
    - UploadMediaWithRetryUseCase - 上传重试逻辑
    - CancelUploadUseCase - 取消上传

- [ ] 7.1.4 测试连接管理 UseCase
  - File: `test/features/im_v2/unit/domain/usecases/connection_usecases_test.dart`
  - Coverage:
    - CheckConnectionStatusUseCase - 连接状态检查
    - ReconnectUseCase - 重连逻辑
    - HandleNetworkChangeUseCase - 网络变化处理
    - HandleAppLifecycleUseCase - 应用生命周期

### 7.2 集成测试 - 完整流程

- [ ] 7.2.1 测试消息接收完整流程
  - File: `test/features/im_v2/integration/message_receive_flow_test.dart`
  - Flow: XMPP Stanza → Processor → UseCase → Repository → Database → Provider
  - Coverage: 文本消息、图片消息、群聊消息

- [ ] 7.2.2 测试消息发送完整流程
  - File: `test/features/im_v2/integration/message_send_flow_test.dart`
  - Flow: UI → UseCase → Repository → XMPP → 状态更新 → 重试
  - Coverage: 正常发送、网络失败重试、取消发送

- [ ] 7.2.3 测试媒体上传完整流程
  - File: `test/features/im_v2/integration/media_upload_flow_test.dart`
  - Flow: 文件选择 → 验证 → 压缩 → 上传 → 发送消息
  - Coverage: 图片上传、文件上传、上传失败重试

### 7.3 Provider 测试 - 状态管理

- [ ] 7.3.1 测试重构后的 ConversationProvider
  - File: `test/features/im_v2/unit/presentation/providers/conversation_provider_test.dart`
  - Coverage:
    - 会话列表加载
    - 会话置顶/取消置顶
    - 会话免打扰切换
    - 未读数更新
    - 新消息到达后排序

- [ ] 7.3.2 测试重构后的 UploadProvider
  - File: `test/features/im_v2/unit/presentation/providers/upload_provider_test.dart`
  - Coverage:
    - 上传任务创建
    - 上传进度更新
    - 上传成功/失败处理
    - 取消上传

### 7.4 回归测试 - 确保未破坏现有功能

- [ ] 7.4.1 运行现有 IM 单元测试
  - Run: `flutter test test/features/im_v2/unit/`
  - Expected: 所有现有测试通过
  - Note: 如有失败，检查是否因重构导致

- [ ] 7.4.2 手工测试关键场景
  - 参考: `docs/testing/IM_MANUAL_TEST.md`
  - Scenarios:
    - 发送/接收文本消息
    - 发送/接收图片消息
    - 群聊消息
    - 在线状态显示
    - 断网重连后消息补发

### 7.5 覆盖率验证 - 达标检查

- [ ] 7.5.1 生成 IM 模块覆盖率报告
  - Run: `flutter test --coverage test/features/im_v2/`
  - Generate: `genhtml coverage/lcov.info -o coverage/html`
  - Open: `coverage/html/index.html`

- [ ] 7.5.2 验证覆盖率达标
  - **Domain 层** (UseCase): ≥ 90% (验收标准要求)
  - **Data 层** (Repository): ≥ 85%
  - **Presentation 层** (Provider): ≥ 70%
  - **整体 IM 模块**: ≥ 80%

- [ ] 7.5.3 识别未覆盖代码
  - Review: 覆盖率报告中的红色区域
  - Action: 补充缺失的测试或标记为不可测试 (注释说明原因)

### 7.6 Golden 测试 - 视觉回归测试

- [ ] 7.6.1 生成 Golden 基准图片
  - File: `test/ui/goldens/message_bubble_golden_test.dart`
  - Run: `flutter test --update-goldens test/ui/goldens/`
  - Note: 当前已 @Skip，需生成基准图片后移除 Skip 注解
  - Reason: 缺少 .png 基准图片，2025-12-26 临时跳过

### 7.7 性能测试 - 确保重构未降低性能

- [ ] 7.7.1 测试消息列表滚动性能
  - Scenario: 10,000条消息快速滚动
  - Measure: 帧率 (应 > 55 FPS)
  - Tool: Flutter DevTools Timeline

- [ ] 7.7.2 测试会话列表加载性能
  - Scenario: 1,000个会话列表加载
  - Measure: 加载时间 (应 < 500ms)

- [ ] 7.7.3 测试内存占用
  - Scenario: 长时间运行 (1小时)
  - Measure: 内存占用 (应 < 100MB)
  - Tool: Flutter DevTools Memory

---

## 测试任务进度

**测试任务总数**: 18 个
**已完成**: 0 个
**阻塞**: 需要 `add-test-infrastructure` Change 先完成

**预计测试工时**: 40 人时 (约5个工作日)

---

## 归档前检查清单

在执行 `openspec archive im-refactoring` 前，必须满足：

- [ ] ✅ 所有功能任务 (Phase 1-6) 已完成
- [ ] ✅ 所有测试任务 (Phase 7) 已完成
- [ ] ✅ IM 模块覆盖率 ≥ 80%
- [ ] ✅ 所有单元测试通过
- [ ] ✅ 手工回归测试通过
- [ ] ✅ 性能指标符合要求
- [ ] ✅ 无 @skip 或 @ignore 的测试（除非有合理说明）

**注意**: 测试不达标则不能归档，必须继续补充测试直到达标。

---

## Phase 8: 业务 API 集成 (二期)

> **状态**: ✅ 方案已确认
> **方案**: ejabberd Admin API 透传
> **依赖**: 一期完成 + 服务器团队配置 ejabberd Admin API 权限
> **预计时间**: 2-3 周

### 8.1 确定的技术方案

```
┌──────────────────────────────────────────────────────────────┐
│                  ejabberd Admin API 透传方案                   │
├──────────────────────────────────────────────────────────────┤
│                                                               │
│  Flutter App          业务服务器              ejabberd        │
│  ┌─────────┐         ┌─────────┐            ┌─────────┐      │
│  │ UseCase │  HTTP   │ 业务校验 │    HTTP    │ Admin   │      │
│  │ 参数    │────────→│ 审计日志 │───────────→│ API     │      │
│  │ 透传    │         │ 参数透传 │            │         │      │
│  └─────────┘         └─────────┘            └─────────┘      │
│                                                               │
└──────────────────────────────────────────────────────────────┘
```

**核心优势**:
- 参数格式与 ejabberd API 一致，几乎透传
- 业务服务器无需 XMPP 连接，只做 HTTP 代理
- 无需创建 XMPP Admin 账号

### 8.2 功能支持情况

| 功能 | ejabberd API | 支持程度 |
|------|-------------|---------|
| 群创建/销毁 | `create_room` / `destroy_room` | ✅ 直接透传 |
| 群成员列表 | `get_room_affiliations` | ✅ 直接透传 |
| 用户的群列表 | `get_user_rooms` | ✅ 直接透传 |
| 设置管理员 | `set_room_affiliation` | ✅ 直接透传 |
| 踢人/拉人/封禁 | `set_room_affiliation` | ✅ 直接透传 |
| 禁言 | `send_stanza` + role 变更 | ⚠️ 需构造 XML |
| 管理员撤回消息 | `send_stanza` + XEP-0424 | ⚠️ 需构造 XML |

### 8.3 二期任务清单

#### 8.3.1 客户端 - DataSource 抽象
- [ ] 定义 `GroupAdminDataSource` 接口
- [ ] 定义 `ConversationDataSource` 接口
- [ ] 实现 `XmppGroupAdminDataSource`（一期兼容）
- [ ] 实现 `BusinessGroupAdminDataSource`（二期）
- [ ] 实现 `BusinessConversationDataSource`（二期）

#### 8.3.2 客户端 - UseCase 改造
- [ ] `SetAffiliationUseCase` 支持数据源切换
- [ ] `GetGroupMembersUseCase` 支持数据源切换
- [ ] `SyncConversationsUseCase` 支持数据源切换
- [ ] 添加 `MucJidHelper.split()` 工具函数

#### 8.3.3 服务器 - 需要配合（非我方任务）
- [ ] 配置 ejabberd Admin API 访问权限
- [ ] 实现业务 API 端点（透传到 ejabberd）
- [ ] 添加业务权限校验逻辑
- [ ] 禁言功能封装（如需要）
- [ ] 消息撤回功能封装（如需要）

#### 8.3.4 数据模型扩展
- [ ] `GroupMember` 增加 `businessRole` 字段
- [ ] `Conversation` 增加 `businessMeta` 字段
- [ ] 数据库迁移脚本

### 8.4 待与服务器团队确认

- [ ] ejabberd Admin API 访问权限配置
- [ ] API 路径规范（/api/im/...）
- [ ] 认证方式（Bearer Token）
- [ ] 错误码定义
- [ ] 禁言功能是否需要
- [ ] 消息撤回功能是否需要

### 8.5 参考文档

| 文档 | 用途 |
|------|------|
| `analysis-08-hybrid-architecture.md` | 混合架构设计 |
| `analysis-09-phase2-api-design.md` | **二期 API 数据格式设计（已确认）** |
| [ejabberd Admin API](https://docs.ejabberd.im/developer/ejabberd-api/admin-api/) | 官方文档 |
