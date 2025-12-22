# Tasks: 修复草稿保存功能

## Change ID
`fix-draft-save-on-dispose`

---

## Phase 1: 修复核心问题

### Task 1.1: 添加文本缓存机制
- [x] 在 `ChatDraftMixin` 中添加 `_cachedDraftText` 字段
- [x] 在 `MessageInputArea` 添加 `onTextChanged` 回调
- [x] 在 `ChatDraftMixin` 添加 `onDraftTextChanged` 方法同步更新缓存
- [x] `saveDraft()` 使用缓存文本而非 `inputKey.currentState`
- [x] `loadDraft()` 时初始化缓存文本

**验收标准**: saveDraft 不再依赖 inputKey.currentState ✅

### Task 1.2: 改进 dispose 中的异步处理
- [x] 使用 `.catchError()` 包装异步调用并添加错误捕获
- [x] 添加日志记录便于调试

**验收标准**: dispose 中的错误不会导致崩溃，且有日志输出 ✅

### Task 1.3: 验证 Drift 更新通知
- [x] 检查 `saveDraft()` 后 `watchConversations()` 是否正确更新
- [x] 确认：Drift 的 `update().write()` 会自动触发 watch 更新，无需手动 `notifyUpdates()`

**验收标准**: 保存草稿后会话列表立即更新 ✅

---

## Phase 2: 测试验证

> 已抽取到 `verify-draft-save-fix`

---

## 代码修改摘要

**Phase 1 已完成的修改文件**：
- `message_input_area.dart:70-73` - 添加 `onTextChanged` 回调
- `chat_draft_mixin.dart` - 添加 `_cachedDraftText` 字段和 `onDraftTextChanged` 方法
- `chat_detail_page.dart:192` - 连接回调，`dispose()` 中使用 `.catchError()` 包装

---

## Dependencies

```
Task 1.1 → Task 1.2 → Task 1.3
Task 1.3 → Task 2.1 → Task 2.2
```

---

## 归档信息

- **归档日期**: 2025-12-05
- **完成状态**: Phase 1 核心修复完成
- **遗留任务**: 手动测试验证（已抽取到 `verify-draft-save-fix`）
