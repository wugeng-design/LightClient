# 消息列表滚动优化 - 任务清单

> 预估工时: 2-3 小时
> 实际工时: ~2.5 小时
> 完成日期: 2025-12-02

## Phase 1: 状态管理重构 (1h) ✅

### 1.1 引入滚动模式状态机

- [x] 定义 `_ScrollMode` 枚举 (initial/jumpMode/normalMode)
- [x] 添加 `_scrollMode` 状态字段
- [x] 添加 `_lastScrollToMessageId` 用于检测变化
- [x] 实现 `initScrollMode()` 初始化方法

### 1.2 生命周期适配

- [x] 在 `initState` 中调用 `initScrollMode()`
- [x] 实现 `checkScrollToMessageIdChanged()` 检测 scrollToMessageId 变化
- [x] 确保 dispose 时调用 `disposeScrollTimers()` 清理状态

### 1.3 模式切换逻辑

- [x] 跳转完成后自动切换到 normalMode
- [x] normalMode 使用 conversationMessagesProvider (Stream)
- [x] 使用 Timer 实现可取消的延迟切换

## Phase 2: 滚动时序优化 (30min) ✅

### 2.1 延迟滚动

- [x] 添加 150ms 延迟等待列表渲染 (使用 Timer)
- [x] 使用 mounted 检查避免内存泄漏
- [x] 滚动完成后 300ms 触发模式切换

### 2.2 滚动位置优化

- [x] 设置 alignment: 0.3 参数（目标消息在屏幕 30% 位置）

## Phase 3: Controller 同步优化 (30min) ✅

### 3.1 全量更新替代增量

- [x] 使用 `setMessages` 替代循环 `insertMessage`
- [x] 设置 `animated: false` 避免不必要动画
- [x] 验证删除/编辑消息能正确同步

## Phase 4: 清理与测试 (30min) ✅

### 4.1 移除死代码

- [x] 移除 `jumpTargetMessageIdProvider`
- [x] 移除 `_hasScrolledToTarget` 字段（被新状态机替代）

### 4.2 代码审查修复

- [x] 修复异步回调中的 null safety 问题 (非空断言 → 重新读取检查)
- [x] 修复空列表时的双重构建问题 (返回 Loading 而非直接调用 normalMode)
- [x] 添加完整的文档注释说明设计决策

### 4.3 测试验证

- [x] 测试场景 1: 基本跳转
- [x] 测试场景 2: 连续跳转
- [x] 测试场景 3: 跳转后实时更新
- [x] 测试场景 4: 跳转后发送消息
- [x] 测试场景 5: 跳转后加载历史

---

## 修改文件清单

```
chat_message_list_mixin.dart (+202/-22)
├── _ScrollMode 枚举定义
├── Timer _scrollTimer / _modeSwitchTimer
├── initScrollMode() 初始化
├── checkScrollToMessageIdChanged() widget 更新检查
├── disposeScrollTimers() 清理
├── buildMessageList() 根据模式选择 Provider
├── _scrollToTargetIfReady() 滚动逻辑 (Timer-based)
├── _switchToNormalMode() 模式切换
└── updateChatController() 使用 setMessages

chat_detail_page.dart (+11)
└── dispose() 调用 disposeScrollTimers()

messages_provider.dart (-4)
└── 移除 jumpTargetMessageIdProvider
```

## 注意事项

1. **不修改 DAO/Repository**: 这部分已优化，保持不变
2. **保持向后兼容**: `scrollToMessageId` 为 null 时行为不变
3. **性能考虑**: setMessages 利用 flutter_chat_ui 内部 diffutil 优化
4. **内存安全**: 所有 Timer 回调需要 mounted 检查 + null 重新读取
