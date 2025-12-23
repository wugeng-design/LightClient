# 消息搜索优化 - 技术设计

## Context

### 当前实现分析

**搜索入口** (`messages_dao.dart:238-245`):
```dart
Future<List<Message>> searchMessages(String keyword) async {
  final query = select(messages)
    ..where((m) => m.body.like('%$keyword%'))  // ❌ 全表扫描
    ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
    ..limit(100);
  return await query.get();
}
```

**会话筛选** (`message_repository_impl.dart:217-240`):
```dart
// ❌ 内存过滤，应在 SQL 层完成
if (conversationJid != null) {
  results = results.where((msg) => /* 内存过滤 */).toList();
}
```

### 性能基准

| 消息量 | 当前 LIKE 查询 | FTS5 查询 (目标) |
|--------|---------------|-----------------|
| 1 万条 | ~50ms | ~5ms |
| 10 万条 | ~500ms | ~10ms |
| 100 万条 | ~5s | ~50ms |

### 约束条件

- **平台兼容**: Native (sqlite3) + Web (sql.js) 都需支持
- **存储限制**: 移动端存储敏感，索引不宜过大
- **实时性**: 新消息应立即可搜索

---

## Goals / Non-Goals

### Goals
- Phase 1: 在现有架构下提升 20-30% 搜索性能
- Phase 2: 支持 10-100 万消息规模的毫秒级搜索
- Phase 3: 提供中文分词和拼音搜索能力

### Non-Goals
- 不实现 Elasticsearch 等外部搜索引擎（过度复杂）
- 不支持模糊拼音匹配（如 "zh" 匹配 "张"）—— Phase 3 范围外
- 不实现跨设备搜索同步

---

## Phase 1: 基础优化

### 1.1 SQL 层会话筛选

**修改**: `messages_dao.dart` 新增方法

```dart
/// 在指定会话内搜索消息（SQL 层筛选）
Future<List<Message>> searchMessagesInConversation(
  String keyword, {
  required String conversationJid,
  int limit = 100,
}) async {
  final bareJid = JidHelper.normalizeBareJid(conversationJid);
  final isGroupChat = JidHelper.isGroupJid(bareJid);

  Expression<bool> Function(Messages m) whereCondition;

  if (isGroupChat) {
    whereCondition = (m) =>
        m.body.like('%$keyword%') &
        m.type.equals('groupchat') &
        (m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%'));
  } else {
    whereCondition = (m) =>
        m.body.like('%$keyword%') &
        m.type.equals('groupchat').not() &
        ((m.fromJid.equals(bareJid) | m.fromJid.like('$bareJid/%')) |
         (m.toJid.equals(bareJid) | m.toJid.like('$bareJid/%')));
  }

  return (select(messages)
        ..where(whereCondition)
        ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
        ..limit(limit))
      .get();
}
```

### 1.2 分页搜索

```dart
/// 分页搜索（cursor-based）
Future<List<Message>> searchMessagesPaginated(
  String keyword, {
  int? beforeTimestamp,  // 游标分页
  int limit = 50,
}) async {
  var query = select(messages)
    ..where((m) => m.body.like('%$keyword%'));

  if (beforeTimestamp != null) {
    query = query..where((m) => m.timestamp.isSmallerThanValue(beforeTimestamp));
  }

  return (query
        ..orderBy([(m) => OrderingTerm.desc(m.timestamp)])
        ..limit(limit))
      .get();
}
```

### 1.3 索引优化

当前索引：
```sql
CREATE INDEX idx_messages_timestamp ON messages(timestamp DESC);
CREATE INDEX idx_messages_conversation ON messages(to_jid, timestamp DESC);
```

**无需新增索引**：LIKE '%keyword%' 无法利用 B-tree 索引，Phase 1 专注于减少内存操作。

---

## Phase 2: FTS5 全文搜索

### 2.1 FTS5 表设计

```sql
-- 创建 FTS5 虚拟表
CREATE VIRTUAL TABLE messages_fts USING fts5(
    message_id UNINDEXED,        -- 关联原消息 ID（不索引）
    searchable_content,          -- 可搜索内容（放第一列，减少列分隔开销）
    conversation_jid UNINDEXED,  -- 会话 JID（不索引，仅存储）
    tokenize = 'unicode61 remove_diacritics 2'  -- Unicode 分词器
);

-- 自定义分词器（按字分词，中文友好）
-- 注: Drift 需要使用 customStatement 或迁移脚本
```

### 2.2 分词策略对比

| 分词器 | 优点 | 缺点 | 适用场景 |
|--------|------|------|----------|
| **unicode61** | 内置，无需依赖 | 中文按字分词 | 通用，推荐 |
| **trigram** | 支持子串匹配 | 索引膨胀 3x | 需要模糊搜索 |
| **porter** | 英文词形还原 | 不支持中文 | 纯英文 |

**选择**: `unicode61`，中文按字分词，英文按空格分词。

### 2.3 索引同步机制

**方案 A: 触发器同步** (推荐)

```sql
-- 插入触发器
CREATE TRIGGER messages_fts_insert AFTER INSERT ON messages
BEGIN
    INSERT INTO messages_fts(message_id, searchable_content, conversation_jid)
    VALUES (NEW.id, NEW.body, NEW.to_jid);
END;

-- 更新触发器
CREATE TRIGGER messages_fts_update AFTER UPDATE OF body ON messages
BEGIN
    UPDATE messages_fts
    SET searchable_content = NEW.body
    WHERE message_id = NEW.id;
END;

-- 删除触发器
CREATE TRIGGER messages_fts_delete AFTER DELETE ON messages
BEGIN
    DELETE FROM messages_fts WHERE message_id = OLD.id;
END;
```

**方案 B: 应用层同步**

```dart
// 在 MessagesDao.insertMessage 中同步
Future<void> insertMessage(MessagesCompanion message) async {
  await transaction(() async {
    await into(messages).insert(message, mode: InsertMode.replace);
    await _syncToFts(message);  // 同步到 FTS
  });
}
```

**决策**: 选择方案 A（触发器），理由：
- 保证原子性
- 无需修改现有 DAO 方法
- 性能更好（SQLite 内部执行）

### 2.4 FTS5 搜索查询

```dart
/// FTS5 搜索
Future<List<Message>> searchMessagesFts(String keyword, {int limit = 100}) async {
  // 转义特殊字符
  final escaped = keyword.replaceAll('"', '""');

  // FTS5 查询语法
  final results = await customSelect(
    '''
    SELECT m.* FROM messages m
    INNER JOIN messages_fts fts ON m.id = fts.message_id
    WHERE messages_fts MATCH ?
    ORDER BY rank  -- FTS5 内置相关性排序
    LIMIT ?
    ''',
    variables: [Variable.withString('"$escaped"'), Variable.withInt(limit)],
    readsFrom: {messages},
  ).get();

  return results.map((row) => Message.fromData(row.data)).toList();
}
```

### 2.5 会话内 FTS 搜索

```dart
/// 会话内 FTS 搜索
Future<List<Message>> searchMessagesInConversationFts(
  String keyword, {
  required String conversationJid,
  int limit = 100,
}) async {
  final bareJid = JidHelper.normalizeBareJid(conversationJid);
  final escaped = keyword.replaceAll('"', '""');

  return await customSelect(
    '''
    SELECT m.* FROM messages m
    INNER JOIN messages_fts fts ON m.id = fts.message_id
    WHERE messages_fts MATCH ?
      AND fts.conversation_jid = ?
    ORDER BY rank
    LIMIT ?
    ''',
    variables: [
      Variable.withString('"$escaped"'),
      Variable.withString(bareJid),
      Variable.withInt(limit),
    ],
    readsFrom: {messages},
  ).get();
}
```

---

## Phase 3: 高级特性

### 3.1 拼音搜索架构

```
┌─────────────────────────────────────────────────────┐
│                    搜索请求                          │
│                   "zhang san"                       │
└─────────────────────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────┐
│              拼音转换器 (PinyinConverter)            │
│  输入: "zhang san"                                  │
│  输出: ["zhangsan", "张三", ...]                    │
└─────────────────────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────┐
│              FTS5 多条件查询                         │
│  WHERE fts MATCH '"zhangsan" OR "张三"'             │
└─────────────────────────────────────────────────────┘
```

### 3.2 拼音索引方案

```sql
-- 联系人/群聊名称的拼音索引
CREATE VIRTUAL TABLE names_fts USING fts5(
    entity_id UNINDEXED,     -- 联系人/群聊 JID
    entity_type UNINDEXED,   -- 'contact' | 'group'
    name,                    -- 原名称
    name_pinyin,             -- 拼音（全拼）
    name_pinyin_abbr,        -- 拼音首字母
    tokenize = 'unicode61'
);

-- 示例数据
-- entity_id: "zhangsan@example.com"
-- name: "张三"
-- name_pinyin: "zhangsan"
-- name_pinyin_abbr: "zs"
```

### 3.3 拼音转换依赖

**推荐库**: `lpinyin` (Dart)
- 支持多音字
- 体积小 (~200KB)
- 无需原生依赖

```dart
import 'package:lpinyin/lpinyin.dart';

String toPinyin(String text) {
  return PinyinHelper.getPinyinE(text, separator: '');
}

String toPinyinAbbr(String text) {
  return PinyinHelper.getShortPinyin(text);
}
```

### 3.4 后台索引维护

参考微信方案：
- 使用独立线程执行 merge 操作
- 批量索引更新（每 100 条提交一次）
- 应用切到后台时触发优化

```dart
/// 后台索引优化
class FtsIndexOptimizer {
  /// 执行 FTS5 优化（合并 segments）
  Future<void> optimize() async {
    await db.customStatement("INSERT INTO messages_fts(messages_fts) VALUES('optimize')");
  }

  /// 检查索引健康度
  Future<int> getSegmentCount() async {
    // FTS5 内部表查询
    final result = await db.customSelect(
      "SELECT * FROM messages_fts_config WHERE k='crisismerge'"
    ).getSingle();
    return result.data['v'] as int;
  }
}
```

---

## Migration Plan

### Phase 1 迁移 (无破坏性)

1. 添加新方法 `searchMessagesInConversation`
2. 修改 `MessageRepositoryImpl.searchMessages` 调用新方法
3. 删除内存过滤逻辑

**回滚**: 恢复旧方法即可。

### Phase 2 迁移

1. **数据库版本升级** (Drift migration)
   ```dart
   @override
   int get schemaVersion => 5;  // +1

   @override
   MigrationStrategy get migration => MigrationStrategy(
     onCreate: (m) async {
       await m.createAll();
       await _createFtsTriggers();
     },
     onUpgrade: (m, from, to) async {
       if (from < 5) {
         await _createFtsTable();
         await _createFtsTriggers();
         await _rebuildFtsIndex();  // 全量重建
       }
     },
   );
   ```

2. **全量索引重建** (~100ms/万条消息)
   ```dart
   Future<void> _rebuildFtsIndex() async {
     await customStatement('''
       INSERT INTO messages_fts(message_id, searchable_content, conversation_jid)
       SELECT id, body, to_jid FROM messages WHERE body != ''
     ''');
   }
   ```

3. **灰度策略**
   - 先对新用户启用
   - 监控 FTS 表大小和查询性能
   - 确认稳定后全量开放

**回滚**:
- 删除 FTS 表和触发器
- 降级 `schemaVersion`
- 恢复 LIKE 查询

---

## Open Questions

1. **Web 平台验证**: sql.js 对 FTS5 的支持程度需要实际测试
2. **存储影响**: 需要在真实数据上测量 FTS 索引占用空间
3. **拼音库选择**: `lpinyin` vs `pinyin` 需要评估包体积和准确性

---

## 参考资料

- [微信全文搜索技术优化](https://cloud.tencent.com/developer/article/2220615)
- [WCDB FTS5 Wiki](https://github.com/Tencent/wcdb/wiki/%E5%85%A8%E6%96%87%E6%90%9C%E7%B4%A2%E4%BD%BF%E7%94%A8%E6%95%99%E7%A8%8B)
- [SQLite FTS5 官方文档](https://www.sqlite.org/fts5.html)
- [Drift Custom Queries](https://drift.simonbinder.eu/docs/using-sql/custom_queries/)
