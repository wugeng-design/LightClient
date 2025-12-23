# im-group 规格

> 版本: 1.0
> 更新: 2025-12-23
> 状态: Baseline

群聊功能规格，基于 XMPP MUC (XEP-0045)。

---

## 1. 群组生命周期

### Requirement: 创建群组

系统 SHALL 支持管理员创建新群组。

#### Scenario: 创建成功
- **GIVEN** 用户具有创建群组权限
- **WHEN** 提供群名称和初始成员列表
- **THEN** 在 XMPP 服务器创建 MUC 房间
- **AND** 邀请初始成员加入
- **AND** 保存群组信息到本地数据库

#### Scenario: 群组配置
- **GIVEN** 群组已创建
- **WHEN** 初始化配置
- **THEN** 设置为持久化房间（persistent）
- **AND** 设置成员列表可见性
- **AND** 配置邀请权限

---

### Requirement: 加入群组

系统 SHALL 支持用户加入已存在的群组。

#### Scenario: 主动加入
- **GIVEN** 群组存在且允许加入
- **WHEN** 用户请求加入并提供昵称
- **THEN** 发送 presence 到 MUC 房间
- **AND** 服务器返回房间配置和成员列表
- **AND** 本地保存群组和成员信息

#### Scenario: 被邀请加入
- **GIVEN** 收到群组邀请（XEP-0249）
- **WHEN** 处理邀请消息
- **THEN** 创建 GroupInvitation 记录
- **AND** 用户可选择接受或拒绝

#### Scenario: 自动接受邀请
- **GIVEN** 配置 `discoverAffiliatedGroups=true`
- **WHEN** 收到群组邀请
- **THEN** 自动加入群组
- **AND** 添加到 Bookmarks 确保重连后自动加入

---

### Requirement: 离开群组

系统 SHALL 支持用户离开群组。

#### Scenario: 主动离开
- **GIVEN** 用户已加入群组且非群主
- **WHEN** 用户请求离开
- **THEN** 发送 unavailable presence
- **AND** 从本地删除群组数据

#### Scenario: 群主离开限制
- **GIVEN** 用户是群主
- **WHEN** 用户尝试离开
- **THEN** 拒绝操作
- **AND** 提示需要先转让群主或解散群组

---

### Requirement: 解散群组

系统 SHALL 支持群主解散群组。

#### Scenario: 解散成功
- **GIVEN** 用户是群主
- **WHEN** 用户解散群组
- **THEN** 销毁 MUC 房间
- **AND** 所有成员收到通知
- **AND** 清理本地数据

---

## 2. 群组信息

### Requirement: 群组基本信息

系统 SHALL 维护群组的基本信息。

#### Scenario: 信息结构
- `roomBareJid`: 群组 JID（主键）
- `name`: 群组名称
- `description`: 群组描述
- `subject`: 群组主题（可动态修改）
- `myNickname`: 我在群中的昵称
- `myRole`: 我的角色（owner/admin/member/visitor）
- `memberCount`: 成员数量
- `classId`: 关联的班级 ID（可选，用于班级群）

#### Scenario: 更新群组信息
- **GIVEN** 用户是管理员
- **WHEN** 修改群组名称或描述
- **THEN** 发送配置更新到服务器
- **AND** 同步更新本地数据

---

### Requirement: 班级群关联

系统 SHALL 支持群组与业务班级的关联。

#### Scenario: 建立关联
- **GIVEN** 群组是班级群
- **WHEN** 从业务 API 获取 classId
- **THEN** 保存 classId 到 Groups 表
- **AND** 禁止通过 JID 正则匹配判断班级群

#### Scenario: 班级群特殊规则
- **GIVEN** 群组有 classId
- **WHEN** 进行成员管理
- **THEN** 禁用邀请成员功能
- **AND** 禁用移除成员功能
- **AND** 成员由业务系统管理

---

## 3. 成员管理

### Requirement: 成员列表

系统 SHALL 维护群组成员列表。

#### Scenario: 成员信息结构
- `memberXmppJid`: 成员 JID（bareJid 或 occupant fullJid）
- `nickname`: 群内昵称
- `uid`: 业务系统用户 ID（可选）
- `role`: 角色（owner/admin/member/visitor）
- `isOnline`: 在线状态
- `isAnonymous`: 是否匿名（半匿名群）
- `avatar`: 头像 URL

#### Scenario: 查询成员
- **GIVEN** 用户打开群成员页面
- **WHEN** 加载成员列表
- **THEN** 按角色排序：owner > admin > member > visitor
- **AND** 同角色按昵称字母序排列

---

### Requirement: 邀请成员

系统 SHALL 支持管理员邀请新成员。

#### Scenario: 邀请成功
- **GIVEN** 用户是管理员且非班级群
- **WHEN** 选择联系人邀请
- **THEN** 发送 MUC 邀请消息
- **AND** 被邀请者收到邀请通知

---

### Requirement: 移除成员

系统 SHALL 支持管理员移除成员。

#### Scenario: 移除成功
- **GIVEN** 用户是管理员
- **WHEN** 移除普通成员
- **THEN** 修改成员 affiliation 为 none
- **AND** 成员收到被踢通知
- **AND** 更新本地成员列表

#### Scenario: 移除限制
- **GIVEN** 目标是管理员或群主
- **WHEN** 尝试移除
- **THEN** 拒绝操作（权限不足）

---

### Requirement: 角色管理

系统 SHALL 支持群主管理成员角色。

#### Scenario: 提升为管理员
- **GIVEN** 用户是群主
- **WHEN** 提升成员为管理员
- **THEN** 修改成员 affiliation 为 admin
- **AND** 成员获得管理权限

#### Scenario: 转让群主
- **GIVEN** 用户是群主
- **WHEN** 转让群主给其他成员
- **THEN** 目标成员成为新群主
- **AND** 原群主降级为管理员

---

## 4. 在线状态

### Requirement: 成员在线状态

系统 SHALL 追踪群成员的在线状态。

#### Scenario: 状态更新
- **GIVEN** 收到成员 presence stanza
- **WHEN** 处理 presence
- **THEN** 更新成员 isOnline 状态
- **AND** 触发 UI 刷新

#### Scenario: 断线重置
- **GIVEN** XMPP 连接断开
- **WHEN** 检测到断线
- **THEN** 将所有成员设为离线

---

## 5. 群组同步

### Requirement: Bookmarks 同步

系统 SHALL 使用 Bookmarks (XEP-0048) 管理群组列表。

#### Scenario: 加载 Bookmarks
- **GIVEN** 连接成功
- **WHEN** 初始化完成
- **THEN** 从服务器获取 Bookmarks
- **AND** 自动加入 autojoin=true 的群组

#### Scenario: 更新 Bookmarks
- **GIVEN** 群组列表变化
- **WHEN** 加入或离开群组
- **THEN** 同步更新 Bookmarks
- **AND** 确保重连后状态一致

---

### Requirement: 成员同步

系统 SHALL 同步群组成员信息。

#### Scenario: 班级群成员同步
- **GIVEN** 群组有 classId
- **WHEN** 打开成员列表
- **THEN** 从业务 API 获取成员信息
- **AND** 合并 uid、nickname、avatar 到本地

#### Scenario: 缓存策略
- **GIVEN** 成员数据已缓存
- **WHEN** 缓存时间 < 1 分钟
- **THEN** 直接使用缓存
- **WHEN** 缓存过期
- **THEN** 后台刷新数据

---

## 6. 角色与权限

### Requirement: 权限矩阵

系统 SHALL 按角色控制操作权限。

#### Scenario: 权限定义

| 操作 | Owner | Admin | Member | Visitor |
|------|-------|-------|--------|---------|
| 修改群信息 | ✓ | ✓ | ✗ | ✗ |
| 邀请成员 | ✓ | ✓ | ✗ | ✗ |
| 移除成员 | ✓ | ✓ (仅member) | ✗ | ✗ |
| 提升管理员 | ✓ | ✗ | ✗ | ✗ |
| 解散群组 | ✓ | ✗ | ✗ | ✗ |
| 发送消息 | ✓ | ✓ | ✓ | ✗ |
| 查看消息 | ✓ | ✓ | ✓ | ✓ |
