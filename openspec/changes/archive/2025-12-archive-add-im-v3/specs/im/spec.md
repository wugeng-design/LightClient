# IM Capability - Delta Specs

## ADDED Requirements

### Requirement: Chat Detail Page

系统 SHALL 提供聊天详情页面，展示会话消息并支持发送新消息。

#### Scenario: Display chat messages
- **WHEN** 用户从会话列表点击某个会话
- **THEN** 进入聊天详情页
- **AND** 显示历史消息列表（最新 20 条）
- **AND** 消息按时间正序排列

#### Scenario: Send new message
- **WHEN** 用户在输入框输入文本并点击发送
- **THEN** 消息立即出现在列表底部（状态: sending）
- **AND** 发送成功后状态变为 sent
- **AND** 输入框清空

#### Scenario: Load more history
- **WHEN** 用户下拉消息列表
- **THEN** 加载更早的 20 条消息
- **AND** 保持当前滚动位置

---

### Requirement: Group Chat

系统 SHALL 支持群聊功能，包括创建群、管理成员、群内消息。

#### Scenario: Create group (admin only)
- **WHEN** 管理员点击创建群聊
- **THEN** 显示创建群聊页面
- **AND** 可选择成员、设置群名
- **AND** 创建成功后进入群聊详情

#### Scenario: Create group (non-admin)
- **WHEN** 非管理员角色尝试创建群聊
- **THEN** 创建入口不可见或禁用

#### Scenario: Group message with sender info
- **WHEN** 群内收到消息
- **THEN** 消息气泡显示发送者头像和昵称

#### Scenario: Leave group
- **WHEN** 用户点击退出群聊
- **THEN** 确认弹窗后退出
- **AND** 会话从列表中移除

---

### Requirement: Message Retraction

系统 SHALL 支持 2 分钟内撤回已发送的消息。

#### Scenario: Retract within time limit
- **WHEN** 用户长按自己发送的消息并选择撤回
- **AND** 消息发送时间在 2 分钟内
- **THEN** 消息内容替换为"消息已撤回"
- **AND** 对方同步显示撤回状态

#### Scenario: Retract after time limit
- **WHEN** 用户尝试撤回超过 2 分钟的消息
- **THEN** 显示错误提示"已超过撤回时间限制"

#### Scenario: Receive retraction
- **WHEN** 收到对方的撤回通知
- **THEN** 对应消息显示"对方撤回了一条消息"

---

### Requirement: Message Edit

系统 SHALL 支持编辑已发送的消息。

#### Scenario: Edit own message
- **WHEN** 用户长按自己发送的消息并选择编辑
- **THEN** 输入框显示原消息内容
- **AND** 用户修改后发送
- **THEN** 消息内容更新
- **AND** 显示"已编辑"标记

#### Scenario: View edited message
- **WHEN** 消息被编辑过
- **THEN** 消息气泡显示"已编辑"文字

---

### Requirement: Message Reply

系统 SHALL 支持引用回复消息。

#### Scenario: Reply to message
- **WHEN** 用户长按消息并选择回复
- **THEN** 输入框上方显示引用预览
- **AND** 发送后新消息包含引用信息

#### Scenario: Display reply reference
- **WHEN** 消息包含引用
- **THEN** 消息气泡上方显示被引用的消息摘要
- **AND** 点击引用可跳转到原消息

---

### Requirement: Multi-User Data Isolation

系统 SHALL 按用户隔离本地数据库，防止数据混淆。

#### Scenario: User login creates database
- **WHEN** 用户 A 登录
- **THEN** 使用数据库 `im_database_A.db`
- **WHEN** 用户 B 登录
- **THEN** 使用数据库 `im_database_B.db`

#### Scenario: User switch preserves data
- **WHEN** 用户 A 登出，用户 B 登录后再切回用户 A
- **THEN** 用户 A 的历史消息仍然存在

---

### Requirement: Chat Permission Control

系统 SHALL 基于角色控制聊天发起权限。

#### Scenario: Student cannot initiate chat
- **WHEN** 学生角色查看其他用户资料
- **THEN** "发起聊天"按钮不可见或禁用

#### Scenario: Student can reply to admin
- **WHEN** 管理员已向学生发起会话
- **THEN** 学生可以在该会话中回复消息

#### Scenario: Teacher can chat with admin
- **WHEN** 教师角色查看管理员资料
- **THEN** "发起聊天"按钮可用

#### Scenario: Admin can chat with anyone
- **WHEN** 管理员角色查看任何用户资料
- **THEN** "发起聊天"按钮可用

---

### Requirement: Contact List

系统 SHALL 提供联系人列表页面，展示可联系的用户。

#### Scenario: Display contacts
- **WHEN** 用户进入联系人页面
- **THEN** 显示联系人列表（按字母分组）
- **AND** 显示字母索引

#### Scenario: Search contacts
- **WHEN** 用户在搜索框输入关键词
- **THEN** 过滤显示匹配的联系人

#### Scenario: Start chat from contact
- **WHEN** 用户点击联系人
- **THEN** 进入与该联系人的聊天详情页

---

### Requirement: Message Search

系统 SHALL 支持在消息历史中搜索关键词。

#### Scenario: Search messages
- **WHEN** 用户输入搜索关键词
- **THEN** 显示包含关键词的消息列表
- **AND** 关键词高亮显示

#### Scenario: Jump to message
- **WHEN** 用户点击搜索结果
- **THEN** 跳转到该消息所在的会话
- **AND** 滚动到消息位置并高亮
