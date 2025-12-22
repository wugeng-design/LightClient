# POOL-001: FTS5 全文搜索优化

> 状态: 池化 | 来源: optimize-message-search Phase 2/3 | 日期: 2024-12-02

## 背景

Phase 1 (SQL层筛选+游标分页) 已完成，满足当前需求。

当消息量超过 10 万条时，`LIKE '%keyword%'` 查询会变慢，届时可启动此优化。

## Phase 2: FTS5 全文搜索

**预估工作量**: 8-12h

### 技术方案

```sql
-- FTS5 虚拟表
CREATE VIRTUAL TABLE messages_fts USING fts5(
    message_id UNINDEXED,
    searchable_content,
    conversation_jid UNINDEXED,
    tokenize = 'unicode61'  -- 中文按字分词
);

-- 触发器同步
CREATE TRIGGER messages_fts_insert AFTER INSERT ON messages
BEGIN
    INSERT INTO messages_fts VALUES (NEW.id, NEW.body, NEW.to_jid);
END;
```

### 预期收益

| 消息量 | LIKE 查询 | FTS5 查询 |
|--------|----------|-----------|
| 10 万条 | ~500ms | ~10ms |
| 100 万条 | ~5s | ~20ms |

### 实施步骤

1. 数据库迁移：创建 FTS5 表和触发器
2. 历史数据迁移：填充现有消息到 FTS 表
3. DAO 层：新增 `searchMessagesFts` 方法
4. Repository 层：根据消息量自动选择查询策略
5. 测试验证

### 风险

- 存储空间增加 1.5-2 倍
- Web 平台需验证 sql.js FTS5 支持

---

## Phase 3: 高级搜索特性

**预估工作量**: 12-16h

### 3.1 拼音搜索

- 联系人/群聊名称支持拼音首字母搜索
- 需要拼音转换库 (如 pinyin)
- 建立拼音索引表

### 3.2 相关性排序

- 利用 FTS5 内置 BM25 算法
- 标题匹配权重 > 内容匹配
- 最近消息权重更高

### 3.3 后台索引维护

- 异步构建/重建索引
- 增量更新优化
- 索引健康检查

---

## 启动条件

满足以下任一条件时考虑启动：

- [ ] 单用户消息量超过 10 万条
- [ ] 用户反馈搜索响应慢 (>1s)
- [ ] 产品需要相关性排序功能
- [ ] 需要拼音搜索能力

---

## 参考资料

- [SQLite FTS5 文档](https://www.sqlite.org/fts5.html)
- [微信 WCDB FTS 优化](https://cloud.tencent.com/developer/article/1905553)
- 原始设计: `changes/archive/*/optimize-message-search/design.md`
