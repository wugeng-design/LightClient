# im-messaging 规格

> 版本: 1.0
> 更新: 2025-12-23
> 状态: Baseline

消息收发、存储、同步的核心功能规格。

---

## 1. 消息发送

### Requirement: 发送文本消息

系统 SHALL 支持发送纯文本消息到单聊和群聊。

#### Scenario: 发送成功
- **GIVEN** 用户已连接 XMPP 服务器
- **WHEN** 用户发送文本消息
- **THEN** 消息立即保存到本地（状态=sending）
- **AND** 消息序列化为 XMPP XML 并发送
- **AND** 收到服务器确认后状态更新为 sent

#### Scenario: 发送失败
- **GIVEN** 网络中断或服务器不可达
- **WHEN** 用户发送消息
- **THEN** 消息状态更新为 failed
- **AND** 用户可以选择重发

#### Scenario: 乐观更新
- **GIVEN** 消息发送中
- **WHEN** 消息刚创建
- **THEN** 消息立即显示在聊天界面（状态指示器显示发送中）

---

### Requirement: 重发失败消息

系统 SHALL 支持重发发送失败的消息。

#### Scenario: 重发文本消息
- **GIVEN** 文本消息状态为 failed
- **WHEN** 用户点击重发
- **THEN** 消息状态更新为 sending
- **AND** 重新发送到服务器

#### Scenario: 重发媒体消息
- **GIVEN** 媒体消息状态为 failed
- **WHEN** 用户点击重发
- **THEN** 检查本地文件是否存在
- **AND** 重新上传媒体并发送消息

---

### Requirement: 撤回消息

系统 SHALL 支持撤回已发送的消息（XEP-0424）。

#### Scenario: 撤回成功
- **GIVEN** 消息已发送且在可撤回时限内
- **WHEN** 用户撤回消息
- **THEN** 发送撤回请求到服务器
- **AND** 本地消息状态更新为 retracted
- **AND** 消息内容替换为"消息已撤回"

#### Scenario: 收到撤回通知
- **GIVEN** 收到对方的撤回请求
- **WHEN** 处理撤回 stanza
- **THEN** 更新本地消息状态为 retracted

---

### Requirement: 编辑消息

系统 SHALL 支持编辑已发送的消息（XEP-0308）。

#### Scenario: 编辑成功
- **GIVEN** 消息已发送且可编辑
- **WHEN** 用户编辑消息内容
- **THEN** 发送更正消息到服务器
- **AND** 本地消息内容更新
- **AND** 显示"已编辑"标记

---

## 2. 消息接收

### Requirement: 接收实时消息

系统 SHALL 实时接收并处理入站消息。

#### Scenario: 接收单聊消息
- **GIVEN** XMPP 连接已建立
- **WHEN** 收到消息 stanza
- **THEN** 解析消息内容（body, 时间戳, 发送者）
- **AND** 保存到本地数据库
- **AND** 更新会话列表
- **AND** 发布 MessageReceived 事件

#### Scenario: 接收群聊消息
- **GIVEN** 用户已加入群组
- **WHEN** 收到群消息 stanza
- **THEN** 解析发送者 occupant JID
- **AND** 保存到本地数据库
- **AND** 更新群会话

#### Scenario: 消息去重
- **GIVEN** 收到消息
- **WHEN** 本地已存在相同 stanzaId 的消息
- **THEN** 跳过存储，避免重复

---

### Requirement: 消息回执

系统 SHALL 支持消息已读回执（XEP-0333）。

#### Scenario: 发送已读回执
- **GIVEN** 用户查看了消息
- **WHEN** 消息进入可视区域
- **THEN** 发送已读回执给发送方

#### Scenario: 接收已读回执
- **GIVEN** 收到已读回执
- **WHEN** 处理回执 stanza
- **THEN** 更新对应消息状态为 read

---

## 3. 消息存储

### Requirement: 本地持久化

系统 SHALL 将消息持久化到本地 SQLite 数据库。

#### Scenario: 存储消息
- **GIVEN** 收到或发送消息
- **WHEN** 消息通过处理管道
- **THEN** 保存到 Messages 表
- **AND** 包含：messageId, stanzaId, conversationJid, body, timestamp, status, type

#### Scenario: 查询消息
- **GIVEN** 用户打开会话
- **WHEN** 加载消息列表
- **THEN** 从数据库按时间倒序查询
- **AND** 支持分页加载

---

### Requirement: 消息分页

系统 SHALL 支持大数据量下的高效分页。

#### Scenario: 首次加载
- **GIVEN** 用户打开会话
- **WHEN** 首次加载
- **THEN** 获取最新 50 条消息

#### Scenario: 加载更多历史
- **GIVEN** 用户滚动到列表顶部
- **WHEN** 触发加载更多
- **THEN** 使用 beforeMessageId 游标获取更早消息
- **AND** 避免 offset 分页的性能问题

---

## 4. 历史同步 (MAM)

### Requirement: MAM 同步

系统 SHALL 使用 MAM (XEP-0313) 同步历史消息。

#### Scenario: 启动时同步
- **GIVEN** 应用启动且连接成功
- **WHEN** 初始化完成
- **THEN** 从上次同步点开始拉取历史消息
- **AND** 使用时间片任务隔离

#### Scenario: 反向分页
- **GIVEN** 需要同步大量历史
- **WHEN** 执行 MAM 查询
- **THEN** 使用 `before` 参数从最新向历史分页
- **AND** 每页 50 条，直到 complete=true

#### Scenario: 断点续传
- **GIVEN** 同步任务中断
- **WHEN** 下次启动
- **THEN** 从中断点继续（使用 pagingBeforeId 游标）
- **AND** 创建新时间片任务处理新区间

---

### Requirement: 增量同步

系统 SHALL 支持增量消息同步。

#### Scenario: 空洞检测
- **GIVEN** 在线状态收到消息
- **WHEN** 检测到 stanzaId 不连续
- **THEN** 触发增量补全查询
- **AND** 填补丢失的消息

---

## 5. 消息搜索

### Requirement: 全文搜索

系统 SHALL 支持消息内容的全文搜索。

#### Scenario: 全局搜索
- **GIVEN** 用户输入搜索关键词
- **WHEN** 执行搜索
- **THEN** 在所有会话中搜索
- **AND** 返回匹配的消息列表（按时间降序）

#### Scenario: 会话内搜索
- **GIVEN** 用户在特定会话中搜索
- **WHEN** 执行搜索
- **THEN** 仅在该会话内搜索
- **AND** 支持跳转到消息位置

#### Scenario: 搜索分页
- **GIVEN** 搜索结果较多
- **WHEN** 用户下拉加载更多
- **THEN** 使用时间戳游标分页
- **AND** 避免深分页性能问题

---

## 6. 消息状态

### Requirement: 状态流转

消息 SHALL 遵循以下状态流转：

#### Scenario: 发送状态流
- `sending` → `sent` → `delivered` → `read`
- `sending` → `failed`

#### Scenario: 接收状态流
- `received` → `read`

#### Scenario: 特殊状态
- `retracted`: 消息已撤回
- `edited`: 消息已编辑

---

## 7. 未读计数

### Requirement: 未读管理

系统 SHALL 准确维护未读消息计数。

#### Scenario: 计算未读数
- **GIVEN** 会话存在未读消息
- **WHEN** 查询未读数
- **THEN** 返回状态为 received 且未标记已读的消息数

#### Scenario: 清除未读
- **GIVEN** 用户打开会话
- **WHEN** 消息显示在界面
- **THEN** 批量标记为已读
- **AND** 更新会话未读数为 0

#### Scenario: 总未读数
- **GIVEN** 多个会话有未读消息
- **WHEN** 查询总未读数
- **THEN** 返回所有会话未读数之和
