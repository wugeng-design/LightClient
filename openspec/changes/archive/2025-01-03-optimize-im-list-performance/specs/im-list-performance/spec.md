# IM List Performance Spec

## ADDED Requirements

### Requirement: Style Caching System

消息组件样式 MUST 使用缓存系统，避免在 build 方法中创建临时对象。

#### Scenario: Use cached TextStyle

```gherkin
Given 消息气泡组件需要设置文本样式
When 调用 MessageStyles.bodyText(color)
Then 返回缓存的 TextStyle 实例
And 相同颜色的后续调用返回同一实例
```

#### Scenario: Use cached BoxDecoration

```gherkin
Given 消息气泡组件需要设置背景装饰
When 调用 MessageStyles.bubble(color)
Then 返回缓存的 BoxDecoration 实例
And 相同参数的后续调用返回同一实例
```

#### Scenario: Clear cache on theme change

```gherkin
Given 用户切换主题或退出聊天页面
When 调用 MessageStyles.clearAllCaches()
Then 所有样式缓存被清空
And 下次调用重新创建样式实例
```

### Requirement: Message List Cache Key

消息列表 MUST 使用缓存 key 机制，避免不必要的重复计算。

#### Scenario: Skip recomputation when messages unchanged

```gherkin
Given 消息列表已加载并渲染
And 缓存 key 为 "100_msg1_msg100_ts1_ts100"
When build 方法再次执行
And 新的缓存 key 仍为 "100_msg1_msg100_ts1_ts100"
Then 跳过排序、转换、分隔符插入等 O(n) 操作
And 直接使用缓存的 chatMessages
```

#### Scenario: Recompute when messages changed

```gherkin
Given 消息列表已加载
And 缓存 key 为 "100_msg1_msg100_ts1_ts100"
When 收到新消息
And 新的缓存 key 变为 "101_msg1_msg101_ts1_ts101"
Then 重新执行排序、转换、分隔符插入
And 更新 chatController
And 更新缓存 key
```

### Requirement: Mark-as-Read Deduplication

标记已读操作 MUST 防止重复触发，避免滚动时频繁更新数据库。

#### Scenario: Prevent concurrent mark-as-read

```gherkin
Given 用户正在滚动消息列表
And 可见消息变化回调频繁触发
When 第一次 _markConversationAsRead 开始执行
And 第二次 _markConversationAsRead 被调用
Then 第二次调用立即返回
And 不触发重复的数据库更新
```

#### Scenario: Allow mark-as-read after previous completes

```gherkin
Given 第一次 _markConversationAsRead 已完成
When 新的可见消息变化触发
And 调用 _markConversationAsRead
Then 正常执行数据库更新
```

## ADDED Requirements

### Requirement: Static Style Constants

所有可使用 const 的样式值 MUST 定义为静态常量。

#### Scenario: Use const BorderRadius

```gherkin
Given 消息气泡需要设置圆角
When 使用 MessageStyles.bubbleRadius
Then 返回预定义的 const BorderRadius
And 不创建新对象
```

#### Scenario: Use const EdgeInsets

```gherkin
Given 消息气泡需要设置内边距
When 使用 MessageStyles.bubblePadding
Then 返回预定义的 const EdgeInsets
And 不创建新对象
```
