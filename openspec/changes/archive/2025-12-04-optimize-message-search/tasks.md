# 消息搜索优化 - 任务清单

## Phase 1: 基础优化 ✅ 已完成

### 1.1 DAO 层优化 ✅
- [x] 新增 `searchMessagesInConversation` 方法
- [x] 新增 `searchMessagesPaginated` 方法（游标分页）

### 1.2 Repository 层重构 ✅
- [x] 修改 `searchMessages` 使用 SQL 层筛选
- [x] 删除内存过滤逻辑
- [x] 新增 `searchMessagesPaginated` 接口

### 1.3 验证 ✅
- [x] 代码分析通过
- [x] API 向后兼容

---

## Phase 2/3: 已移至需求池

FTS5 全文搜索、拼音搜索等高级特性已移至：

`openspec/pool/pool-001-fts5-search.md`

启动条件：消息量 > 10 万条 或 用户反馈搜索慢
