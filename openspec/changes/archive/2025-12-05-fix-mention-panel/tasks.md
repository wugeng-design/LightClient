# Tasks: @提及功能修复与增强

> 合并自: debug-mention-panel-issues, mention-display-enhancement

---

## Phase 1: Bug Fix (高优先级) ✅

### 1.1 修复上箭头收起面板 ✅
- [x] 定位键盘事件处理代码
- [x] 面板显示时拦截上下箭头事件
  - 上箭头：向上选择
  - 下箭头：向下选择
  - Enter：确认选择
  - Esc：关闭面板

**修改文件**：
- `mention_overlay.dart` - 改为 StatefulWidget，添加选中状态和导航方法
- `message_input_area.dart` - 添加 Focus 拦截键盘事件

### 1.2 修复重复数据 ✅
- [x] 检查 @面板数据源
- [x] 检查群成员获取逻辑（occupants 列表）
- [x] 数据源根据 JID 去重

### 1.3 修复显示群聊 ✅
- [x] 检查数据来源是否混入群聊 JID
- [x] 使用 `JidHelper.isGroupJid()` 过滤
- [x] 只保留个人用户

**修改文件**：
- `chat_event_handlers_mixin.dart` - `getMentionableMembers()` 添加去重和群聊JID过滤

### 1.4 验证

> 已抽取到 `verify-mention-panel-fix`

---

## Phase 2: Enhancement

> 已抽取到 `enhance-mention-display`

---

## Dependencies

```
Phase 1 (独立，可并行):
1.1, 1.2, 1.3 → 1.4

Phase 2:
2.1 (独立)
2.2 → 2.3 → 2.4
```

---

---

## 归档信息

- **归档日期**: 2025-12-05
- **完成状态**: Phase 1 Bug Fix 代码修复完成
- **遗留任务**:
  - 验证测试（已抽取到 `verify-mention-panel-fix`）
  - 增强功能（已抽取到 `enhance-mention-display`）
