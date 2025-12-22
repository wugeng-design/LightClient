# Change: 完成 IM v3 核心功能

## Why

IM 模块架构重构已完成（Phase 0-11.3），但核心 UI 页面和群聊功能尚未实现。用户无法正常使用聊天功能。

**当前状态:**
- Domain/Data 层: 100% 完成
- UseCase 层: 44% (4/9)
- UI 页面: 13% (2/15)
- 综合完成度: 67%

## What Changes

### Phase 12: 聊天核心功能 (P0)
- 新增 `ChatDetailPage` 聊天详情页
- 新增 `MessageBubble` 消息气泡组件
- 新增 `MessageInputWidget` 消息输入组件
- 集成现有 UseCase 和 Provider

### Phase 13: 群聊功能 (P0)
- 新增 `CreateGroupUseCase` (仅管理员)
- 新增 `JoinGroupUseCase`, `LeaveGroupUseCase`
- 新增 `InviteMemberUseCase`, `RemoveMemberUseCase`
- 新增 `GroupDetailPage` 群详情页
- ChatDetailPage 适配群聊模式

### Phase 14: 消息增强 (P0/P1)
- 新增 `RetractMessageUseCase` 消息撤回 (2分钟限制)
- 新增 `EditMessageUseCase` 消息编辑
- 新增 `ReplyMessageUseCase` 消息回复

### Phase 15: 系统集成 (P1)
- **BREAKING** 多用户数据隔离 (`im_database_{userId}.db`)
- 新增 `CheckCanStartConversationUseCase` 权限检查
- 对接联系人 API

### Phase 16: 完善 (P1/P2)
- 新增 `ContactListPage` 联系人列表
- 新增 `SearchMessagesUseCase` 消息搜索

## Impact

- **Affected specs**: `specs/im/spec.md`
- **Affected code**:
  - `lib/features/im_v2/presentation/pages/`
  - `lib/features/im_v2/presentation/widgets/`
  - `lib/features/im_v2/domain/usecases/`
  - `lib/features/im_v2/data/database/`
- **工作量预估**: 97 小时
- **Breaking changes**:
  - 数据库文件名变更 (Phase 15)
  - 需要用户重新同步消息历史
