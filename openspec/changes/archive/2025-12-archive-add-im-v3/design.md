# Design Document: IM v3 Core Features

## Context

IM 模块基于 XMPP 协议实现，已完成底层架构（Phase 0-11.3）。本次变更完成 UI 层和高级功能。

**约束:**
- 遵循 Clean Architecture 三层分离
- 单文件 < 300 行红线
- 权限控制基于角色（学生/教师/管理员）

## Goals / Non-Goals

**Goals:**
- 完成聊天详情页，实现单聊功能
- 实现群聊功能（创建、管理、消息）
- 实现消息撤回、编辑、回复
- 多用户数据隔离

**Non-Goals:**
- 音视频通话（二期）
- 端到端加密（二期）
- 消息离线队列优化（Low优先级）

## Decisions

### 1. ChatDetailPage 架构

**Decision:** 使用 Riverpod + 组合式 Widget

```
ChatDetailPage (ConsumerStatefulWidget)
├── AppBar (会话信息)
├── MessageList (消息列表)
│   ├── DateSeparator (日期分隔)
│   └── MessageBubble (消息气泡)
└── MessageInputWidget (输入框)
```

**Alternatives:**
- flutter_chat_ui 完整集成：过于重量级，自定义困难
- 纯 StatefulWidget：状态管理复杂

### 2. 消息气泡状态显示

**Decision:** 使用图标 + 颜色组合

| 状态 | 图标 | 颜色 |
|------|------|------|
| sending | clock | gray |
| sent | check | gray |
| delivered | check_all | gray |
| read | check_all | primary |
| failed | error | red |

### 3. 多用户数据隔离

**Decision:** 按用户分库 `im_database_{userId}.db`

**Rationale:**
- 数据完全隔离，无污染风险
- 切换用户无需清空数据
- 离线数据保留

**Migration:**
1. 检测旧数据库 `im_database.db`
2. 登录时迁移到新命名
3. 迁移成功后删除旧文件

### 4. 群聊权限模型

**Decision:** RBAC 三级权限

```
管理员 (admin)
├── 创建群聊 ✓
├── 解散群聊 ✓
├── 移除成员 ✓
└── 所有消息操作 ✓

教师 (teacher)
├── 创建群聊 ✗
├── 发送消息 ✓
└── 退出群聊 ✓

学生 (student)
├── 创建群聊 ✗
├── 发送消息 ✓
└── 退出群聊 ✓
```

### 5. 消息撤回时间限制

**Decision:** 2 分钟内可撤回

**Implementation:**
```dart
class RetractMessageUseCase {
  Future<Result<void>> execute(String messageId) {
    final message = await _repository.getMessage(messageId);
    final elapsed = DateTime.now().difference(message.createdAt);
    if (elapsed.inMinutes > 2) {
      return Result.failure('超过撤回时间限制');
    }
    // ... 执行撤回
  }
}
```

## Risks / Trade-offs

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|----------|
| 联系人 API 未就绪 | 高 | 中 | Mock 数据先行，接口预定义 |
| 群聊 MUC 协议复杂 | 中 | 中 | 参考 im_v1 实现，分步验证 |
| 数据库迁移失败 | 低 | 高 | 保留旧文件，支持回滚 |

## Migration Plan

### Phase 15: 数据库迁移

1. **检测阶段**: 启动时检查是否存在 `im_database.db`
2. **迁移阶段**: 登录后复制到 `im_database_{userId}.db`
3. **验证阶段**: 确认新数据库可用
4. **清理阶段**: 删除旧数据库（保留 7 天备份）

**Rollback:**
- 如迁移失败，保留旧数据库继续使用
- 用户可手动清除缓存重新同步

## Open Questions

1. ~~联系人 API 规格~~ → 待后端确认 (见 PENDING_ITEMS.md)
2. ~~权限规则调整频率~~ → 已确认，暂按当前规则实现
3. 群聊上限人数 → 待确认 (默认 100)

## References

- 详细架构: `docs/work/2025.11.25 im v3/architecture/`
- 权限规则: `docs/work/2025.11.25 im v3/design/ARISEEDX_CHAT_PERMISSION_RULES.md`
- 数据库设计: `docs/work/2025.11.25 im v3/specs/DATABASE_SCHEMA.md`
