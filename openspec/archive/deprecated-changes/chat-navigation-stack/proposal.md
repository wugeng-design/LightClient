# 聊天导航栈优化

> 创建时间: 2025-12-02
> 状态: Draft

## 背景

### 问题场景

用户在聊天相关页面深度导航时，导航栈会无限增长：

```
会话列表 → 聊天A → 设置A → 聊天B → 设置B → 聊天C → 设置C → ...
```

每个页面都占用内存，且返回体验差（需要多次返回）。

### 复杂场景

混合单聊和群聊：
```
聊天A → 设置A → 群聊G → 群设置G → 点击成员B → 聊天B → 设置B → ...
```

从群聊跳到群成员的单聊，再跳到其他人，路径可能更复杂。

## 微信行为分析

观察微信：
- 保留最近 2 组「聊天页 + 设置页」
- 当 push 第 3 个聊天页时，移除中间那组
- 不区分单聊/群聊，统一作为「会话」处理

```
演变示例：
1. [聊天A, 设置A, 聊天B] → 保留
2. [聊天A, 设置A, 聊天B, 设置B, 聊天C]
   → 移除中间组 → [聊天A, 设置A, 聊天C]
```

## 方案对比

| 方案 | 实现难度 | 内存控制 | 用户体验 | 适用场景 |
|------|---------|---------|---------|---------|
| 简单计数 | ⭐ 低 | ✅ 好 | ⚠️ 一般 | MVP / Phase 1 |
| 分类计数 | ⭐⭐ 中低 | ✅ 好 | ✅ 较好 | 区分单聊群聊 |
| LRU 缓存 | ⭐⭐ 中 | ✅ 好 | ⚠️ 返回不直观 | 不推荐 |
| 来源追踪 | ⭐⭐⭐ 中高 | ✅ 好 | ✅✅ 最佳 | 推荐 Phase 2 |
| 关系图谱 | ⭐⭐⭐⭐ 高 | ✅ 好 | ✅✅ 最佳 | 过度设计 |

## 方案详解

### 方案 1：简单计数法（Phase 1 推荐）

**规则**：最多保留 2 个聊天页，超出时移除最早的那组

```dart
class ChatStackManager {
  static const maxChatPages = 2;

  // 追踪栈中的聊天页
  final List<String> _chatPageIds = []; // 存储 conversationId

  void onChatPagePushed(String conversationId) {
    _chatPageIds.add(conversationId);

    if (_chatPageIds.length > maxChatPages) {
      // 移除第一个（最早的）聊天页及其设置页
      final oldestId = _chatPageIds.removeAt(0);
      _removeRouteGroup(oldestId);
    }
  }
}
```

**优点**：简单，覆盖大部分场景
**缺点**：可能移除用户想保留的页面

### 方案 2：智能保留法

**规则**：基于「会话链」的概念

```
会话链定义：从一个会话出发，通过设置页/群成员跳转到的一系列相关会话

示例：
链1: 聊天A → 设置A
链2: 从设置A点击群成员 → 聊天B → 设置B
链3: 从设置B点击 → 聊天C

保留规则：只保留当前链 + 起始点
结果：[聊天A, 聊天C, 设置C]
```

**优点**：更智能，保留关键节点
**缺点**：实现复杂

### 方案 3：LRU 页面缓存

**规则**：类似 LRU 缓存，按访问时间淘汰

```dart
class PageLRUCache {
  static const maxPages = 4; // 最多保留 4 个聊天相关页面

  final LinkedHashMap<String, Route> _cache = LinkedHashMap();

  void access(String pageId, Route route) {
    // 移到最后（最近访问）
    _cache.remove(pageId);
    _cache[pageId] = route;

    // 超出限制时移除最早的
    while (_cache.length > maxPages) {
      final oldest = _cache.keys.first;
      final route = _cache.remove(oldest);
      _removeRoute(route);
    }
  }
}
```

**优点**：内存可控，最近访问的保留
**缺点**：可能打断用户的返回预期

### 方案 4：来源追踪法（Phase 2 推荐）⭐

**核心思想**：记录每个页面是从哪里跳转来的，形成导航链，只保留链上的关键节点。

#### 数据结构

```dart
class ChatRouteInfo {
  final String conversationId;
  final ChatType type;              // single / group
  final Route chatRoute;
  Route? settingsRoute;

  // 🔑 关键：记录来源
  final String? sourceConversationId;  // 从哪个会话跳过来的
  final SourceType sourceType;          // 从哪种页面跳过来的
}

enum SourceType {
  conversationList,  // 从会话列表进入
  chatSettings,      // 从聊天设置页进入（点击群成员等）
  deepLink,          // 从外部链接进入
}
```

#### 导航链示例

```
用户操作：会话列表 → 单聊A → 设置A → 群聊G → 群设置G → 单聊B → 设置B → 单聊C

形成的导航链：
┌─────────┐    ┌─────────┐    ┌─────────┐    ┌─────────┐
│ 单聊A   │ ←─ │ 群聊G   │ ←─ │ 单聊B   │ ←─ │ 单聊C   │
│ source: │    │ source: │    │ source: │    │ source: │
│ list    │    │ 设置A   │    │ 群设置G │    │ 设置B   │
└─────────┘    └─────────┘    └─────────┘    └─────────┘
    ↑                                            ↑
  入口点                                       当前位置
```

#### 清理规则

```dart
void _trimBySourceChain() {
  // 规则：保留入口点 + 当前位置 + 中间的群聊（作为上下文）
  // 移除：中间的单聊页面

  // 1. 从当前位置往回追溯 source
  final chain = _buildSourceChain(currentRoute);

  // 2. 标记要保留的节点
  final toKeep = <String>{};
  toKeep.add(chain.first.conversationId);  // 入口点
  toKeep.add(chain.last.conversationId);   // 当前位置

  // 3. 保留中间的群聊（提供上下文）
  for (final node in chain) {
    if (node.type == ChatType.group) {
      toKeep.add(node.conversationId);
    }
  }

  // 4. 移除不在保留列表中的页面
  for (final info in _allRoutes) {
    if (!toKeep.contains(info.conversationId)) {
      _removeRouteGroup(info);
    }
  }
}
```

#### 清理结果

```
原始栈：[单聊A, 设置A, 群聊G, 群设置G, 单聊B, 设置B, 单聊C]

应用规则后：
- 保留入口点：单聊A ✅
- 保留当前位置：单聊C ✅
- 保留中间群聊：群聊G ✅（提供"为什么会到C"的上下文）
- 移除中间单聊：单聊B ❌

结果栈：[单聊A, 设置A, 群聊G, 群设置G, 单聊C]

返回路径：单聊C → 群设置G → 群聊G → 设置A → 单聊A → 会话列表
```

#### 实现难度分析

| 步骤 | 难度 | 工作量 | 说明 |
|------|------|--------|------|
| 1. 修改路由传递 source 参数 | ⭐ | 1h | 每个跳转处添加参数 |
| 2. ChatRouteInfo 数据结构 | ⭐ | 0.5h | 简单类定义 |
| 3. NavigatorObserver 追踪 | ⭐⭐ | 2h | 需要正确关联设置页 |
| 4. 链式追溯算法 | ⭐⭐ | 1h | 简单链表遍历 |
| 5. 清理逻辑 | ⭐⭐ | 1h | 需要处理边界情况 |
| **总计** | **⭐⭐⭐** | **5-6h** | |

#### 优势

1. **保留上下文**：用户知道自己是怎么到达当前页面的
2. **智能清理**：只移除"旁支"，不影响主路径
3. **群聊优先**：群聊作为"枢纽"保留，单聊作为"叶子"可移除
4. **返回直观**：返回路径符合用户心理预期

### 方案 5：分类计数法（简化版 Phase 2）

结合多种规则，比来源追踪更简单：

```dart
class SmartNavigationManager {
  // 规则 1：单聊最多 2 个
  static const maxSingleChats = 2;
  // 规则 2：群聊最多 1 个（群聊通常是枢纽，保留最近的）
  static const maxGroupChats = 1;

  void onPushChatPage(ChatType type, String id) {
    if (type == ChatType.single) {
      _trimStack(_singleStack, maxSingleChats);
    } else {
      _trimStack(_groupStack, maxGroupChats);
    }
  }
}
```

**效果**：最多 3 个聊天页（2单聊 + 1群聊），内存可控。

## 推荐实现路径

```
Phase 1（1-2h）
├── 简单计数法
├── 不区分单聊/群聊
└── 验证基础功能

Phase 2（2-3h）
├── 分类计数法
├── 单聊 2 个 + 群聊 1 个
└── 覆盖大部分场景

Phase 3（可选，5-6h）
├── 来源追踪法
├── 最佳用户体验
└── 按需实现
```

## 推荐实现

### Phase 1：简单版本

```dart
// NavigatorObserver 实现
class ChatNavigationObserver extends NavigatorObserver {
  final List<_ChatRouteInfo> _chatStack = [];

  @override
  void didPush(Route route, Route? previousRoute) {
    if (_isChatDetailRoute(route)) {
      final conversationId = _extractConversationId(route);
      _chatStack.add(_ChatRouteInfo(
        conversationId: conversationId,
        chatRoute: route,
        settingsRoute: null,
      ));
      _trimIfNeeded();
    } else if (_isChatSettingsRoute(route)) {
      // 关联到最近的聊天页
      if (_chatStack.isNotEmpty) {
        _chatStack.last.settingsRoute = route;
      }
    }
  }

  void _trimIfNeeded() {
    const maxGroups = 2;
    while (_chatStack.length > maxGroups) {
      final oldest = _chatStack.removeAt(0);
      // 移除聊天页和设置页
      if (oldest.settingsRoute != null) {
        navigator?.removeRoute(oldest.settingsRoute!);
      }
      navigator?.removeRoute(oldest.chatRoute);
    }
  }
}

class _ChatRouteInfo {
  final String conversationId;
  final Route chatRoute;
  Route? settingsRoute;

  _ChatRouteInfo({
    required this.conversationId,
    required this.chatRoute,
    this.settingsRoute,
  });
}
```

### Phase 2：区分单聊/群聊

```dart
// 单聊和群聊各自独立计数
class ChatNavigationObserver extends NavigatorObserver {
  final List<_ChatRouteInfo> _singleChatStack = [];
  final List<_ChatRouteInfo> _groupChatStack = [];

  static const maxSingleChats = 2;
  static const maxGroupChats = 2;

  void _trimIfNeeded(ChatType type) {
    if (type == ChatType.single) {
      _trimStack(_singleChatStack, maxSingleChats);
    } else {
      _trimStack(_groupChatStack, maxGroupChats);
    }
  }
}
```

## 用户体验考虑

### 返回行为

被移除的页面，用户返回时会跳过：
```
栈: [聊天A, 设置A, 聊天C]  （B 被移除）
用户在聊天C按返回 → 回到设置A（而不是聊天B）
```

这是符合预期的，因为用户不需要回到中间的聊天。

### 边界情况

1. **同一会话再次打开**：不新增，复用现有页面
2. **从外部链接打开聊天**：正常 push，遵循同样规则
3. **切换 tab 后再回来**：栈保持不变

## 内存影响

假设每个聊天页 ~2MB（包含消息列表、图片缓存）：
- 无限制：可能 10+ 页面 = 20MB+
- 限制 2 组：最多 4 页面 = 8MB

## 验收标准

- [ ] 聊天页最多同时存在 2 个（不含会话列表）
- [ ] 从设置页跳转新聊天时，自动清理多余页面
- [ ] 返回操作流畅，不会回到已移除的页面
- [ ] 单聊和群聊正确区分（Phase 2）
