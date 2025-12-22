# @提及功能修复与增强

> 修复 @面板 Bug 并优化会话列表显示体验

---

## Summary

分两阶段处理 @提及功能：
1. **Phase 1 (Bug Fix)**: 修复 @面板的三个问题
2. **Phase 2 (Enhancement)**: 优化会话列表@显示，增加被@高亮提示

---

## Why

### Phase 1 问题

1. **上箭头收起面板**: 在 @面板中按上箭头，面板被收起而非向上选择
2. **重复数据**: @面板中某些成员重复显示
3. **显示群聊**: @面板错误地显示了群聊，应只显示群成员

### Phase 2 问题

1. **@格式不友好**: 会话列表预览显示 `@[user1](user1@domain) 你好`，应显示 `@user1 你好`
2. **缺少被@提示**: 有人@自己时，会话列表没有醒目提示

---

## What Changes

### Phase 1: Bug Fix

| Bug | 修复方案 |
|-----|---------|
| 上箭头收起面板 | 拦截键盘事件，上下箭头控制列表选择 |
| 重复数据 | 数据源根据 JID 去重 |
| 显示群聊 | 使用 `JidHelper.isGroupJid()` 过滤 |

### Phase 2: Enhancement

| 功能 | 实现方案 |
|------|---------|
| @格式友好显示 | 解析 `@[name](jid)` → `@name` |
| 被@高亮提示 | 新增 `hasMentionMe` 字段，显示 `[有人@我]` 标签 |

---

## Impact

### 影响范围

| 层 | 变更 |
|----|------|
| Data | Conversation 新增 `hasMentionMe` 字段 |
| Presentation | 修改 @面板组件、ConversationTile |

### 风险

| 风险 | 缓解措施 |
|------|----------|
| 键盘事件冲突 | 仅在面板显示时拦截 |
| 性能问题 | @格式解析使用缓存/lazy |

---

## References

- 合并自: `debug-mention-panel-issues`, `mention-display-enhancement`
- 现有实现: MentionOverlay, ConversationTile
