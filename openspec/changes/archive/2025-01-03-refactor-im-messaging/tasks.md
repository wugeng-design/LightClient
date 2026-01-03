# Tasks: refactor-im-messaging

## Phase 0: 生命周期修复 (Day 0.5)

> 修复高风险的生命周期问题，确保后续开发稳定

### 0.1 ReceiveCoordinator Dispose 保护

- [ ] 0.1.1 添加 `_isDisposed` 标志
  ```dart
  bool _isDisposed = false;
  ```

- [ ] 0.1.2 修改 `ingestMessage()`, `ingestPresence()`, `ingestIq()`
  - 添加 dispose 检查
  - 记录警告日志

- [ ] 0.1.3 修改 `dispose()`
  - 先设置 `_isDisposed = true`
  - 再关闭 StreamController

### 0.2 快速断连重连保护

- [ ] 0.2.1 修改 DataSyncCoordinator.stopSync()
  - 等待 `_backgroundSyncFuture` 完成
  - 添加 5 秒超时

- [ ] 0.2.2 修改 startSync()
  - 检查 stopSync() 是否完成
  - 防止新旧任务并行

### 0.3 失败消息重试时机修复

- [ ] 0.3.1 修改 ImLifecycleCoordinator._retryFailedMessages()
  - 改为检查 `connectionProvider.isConnected`
  - 而非 `_isInitialized`

### 0.4 生命周期管理框架

- [ ] 0.4.1 创建 `lib/core/lifecycle/lifecycle_scope.dart`
  - LifecycleScope 基类
  - 管理 subscriptions, timers, operations

- [ ] 0.4.2 创建 `lib/core/lifecycle/supervised_scope.dart`
  - 继承 LifecycleScope
  - launchSupervised() 失败隔离
  - launchAll() 批量执行

- [ ] 0.4.3 创建 `lib/features/im_v2/core/im_lifecycle_manager.dart`
  - ImLifecycleState 状态机
  - ImLifecycleObserver 观察者接口
  - shutdown() 优雅关闭

- [ ] 0.4.4 创建 `lib/features/im_v2/presentation/providers/lifecycle_providers.dart`
  - imLifecycleManagerProvider
  - messageSendScopeProvider
  - fileUploadScopeProvider
  - mamSyncScopeProvider

### 0.5 单元测试

- [ ] 0.5.1 测试: dispose 后 ingestMessage 不抛异常
- [ ] 0.5.2 测试: 快速断连重连无并行任务
- [ ] 0.5.3 测试: 断连状态不执行消息重试
- [ ] 0.5.4 测试: LifecycleScope.dispose() 取消所有操作
- [ ] 0.5.5 测试: SupervisedScope 一个失败不影响其他
- [ ] 0.5.6 测试: ImLifecycleManager 状态转换和观察者通知

---

## Phase 0.5: 连接可靠性修复 (Day 0.5)

> 修复"僵尸连接"和多设备消息路由问题，这些是快速修复

### 0.6 Presence Priority 修复

- [x] 0.6.1 修改 `xmpp_connection.dart` ✅ 2026-01-02
  - `_sendInitialPresence()` 设置 `priority = 50`（移动端标准优先级）
  ```dart
  final presence = Presence(priority: 50);
  ```

### 0.7 消息缓冲区扩容

- [x] 0.7.1 修改 `_BufferedBroadcastController` ✅ 2026-01-02
  - `_maxBufferSize` 从 100 增加到 1000
  - 避免高并发时丢失事件

### 0.8 Carbons 启用等待

- [~] 0.8.1 修改 `_startSession()` 或 `_enableCarbons()` ⏸️ 暂缓
  - 当前：添加了说明注释，保持非阻塞设计
  - 原因：事件处理器回调不支持 async，无法 await
  - 风险：Carbons 启用通常很快（<100ms），窗口期内收消息概率低

### 0.9 CSI 状态管理

- [ ] 0.9.1 创建 `lib/features/im_v2/data/xmpp/csi_manager.dart`
  - `setActive()` / `setInactive()` 方法
  - 发送 CSI 通知

- [ ] 0.9.2 集成 AppLifecycle 监听
  - 在 ImLifecycleCoordinator 中监听 AppResumed/AppPaused
  - 调用 CsiManager

### 0.10 诊断日志增强

- [ ] 0.10.1 添加消息流转日志
  - whixp_received → coordinator_ingested → persisted
  - 便于排查消息丢失问题

- [ ] 0.10.2 添加连接状态日志
  - Carbons 启用状态
  - Presence 发送内容
  - 心跳状态

---

## Phase 0.6: 多设备感知 (Day 0.5)

> 多设备登录检测和提醒

### 0.11 设备信息解析

- [ ] 0.11.1 创建 `lib/features/im_v2/domain/models/device_info.dart`
  - DeviceInfo 类
  - DeviceType 枚举 (iPhone, Android, Web, Mac, Windows, Unknown)
  - 从 resource 解析设备类型

### 0.12 在线设备查询

- [ ] 0.12.1 创建 `lib/features/im_v2/data/xmpp/multi_device_manager.dart`
  - `getMyOnlineDevices()` 使用 Disco Items 查询
  - `devicesStream` 设备变化流

- [ ] 0.12.2 监听自己其他设备的 Presence
  - 检测新设备登录
  - 检测设备离线

### 0.13 新设备登录提醒

- [ ] 0.13.1 显示通知
  - "您的账号已在 XX 上登录"
  - 可配置是否显示

### 0.14 单元测试

- [ ] 0.14.1 测试: DeviceInfo 从 resource 正确解析
- [ ] 0.14.2 测试: 新设备 Presence 触发通知
- [ ] 0.14.3 测试: 设备离线正确更新列表

---

## Phase 1: 基础设施 (Day 1)

> 创建核心组件，不破坏现有功能

### 1.1 创建 MessageOperationManager

- [ ] 1.1.1 创建 `domain/managers/message_operation_manager.dart`
  - 定义公开接口: edit(), retract(), forward(), delete()
  - 实现权限校验逻辑: _canEdit(), _canRetract()
  - 实现 lastMessage 同步: _syncLastMessage()

- [ ] 1.1.2 创建 `data/senders/xmpp_operation_sender.dart`
  - 封装 XMPP 操作发送: sendEdit(), sendRetract()
  - 统一错误处理

- [ ] 1.1.3 创建 Provider
  ```dart
  final messageOperationManagerProvider = Provider<MessageOperationManager>((ref) {
    return MessageOperationManager(
      messageRepo: ref.watch(messageRepositoryProvider),
      conversationRepo: ref.watch(conversationRepositoryProvider),
      operationSender: ref.watch(xmppOperationSenderProvider),
      eventBus: ref.watch(eventBusProvider),
    );
  });
  ```

### 1.2 扩展 ConversationsDao

- [ ] 1.2.1 添加 `updateLastMessageContent()` 方法
  - 强制更新 body，不检查时间戳
  - 通知 Stream 更新

- [ ] 1.2.2 添加 `clearLastMessage()` 方法
  - 清空 lastMessage 字段

- [ ] 1.2.3 更新 ConversationRepository 接口
  - 添加对应方法

### 1.3 单元测试

- [ ] 1.3.1 MessageOperationManager 测试
  - 测试: 编辑成功更新 lastMessage
  - 测试: 编辑他人消息失败
  - 测试: 超时编辑失败
  - 测试: 撤回更新 lastMessage 为 "[消息已撤回]"
  - 测试: 删除后 lastMessage 回退

---

## Phase 2: 迁移消息操作 (Day 2)

> 将现有操作迁移到 Manager

### 2.1 迁移编辑操作

- [ ] 2.1.1 修改 `message_actions_provider.dart`
  - 使用 MessageOperationManager.editMessage()

- [ ] 2.1.2 废弃 EditMessageUseCase
  - 保留作为 facade，内部调用 Manager

### 2.2 迁移撤回操作

- [ ] 2.2.1 修改撤回调用链
  - 使用 MessageOperationManager.retractMessage()

- [ ] 2.2.2 废弃 RetractMessageUseCase

### 2.3 迁移转发操作

- [ ] 2.3.1 移动 forwardMessage() 到 Manager
  - 从 MessagesProvider 移出
  - 返回转发后的消息 ID

- [ ] 2.3.2 修改 MessagesProvider
  - 调用 Manager 方法

### 2.4 迁移删除操作

- [ ] 2.4.1 修改删除调用链
  - 使用 MessageOperationManager.deleteMessage()

- [ ] 2.4.2 实现删除后 lastMessage 回退逻辑

---

## Phase 3: UI 交互修复 (Day 3)

> 修复用户可感知的问题

### 3.1 引用消息跳转

- [x] 3.1.1 修改 ChatBuildersFactory ✅ 2026-01-02
  - 添加 onReplyTap 参数

- [x] 3.1.2 修改 message_bubble_builders.dart ✅ 2026-01-02
  - 传递 onReplyTap 到 ReplyMessageBubble
  - 添加 MessageLookup 回调查找原消息

- [x] 3.1.3 实现 ChatDetailPage._handleReplyTap() ✅ 2026-01-02
  - 使用 chatController.scrollToMessage()
  - 处理消息不在加载范围的情况（显示提示）

### 3.2 转发后定位

- [x] 3.2.1 修改 forwardSelectedMessages() ✅ 2026-01-02
  - 记录 lastSuccessMessageId

- [x] 3.2.2 修改 _showForwardSuccessSnackBarSafe() ✅ 2026-01-02
  - 传递 scrollToMessageId 参数

- [x] 3.2.3 修改 _navigateToTargetConversation() ✅ 2026-01-02
  - 传入 scrollToMessageId 到 ChatDetailPage

### 3.2.5 转发媒体消息修复 (新增)

- [x] 3.2.5.1 单选转发支持媒体消息 ✅ 2026-01-02
  - 之前只有 TODO 注释，实际未实现
  - 使用 forwardMessage 转发远程媒体
  - 使用 sendMessage 转发纯文本
  - 本地媒体/无效媒体/空消息显示失败提示

- [x] 3.2.5.2 批量转发失败提示优化 ✅ 2026-01-02
  - 细分跳过原因（本地媒体/无效媒体/空消息/API失败）
  - 全部失败时不显示"查看"按钮
  - 根据失败原因显示不同错误提示

### 3.3 权限校验

- [ ] 3.3.1 修改 message_context_menu.dart
  - 检查 isSentByMe
  - 检查时间限制

### 3.4 断开重连保持

- [ ] 3.4.1 修改 chat_message_list_mixin.dart
  - loading 状态保留 valueOrNull
  - error 状态保留 valueOrNull
  - 添加连接状态指示器

---

## Phase 4: 测试验证 (Day 4)

> 确保功能正确

### 4.1 单元测试补充

- [ ] 4.1.1 XmppOperationSender 测试
- [ ] 4.1.2 ConversationsDao 扩展方法测试

### 4.2 集成测试

- [ ] 4.2.1 编辑消息场景
  - 编辑 → 验证 lastMessage 更新
  - 编辑他人消息 → 验证菜单不显示

- [ ] 4.2.2 撤回消息场景
  - 撤回 → 验证 lastMessage 显示 "[消息已撤回]"

- [ ] 4.2.3 转发消息场景
  - 转发 → 点击查看 → 验证定位

- [ ] 4.2.4 删除消息场景
  - 删除最后一条 → 验证 lastMessage 回退

- [ ] 4.2.5 引用消息场景
  - 点击引用 → 验证跳转

- [ ] 4.2.6 断开重连场景
  - 断网 → 验证页面不闪烁
  - 恢复 → 验证继续正常

### 4.3 手动测试清单

- [ ] 4.3.1 发送文本消息
- [ ] 4.3.2 发送图片消息
- [ ] 4.3.3 编辑自己的消息
- [ ] 4.3.4 尝试编辑他人消息（应不可见编辑选项）
- [ ] 4.3.5 撤回自己的消息
- [ ] 4.3.6 转发消息到单聊
- [ ] 4.3.7 转发消息到群聊
- [ ] 4.3.8 点击引用消息跳转
- [ ] 4.3.9 删除消息
- [ ] 4.3.10 断开网络后操作
- [ ] 4.3.11 恢复网络后操作

---

## Phase 5: 清理优化 (Day 5)

> 移除废弃代码，优化性能

### 5.1 清理废弃代码

- [ ] 5.1.1 移除 forwardMessage 从 MessagesProvider
  - 确认所有调用方已迁移

- [ ] 5.1.2 标记废弃 UseCase
  - 添加 @Deprecated 注解
  - 更新文档

### 5.2 代码质量

- [ ] 5.2.1 运行 lint 检查
  ```bash
  flutter analyze lib/features/im_v2/
  ```

- [ ] 5.2.2 检查测试覆盖率
  ```bash
  flutter test --coverage test/features/im_v2/
  ```

### 5.3 文档更新

- [ ] 5.3.1 更新 IM 模块架构文档
- [ ] 5.3.2 更新 API 文档

---

## Dependencies

```
Phase 0 (生命周期修复) ← 最高优先级
    │
    ├──→ Phase 0.5 (连接可靠性) ← 快速修复，可独立
    │
    ├──→ Phase 0.6 (多设备感知) ← 可独立
    │
    └──→ Phase 1 (基础设施)
             │
             ├──→ Phase 2 (迁移操作)
             │        │
             │        └──→ Phase 3 (UI 修复)
             │                 │
             │                 └──→ Phase 4 (测试)
             │                          │
             │                          └──→ Phase 5 (清理)
             │
             └──→ 可并行: 1.3 单元测试

快速修复优先级:
┌────────────────────────────────────────────────────────┐
│ P0 (立即): Presence priority + 缓冲区扩容 (2行代码)    │
│ P1 (尽快): Carbons await + 诊断日志                    │
│ P2 (计划): CSI 集成 + 多设备感知                       │
└────────────────────────────────────────────────────────┘
```

---

## Validation Criteria

- [ ] `flutter test test/features/im_v2/` 全部通过
- [ ] `flutter analyze lib/features/im_v2/` 无警告
- [ ] 手动测试清单 4.3 全部通过
- [x] 编辑/撤回/删除后 lastMessage 立即更新 ✅ 2026-01-02
- [x] 点击引用消息可跳转 ✅ 2026-01-02
- [x] 转发后"查看"可定位 ✅ 2026-01-02
- [x] 转发媒体消息正常工作 ✅ 2026-01-02 (新增)
- [ ] 无法编辑他人消息
- [ ] 断开重连页面不闪烁

---

## Rollback Plan

如果出现严重问题：

1. 恢复原 UseCase 调用（不通过 Manager）
2. 移除 MessageOperationManager Provider
3. 保留 ConversationsDao 扩展方法（无害）

---

## Estimated Effort

| Phase | 工作量 | 说明 |
|-------|--------|------|
| Phase 0 | 1.5 天 | 生命周期修复 + 框架搭建（高优先级） |
| Phase 0.5 | 0.5 天 | 连接可靠性快速修复（P0/P1 可 1 小时内完成） |
| Phase 0.6 | 0.5 天 | 多设备感知功能 |
| Phase 1 | 1 天 | 创建核心组件 |
| Phase 2 | 1 天 | 迁移操作 |
| Phase 3 | 1 天 | UI 修复 |
| Phase 4 | 1 天 | 测试验证 |
| Phase 5 | 0.5 天 | 清理优化 |
| **总计** | **7 天** | |

### 快速修复（可立即执行）

| 修复项 | 代码量 | 风险 |
|--------|--------|------|
| Presence priority = 20 | 1 行 | 极低 |
| 缓冲区 100 → 1000 | 1 行 | 极低 |
| await Carbons.enableSafe() | 5 行 | 低 |
| 诊断日志 | 20 行 | 无 |
