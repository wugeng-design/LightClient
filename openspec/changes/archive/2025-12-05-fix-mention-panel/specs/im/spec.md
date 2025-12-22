# IM Capability - Mention Feature Fix and Enhancement

## MODIFIED Requirements

### Requirement: @提及面板功能
群聊消息输入框 SHALL 在用户输入 @ 时显示成员选择面板。

#### Scenario: 键盘导航选择成员
- Given @面板已显示成员列表
- When 用户按上箭头
- Then 选中项向上移动
- When 用户按下箭头
- Then 选中项向下移动
- When 用户按 Enter
- Then 确认选择当前成员
- When 用户按 Esc
- Then 关闭面板

#### Scenario: 成员列表数据正确性
- Given 用户在群聊中输入 @
- When @面板显示
- Then 列表仅显示群成员（不含群聊本身）
- And 每个成员只显示一次（无重复）

---

### Requirement: 会话列表@提及显示
会话列表 SHALL 友好地显示包含@提及的消息预览。

#### Scenario: @格式友好显示
- Given 最后一条消息包含 `@[用户名](jid)` 格式
- When 会话列表显示消息预览
- Then 显示为 `@用户名` 友好格式
- And 不显示 JID 信息

---

## ADDED Requirements

### Requirement: 被@高亮提示
会话列表 SHALL 在用户被@时显示醒目提示。

#### Scenario: 显示被@提示
- Given 群聊有未读消息
- And 其中有消息@了当前用户
- When 用户查看会话列表
- Then 该会话显示 `[有人@我]` 红色标签
- And 标签显示在消息预览前

#### Scenario: 清除被@提示
- Given 会话有 `[有人@我]` 标签
- When 用户进入该会话
- Then 标签消失
- And `hasMentionMe` 重置为 false

---

## Cross-References

- @面板组件: `MentionOverlay`
- 会话列表: `ConversationTile`
- JID 判断: `JidHelper.isGroupJid()`
