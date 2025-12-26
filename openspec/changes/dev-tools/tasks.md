# 调试开发工具 - 前端任务

> 更新: 2025-12-26
> 范围: 纯前端

---

## 设计概要

### 两个追踪维度

| 维度 | 追踪器 | 位置 | 关注点 |
|------|--------|------|--------|
| **数据诞生** | `MessageJourney` | Coordinator | 类型、来源、处理过程 |
| **数据使用** | `ActionLog` | Actions 类 | Action、发起者、结果 |

### 三个调试维度

| 维度 | 工具 | 触发方式 | 关注点 |
|------|------|----------|--------|
| **数据诞生** | `MessageJourney` | 自动 | 处理流程、异常追踪 |
| **数据使用** | `ActionLog` | 自动 | Action 操作记录 |
| **数据检查** | `DebugInspector` | 长按 | 运行时对象状态 |

### 核心理念

- **接收链路**：未知信息 → 解析 → 处理 → 变成数据（Journey 追踪）
- **使用链路**：数据只是被操作的对象，Action 才是主角（ActionLog 追踪）
- **检查链路**：长按 UI 元素 → 显示对象完整状态（Inspector 检查）
- **正常时静默**：只在异常或需要时输出日志
- **Debug 隔离**：调试信息不污染正常 UI 数据流

---

## Phase 1: 日志基础设施 (P2)

### 1.1 ImLogTags 常量类
- [ ] 创建 `lib/features/im_v2/core/im_log_tags.dart`
  - 连接层: XMPP, Connection, Heartbeat, Auth
  - 消息层: Message, Parser, MAM, Carbons
  - 会话层: Conversation, Roster, Presence
  - 群组层: MUC, Room
  - 基础设施: DB, Lifecycle, Perf, Stream

### 1.2 ImLogConfig 日志级别控制
- [ ] 创建 `lib/features/im_v2/core/im_log_config.dart`
  - 添加 `verbose` 级别（正常时静默）
  - `setMinLevel()` - 运行时调整最低输出级别
  - `setTagLevel()` - 按 Tag 单独设置级别
  - `enableVerbose()` / `disableVerbose()`

---

## Phase 2: Journey 追踪器 - 数据诞生链路 (P2)

### 2.1 MessageJourney 实现
- [ ] 创建 `lib/features/im_v2/core/message_journey.dart`
  - 记录：类型、来源(from)、去向(to/conversation)、每一步耗时
  - `step(action, {data})` - 记录步骤（内存中，静默）
  - `arrive()` - 正常完成（静默，不输出）
  - `crash(error, stack)` - 异常时输出完整旅程日志

### 2.2 集成到 Coordinator
- [ ] 集成到 `ReceiveCoordinator._processStanza()`
  - 包装整个处理流程
  - 关键步骤：解析 → 处理 → 入库 → 发送事件
- [ ] 集成到 `SendCoordinator`（发送链路）
  - 关键步骤：构建消息 → 入库 → 序列化 → 发送 XMPP

---

## Phase 3: ActionLog - 数据使用链路 (P2)

### 3.1 ActionLog 实现
- [ ] 创建 `lib/features/im_v2/core/action_log.dart`
  - `ActionType` 枚举: show, load, search, send, update, delete, retry, retract
  - `ActionLog.start(action, target, {source})` - 开始操作
  - `ActionLog.end(action, target, {result, error})` - 结束操作
  - 格式: `[Action] source → action(target) → result`

### 3.2 集成到 Actions 类
- [ ] `MessageActions`: send, delete, resend, retract, markAsRead, search
- [ ] `BookmarkActions`: add, remove, update
- [ ] `SubscriptionActions`: subscribe, unsubscribe, approve
- [ ] `GroupInvitationActions`: invite, accept, reject
- [ ] `DeviceManagementActions`: revoke

---

## Phase 4: Log 过滤工具 (P2)

### 4.1 ImLogFilter
- [ ] 创建 `lib/features/im_v2/core/im_log_filter.dart`
  - 按 Tag 过滤
  - 按级别过滤
  - 按时间范围过滤
  - 关键词搜索
  - 按 messageId/conversationId 过滤

### 4.2 集成过滤器
- [ ] 修改 `ImFileLogger` 支持运行时过滤
- [ ] 添加 `filterFromFile()` 从历史日志过滤

---

## Phase 5: IM 日志查看界面 (P2)

> 现状分析：
> - ImFileLogger 写入 `logs/im/` 但无查看 UI
> - TalkerScreen 只显示全局 Talker 日志
> - debug_event_log 显示内存事件，非持久化日志

### 5.1 ImFileLogReader 日志读取器
- [ ] 创建 `lib/features/im_v2/core/im_file_log_reader.dart`
  - 读取 `logs/im/` 目录下的日志文件
  - 解析日志格式（时间戳、级别、Tag、内容）
  - 支持按日期选择文件
  - 流式加载（避免大文件阻塞 UI）
  - 支持 ImLogFilter 过滤

### 5.2 IM 日志 Tab
- [ ] 创建 `lib/features/im_v2/presentation/pages/debug/im_log_screen.dart`
  - 日期选择器（切换日志文件）
  - Tag 快捷过滤按钮（XMPP/MAM/Heartbeat 等）
  - messageId/conversationId 搜索框
  - 级别过滤切换
  - 虚拟列表（性能优化）

### 5.3 集成入口
- [ ] 修改 `debug_floating_button.dart` - 添加 IM 日志入口
- [ ] 修改 `shake_debug_wrapper.dart` - 同步更新
- [ ] 考虑：是否合并到 TalkerScreen 作为 Tab，还是独立页面

---

## Phase 6: Debug Inspector - 数据检查器 (P2)

> 长按 UI 元素显示对象完整状态，不污染正常 UI 数据流

### 6.1 Debuggable 协议
- [ ] 创建 `lib/shared/debug/debuggable.dart`
  - `Debuggable` mixin: `debugInfo`, `debugTitle`
  - `DebugConfig.inspectorEnabled` 全局开关
  - 条件编译：Release 模式不包含调试代码

### 6.2 DebugInspectable 包装器
- [ ] 创建 `lib/shared/debug/debug_inspectable.dart`
  - 检测长按手势
  - `data`: 当前对象（实现 Debuggable）
  - `parent`: 上级对象回调（懒加载）
  - Debug 模式才生效，Release 模式直接返回 child

### 6.3 DebugInfoSheet 展示组件
- [ ] 创建 `lib/shared/debug/debug_info_sheet.dart`
  - 层级展示（当前对象 → 上级对象）
  - 可展开/折叠
  - 复制全部到剪贴板
  - 跳转到相关日志（如果有 messageId）

### 6.4 IM 模块集成
- [ ] `Conversation` 实现 `Debuggable`
- [ ] `Message` 实现 `Debuggable`
- [ ] `ConversationTile` 包装 `DebugInspectable`
- [ ] `MessageBubble` 包装 `DebugInspectable`
- [ ] `ContactTile` 包装 `DebugInspectable`

---

## Phase 7: Claude Skill (P2)

- [ ] 创建 `../.claude/skills/im-debugger/SKILL.md`
  - IM 日志分析流程
  - 连接问题诊断清单
  - 消息丢失定位步骤
  - MAM 同步状态检查
  - Debug Inspector 使用指南

---

## Phase 8: 文档

- [ ] 创建 `docs/knowledge/guides/IM_DEBUG_GUIDE.md`
  - Tag 使用规范
  - Journey 使用示例
  - ActionLog 使用示例
  - Debug Inspector 使用示例
  - 过滤工具使用
  - 常见问题诊断流程

---

## Dependencies (非我方任务)

无外部依赖

---

## 测试覆盖

### 单元测试
- [ ] `test/features/im_v2/core/message_journey_test.dart`
  - step/arrive/crash 行为
  - 日志格式验证
- [ ] `test/features/im_v2/core/action_log_test.dart`
  - start/end 配对
  - 日志格式验证
- [ ] `test/features/im_v2/core/im_log_filter_test.dart`
  - 各种过滤条件
- [ ] `test/shared/debug/debug_inspectable_test.dart`
  - 长按触发
  - Debug 模式开关
  - 层级数据收集

### 集成测试
- [ ] Journey 集成到 ReceiveCoordinator 后的完整流程
- [ ] ActionLog 集成到 MessageActions 后的操作记录

### 手工测试
- [ ] 正常消息收发 - 验证静默（无日志输出）
- [ ] 制造异常 - 验证 Journey 完整输出
- [ ] TalkerScreen IM Tab - 过滤功能可用
- [ ] Debug Inspector - 长按会话/消息显示详情

---

## 归档前检查

- [ ] 所有功能任务已完成
- [ ] 测试任务已完成
- [ ] 文档已更新
- [ ] CI 测试通过
