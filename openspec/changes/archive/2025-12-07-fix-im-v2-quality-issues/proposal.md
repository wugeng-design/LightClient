# Change: IM v2 质量问题修复

## Why

IM v2 模块代码分析发现多个质量问题需要修复：
1. 分层违反（Core → Domain 依赖）
2. 超大文件影响可维护性
3. 数据一致性问题（事务、JID 规范化）
4. 群成员角色显示异常
5. MAM 同步逻辑需要优化

## What Changes

### P0 - 立即修复
- 将 `IMEvent` 移到 Core 层，修复分层违反
- 修复 `groups_dao.dart` 级联删除缺事务问题
- 统一 JID 规范化（`conversation_sync_meta_dao.dart`, `mam_sync_tasks_dao.dart`）

### P1 - 本周完成
- 审查群成员角色更新逻辑（`PresenceProcessor` → `myRole` 不显示问题）
- 拆分 `MamSyncManager`（819行）为多个职责单一的子类
- 拆分 `DataSyncCoordinator`（615行）

### P2 - 下周完成
- 拆分 `chat_message_list_mixin.dart`（724行）
- 拆分 `group_members_page.dart`（706行）
- 拆分 `usecase_providers.dart`（526行）

### P3 - 后续优化
- 评估 JID 对象封装方案（类型安全）
- 评估 `AudioMessageSender` 与 `MediaMessageSender` 合并
- 优化 MAM 同步减少无效检查

## Impact

- Affected specs: im-v2
- Affected code:
  - `lib/features/im_v2/core/event_bus.dart`
  - `lib/features/im_v2/data/database/daos/groups_dao.dart`
  - `lib/features/im_v2/data/database/daos/*_sync_*.dart`
  - `lib/features/im_v2/data/processors/presence_processor.dart`
  - `lib/features/im_v2/data/coordinators/mam_sync_manager.dart`
  - `lib/features/im_v2/data/coordinators/data_sync_coordinator.dart`
  - `lib/features/im_v2/presentation/pages/mixins/chat_message_list_mixin.dart`
  - `lib/features/im_v2/presentation/pages/group_members_page.dart`
  - `lib/features/im_v2/presentation/providers/usecase_providers.dart`
