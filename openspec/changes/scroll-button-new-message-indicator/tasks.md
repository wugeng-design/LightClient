# Tasks

## Implementation

- [ ] **ScrollToBottomButton 增加红点参数**
  - 位置: `chat_state_widgets.dart`
  - 新增 `hasNewMessage: bool` 参数
  - 使用 `Stack` + 小红点装饰

- [ ] **ChatDetailPage 状态管理**
  - 新增 `_hasNewMessageWhileScrolled` 状态
  - 在 `_onNewMessageReceived` 中判断是否在底部
  - 点击按钮时重置状态

- [ ] **验证**
  - Light/Dark 主题切换测试
  - 滚动到底部后红点消失
