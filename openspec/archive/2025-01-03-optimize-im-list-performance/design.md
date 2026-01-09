# Design: IM List Performance Optimization

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                    Performance Optimization Layers              │
├─────────────────────────────────────────────────────────────────┤
│  Layer 1: Style Constants (MessageStyles) [全局缓存]            │
│  ├─ Static const: BorderRadius, EdgeInsets, BoxConstraints     │
│  └─ Dynamic cache: TextStyle, BoxDecoration (by color value)   │
├─────────────────────────────────────────────────────────────────┤
│  Layer 2: Session Cache (ChatSessionCache) [会话级缓存]         │
│  ├─ messages: Map<String, ImMessage> (O(1) 查找)               │
│  ├─ cacheKey: 消息列表变化检测                                  │
│  ├─ imageSizes: 图片尺寸缓存（预留）                            │
│  └─ runGuarded(): 操作防重入保护                               │
├─────────────────────────────────────────────────────────────────┤
│  Layer 3: Optional Semantics Control                            │
│  └─ ExcludeSemantics: reduce RenderIndexedSemantics calls      │
└─────────────────────────────────────────────────────────────────┘

缓存生命周期：
┌──────────────────┬──────────────────┬────────────────────────────┐
│ 缓存类型         │ 生命周期         │ 清理时机                    │
├──────────────────┼──────────────────┼────────────────────────────┤
│ MessageStyles    │ 应用级（全局）    │ 主题切换 / 低内存警告       │
│ ChatSessionCache │ 会话级           │ 退出聊天页面 (dispose)      │
│ ImageMessageBubble._sizeCache │ 静态 │ 退出聊天页面               │
└──────────────────┴──────────────────┴────────────────────────────┘
```

## Component Design

### 1. MessageStyles

**位置**: `lib/features/im_v2/presentation/theme/message_styles.dart`

**设计原则**:
- 所有可 const 的值使用 static const
- 动态值使用 Map 缓存，key 为 `color.toARGB32()`
- 提供 `clearAllCaches()` 方法用于主题切换/页面退出

**结构**:

```dart
class MessageStyles {
  // 1. 静态常量区
  static const bubbleRadius = BorderRadius.all(Radius.circular(12));
  static const bubblePadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
  static const bubbleConstraints = BoxConstraints(maxWidth: 280);

  // 2. 缓存区
  static final Map<int, TextStyle> _bodyTextCache = {};
  static final Map<String, BoxDecoration> _bubbleDecorationCache = {};

  // 3. 获取方法
  static TextStyle bodyText(Color color) {
    return _bodyTextCache.putIfAbsent(
      color.toARGB32(),
      () => TextStyle(fontSize: 15, color: color, height: 1.4),
    );
  }

  static BoxDecoration bubble(Color color, {BorderRadius? radius}) {
    final key = '${color.toARGB32()}_${identityHashCode(radius ?? bubbleRadius)}';
    return _bubbleDecorationCache.putIfAbsent(
      key,
      () => BoxDecoration(color: color, borderRadius: radius ?? bubbleRadius),
    );
  }

  // 4. 缓存管理
  static void clearAllCaches() { ... }
}
```

### 2. ChatSessionCache（会话级缓存管理器）

**位置**: `lib/features/im_v2/presentation/pages/mixins/chat_session_cache.dart`

**设计原则**:
- 统一管理会话级别的所有缓存
- 类型安全（`Map<String, ImMessage>` 而非 `dynamic`）
- 单一 dispose 入口
- 可复用的防重入保护

**结构**:

```dart
class ChatSessionCache {
  // 1. 消息缓存（O(1) 查找）
  final Map<String, ImMessage> _messages = {};
  ImMessage? getMessage(String id) => _messages[id];
  void updateMessages(List<ImMessage> messages) { ... }

  // 2. 缓存 key（避免重复计算）
  String? _lastMessagesCacheKey;
  bool needsRecompute(String newCacheKey) { ... }
  static String buildCacheKey(List<ImMessage> messages) { ... }

  // 3. 图片尺寸缓存（预留）
  final Map<String, Size> _imageSizes = {};
  Size getOrComputeImageSize(String messageId, double maxWidth, Size Function() compute) { ... }

  // 4. 操作防重入
  final Set<String> _runningOperations = {};
  Future<T?> runGuarded<T>(String operationId, Future<T> Function() operation) { ... }

  // 5. 生命周期
  void dispose() { ... }
}
```

**使用示例**:

```dart
// ChatMessageListMixin 中
final cacheKey = ChatSessionCache.buildCacheKey(messages);
if (sessionCache.needsRecompute(cacheKey)) {
  messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
  sessionCache.updateMessages(messages);
  // ... 执行转换
}

// ChatDetailPage 中
Future<void> _markConversationAsRead() async {
  await sessionCache.runGuarded('markAsRead', () async {
    await actions.markConversationAsRead(conversationId);
  });
}

ImMessage? _lookupMessage(String messageId) {
  return sessionCache.getMessage(messageId);
}
```

## File Changes Summary

### 已完成的修改

| 文件 | 修改内容 |
|------|---------|
| `chat_session_cache.dart` | **新建** 会话级缓存管理器 |
| `chat_detail_base.dart` | 添加 `sessionCache: ChatSessionCache` |
| `chat_message_list_mixin.dart` | 使用 `sessionCache` 替代分散的缓存 |
| `chat_detail_page.dart` | 使用 `sessionCache.runGuarded()` + `getMessage()` |
| `message_styles.dart` | **新建** 样式常量和缓存类 |
| `FLUTTER_LIST_PERFORMANCE_GUIDE.md` | **新建** 性能优化规范文档 |

### 待修改的文件（Phase 2: 样式迁移）

| 文件 | 修改内容 |
|------|---------|
| `rich_text_message_bubble.dart` | 使用 MessageStyles |
| `reply_message_bubble.dart` | 使用 MessageStyles |
| `image_message_bubble.dart` | 使用 MessageStyles |
| `edited_message_bubble.dart` | 使用 MessageStyles |
| `retracted_message_bubble.dart` | 使用 MessageStyles |
| `message_bubble_builders.dart` | 使用 MessageStyles |
| `chat_builders_factory.dart` | 使用 MessageStyles |

## Trade-offs

### 选择 1: 缓存粒度

**选项 A**: 全局缓存（当前选择）
- 优点：简单，缓存命中率高
- 缺点：内存占用略高，需手动清除

**选项 B**: 组件级缓存
- 优点：自动随组件销毁
- 缺点：缓存命中率低，实现复杂

**决策**: 选择 A，因为颜色种类有限（亮色/暗色主题各几种），内存可控。

### 选择 2: 缓存 Key 设计

**选项 A**: 简单 key（count_firstId_lastId）
- 优点：计算快
- 缺点：中间变化检测不到

**选项 B**: 完整 key（含时间戳，当前选择）
- 优点：更精确
- 缺点：略长

**决策**: 选择 B，因为消息状态变化（如发送中→已发送）需要触发更新。

## Verification

### 性能验证

```bash
# Profile 模式运行
flutter run --profile

# 打开 DevTools，观察：
# 1. Timeline → Frame Build/Layout 时间
# 2. Memory → GC 频率
# 3. Performance Overlay → 帧率
```

### 缓存命中率验证

```dart
// 在 MessageStyles 中已提供
print('Cache stats: ${MessageStyles.cacheStats}');
print('Total cache size: ${MessageStyles.totalCacheSize}');
```
