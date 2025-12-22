# Proposal: 修复草稿保存功能

## Change ID
`fix-draft-save-on-dispose`

## Status
Draft

---

## Why - 问题分析

### 现象
用户在聊天页输入内容后返回会话列表，草稿未能正确保存和显示。

### 根本原因
经代码分析，发现以下问题：

#### 问题 1: dispose 中调用异步方法但未等待
```dart
// chat_detail_page.dart:131-138
@override
void dispose() {
  saveDraft();  // ❌ 异步方法，但没有 await
  disposeScrollTimers();
  chatController?.dispose();
  super.dispose();  // ← Widget 立即被销毁
}
```

`saveDraft()` 是 `Future<void>`，在 `dispose()` 中调用但没有 `await`。这导致：
1. `saveDraft()` 开始执行
2. `dispose()` 立即继续执行后续代码
3. `super.dispose()` 销毁 Widget 和相关资源
4. `saveDraft()` 的数据库写入操作可能在资源销毁后才执行

#### 问题 2: inputKey.currentState 可能为 null
```dart
// chat_draft_mixin.dart:91
final currentText = inputKey.currentState?.currentText ?? '';
```

在 `dispose()` 执行时，`MessageInputArea` 的 State 可能已经被销毁，导致 `inputKey.currentState` 返回 `null`，从而获取不到用户输入的文本。

#### 问题 3: saveDraft 后未通知 Drift 更新
```dart
// conversations_dao.dart:133-134
await (update(conversations)..where((c) => c.jid.equals(bareJid)))
    .write(ConversationsCompanion(draft: Value(draft)));
// ❌ 缺少 db.notifyUpdates() 调用
```

与 `updateLastMessage()` 不同，`saveDraft()` 使用标准 Drift API 而非 `customStatement`，但仍可能需要确认是否触发了 `watchConversations()` 的更新。

---

## What Changes

### 修复方案

#### 1. 改用同步方式保存草稿
在 `dispose()` 调用前，使用 `WidgetsBinding.addPostFrameCallback` 或其他机制确保草稿已保存。

**方案 A: 使用 RouteAware 监听路由变化**
```dart
// 在用户即将离开页面时（路由变化）保存草稿
@override
void didPop() {
  _saveDraftSync();
  super.didPop();
}
```

**方案 B: 提前缓存输入文本**
```dart
// 在每次输入变化时缓存文本
String _cachedText = '';

void _onInputChanged(String text) {
  _cachedText = text;  // 同步缓存
}

// dispose 时使用缓存的文本
Future<void> saveDraft() async {
  final text = _cachedText;  // 不依赖 inputKey.currentState
  // ...
}
```

**选择方案 B**：更简单直接，不需要额外的路由监听。

#### 2. 确保异步操作完成
使用 `unawaited()` 或 fire-and-forget 模式，但记录日志以便调试：
```dart
@override
void dispose() {
  // 使用 fire-and-forget 但捕获错误
  saveDraft().catchError((e) {
    debugPrint('⚠️ 保存草稿失败: $e');
  });
  // ...
}
```

#### 3. 验证 Drift 更新通知
检查 `saveDraft()` 是否需要手动调用 `notifyUpdates()`。

---

## Impact Analysis

| 文件 | 改动 |
|------|------|
| `chat_draft_mixin.dart` | 增加文本缓存机制 |
| `chat_detail_page.dart` | 调整 dispose 逻辑 |
| `conversations_dao.dart` | 验证/添加 notifyUpdates |

### 风险评估

| 风险 | 等级 | 缓解措施 |
|------|------|---------|
| 缓存与实际输入不同步 | 低 | 在 InputController 监听器中同步更新 |
| dispose 后执行失败 | 中 | 添加错误捕获和日志 |

---

## Success Criteria

1. 用户输入文本后返回会话列表，草稿正确显示红色 "[草稿]" 前缀
2. 重新进入聊天页，草稿内容正确恢复到输入框
3. 发送消息后，草稿自动清除
4. 无日志报错

---

## Testing Plan

1. **手动测试**：
   - 输入文本 → 返回 → 检查会话列表草稿显示
   - 再次进入 → 检查输入框恢复内容
   - 发送 → 检查草稿清除

2. **边界测试**：
   - 快速返回（输入后立即返回）
   - 空内容（清空后返回）
   - 中文、Emoji、长文本
