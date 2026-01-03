# Optimize IM List Performance

## Summary

优化 IM 消息列表的滚动性能，解决当前存在的 UI 卡顿问题。

## Problem Statement

通过 Flutter DevTools 分析发现以下性能问题：

| 指标 | 当前值 | 目标值 |
|------|--------|--------|
| Build 时间 | 92-267ms | < 16ms |
| Layout 时间 | 260ms | < 8ms |
| Scavenge (GC) | 5195 次 | < 500 次 |
| 滚动帧率 | 卡顿 | 60fps |

**根本原因**：

1. **临时对象创建过多**：每条消息的 build 创建 10+ 个临时对象（TextStyle、BoxDecoration、EdgeInsets 等），导致 GC 压力大
2. **不必要的重建**：消息数据变化时触发全量重建，而非增量更新
3. **Semantics 开销**：RenderIndexedSemantics 调用 7636 次
4. **热路径重复计算**：消息排序、转换、缓存更新在每次 build 都执行

## Proposed Solution

### 1. 样式常量化 + 缓存

创建 `MessageStyles` 类，将所有样式抽取为：
- **静态常量**：BorderRadius、EdgeInsets、BoxConstraints
- **动态缓存**：TextStyle、BoxDecoration（按颜色值缓存）

### 2. 消息列表缓存机制

- 使用 cache key 判断消息列表是否变化
- 未变化时跳过排序、转换、diff 计算等 O(n) 操作
- 已实现并验证有效

### 3. 防重复触发优化

- 标记已读操作添加防重入锁
- 避免滚动时频繁触发数据库更新

### 4. 可选：Semantics 优化

- 调试时可用 ExcludeSemantics 减少开销
- 生产环境保留无障碍支持

## Scope

### In Scope

- 消息气泡组件样式优化
- 消息列表缓存机制
- 防重复标记已读
- 性能规范文档

### Out of Scope

- 消息虚拟化（长期优化）
- 自定义列表组件（长期优化）
- flutter_chat_ui 内部优化

## Dependencies

- 无外部依赖变更
- 纯内部优化

## Risks & Mitigations

| 风险 | 缓解措施 |
|------|---------|
| 缓存导致样式不更新 | 主题切换/退出页面时清除缓存 |
| 过度优化导致代码复杂 | 保持简单，只优化热路径 |

## Success Criteria

- [ ] 滚动时无明显卡顿（60fps）
- [ ] DevTools 无频繁 GC
- [ ] Build 时间 < 16ms

## References

- `docs/knowledge/guides/FLUTTER_LIST_PERFORMANCE_GUIDE.md` - 性能优化规范
- `lib/features/im_v2/presentation/theme/message_styles.dart` - 样式常量类
