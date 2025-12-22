# IM 用户数据表重构 - 任务清单

> 采用渐进式迁移策略：新表与旧表并存，逐步迁移使用方

## Phase 1: 表结构更新 ✅ 已完成

- [x] **1.1 更新 tables.dart**
  - [x] 新增 `ImUserCache` 表（用户详情，不含 subscription/rosterGroups）
  - [x] 新增 `ImRoster` 表（XMPP 好友关系）
  - [x] 标记 `Contacts` 为 @Deprecated（保留迁移兼容）
  - [x] 标记 `ImUserProfiles` 为 @Deprecated（保留迁移兼容）
  - [x] 更新 `GroupMembers` 文档说明双数据源合并策略

- [x] **1.2 创建新 DAO**
  - [x] 创建 `ImUserCacheDao`（简化版，不含 subscription/rosterGroups）
  - [x] 创建 `ImRosterDao`（XMPP 好友关系）
  - [ ] 更新 `GroupMembersDao` 支持 source 字段（待后续实现）

- [x] **1.3 数据库 Schema v7**
  - [x] 更新 `schemaVersion` 为 7
  - [x] 添加新表索引（idx_im_user_cache_*, idx_im_roster_*）
  - [x] 运行 `build_runner` 生成代码

## Phase 2: Provider 更新 ✅ 已完成

- [x] **2.1 conversation_provider.dart**
  - [x] 添加 `imUserCacheDaoProvider`
  - [x] 添加 `imRosterDaoProvider`
  - [x] 标记 `imUserProfilesDaoProvider` 为 @deprecated
  - [x] 保留 `contactsDaoProvider`（兼容现有代码）

- [x] **2.2 group_members_provider.dart**
  - [x] 添加 `userCacheByJidProvider`（使用 ImUserCache）
  - [x] 添加 `cachedUserCacheProvider`（同步版本）
  - [x] 保留 `userProfileByJidProvider`/`cachedUserProfileProvider`（兼容）

- [x] **2.3 subscription_provider.dart**
  - [x] 添加 `rosterSubscriptionProvider`（使用 ImRoster）
  - [x] 添加 `rosterSubscriptionStreamProvider`（响应式）
  - [x] 保留 `contactSubscriptionProvider`（兼容）

## Phase 3: Repository 更新 ✅ 已完成

- [x] **3.1 contact_repository_impl.dart**
  - [x] 添加 ImUserCacheDao 依赖（可选参数）
  - [x] 添加 ImRosterDao 依赖（预留，暂未使用）
  - [x] 更新同步逻辑双写新表（_writeToV7Tables）
  - [x] 注意：ImRoster 由 XMPP Roster 同步写入，非业务 API

- [x] **3.2 data_sync_coordinator.dart**
  - [x] 添加 ImUserCacheDao 依赖
  - [x] 更新 _saveUserProfiles 双写 ImUserProfiles + ImUserCache
  - [x] 保留对旧表的兼容写入

- [x] **3.3 coordinator_providers.dart**
  - [x] 注入 imUserCacheDaoProvider 到 DataSyncCoordinator

## Phase 4: 文档更新 ✅ 已完成 + 清理（延后）

- [x] **4.1 更新文档**
  - [x] 更新 CLASS_HIERARCHY.md（v7 数据库、DAO、Provider 信息）
  - [x] 添加 v7 重要变更说明
  - [x] 标记 deprecated Provider 状态

- [ ] **4.2 删除废弃代码（延后）**
  - [ ] 删除 `ContactsDao` 文件（当前仍有 11 个文件引用）
  - [ ] 删除 `ImUserProfilesDao` 文件（当前仍有 6 个文件引用）
  - [ ] 清理无用 import
  - 说明：待各模块逐步切换到 v7 Provider 后再删除

## Phase 5: 验证 ⏳ 待开始

- [x] **5.1 编译检查**
  - [x] `flutter pub run build_runner build` ✅ 通过
  - [x] `flutter analyze` ✅ Provider 目录无错误

- [ ] **5.2 功能验证**
  - [ ] 通讯录列表显示正确
  - [ ] 群成员列表显示正确（头像、昵称）
  - [ ] 消息发送者信息显示正确
  - [ ] 在线状态正常更新
  - [ ] 订阅状态正常工作

- [ ] **5.3 迁移验证**
  - [ ] 全新安装正常
  - [ ] 从 v6 升级到 v7 数据保留

## 进度追踪

| Phase | 状态 | 说明 |
|-------|------|------|
| Phase 1 | ✅ 完成 | 表结构、DAO、Schema |
| Phase 2 | ✅ 完成 | Provider 新增完成 |
| Phase 3 | ✅ 完成 | Repository + DataSync 双写完成 |
| Phase 4.1 | ✅ 完成 | 文档更新 (CLASS_HIERARCHY.md) |
| Phase 4.2 | ⏳ 延后 | 废弃代码清理（待模块迁移后） |
| Phase 5 | ⏳ 待验证 | 编译通过，功能待验证 |

## 迁移策略说明

采用**渐进式迁移**而非**破坏性替换**：

1. **新旧并存**: 新表（ImUserCache, ImRoster）与旧表（Contacts, ImUserProfiles）并存
2. **标记废弃**: 旧表和 DAO 标记 @Deprecated，提示迁移
3. **新 Provider 可选**: 添加新 Provider，不删除旧 Provider
4. **逐步切换**: 各模块可逐步切换到新 Provider
5. **数据兼容**: Debug 模式自动删库重建，Release 需要写迁移

这样做的好处：
- 不会一次性破坏大量代码
- 可以分模块验证
- 降低回归风险
