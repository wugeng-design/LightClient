## ADDED Requirements

### Requirement: 连接后数据初始化

连接成功后系统 SHALL 自动同步用户数据，包括联系人、群聊列表和历史消息。

#### Scenario: 首次登录同步
- **WHEN** 用户首次连接 IM 服务器
- **THEN** 系统拉取完整 Roster（联系人列表）
- **AND** 系统拉取 Bookmarks（群聊列表）
- **AND** 系统拉取最近 2 小时的历史消息

#### Scenario: 增量同步
- **WHEN** 用户重新连接（非首次）
- **THEN** 系统从上次同步位置开始增量拉取消息
- **AND** 使用最后一条消息的 stanza_id 作为起点

#### Scenario: 同步状态展示
- **WHEN** 数据同步进行中
- **THEN** UI 可显示同步状态（可选）

---

### Requirement: 群主解散群

群主 SHALL 能够解散群聊，解散后所有成员退出群聊。

#### Scenario: 群主解散群成功
- **WHEN** 群主点击"解散群聊"
- **THEN** 发送 MUC destroy 请求
- **AND** 清理本地群聊数据
- **AND** 群成员收到群解散通知

#### Scenario: 非群主无法解散
- **WHEN** 非群主用户尝试解散群
- **THEN** 系统拒绝操作
- **AND** 显示权限不足提示

---

### Requirement: 图片消息

用户 SHALL 能够发送和接收图片消息。

#### Scenario: 发送图片
- **WHEN** 用户选择本地图片
- **THEN** 系统上传图片到服务器
- **AND** 发送包含图片 URL 的消息
- **AND** 显示发送进度

#### Scenario: 接收图片
- **WHEN** 收到图片消息
- **THEN** 显示图片缩略图
- **AND** 点击可放大查看

#### Scenario: 上传失败处理
- **WHEN** 图片上传失败
- **THEN** 显示错误提示
- **AND** 允许重试

---

## MODIFIED Requirements

### Requirement: 创建群聊

用户 SHALL 能够创建群聊并邀请初始成员。

#### Scenario: 创建群并添加成员
- **WHEN** 用户创建群聊并选择初始成员
- **THEN** 系统创建 MUC 房间
- **AND** 自动邀请选中的成员加入
- **AND** 被邀请成员收到入群通知

#### Scenario: 创建空群
- **WHEN** 用户创建群聊但不选择成员
- **THEN** 系统创建只有创建者的群聊
