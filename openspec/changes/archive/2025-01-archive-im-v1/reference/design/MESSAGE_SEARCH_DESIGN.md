# 消息搜索功能设计

> 创建时间: 2025-11-16
> 状态: 已实现
> 版本: 1.0.0

## 1. 功能概述

### 背景
用户需要在大量历史消息中快速找到特定内容，支持按关键词、时间范围、会话进行搜索。

### 目标
- 提供快速、准确的消息搜索体验
- 支持本地数据库和服务器 MAM 存档的混合搜索
- 支持高级过滤条件（时间、会话、关键词）

### 用户场景
1. 用户想要查找上周提到"会议时间"的消息
2. 用户想要搜索与特定联系人的所有包含"项目"的对话
3. 用户想要查找某个日期范围内的重要消息

## 2. 技术方案

### 架构设计

```
┌─────────────────────┐
│    ImSearchPage     │
│   (Presentation)    │
└──────────┬──────────┘
           │
┌──────────▼──────────┐
│    ImNotifier       │
│ searchMessages()    │
└──────────┬──────────┘
           │
┌──────────▼──────────┐
│   ImRepository      │
│ searchMessages()    │
└──────────┬──────────┘
           │
     ┌─────┴─────┐
     ▼           ▼
┌─────────┐ ┌─────────┐
│ Local   │ │ Server  │
│ SQLite  │ │  MAM    │
└─────────┘ └─────────┘
           │
     ┌─────┴─────┐
     ▼           ▼
┌─────────────────────┐
│ MessageSearchResult │
│   (合并+去重)        │
└─────────────────────┘
```

### Domain 层

```dart
// 搜索过滤条件
class MAMSearchFilter {
  final String keyword;
  final String? withJid;
  final DateTime? startTime;
  final DateTime? endTime;
  final int limit;
}

// 搜索结果
class MessageSearchResult {
  final List<ImMessage> messages;
  final bool hasMore;
  final SearchSource source;  // local/server/combined
  final String keyword;
  final int? totalCount;

  // 合并两个结果（去重）
  MessageSearchResult mergeWith(MessageSearchResult other);
}

// Repository 接口
abstract class ImRepository {
  Future<MessageSearchResult> searchMessages({
    required String keyword,
    String? withJid,
    DateTime? startTime,
    DateTime? endTime,
    bool searchServer = true,
    int limit = 100,
  });
}
```

### Data 层

```dart
// 本地数据库搜索
class MessagesDao {
  Future<List<Message>> searchMessages({
    required String keyword,
    String? withJid,
    DateTime? startTime,
    DateTime? endTime,
    int limit = 100,
  }) async {
    // 使用 LIKE 语句搜索
    // SELECT * FROM messages
    // WHERE body LIKE '%keyword%'
    // AND timestamp BETWEEN startTime AND endTime
  }
}

// 服务器 MAM 搜索
class XmppDataSource {
  Future<MessageSearchResult> searchMessageArchive(MAMSearchFilter filter);
}
```

### Presentation 层

```dart
// Provider 方法
class ImNotifier {
  Future<MessageSearchResult> searchMessages({
    required String keyword,
    String? withJid,
    DateTime? startTime,
    DateTime? endTime,
    bool searchServer = true,
    int limit = 100,
  }) async {
    // 1. 先搜索本地
    final localResult = await _repository.searchMessages(
      keyword: keyword,
      searchServer: false,
    );

    // 2. 如果需要，搜索服务器
    if (searchServer) {
      final serverResult = await _repository.searchMessages(
        keyword: keyword,
        searchServer: true,
      );
      // 3. 合并结果
      return localResult.mergeWith(serverResult);
    }

    return localResult;
  }
}
```

## 3. 搜索策略

### 混合搜索算法

```
1. 本地搜索（快速，离线可用）
   ├─ SQLite LIKE 查询
   ├─ 支持全文匹配
   └─ 结果立即返回

2. 服务器搜索（完整，需要网络）
   ├─ MAM 协议时间范围查询
   ├─ 客户端关键词过滤（MAM不支持文本搜索）
   └─ 分页加载

3. 结果合并
   ├─ 按消息ID去重
   ├─ 按时间倒序排序
   └─ 标记来源（local/server/combined）
```

### MAM 协议限制

XEP-0313 Message Archive Management 标准不支持文本内容搜索，因此采用：

1. 发送 MAM 查询获取时间范围内的消息
2. 客户端过滤包含关键词的消息
3. 合并本地结果确保完整性

## 4. UI 设计

### 搜索页面

```dart
class ImSearchPage extends ConsumerStatefulWidget {
  // 功能：
  // - 搜索输入框（实时搜索/手动搜索）
  // - 高级过滤器（时间范围、会话选择）
  // - 结果列表（消息预览+高亮关键词）
  // - 点击跳转到原消息位置
}
```

### 搜索结果展示

- 显示消息发送者和时间
- 高亮匹配的关键词
- 显示消息上下文（前后几个字）
- 支持点击跳转到聊天详情页

## 5. 性能优化

### 本地搜索优化
- 使用数据库索引（body, timestamp）
- 限制结果数量（默认100条）
- 分页加载

### 服务器搜索优化
- 缓存服务器结果
- 避免重复查询相同时间范围
- 超时控制（10秒）

### 内存优化
- 结果去重使用 Set
- 延迟加载消息详情
- 及时释放搜索结果

## 6. 错误处理

```dart
try {
  final result = await searchMessages(keyword: '...');
} catch (e) {
  if (e is NetworkException) {
    // 使用本地搜索结果
  } else if (e is TimeoutException) {
    // 返回已获取的部分结果
  } else {
    // 显示错误通知
  }
}
```

## 7. 使用示例

### 基础搜索
```dart
final result = await imNotifier.searchMessages(
  keyword: '会议',
);
print('找到 ${result.messages.length} 条消息');
```

### 高级搜索
```dart
final result = await imNotifier.searchMessages(
  keyword: '项目进度',
  withJid: 'colleague@example.com',
  startTime: DateTime(2025, 11, 1),
  endTime: DateTime(2025, 11, 15),
  searchServer: true,
  limit: 50,
);
```

### UI 集成
```dart
// 在 Widget 中使用
Consumer(
  builder: (context, ref, child) {
    return TextField(
      onSubmitted: (keyword) async {
        final result = await ref.read(imProvider.notifier)
            .searchMessages(keyword: keyword);
        // 显示结果
      },
    );
  },
)
```

## 8. 测试计划

### 单元测试
- [x] MessageSearchResult 去重逻辑
- [x] MAMSearchFilter 参数验证
- [x] 本地数据库 LIKE 查询

### 集成测试
- [x] 本地+服务器混合搜索
- [x] 结果合并正确性
- [x] 错误恢复机制

### 性能测试
- [ ] 10000+ 消息搜索性能
- [ ] 内存使用监控
- [ ] 网络延迟处理

## 9. 已知限制

1. **MAM 不支持全文搜索** - 需要客户端过滤
2. **大量结果性能问题** - 建议使用时间范围限制
3. **离线搜索受限** - 只能搜索本地已缓存消息

## 10. 未来改进

- [ ] 添加正则表达式搜索支持
- [ ] 实现搜索历史记录
- [ ] 添加搜索建议/自动完成
- [ ] 支持多关键词 AND/OR 搜索
- [ ] 集成全文搜索引擎（如 FTS5）
