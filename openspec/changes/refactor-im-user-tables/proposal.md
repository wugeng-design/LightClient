# IM 用户数据表重构

## 背景

当前 IM 数据库存在表结构冗余和职责不清的问题：

1. **Contacts vs ImUserProfiles 功能重叠**
   - 两者都有 `bareJid`, `uid`, `subscription` 字段
   - Contacts 标记为 @Deprecated 但仍在使用

2. **用户详情分散**
   - SharedUserProfiles 有完整信息
   - ImUserProfiles 有部分信息
   - GroupMembers 只有 nickname（无 avatar）

3. **GroupMembers 双来源未统一**
   - 业务 API：返回 uid, nickname, avatar, role
   - XMPP Presence：返回 occupantJid, nickname, isOnline

## 目标

1. **职责分离**：关系表 vs 详情表
2. **消除冗余**：每种数据只存一处
3. **统一入口**：所有用户详情从 ImUserCache 获取
4. **双来源合并**：业务 API + XMPP Presence 数据互补

## 设计方案

### 表结构变更

```
变更前                              变更后
─────────────────────────────────────────────────────────────
Contacts (废弃但在用)         →    ImRoster (重命名，明确职责)
  - bareJid                         - bareJid
  - uid                             - uid
  - subscription                    - subscription
  - groups                          - rosterGroups

ImUserProfiles (冗余)         →    ImUserCache (简化)
  - bareJid                         - bareJid
  - uid                             - uid
  - nickname                        - nickname
  - avatar                          - avatar
  - gender                          - gender
  - subscription  ← 移除
  - rosterGroups  ← 移除

GroupMembers (保持)           →    GroupMembers (增强)
  - roomBareJid                     - roomBareJid
  - memberJid                       - memberJid
  - uid                             - uid
  - nickname                        - nickname (XMPP 备用)
  - role                            - role
  - isOnline                        - isOnline
  - isAnonymous                     - isAnonymous
                                    - source (新增：标记数据来源)
```

### 最终架构

```
┌─────────────────────────────────────────────────────────────────┐
│                         IM 数据库架构                            │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  【详情表】用户信息缓存（所有人）                                  │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │                      ImUserCache                        │   │
│  │  bareJid (PK) │ uid │ nickname │ avatar │ gender       │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              ▲                                  │
│                              │ JOIN by bareJid                  │
│              ┌───────────────┴───────────────┐                  │
│              │                               │                  │
│  【关系表】   │                               │                  │
│  ┌───────────┴───────────┐   ┌───────────────┴───────────┐     │
│  │       ImRoster        │   │       GroupMembers        │     │
│  │    (XMPP 好友关系)     │   │       (群成员关系)         │     │
│  ├───────────────────────┤   ├───────────────────────────┤     │
│  │ bareJid (PK)          │   │ roomBareJid (PK)          │     │
│  │ uid                   │   │ memberJid (PK)            │     │
│  │ subscription          │   │ uid                       │     │
│  │ rosterGroups          │   │ nickname (备用)           │     │
│  │ updatedAt             │   │ role                      │     │
│  └───────────────────────┘   │ isOnline                  │     │
│                              │ isAnonymous               │     │
│                              │ source                    │     │
│                              └───────────────────────────┘     │
│                                                                 │
│  【会话表】                                                      │
│  ┌───────────────────────┐   ┌───────────────────────────┐     │
│  │    Conversations      │   │         Groups            │     │
│  │    (会话 UI 状态)      │   │       (群组属性)          │     │
│  ├───────────────────────┤   ├───────────────────────────┤     │
│  │ bareJid (PK)          │◄─►│ roomBareJid (PK)          │     │
│  │ lastMessageBody       │1:1│ name                      │     │
│  │ lastMessageTimestamp  │   │ subject                   │     │
│  │ unreadCount           │   │ classId                   │     │
│  │ isPinned              │   │ myRole                    │     │
│  │ draft                 │   │ memberSyncTime            │     │
│  └───────────────────────┘   └───────────────────────────┘     │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```

### GroupMembers 双来源合并策略

```
┌─────────────────────────────────────────────────────────────────┐
│                   GroupMembers 数据来源                          │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  来源 1: 业务 API (/api/v1/classes/{id}/members)                │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ 返回: uid, nickname, avatar, role                       │   │
│  │ 特点: 完整用户信息，包含离线成员                          │   │
│  │ 写入:                                                   │   │
│  │   - ImUserCache: nickname, avatar, gender               │   │
│  │   - GroupMembers: uid, role, source='api'               │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              │                                  │
│                              ▼ 通过 bareJid 关联                │
│                                                                 │
│  来源 2: XMPP MUC Presence                                      │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ 返回: occupantJid, nickname, role, affiliation          │   │
│  │ 特点: 实时在线状态，可能无 uid（匿名群）                   │   │
│  │ 写入:                                                   │   │
│  │   - GroupMembers: isOnline=true, source='xmpp'          │   │
│  │   - 如果已存在记录: 更新 isOnline                        │   │
│  │   - 如果不存在: 创建记录 (isAnonymous=true if no uid)    │   │
│  └─────────────────────────────────────────────────────────┘   │
│                                                                 │
│  合并逻辑:                                                       │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │ 1. 业务 API 同步时:                                      │   │
│  │    - bareJid = {uid}@{domain}                           │   │
│  │    - UPSERT GroupMembers (保留 isOnline 状态)            │   │
│  │    - UPSERT ImUserCache (更新用户详情)                   │   │
│  │                                                         │   │
│  │ 2. XMPP Presence 到达时:                                 │   │
│  │    - 非匿名群: 从 presence 获取真实 bareJid              │   │
│  │    - 匿名群: 使用 occupantFullJid 作为 memberJid         │   │
│  │    - UPDATE GroupMembers SET isOnline = true/false      │   │
│  │                                                         │   │
│  │ 3. 查询时:                                               │   │
│  │    SELECT gm.*, uc.nickname, uc.avatar                  │   │
│  │    FROM GroupMembers gm                                 │   │
│  │    LEFT JOIN ImUserCache uc ON gm.memberJid = uc.bareJid│   │
│  │    - 优先使用 ImUserCache 的 nickname/avatar             │   │
│  │    - 没有时 fallback 到 GroupMembers.nickname           │   │
│  └─────────────────────────────────────────────────────────┘   │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```

## 影响范围

### 需要修改的文件

1. **表定义**: `tables.dart`
2. **DAO**:
   - 删除 `ContactsDao` → 功能迁移到 `ImRosterDao`
   - 重命名/简化 `ImUserProfilesDao` → `ImUserCacheDao`
3. **Provider**:
   - `conversation_provider.dart`
   - `coordinator_providers.dart`
   - `subscription_provider.dart`
   - `presence_providers.dart`
4. **Repository**: `contact_repository_impl.dart`
5. **Coordinator**: `data_sync_coordinator.dart`, `mam_sync_manager.dart`

### 数据迁移

Schema v6 → v7:
1. 重命名 `Contacts` → `ImRoster`
2. 从 `ImUserProfiles` 移除 `subscription`, `rosterGroups` 字段
3. 重命名 `ImUserProfiles` → `ImUserCache`
4. `GroupMembers` 添加 `source` 字段

## 验收标准

- [ ] 通讯录列表正常显示（从 ImRoster + ImUserCache JOIN）
- [ ] 群成员列表正常显示（从 GroupMembers + ImUserCache JOIN）
- [ ] 消息发送者头像正常显示
- [ ] XMPP 订阅状态正常工作
- [ ] 在线状态正常更新
- [ ] 数据库迁移无数据丢失
