# im-search 规格

> 版本: 1.0
> 更新: 2025-12-23
> 状态: Baseline

消息搜索功能规格。

---

## 1. 搜索范围

### Requirement: 全局搜索

系统 SHALL 支持在所有会话中搜索消息。

#### Scenario: 全局搜索
- **GIVEN** 用户在搜索页面
- **WHEN** 输入关键词搜索
- **THEN** 在所有会话的消息中搜索
- **AND** 返回匹配的消息列表
- **AND** 按时间降序排列

---

### Requirement: 会话内搜索

系统 SHALL 支持在特定会话内搜索消息。

#### Scenario: 会话内搜索
- **GIVEN** 用户在聊天详情页
- **WHEN** 触发会话内搜索
- **THEN** 仅在当前会话中搜索
- **AND** 支持跳转到匹配消息位置

---

## 2. 搜索实现

### Requirement: SQL 层搜索

系统 SHALL 在 SQL 层实现搜索过滤，避免内存过滤。

#### Scenario: 关键词匹配
- **GIVEN** 用户输入搜索关键词
- **WHEN** 执行搜索查询
- **THEN** 使用 SQL LIKE 查询
- **AND** 在 body 字段中匹配

#### Scenario: 会话筛选
- **GIVEN** 指定会话 JID 搜索
- **WHEN** 执行搜索
- **THEN** 在 SQL WHERE 子句中筛选会话
- **AND** 区分单聊和群聊的 JID 匹配逻辑

---

### Requirement: 分页搜索

系统 SHALL 支持游标分页搜索，避免深分页性能问题。

#### Scenario: 首次搜索
- **GIVEN** 用户发起搜索
- **WHEN** 首次加载
- **THEN** 返回最新的 50 条匹配结果

#### Scenario: 加载更多
- **GIVEN** 搜索结果较多
- **WHEN** 用户下拉加载更多
- **THEN** 使用 beforeTimestamp 游标获取更早结果
- **AND** 避免 OFFSET 分页

---

## 3. 搜索结果

### Requirement: 结果展示

系统 SHALL 清晰展示搜索结果。

#### Scenario: 结果项信息
- **GIVEN** 搜索返回结果
- **WHEN** 展示结果列表
- **THEN** 显示：消息内容、发送者、时间、所属会话
- **AND** 关键词高亮显示

#### Scenario: 跳转到消息
- **GIVEN** 用户点击搜索结果
- **WHEN** 跳转到消息
- **THEN** 打开对应会话
- **AND** 滚动到目标消息位置
- **AND** 高亮显示目标消息

---

## 4. 搜索性能

### Requirement: 性能目标

系统 SHALL 满足以下性能指标：

#### Scenario: 性能基准
| 消息量 | 目标响应时间 |
|--------|-------------|
| 1 万条 | < 100ms |
| 10 万条 | < 500ms |

---

### Requirement: 搜索优化

系统 SHALL 应用必要的优化措施。

#### Scenario: 索引优化
- **GIVEN** 消息表
- **WHEN** 执行搜索
- **THEN** 利用 timestamp 索引加速排序
- **AND** 利用 conversationJid 索引加速会话筛选

#### Scenario: 结果限制
- **GIVEN** 搜索执行中
- **WHEN** 结果数量较多
- **THEN** 限制单次返回数量（默认 50）
- **AND** 提供分页加载更多

---

## 5. 搜索 UI

### Requirement: 搜索交互

系统 SHALL 提供良好的搜索交互体验。

#### Scenario: 实时搜索
- **GIVEN** 用户输入关键词
- **WHEN** 输入停止 300ms 后
- **THEN** 自动触发搜索
- **AND** 显示加载指示器

#### Scenario: 清空搜索
- **GIVEN** 搜索框有内容
- **WHEN** 点击清空按钮
- **THEN** 清空搜索框
- **AND** 清空搜索结果

#### Scenario: 无结果状态
- **GIVEN** 搜索完成
- **WHEN** 没有匹配结果
- **THEN** 显示"未找到相关消息"提示

---

## 6. 扩展能力（预留）

### Requirement: 高级搜索（Phase 2）

系统 MAY 在后续版本支持高级搜索能力。

#### Scenario: FTS5 全文搜索
- 使用 SQLite FTS5 扩展
- 支持更高效的全文搜索
- 性能提升 10-100 倍

#### Scenario: 中文分词
- 支持中文分词搜索
- 提升中文搜索准确性
