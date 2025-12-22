# Change: 消息搜索性能优化 (Phase 1)

## Status: ✅ 已完成

## Why

当前消息搜索存在内存筛选问题：
1. 会话内搜索在内存中过滤，数据传输量大
2. 无分页支持，深翻页性能差

## What Changes

### Phase 1: SQL层筛选 + 游标分页 ✅

- 将会话筛选逻辑从内存移至 SQL 层
- 添加游标分页 (`beforeTimestamp`)
- 群聊/单聊区分查询

### Phase 2/3: 已移至需求池

FTS5 全文搜索等高级优化已移至 `openspec/pool/pool-001-fts5-search.md`，
待消息量超过 10 万条时再考虑启动。

## Impact

- **修改文件**:
  - `messages_dao.dart` - 新增 2 个搜索方法
  - `message_repository_impl.dart` - 移除内存筛选
  - `message_repository.dart` - 新增分页接口

## 完成记录

- 日期: 2024-12-02
- 分支: `feature/optimize-message-search`
- 改动: +137 行, -16 行
