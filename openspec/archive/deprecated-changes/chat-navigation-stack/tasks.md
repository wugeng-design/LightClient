# 聊天导航栈优化 - 任务清单

> 预估工时: 3-4 小时

## Phase 1: 基础实现

### 1.1 创建 NavigatorObserver

- [ ] 创建 `ChatNavigationObserver` 类
- [ ] 追踪聊天页和设置页的 push/pop
- [ ] 实现 `_trimIfNeeded()` 清理逻辑

### 1.2 集成到路由

- [ ] 在 GoRouter 或 Navigator 中注册 Observer
- [ ] 测试基本的清理功能

### 1.3 处理边界情况

- [ ] 同一会话再次打开（不重复添加）
- [ ] 设置页关联到正确的聊天页
- [ ] pop 时正确更新追踪列表

## Phase 2: 区分单聊/群聊

### 2.1 类型识别

- [ ] 从 Route 中提取会话类型（单聊/群聊）
- [ ] 分别维护两个栈

### 2.2 独立计数

- [ ] 单聊最多 2 组
- [ ] 群聊最多 2 组
- [ ] 总计最多 4 组

## Phase 3: 优化体验

### 3.1 动画优化

- [ ] 移除页面时不要有闪烁
- [ ] 考虑使用 `removeRoute` vs `replace`

### 3.2 状态保持

- [ ] 被移除页面的草稿是否需要保存？
- [ ] 滚动位置是否需要记忆？

---

## 技术要点

### Navigator.removeRoute

```dart
// 直接移除指定 route，不触发动画
navigator.removeRoute(route);
```

### GoRouter 集成

```dart
GoRouter(
  observers: [ChatNavigationObserver()],
  // ...
)
```

### Route 类型判断

```dart
bool _isChatDetailRoute(Route route) {
  if (route.settings.name?.startsWith('/im/chat/') ?? false) {
    return true;
  }
  return false;
}

String? _extractConversationId(Route route) {
  final name = route.settings.name;
  // /im/chat/{conversationId} → conversationId
  final match = RegExp(r'/im/chat/(.+)').firstMatch(name ?? '');
  return match?.group(1);
}
```

## 测试场景

### 场景 1：连续跳转

```
操作：聊天A → 设置A → 聊天B → 设置B → 聊天C
预期：栈变为 [聊天A, 设置A, 聊天C]
返回：聊天C → 设置A → 聊天A → 会话列表
```

### 场景 2：混合单聊群聊

```
操作：单聊A → 群聊G → 群设置G → 点击成员 → 单聊B → 单聊C
预期：
  - 单聊栈：[单聊A, 单聊C]（B 被移除）
  - 群聊栈：[群聊G, 群设置G]
```

### 场景 3：同一会话多次打开

```
操作：聊天A → 设置A → 聊天B → 设置B → 再次打开聊天A
预期：复用已有的聊天A，不新增
```
