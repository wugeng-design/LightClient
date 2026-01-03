# Flutter 列表性能优化规范

> 适用于 IM 消息列表、动态流、商品列表等高频滚动场景

## 一、核心原则

### 1.1 性能目标

| 指标 | 目标值 | 说明 |
|------|--------|------|
| 单帧 Build 时间 | < 8ms | 16ms 帧预算的一半 |
| 单帧 Layout 时间 | < 4ms | 留余量给 Paint |
| 单帧 Paint 时间 | < 4ms | 留余量给 GPU |
| GC 频率 | < 100次/分钟 | 避免 GC 导致的卡顿 |
| 滚动帧率 | 60fps (无红条) | Performance Overlay 验证 |

### 1.2 三大敌人

```
┌─────────────────────────────────────────────────────────────┐
│  敌人 1: 临时对象创建                                         │
│  ────────────────────                                        │
│  每次 build 创建 TextStyle、BoxDecoration、EdgeInsets 等      │
│  → 触发频繁 GC → 帧率下降                                     │
├─────────────────────────────────────────────────────────────┤
│  敌人 2: 不必要的 Widget 重建                                 │
│  ────────────────────────                                    │
│  数据变化 → 整个列表重建 → Build 时间过长                      │
├─────────────────────────────────────────────────────────────┤
│  敌人 3: 过重的 build 方法                                    │
│  ────────────────────                                        │
│  在 build 中执行计算、创建闭包、遍历集合                        │
│  → 阻塞 UI 线程                                              │
└─────────────────────────────────────────────────────────────┘
```

---

## 二、强制规则 (MUST)

### 2.1 使用 const 构造函数

```dart
// ❌ 错误：每次 build 创建新对象
Container(
  padding: EdgeInsets.all(16),
  child: SizedBox(height: 8),
)

// ✅ 正确：使用 const
Container(
  padding: const EdgeInsets.all(16),
  child: const SizedBox(height: 8),
)
```

### 2.2 预定义 BorderRadius

```dart
// ❌ 错误：BorderRadius.circular() 不支持 const
decoration: BoxDecoration(
  borderRadius: BorderRadius.circular(12),
)

// ✅ 正确：使用 BorderRadius.all + Radius.circular
// 定义在类顶部或样式常量类中
static const _radius12 = BorderRadius.all(Radius.circular(12));

decoration: BoxDecoration(
  borderRadius: _radius12,
)
```

### 2.3 缓存动态样式

```dart
// ❌ 错误：每次 build 创建新 TextStyle
Text(
  'Hello',
  style: TextStyle(
    fontSize: 14,
    color: theme.textColor,  // 动态颜色
  ),
)

// ✅ 正确：使用缓存
Text(
  'Hello',
  style: StyleCache.body(theme.textColor),
)

// StyleCache 实现
class StyleCache {
  static final Map<int, TextStyle> _bodyCache = {};

  static TextStyle body(Color color) {
    return _bodyCache.putIfAbsent(
      color.value,
      () => TextStyle(fontSize: 14, color: color),
    );
  }
}
```

### 2.4 避免在 build 中创建闭包

```dart
// ❌ 错误：每次 build 创建新闭包
GestureDetector(
  onTap: () => onItemTap(item.id),
  child: ...,
)

// ✅ 正确：使用方法引用或 final 变量
GestureDetector(
  onTap: _handleTap,  // 方法引用
  child: ...,
)

void _handleTap() => onItemTap(item.id);

// 或者对于列表项，使用 GestureDetector + Callback 封装
class TappableItem extends StatelessWidget {
  final String itemId;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onTap(itemId),  // 这里可以接受，因为整个 Widget 是轻量的
      child: ...,
    );
  }
}
```

### 2.5 避免在 build 中遍历集合

```dart
// ❌ 错误：build 中遍历
@override
Widget build(BuildContext context) {
  final total = items.fold(0, (sum, item) => sum + item.count);
  final filtered = items.where((i) => i.isActive).toList();

  return Column(children: filtered.map((i) => ItemWidget(i)).toList());
}

// ✅ 正确：预计算或使用缓存
// 方案 A：在数据层预计算
class ItemListState {
  final List<Item> items;
  late final int total = items.fold(0, (sum, item) => sum + item.count);
  late final List<Item> activeItems = items.where((i) => i.isActive).toList();
}

// 方案 B：使用 ListView.builder 避免 .map().toList()
ListView.builder(
  itemCount: items.length,
  itemBuilder: (context, index) => ItemWidget(items[index]),
)
```

---

## 三、推荐规则 (SHOULD)

### 3.1 使用 RepaintBoundary 隔离重绘

```dart
// 对于复杂的、独立的组件（如图片、视频缩略图）
RepaintBoundary(
  child: ComplexImageWidget(...),
)
```

**何时使用**：
- ✅ 图片/视频消息
- ✅ 动画组件
- ✅ 频繁更新但其他部分不变的组件
- ❌ 简单文本（过度使用增加内存）

### 3.2 使用 AutomaticKeepAlive 保持状态

```dart
// 对于需要保持状态的列表项（如播放中的视频）
class VideoMessage extends StatefulWidget {
  @override
  State createState() => _VideoMessageState();
}

class _VideoMessageState extends State<VideoMessage>
    with AutomaticKeepAliveClientMixin {

  @override
  bool get wantKeepAlive => _isPlaying;  // 播放时保持

  @override
  Widget build(BuildContext context) {
    super.build(context);  // 必须调用
    return ...;
  }
}
```

### 3.3 使用 ExcludeSemantics 减少开销

```dart
// 对于纯装饰性或无障碍不需要的组件
ExcludeSemantics(
  child: DecorativeBackground(...),
)

// 对于整个列表（调试时）
ExcludeSemantics(
  excluding: kDebugMode,  // 仅调试时排除
  child: MessageList(...),
)
```

### 3.4 预计算布局尺寸

```dart
// ❌ 错误：每次 build 计算
@override
Widget build(BuildContext context) {
  final width = MediaQuery.of(context).size.width * 0.7;
  final height = calculateHeight(message);

  return SizedBox(width: width, height: height, ...);
}

// ✅ 正确：缓存计算结果
class ImageMessage extends StatelessWidget {
  static final Map<String, Size> _sizeCache = {};

  Size _getSize(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final key = '${message.id}_${screenWidth.toInt()}';

    return _sizeCache.putIfAbsent(key, () => _calculateSize(screenWidth));
  }

  @override
  Widget build(BuildContext context) {
    final size = _getSize(context);
    return SizedBox(width: size.width, height: size.height, ...);
  }
}
```

---

## 四、禁止规则 (MUST NOT)

### 4.1 禁止在 itemBuilder 中使用 context.watch 全局状态

```dart
// ❌ 禁止：任何用户更新都会重建所有消息
ListView.builder(
  itemBuilder: (context, index) {
    final user = context.watch<UserProvider>().getUser(message.authorId);
    return MessageWidget(message: message, user: user);
  },
)

// ✅ 正确：使用局部监听或 Selector
ListView.builder(
  itemBuilder: (context, index) {
    return Consumer<UserProvider>(
      // 只监听特定用户
      selector: (_, provider) => provider.getUser(message.authorId),
      builder: (context, user, child) {
        return MessageWidget(message: message, user: user);
      },
    );
  },
)

// 或使用 Riverpod 的 family
final userProvider = FutureProvider.family<User, String>((ref, id) => ...);

// 在 itemBuilder 中
Consumer(
  builder: (context, ref, _) {
    final user = ref.watch(userProvider(message.authorId));
    return ...;
  },
)
```

### 4.2 禁止在 build 中创建大量中间集合

```dart
// ❌ 禁止：创建 3 个中间集合
return messages
    .where((m) => m.isVisible)      // Iterable 1
    .map((m) => convertMessage(m))  // Iterable 2
    .toList();                      // List 3

// ✅ 正确：单次遍历
final result = <Message>[];
for (final m in messages) {
  if (m.isVisible) {
    result.add(convertMessage(m));
  }
}
return result;
```

### 4.3 禁止频繁调用 setState 或 notifyListeners

```dart
// ❌ 禁止：每条消息状态变化都触发
void onMessageStatusChanged(String id, Status status) {
  setState(() {
    messages.firstWhere((m) => m.id == id).status = status;
  });
}

// ✅ 正确：批量更新 + 防抖
final _pendingUpdates = <String, Status>{};
Timer? _updateTimer;

void onMessageStatusChanged(String id, Status status) {
  _pendingUpdates[id] = status;
  _updateTimer?.cancel();
  _updateTimer = Timer(const Duration(milliseconds: 100), _applyUpdates);
}

void _applyUpdates() {
  setState(() {
    for (final entry in _pendingUpdates.entries) {
      messages.firstWhere((m) => m.id == entry.key).status = entry.value;
    }
    _pendingUpdates.clear();
  });
}
```

---

## 五、样式系统架构

### 5.1 目录结构

```
lib/features/im_v2/presentation/theme/
├── im_design_tokens.dart      # 颜色、尺寸等设计令牌
├── message_styles.dart        # 消息组件样式常量和缓存
└── message_decorations.dart   # BoxDecoration 等装饰缓存（可选，可合并到 styles）
```

### 5.2 样式常量类模板

```dart
/// 消息样式常量
///
/// 设计原则：
/// 1. 所有 const 可用的值定义为 static const
/// 2. 动态值（依赖颜色等）使用 Map 缓存
/// 3. 主题切换时调用 clearCache()
class MessageStyles {
  MessageStyles._();

  // =========================================================================
  // 1. 静态常量区：可使用 const 的值
  // =========================================================================

  // 圆角
  static const bubbleRadius = BorderRadius.all(Radius.circular(12));

  // 内边距
  static const bubblePadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

  // 约束
  static const bubbleMaxWidth = BoxConstraints(maxWidth: 280);

  // =========================================================================
  // 2. 缓存区：动态值的缓存
  // =========================================================================

  static final Map<int, TextStyle> _textStyleCache = {};
  static final Map<String, BoxDecoration> _decorationCache = {};

  // =========================================================================
  // 3. 获取方法：返回缓存的样式
  // =========================================================================

  /// 获取消息文本样式
  ///
  /// [color] 文本颜色（来自主题）
  static TextStyle bodyText(Color color) {
    return _textStyleCache.putIfAbsent(
      color.value,
      () => TextStyle(fontSize: 15, color: color, height: 1.4),
    );
  }

  /// 获取消息气泡装饰
  ///
  /// [color] 气泡背景色
  /// [radius] 圆角，默认使用 bubbleRadius
  static BoxDecoration bubble(Color color, {BorderRadius? radius}) {
    final r = radius ?? bubbleRadius;
    final key = '${color.value}_${identityHashCode(r)}';
    return _decorationCache.putIfAbsent(
      key,
      () => BoxDecoration(color: color, borderRadius: r),
    );
  }

  // =========================================================================
  // 4. 缓存管理
  // =========================================================================

  /// 清除所有缓存
  ///
  /// 在以下情况调用：
  /// - 主题切换
  /// - 退出聊天页面
  /// - 内存警告
  static void clearCache() {
    _textStyleCache.clear();
    _decorationCache.clear();
  }

  /// 缓存统计（调试用）
  static Map<String, int> get cacheStats => {
    'textStyles': _textStyleCache.length,
    'decorations': _decorationCache.length,
  };
}
```

### 5.3 使用示例

```dart
class RichTextMessageBubble extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Container(
      // ✅ 使用静态常量
      constraints: MessageStyles.bubbleMaxWidth,
      padding: MessageStyles.bubblePadding,

      // ✅ 使用缓存方法
      decoration: MessageStyles.bubble(
        isSentByMe ? colors.messageBubbleSent : colors.messageBubbleReceived,
      ),

      child: Text(
        message.text,
        // ✅ 使用缓存方法
        style: MessageStyles.bodyText(colors.textPrimary),
      ),
    );
  }
}
```

---

## 六、列表增量更新架构

### 6.1 问题：全量更新

```dart
// ❌ 问题代码：每次数据变化都替换整个列表
void onMessagesChanged(List<Message> newMessages) {
  controller.setMessages(newMessages);  // 触发整个列表重建
}
```

### 6.2 解决方案：差异计算 + 增量应用

```dart
/// 消息列表控制器（增量更新版）
class IncrementalMessageController {
  final ChatController _controller;
  List<Message> _currentMessages = [];

  /// 更新消息列表（自动计算差异）
  void updateMessages(List<Message> newMessages) {
    final diffs = _calculateDiffs(_currentMessages, newMessages);

    if (diffs.isEmpty) return;

    // 只有新增/删除/更新才触发 UI 更新
    for (final diff in diffs) {
      switch (diff.type) {
        case DiffType.insert:
          _controller.insertMessage(diff.message!, diff.index);
        case DiffType.remove:
          _controller.removeMessage(diff.messageId!);
        case DiffType.update:
          _controller.updateMessage(diff.oldMessage!, diff.newMessage!);
      }
    }

    _currentMessages = List.of(newMessages);
  }

  List<MessageDiff> _calculateDiffs(List<Message> old, List<Message> new_) {
    // 使用 Myers diff 算法或简单的 ID 比对
    // ...
  }
}
```

### 6.3 缓存 Key 策略

```dart
/// 消息列表缓存 Key
///
/// 用于判断消息列表是否真正变化，避免无谓的重计算
class MessagesCacheKey {
  /// 生成缓存 key
  ///
  /// 格式：count_firstId_lastId_firstTs_lastTs
  static String generate(List<Message> messages) {
    if (messages.isEmpty) return 'empty';

    final first = messages.first;
    final last = messages.last;

    return '${messages.length}'
        '_${first.id}'
        '_${last.id}'
        '_${first.createdAt.millisecondsSinceEpoch}'
        '_${last.createdAt.millisecondsSinceEpoch}';
  }

  /// 检查是否需要重新计算
  static bool needsRecompute(String? oldKey, String newKey) {
    return oldKey != newKey;
  }
}

// 使用
String? _lastCacheKey;
List<UiMessage>? _cachedUiMessages;

List<UiMessage> getUiMessages(List<Message> messages) {
  final newKey = MessagesCacheKey.generate(messages);

  if (!MessagesCacheKey.needsRecompute(_lastCacheKey, newKey)) {
    return _cachedUiMessages!;
  }

  // 重新计算
  _cachedUiMessages = _convertMessages(messages);
  _lastCacheKey = newKey;

  return _cachedUiMessages!;
}
```

---

## 七、调试与验证

### 7.1 开启性能覆盖层

```dart
MaterialApp(
  showPerformanceOverlay: true,  // 显示帧率图表
  checkerboardRasterCacheImages: true,  // 检查图片缓存
  checkerboardOffscreenLayers: true,  // 检查离屏渲染
)
```

### 7.2 使用 DevTools

```bash
# 启动 profile 模式（必须！debug 模式帧率不准）
flutter run --profile

# 打开 DevTools
# 按 d 或访问 http://127.0.0.1:xxx
```

**检查项**：

| Tab | 检查内容 | 目标 |
|-----|---------|------|
| Performance | Frame Build 时间 | < 8ms |
| Performance | Frame Layout 时间 | < 4ms |
| Memory | GC 频率 | 无频繁 GC |
| CPU Profiler | 热点函数 | 无意外耗时 |

### 7.3 Widget 重建追踪

```dart
// 在可疑的 Widget build 方法中
@override
Widget build(BuildContext context) {
  debugPrint('${widget.runtimeType} rebuild: ${message.id}');
  return ...;
}
```

### 7.4 缓存命中率监控

```dart
// 在 MessageStyles 中添加
static int _cacheHits = 0;
static int _cacheMisses = 0;

static TextStyle bodyText(Color color) {
  if (_textStyleCache.containsKey(color.value)) {
    _cacheHits++;
  } else {
    _cacheMisses++;
  }
  return _textStyleCache.putIfAbsent(...);
}

static double get cacheHitRate =>
    _cacheHits / (_cacheHits + _cacheMisses);
```

---

## 八、Checklist

### 新建 Widget 前

- [ ] 是否可以复用现有组件？
- [ ] 是否需要状态？（优先 StatelessWidget）
- [ ] 是否在列表中使用？（需要额外关注性能）

### 编写 build 方法时

- [ ] 所有 EdgeInsets 使用 const？
- [ ] 所有 BorderRadius 使用预定义常量？
- [ ] TextStyle 使用缓存方法？
- [ ] BoxDecoration 使用缓存方法？
- [ ] 没有在 build 中遍历集合？
- [ ] 没有在 build 中创建不必要的闭包？

### 列表组件时

- [ ] 使用 ListView.builder 而非 ListView(children:)？
- [ ] itemBuilder 足够轻量？
- [ ] 没有在 itemBuilder 中 watch 全局状态？
- [ ] 数据变化使用增量更新？

### 提交前

- [ ] 在 profile 模式测试滚动性能？
- [ ] DevTools 无明显性能问题？
- [ ] 无频繁 GC？

---

## 九、参考资源

- [Flutter Performance Best Practices](https://docs.flutter.dev/perf/best-practices)
- [Reducing Widget Rebuilds](https://docs.flutter.dev/perf/rendering/best-practices)
- [DevTools Performance View](https://docs.flutter.dev/tools/devtools/performance)

---

**文档版本**: 1.0
**最后更新**: 2026-01-03
**适用范围**: arise_edx IM 模块及类似高频列表场景
