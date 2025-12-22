# 消息列表滚动优化

> 创建时间: 2025-12-02
> 状态: Draft

## 背景

### 当前状态

commit `acc03b0` 实现了搜索结果跳转功能，但存在以下问题：

| 问题 | 描述 | 影响 |
|------|------|------|
| 状态不重置 | `_hasScrolledToTarget` 在二次跳转时仍为 true | 跳转到第二个搜索结果失败 |
| 无实时更新 | 跳转模式使用 FutureProvider，不监听数据库变化 | 跳转后新消息不显示 |
| 时序不稳定 | `addPostFrameCallback` 可能在列表完全渲染前执行 | 偶尔滚动位置不准确 |
| 同步不完整 | Controller 只处理 insert，不处理 remove/update | 删除/编辑消息不同步 |
| 死代码 | `jumpTargetMessageIdProvider` 定义但未使用 | 代码冗余 |

### 问题复现

```
场景 1: 二次跳转失败
1. 搜索 "关键词"，点击结果 A → 正确跳转
2. 返回搜索页，点击结果 B → 不滚动（bug）

场景 2: 跳转后看不到新消息
1. 从搜索结果跳转到历史消息
2. 对方发送新消息
3. 消息列表不更新（bug）
```

## 目标

1. 修复二次跳转失败问题
2. 跳转后支持实时消息更新
3. 提高滚动定位准确性
4. 清理死代码

## 设计方案

### 方案：混合模式 + 状态重置

```
跳转流程（改进后）:

1. 进入跳转模式
   ├─ jumpToMessagesProvider 加载上下文（一次性）
   ├─ 渲染消息列表
   └─ 滚动到目标消息

2. 滚动完成后，切换到正常模式
   ├─ 切换到 conversationMessagesProvider（Stream）
   ├─ 保持当前滚动位置
   └─ 新消息实时更新

3. 退出页面时重置状态
   └─ _hasScrolledToTarget = false
```

### 状态机

```
┌─────────────┐    进入页面(有scrollToMessageId)    ┌─────────────┐
│   Initial   │ ─────────────────────────────────→ │  JumpMode   │
└─────────────┘                                    └──────┬──────┘
      │                                                   │
      │ 进入页面(无scrollToMessageId)                      │ 滚动完成
      ▼                                                   ▼
┌─────────────┐                                    ┌─────────────┐
│ NormalMode  │ ←───────────────────────────────── │  Scrolled   │
│  (Stream)   │        切换到 Stream 模式           │  (切换中)   │
└─────────────┘                                    └─────────────┘
```

### 核心改动

#### 1. ChatMessageListMixin 状态管理

```dart
mixin ChatMessageListMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {

  /// 滚动模式状态
  _ScrollMode _scrollMode = _ScrollMode.initial;

  /// 跳转目标 ID（缓存用于比较变化）
  String? _lastScrollToMessageId;

  @override
  void initState() {
    super.initState();
    _initScrollMode();
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 检测 scrollToMessageId 变化，重置状态
    if (scrollToMessageId != _lastScrollToMessageId) {
      _initScrollMode();
    }
  }

  void _initScrollMode() {
    _lastScrollToMessageId = scrollToMessageId;
    if (scrollToMessageId != null) {
      _scrollMode = _ScrollMode.jumpMode;
    } else {
      _scrollMode = _ScrollMode.normalMode;
    }
  }

  /// 滚动完成后切换到正常模式
  void _onScrollToTargetComplete() {
    if (_scrollMode == _ScrollMode.jumpMode) {
      setState(() {
        _scrollMode = _ScrollMode.normalMode;
      });
    }
  }
}

enum _ScrollMode {
  initial,
  jumpMode,    // 跳转模式（一次性加载）
  normalMode,  // 正常模式（Stream 实时更新）
}
```

#### 2. 滚动时序优化

```dart
void _scrollToTarget() {
  if (scrollToMessageId == null || chatController == null) return;

  // 使用 Future.delayed 确保列表完全渲染
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!mounted) return;

      final controller = chatController;
      if (controller is chat_core.InMemoryChatController) {
        controller.scrollToMessage(
          scrollToMessageId!,
          alignment: 0.3,  // 目标消息显示在屏幕 30% 位置
        ).then((_) {
          _onScrollToTargetComplete();
        });
      }
    });
  });
}
```

#### 3. Controller 同步优化

```dart
void updateChatController(
  List<chat_core.Message> messages,
  List<ImMessage> originalMessages,
) {
  if (chatController == null) {
    chatController = chat_core.InMemoryChatController(messages: messages);
  } else {
    // 使用 setMessages 全量更新，确保删除/编辑同步
    chatController!.setMessages(messages, animated: false);
  }

  // 更新分页用的最旧消息 ID
  if (this is ChatPaginationUpdater) {
    (this as ChatPaginationUpdater).updateOldestMessageId(originalMessages);
  }
}
```

#### 4. 清理死代码

移除未使用的 `jumpTargetMessageIdProvider`。

## 影响范围

### 修改文件

```
lib/features/im_v2/presentation/
├── pages/mixins/
│   └── chat_message_list_mixin.dart  # 主要修改
├── pages/
│   └── chat_detail_page.dart         # 生命周期适配
└── providers/
    └── messages_provider.dart        # 移除死代码
```

### 不影响

- DAO 层（已优化，保持不变）
- Repository 层（已优化，保持不变）
- 其他页面

## 验收标准

### 功能验收

- [ ] 搜索结果跳转到正确位置
- [ ] 连续跳转多个搜索结果都能正确定位
- [ ] 跳转后新消息能实时显示
- [ ] 跳转后上滑加载历史正常
- [ ] 跳转后发送消息正常

### 性能验收

- [ ] 跳转响应时间 < 500ms
- [ ] 无明显卡顿或闪烁
- [ ] 内存无泄漏（切换会话多次）

## 测试场景

```
场景 1: 基本跳转
- 操作: 搜索 → 点击结果
- 预期: 跳转到目标消息，目标消息在屏幕中央附近

场景 2: 连续跳转
- 操作: 搜索 → 点击结果 A → 返回 → 点击结果 B
- 预期: 两次都正确跳转

场景 3: 跳转后实时更新
- 操作: 跳转到历史消息 → 等待对方发送新消息
- 预期: 新消息出现在列表底部

场景 4: 跳转后发送消息
- 操作: 跳转到历史消息 → 发送新消息
- 预期: 消息发送成功，列表滚动到底部

场景 5: 跳转后加载历史
- 操作: 跳转到消息 → 上滑加载更多
- 预期: 历史消息正常加载，无重复
```

## 实现步骤

1. [ ] 重构 ChatMessageListMixin 状态管理
2. [ ] 实现滚动完成后切换到 Stream 模式
3. [ ] 优化滚动时序（添加延迟）
4. [ ] 使用 setMessages 替代 insertMessage
5. [ ] 移除 jumpTargetMessageIdProvider
6. [ ] 测试所有场景
