# IM Capability - Group Features Enhancement

## ADDED Requirements

### Requirement: 群聊静音功能
群详情页 SHALL 提供静音开关，控制该群消息的通知行为。

#### Scenario: 用户开启群消息静音
- Given 用户进入群详情页
- When 用户开启"消息免打扰"开关
- Then 开关显示为开启状态
- And 会话列表中该群显示静音图标
- And 收到该群新消息时不触发通知

---

### Requirement: 群聊置顶功能
群详情页 SHALL 提供置顶开关，将群会话固定在会话列表顶部。

#### Scenario: 用户置顶群聊
- Given 用户进入群详情页
- When 用户开启"置顶聊天"开关
- Then 开关显示为开启状态
- And 该群在会话列表中显示在置顶区域

---

### Requirement: 保存群到通讯录 (Bookmark)
群详情页 SHALL 提供保存到通讯录功能，MUST 使用 XMPP Bookmark (XEP-0048) 存储。

#### Scenario: 用户保存群到通讯录
- Given 用户进入群详情页
- When 用户开启"保存到通讯录"开关
- Then Bookmark 同步到服务器
- And 重新安装应用后该群仍显示为已保存

#### Scenario: Bookmark 操作失败处理
- Given 网络异常或服务器错误
- When 用户切换"保存到通讯录"开关
- Then 显示操作失败提示
- And 开关恢复到操作前状态

---

### Requirement: 群聊内消息搜索
群详情页 SHALL 提供查找聊天记录入口，MUST 支持搜索当前群内的消息。

#### Scenario: 用户搜索群内消息
- Given 用户在群详情页点击"查找聊天记录"
- When 用户输入关键词搜索
- Then 仅显示当前群的匹配消息
- And 点击结果跳转到消息位置

---

### Requirement: 清空群聊天记录
群详情页 SHALL 提供清空聊天记录功能。清空操作 MUST 删除消息但保留会话。

#### Scenario: 用户清空群聊天记录
- Given 用户在群详情页点击"清空聊天记录"
- When 用户在确认对话框点击"清空"
- Then 该群的所有本地消息被删除
- And 会话保留（不从会话列表移除）

---

### Requirement: 群管理操作
群详情页 SHALL 为群主和管理员提供完整的群管理功能。

#### Scenario: 群主解散群组
- Given 用户是群主
- When 用户点击"解散群组"并确认
- Then 群组从服务器删除
- And 所有成员被移出
- And 本地群数据清理

#### Scenario: 群主转让群主
- Given 用户是群主
- When 用户选择新群主并确认
- Then 原群主变为管理员
- And 新成员成为群主

#### Scenario: 群主设置管理员
- Given 用户是群主
- When 用户将普通成员设置为管理员
- Then 该成员获得管理员权限

#### Scenario: 管理员邀请成员
- Given 用户是群主或管理员
- When 用户选择联系人并邀请
- Then 被邀请者加入群聊

#### Scenario: 管理员移除成员
- Given 用户是群主或管理员
- When 用户移除普通成员
- Then 该成员被移出群聊
- And 管理员不能移除其他管理员

---

### Requirement: 群公告编辑
群详情页 SHALL 允许群主和管理员编辑群公告。

#### Scenario: 管理员编辑群公告
- Given 用户是群主或管理员
- When 用户点击公告卡片进入编辑页
- And 输入新公告内容并保存
- Then 公告更新成功
- And 群内成员收到公告变更

#### Scenario: 普通成员查看公告
- Given 用户是普通成员
- When 用户点击公告卡片
- Then 仅展开全文查看
- And 无编辑入口

---

## MODIFIED Requirements

### Requirement: 消息搜索页支持会话过滤
现有的全局消息搜索页 SHALL 支持可选的会话过滤参数。

#### Scenario: 会话内消息搜索
- Given 用户从群详情页进入搜索页（传入 conversationJid）
- When 用户输入关键词搜索
- Then 仅搜索该会话的消息

---

## Cross-References

- 静音/置顶功能复用单聊设置页 (`ChatSettingsPage`) 的逻辑
- Bookmark 功能依赖 whixp 库的 `BookmarksManager`
- 群管理功能依赖 ejabberd MUC Admin API
- 群公告使用 XMPP subject 消息 (XEP-0045)
