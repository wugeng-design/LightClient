# Scroll Button New Message Indicator

## Summary

当用户滚动查看历史消息时，如果有新消息到来，底部的"滚动到底部"按钮显示小红点提示，点击后消除。

## Why

- **用户体验**: 用户在查看历史消息时，可能不知道有新消息到来
- **信息感知**: 小红点是通用的"有新内容"指示器，用户一目了然
- **操作闭环**: 点击按钮滚动到底部并同时清除红点

## What Changes

### UI 变更

1. **ScrollToBottomButton 增加红点**
   - 文件: `presentation/widgets/business/chat_state_widgets.dart`
   - 新增 `hasNewMessage` 参数
   - 右上角显示小红点（使用 `ImBadge` 或简单圆形）

2. **ChatDetailPage 状态管理**
   - 跟踪是否有未读新消息（用户离开底部后收到的消息）
   - 点击按钮时重置状态

### 逻辑

```
用户滚动离开底部
  → 监听新消息
    → 收到新消息 → hasNewMessage = true → 按钮显示红点
      → 用户点击按钮
        → 滚动到底部
        → hasNewMessage = false
        → 红点消失
```

## Impact

- **改动范围**: 小 (~30 行代码)
- **风险**: 低（纯 UI 增强，不影响核心功能）
- **测试**: 手动验证即可

## Acceptance Criteria

- [ ] 用户在底部时，无红点
- [ ] 用户离开底部后收到新消息，按钮显示红点
- [ ] 点击按钮后红点消失
- [ ] 支持 Light/Dark 主题
