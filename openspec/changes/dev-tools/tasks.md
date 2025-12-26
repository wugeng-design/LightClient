# 调试开发工具 - 前端任务

> 更新: 2025-12-26
> 范围: 纯前端
> 方案: 基于现有库简化实现

---

## 设计概要

### 技术选型

| 需求 | 方案 | 库 |
|------|------|-----|
| 状态追踪 | Riverpod 状态时间线 | `enterprise_state_inspector` |
| Debug 面板 | 2指长按/ALT+F12 触发 | `flutter_debug_overlay` |
| 日志系统 | 扩展现有 Talker | `talker_flutter` (已有) |
| 消息链路追踪 | 自己实现 | `MessageJourney` |

### 三个调试维度

| 维度 | 工具 | 来源 | 触发方式 |
|------|------|------|----------|
| **状态追踪** | `enterprise_state_inspector` | 第三方 | 浮动按钮 |
| **Debug 面板** | `flutter_debug_overlay` | 第三方 | 2指长按 |
| **消息链路** | `MessageJourney` | 自己写 | 异常时输出 |

### 核心理念

- **复用优先**：优先使用成熟的第三方库
- **扩展而非重写**：在现有 Talker 基础上扩展
- **最小实现**：只自己写 IM 专用的 MessageJourney

---

## Phase 1: 集成 enterprise_state_inspector (2h)

> Riverpod 状态自动追踪，时间线 + Diff 可视化

### 1.1 添加依赖
- [ ] `pubspec.yaml` 添加 `enterprise_state_inspector`

### 1.2 集成 Observer
- [ ] 修改 `lib/app/app.dart` 或 ProviderScope 位置
  ```dart
  ProviderScope(
    observers: [StateInspectorRiverpodObserver()],
    child: MyApp(),
  )
  ```

### 1.3 添加 Overlay
- [ ] 在 MaterialApp.builder 中添加 StateInspectorOverlay
- [ ] 配置仅 Debug 模式显示

### 1.4 验证
- [ ] 运行 App，点击浮动按钮查看状态时间线
- [ ] 验证 Provider 状态变化被记录

---

## Phase 2: 集成 flutter_debug_overlay (2h)

> Debug 面板：日志查看 + HTTP 检查 + 自定义面板

### 2.1 添加依赖
- [ ] `pubspec.yaml` 添加 `flutter_debug_overlay`

### 2.2 基础集成
- [ ] 修改 MaterialApp.builder
  ```dart
  MaterialApp(
    builder: DebugOverlay.builder(
      logBucket: logBucket,
      httpBucket: httpBucket,
    ),
  )
  ```

### 2.3 连接现有日志系统
- [ ] 创建 Talker → LogBucket 适配器
- [ ] 将现有 Talker 日志桥接到 DebugOverlay

### 2.4 添加 IM 自定义面板（可选）
- [ ] 创建 `ImDebugEntry` 自定义面板
  - 显示连接状态
  - 显示最近消息统计
  - 显示 MAM 同步状态

### 2.5 验证
- [ ] 2指长按或 ALT+F12 打开面板
- [ ] 验证日志显示正常

---

## Phase 3: 扩展 Talker 日志类型 (2h)

> 为 IM 添加专用日志类型，便于过滤

### 3.1 创建 IM 日志类型
- [ ] 创建 `lib/features/im_v2/core/im_talker_logs.dart`
  ```dart
  class ImMessageLog extends TalkerLog {
    final String messageId;
    final String action; // send, receive, delete...
    // ...
  }

  class ImConnectionLog extends TalkerLog {
    final String state; // connected, disconnected...
    // ...
  }
  ```

### 3.2 创建 IM Log Tag 常量
- [ ] 创建 `lib/features/im_v2/core/im_log_tags.dart`
  - XMPP, Connection, Message, MAM, MUC 等

### 3.3 更新 ImLogger
- [ ] 修改 `im_logger.dart` 使用新的日志类型
- [ ] 保持向后兼容

### 3.4 验证
- [ ] TalkerScreen 中可以按类型过滤 IM 日志

---

## Phase 4: MessageJourney 消息链路追踪 (2h)

> IM 专用：追踪消息从 XMPP 到 DB 的处理链路

### 4.1 实现 MessageJourney
- [ ] 创建 `lib/features/im_v2/core/message_journey.dart`
  ```dart
  class MessageJourney {
    final String id;
    final List<JourneyStep> steps = [];

    void step(String action, {dynamic data});
    void arrive();  // 正常完成，静默
    void crash(Object error, StackTrace stack);  // 输出完整链路
  }
  ```

### 4.2 集成到 Coordinator（等 im-refactoring）
- [ ] `ReceiveCoordinator._processStanza()` 包装 Journey
- [ ] `SendCoordinator` 包装 Journey

### 4.3 验证
- [ ] 正常消息：无日志输出
- [ ] 制造异常：输出完整链路

---

## Phase 5: Debuggable 简化版 (1h)

> 简化版：只实现 mixin，配合 flutter_debug_overlay 使用

### 5.1 创建 Debuggable mixin
- [ ] 创建 `lib/shared/debug/debuggable.dart`
  ```dart
  mixin Debuggable {
    String get debugTitle;
    Map<String, dynamic> get debugInfo;
  }
  ```

### 5.2 IM Entity 实现
- [ ] `Conversation` 实现 `Debuggable`
- [ ] `Message` 实现 `Debuggable`

### 5.3 在 DebugOverlay 自定义面板中使用
- [ ] ImDebugEntry 可以显示选中对象的 debugInfo

---

## Phase 6: 文档和 Skill (2h)

### 6.1 Claude Skill
- [ ] 创建 `../.claude/skills/im-debugger/SKILL.md`
  - 如何使用 enterprise_state_inspector
  - 如何使用 flutter_debug_overlay
  - MessageJourney 分析方法
  - 常见问题诊断流程

### 6.2 开发文档
- [ ] 创建 `docs/knowledge/guides/DEBUG_TOOLS_GUIDE.md`
  - 调试工具使用指南
  - 日志类型说明
  - 状态追踪使用

---

## 依赖

### 新增依赖

```yaml
dev_dependencies:
  enterprise_state_inspector: ^latest
  flutter_debug_overlay: ^latest
```

### 现有依赖（无需改动）

- `talker_flutter` - 已有
- `talker_dio_logger` - 已有

---

## 测试覆盖

### 单元测试
- [ ] `message_journey_test.dart` - step/arrive/crash 行为

### 集成测试
- [ ] enterprise_state_inspector 正常工作
- [ ] flutter_debug_overlay 正常工作

### 手工测试
- [ ] 2指长按打开 Debug 面板
- [ ] 状态时间线显示 Provider 变化
- [ ] 消息异常时 Journey 输出链路

---

## 归档前检查

- [ ] 所有 Phase 已完成
- [ ] 新依赖版本兼容
- [ ] 文档已更新
- [ ] Release 模式不包含调试 UI

---

## 工作量估算

| Phase | 内容 | 时间 |
|-------|------|------|
| 1 | enterprise_state_inspector | 2h |
| 2 | flutter_debug_overlay | 2h |
| 3 | Talker 日志类型扩展 | 2h |
| 4 | MessageJourney | 2h |
| 5 | Debuggable 简化版 | 1h |
| 6 | 文档和 Skill | 2h |
| **总计** | | **~11h (1.5天)** |
