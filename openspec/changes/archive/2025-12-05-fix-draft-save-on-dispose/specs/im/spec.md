# IM Capability - Draft Save Fix

## MODIFIED Requirements

### Requirement: 草稿保存机制
聊天详情页 SHALL 在用户离开时可靠地保存草稿内容。

#### Scenario: 用户输入文本后返回
- Given 用户在聊天详情页输入了文本
- When 用户点击返回按钮离开页面
- Then 草稿内容 MUST 被保存到数据库
- And 会话列表中该会话显示红色 "[草稿]" 前缀
- And 草稿内容显示在会话副标题

#### Scenario: 用户快速返回
- Given 用户在聊天详情页输入了文本
- When 用户输入后立即返回（<500ms）
- Then 草稿内容仍然 MUST 被正确保存

#### Scenario: 用户清空输入后返回
- Given 用户之前有草稿内容
- When 用户清空输入框后返回
- Then 草稿 MUST 被清除
- And 会话列表不再显示 "[草稿]" 前缀

#### Scenario: 用户发送消息
- Given 用户有草稿内容
- When 用户发送消息
- Then 草稿 MUST 被自动清除

---

## Cross-References

- 依赖 `ChatDraftMixin` 实现
- 依赖 `ConversationsDao.saveDraft()` 持久化
- 会话列表 `ConversationTile` 显示草稿
