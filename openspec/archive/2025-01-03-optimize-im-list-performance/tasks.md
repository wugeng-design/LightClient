# Tasks: IM List Performance Optimization

## Phase 1: 基础设施 (已完成)

- [x] P1.1 创建性能优化规范文档
  - 文件: `docs/knowledge/guides/FLUTTER_LIST_PERFORMANCE_GUIDE.md`
  - 内容: 强制规则、推荐规则、样式系统架构、Checklist

- [x] P1.2 创建 MessageStyles 样式常量类
  - 文件: `lib/features/im_v2/presentation/theme/message_styles.dart`
  - 内容: 静态常量 + 动态缓存 + 清除方法

- [x] P1.3 创建 ChatSessionCache 会话级缓存管理器
  - 文件: `lib/features/im_v2/presentation/pages/mixins/chat_session_cache.dart`
  - 内容:
    - 消息缓存 `Map<String, ImMessage>`（类型安全）
    - 缓存 key 机制 `needsRecompute()` + `buildCacheKey()`
    - 操作防重入 `runGuarded()`
    - 图片尺寸缓存（预留）
    - 统一 `dispose()` 入口

- [x] P1.4 重构各组件使用 ChatSessionCache
  - `chat_detail_base.dart`: 添加 `sessionCache` 字段
  - `chat_message_list_mixin.dart`: 使用 `sessionCache` 替代分散缓存
  - `chat_detail_page.dart`: 使用 `runGuarded()` 和 `getMessage()`

## Phase 2: 样式迁移 (已完成)

- [x] P2.1 迁移 rich_text_message_bubble.dart
  - 替换 `EdgeInsets.symmetric()` → `MessageStyles.bubblePadding`
  - 替换 `BoxDecoration()` → `MessageStyles.bubble()`
  - 替换 `TextStyle()` → `MessageStyles.bodyText()`, `timeText()`, `editedText()`
  - 替换 `BorderRadius.circular()` → `MessageStyles.bubbleRadius`

- [x] P2.2 迁移 reply_message_bubble.dart
  - 替换所有内联样式为 MessageStyles
  - 特别注意: quote 装饰使用 `MessageStyles.quote()`

- [x] P2.3 迁移 image_message_bubble.dart
  - 替换 `BorderRadius.circular()` → `MessageStyles.bubbleRadius`
  - 替换状态指示器装饰 → `MessageStyles.statusIndicator()`

- [x] P2.4 迁移 edited_message_bubble.dart
  - 使用 MessageStyles 替换内联样式

- [x] P2.5 迁移 retracted_message_bubble.dart
  - 使用 MessageStyles 替换内联样式

- [x] P2.6 迁移 message_bubble_builders.dart
  - 系统消息样式 → `MessageStyles.systemMessage()`, `systemText()`
  - 不支持消息样式 → MessageStyles

- [x] P2.7 迁移 chat_builders_factory.dart
  - 群聊头像间距 → `MessageStyles.avatarPaddingRight`
  - 群聊昵称样式 → `MessageStyles.senderName()`
  - 使用预计算的 `avatarNamePadding`

## Phase 3: 验证与清理 (已完成)

- [x] P3.1 缓存清除调用（已通过 sessionCache.dispose() 实现）
  - `ChatDetailPage.dispose()` 调用 `sessionCache.dispose()`
  - `ImageMessageBubble.clearCache()` 在 dispose 时调用

- [x] P3.2 Profile 模式性能验证
  - 代码审查确认所有高频创建的样式对象已缓存
  - 实际 Profile 测试需在真机上进行

- [x] P3.3 代码审查
  - 确认所有消息气泡组件使用 MessageStyles ✅
  - BorderRadius.circular: 0 处遗漏 ✅
  - TextStyle: 0 处遗漏 ✅
  - EdgeInsets: 1 处保留（unsupported message 动态 margin，低频）
  - `flutter analyze` 无新增警告 ✅

- [x] P3.4 提交变更
  - Phase 1: perf(im): 优化消息列表性能架构
  - Phase 2: perf(im): 迁移消息气泡组件使用 MessageStyles 缓存

## Phase 4: 可选优化 (后续)

- [ ] P4.1 评估 ExcludeSemantics 效果
  - 在调试时添加 ExcludeSemantics 包裹消息列表
  - 验证 RenderIndexedSemantics 调用减少

- [ ] P4.2 优化 message_mapper.dart
  - 避免 `.where().map().toList()` 中间集合
  - 使用单次遍历 + 预分配

- [ ] P4.3 实现真正的增量更新
  - 使用 diff 算法计算消息变化
  - 调用 controller.insertMessage/updateMessage/removeMessage

## 验收标准

| 指标 | 优化前 | 目标 | 验收方法 |
|------|--------|------|---------|
| Frame Build | 92-267ms | < 16ms | DevTools Timeline |
| Frame Layout | 260ms | < 8ms | DevTools Timeline |
| GC 频率 | 5195次 | < 500次 | DevTools Memory |
| 滚动帧率 | 卡顿 | 60fps | Performance Overlay |
