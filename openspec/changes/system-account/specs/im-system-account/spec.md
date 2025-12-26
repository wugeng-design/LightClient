# IM 系统账号识别

> 能力: im-system-account
> 依赖: im-core

## ADDED Requirements

### Requirement: 账号类型识别

系统 SHALL 通过 XMPP Service Discovery (XEP-0030) 识别联系人的账号类型。

#### Scenario: 查询普通用户账号类型

- Given 用户 JID 为 "user@example.com"
- When 系统发起 disco#info 查询
- And 服务器返回 identity category="client" type="pc"
- Then 账号类型解析为 AccountType.user

#### Scenario: 查询平台消息账号类型

- Given 系统账号 JID 为 "platform@example.com"
- When 系统发起 disco#info 查询
- And 服务器返回 identity category="automation" type="notification"
- Then 账号类型解析为 AccountType.platform

#### Scenario: 查询公告号账号类型

- Given 公告号 JID 为 "announce@example.com"
- When 系统发起 disco#info 查询
- And 服务器返回 identity category="pubsub" type="service"
- Then 账号类型解析为 AccountType.announcement

#### Scenario: 查询机器人账号类型

- Given 机器人 JID 为 "bot@example.com"
- When 系统发起 disco#info 查询
- And 服务器返回 identity category="client" type="bot"
- Then 账号类型解析为 AccountType.bot

#### Scenario: disco 查询失败降级

- Given 用户 JID 为 "unknown@example.com"
- When 系统发起 disco#info 查询
- And 查询超时或失败
- Then 账号类型降级为 AccountType.user

---

### Requirement: 账号类型缓存

系统 SHALL 将账号类型信息缓存到本地数据库，减少重复查询。

#### Scenario: 缓存命中

- Given 用户 "user@example.com" 的账号类型已缓存
- And 缓存未过期（24 小时内）
- When 请求该用户的账号类型
- Then 直接返回缓存值
- And 不发起 disco#info 查询

#### Scenario: 缓存过期刷新

- Given 用户 "user@example.com" 的账号类型已缓存
- And 缓存已过期（超过 24 小时）
- When 请求该用户的账号类型
- Then 先返回缓存值
- And 后台发起 disco#info 查询刷新缓存

---

### Requirement: 会话列表系统账号展示

会话列表 SHALL 对系统账号进行差异化展示。

#### Scenario: 平台消息账号展示

- Given 会话对方是 AccountType.platform
- When 渲染会话列表项
- Then 头像显示为系统图标
- And 名称旁显示蓝色"官方"标签
- And 会话自动置顶

#### Scenario: 公告号账号展示

- Given 会话对方是 AccountType.announcement
- When 渲染会话列表项
- Then 头像显示为公告图标
- And 名称旁显示橙色"公告"标签

#### Scenario: 机器人账号展示

- Given 会话对方是 AccountType.bot
- When 渲染会话列表项
- Then 头像显示为机器人图标
- And 名称旁显示绿色"机器人"标签

---

### Requirement: 聊天页面系统账号适配

聊天页面 SHALL 根据账号类型调整交互方式。

#### Scenario: 平台消息只读模式

- Given 当前聊天对象是 AccountType.platform
- When 进入聊天页面
- Then 输入框区域隐藏
- And 显示"此账号不支持回复"提示
- And 消息长按菜单仅显示"复制"选项

#### Scenario: 公告号只读模式

- Given 当前聊天对象是 AccountType.announcement
- When 进入聊天页面
- Then 输入框区域隐藏
- And 显示"此账号不支持回复"提示
- And 消息长按菜单显示"复制"和"转发"选项

#### Scenario: 机器人正常交互模式

- Given 当前聊天对象是 AccountType.bot
- When 进入聊天页面
- Then 输入框正常显示
- And 可发送消息
- And 可能显示快捷回复按钮

#### Scenario: 文件传输助手仅文件模式

- Given 当前聊天对象是 AccountType.fileTransfer
- When 进入聊天页面
- Then 仅显示文件选择按钮
- And 隐藏文本输入和表情按钮

---

### Requirement: 联系人详情系统账号适配

联系人详情页 SHALL 对系统账号展示服务信息。

#### Scenario: 系统账号详情页

- Given 联系人是系统账号（非 AccountType.user）
- When 打开联系人详情页
- Then 显示服务介绍而非个人信息
- And 隐藏"发起视频通话"等不适用操作
- And 保留"消息设置"操作
