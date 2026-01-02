# 分析清单 - Conversations 对比

> 追踪 Conversations 源码分析进度

---

## 编号规则说明

| 编号范围 | 分类 | 说明 |
|----------|------|------|
| 01-14 | 协议层 | XMPP XEP 协议实现对比 |
| 15-19 | 保留 | 预留给未来协议分析 |
| 20-29 | 数据层 | 数据库/实体设计对比 |

**当前分析**: 17 个 Blocks（14 个协议层 + 3 个数据层）

---

## 1. 已完成分析

| Block | 主题 | 涉及 XEP | 状态 |
|-------|------|----------|------|
| 01 | Stream Resume | XEP-0198 | ✅ 完成 |
| 02 | 消息操作 (编辑/撤回/引用) | XEP-0308/0424/0461 | ✅ 完成 |
| 03 | 实时状态 (输入/已读/Presence) | XEP-0085/0333 | ✅ 完成 |
| 04 | MAM 历史同步 | XEP-0313 | ✅ 完成 |
| 05 | Carbons 多设备同步 | XEP-0280 | ✅ 完成 |
| 06 | 心跳机制 | XEP-0199/0198 | ✅ 完成 |
| 07 | 消息去重机制 | XEP-0359 | ✅ 完成 |
| 08 | 群聊管理 | XEP-0045 | ✅ 完成 |
| 09 | 消息反应 | XEP-0444 | ✅ 完成 |
| 10 | 花名册管理 | RFC 6121 / XEP-0237 | ✅ 完成 |
| 11 | 黑名单机制 | XEP-0191 | ✅ 完成 |
| 12 | 书签管理 | XEP-0048/0402 | ✅ 完成 |
| 13 | 服务发现 | XEP-0030 | ✅ 完成 |
| 14 | 发布订阅 | XEP-0060 | ✅ 完成 |
| 20 | 数据库设计 | - | ✅ 完成 |
| 21 | 消息实体 | - | ✅ 完成 |
| 22 | 会话实体 | - | ✅ 完成 |

---

## 2. 待分析 - 高优先级 (P1) ✅ 全部完成

所有 P1 优先级分析已完成，详见对应的分析文档：
- `04_mam_history_sync.md` - MAM 历史同步
- `05_carbons_sync.md` - Carbons 多设备同步
- `06_heartbeat_mechanism.md` - 心跳机制
- `07_message_deduplication.md` - 消息去重机制

---

## 3. 已完成 - 中优先级 (P2) ✅ 全部完成

### Block 08: 群聊管理 (XEP-0045) ✅ 已完成

详见 `08_muc_group_chat.md`

**核心发现**:
- arise_edx 核心功能完整：创建/加入/离开/销毁、邀请/踢人/设管理员/转让群主
- UseCase 层业务逻辑与 Repository 数据层分离，架构清晰
- whixp 已支持但 arise_edx 未使用：封禁、发言权控制、房间配置

---

### Block 09: 消息反应 (XEP-0444) ✅ 已完成

详见 `09_message_reactions.md`

**核心发现**:
- Conversations: 完整实现，包括 MUC 支持、聚合显示、occupantId
- whixp: 完全不支持 XEP-0444
- arise_edx: 未实现（受限于 whixp 无支持）
- 建议: 作为 Post-MVP 功能，需先在 whixp 添加支持

---

### Block 10: 花名册 (RFC 6121 / XEP-0237) ✅ 已完成

详见 `10_roster_management.md`

**核心发现**:
- arise_edx 花名册功能完整：获取/添加/删除/订阅管理
- 支持 XEP-0237 版本控制，增量同步
- 使用 Drift ORM 实现本地持久化
- 待改进：花名册推送处理、订阅请求 UI

---

## 4. 已完成 - 低优先级 (P3) ✅ 全部完成

### Block 11: 黑名单 (XEP-0191) ✅ 已完成

详见 `11_blocking_mechanism.md`

**核心发现**:
- Conversations: 完整实现，包括垃圾举报 (XEP-0377) 和服务器推送
- whixp: 完全不支持 XEP-0191
- arise_edx: 未实现（受限于 whixp 无支持）
- 建议: Post-MVP 功能，需先在 whixp 添加支持

---

### Block 12: 书签 (XEP-0048 / XEP-0402) ✅ 已完成

详见 `12_bookmarks.md`

**核心发现**:
- Conversations: 完整实现，支持多协议策略（Native > Legacy > Private Storage）
- whixp: 支持 XEP-0048 Private Storage
- arise_edx: 完整实现，Riverpod 响应式状态，乐观更新
- 待改进: 添加 XEP-0402 Native Bookmarks 支持以获得实时推送

---

### Block 13: 服务发现 (XEP-0030) ✅ 已完成

详见 `13_service_discovery.md`

**核心发现**:
- Conversations: 完整实现，包括 Entity Caps 2 (XEP-0390) 和数据库缓存
- whixp: 基础 stanza 支持
- arise_edx: 事件驱动，解析完整，缺少功能缓存
- 待改进: 添加 DiscoCache 便捷查询方法

---

### Block 14: 发布订阅 (XEP-0060) ✅ 已完成

详见 `14_pubsub.md`

**核心发现**:
- Conversations: 完整实现，包括事件分发和节点管理
- whixp: 完整底层支持 (createNode, deleteNode, subscribe, vCard4)
- arise_edx: 事件接收完整，主动发布需通过 whixp
- 待改进: 添加 PubSubService 封装常用操作

---

## 5. 数据层对比 ✅ 全部完成

### Block 20: 数据库设计对比 ✅ 已完成

详见 `20_database_design.md`

**核心发现**:
- Conversations: SQLite + SQLiteOpenHelper，54 个版本迁移，支持 OMEMO 加密
- arise_edx: Drift ORM，类型安全，响应式 watch()，独立数据库隔离
- arise_edx 优势: 类型安全、响应式、MAM 元数据持久化
- 待改进: 全文搜索 (FTS)、Entity Caps 缓存

---

### Block 21: 消息实体设计 ✅ 已完成

详见 `21_message_entity.md`

**核心发现**:
- Conversations: 8 种状态、8 种加密类型、7 种消息类型，支持反应和已读标记
- arise_edx: 5 种状态、5 种内容类型，Clean Architecture 分离
- arise_edx 优势: 不可变设计、Mapper 分离、复杂字段独立类
- 待改进: occupantId、消息反应、完整编辑历史

---

### Block 22: 会话实体设计 ✅ 已完成

详见 `22_conversation_entity.md`

**核心发现**:
- Conversations: 聚合根模式，会话持有消息列表 (ArrayList)
- arise_edx: 分离模式，会话只是 UI 元数据，数据库驱动
- arise_edx 优势: 低内存、响应式、原子操作、职责清晰
- 待改进: 归档状态、清空历史、正在编辑追踪

---

## 6. 分析进度统计

```
已完成: 17 / 17 blocks (100%) ✅ 全部完成
├── 基础 blocks: 4 blocks ✅ (01-03 Stream/消息操作/实时状态, 08 群聊)
├── P1 已完成: 4 blocks ✅ (MAM、Carbons、心跳、去重)
├── P2 已完成: 3 blocks ✅ (群聊管理、消息反应、花名册)
├── P3 已完成: 4 blocks ✅ (黑名单、书签、服务发现、发布订阅)
└── 数据层: 3 blocks ✅ (数据库设计、消息实体、会话实体)
```

---

## 7. 下一步建议

1. ~~**优先完成 P1 blocks (04-07)**~~ ✅ 已完成
2. ~~**P2 分析**~~ ✅ 已完成 (群聊管理、消息反应、花名册)
3. ~~**P3 分析**~~ ✅ 已完成 (黑名单、书签、服务发现、发布订阅)
4. ~~**数据层分析**~~ ✅ 已完成 (数据库设计、消息实体、会话实体)
5. **验证 arise_edx 现有实现** - 根据分析结果修复问题
6. **功能增强** - 根据对比结果添加缺失功能：
   - 消息反应 (XEP-0444) - 需 whixp 支持
   - 黑名单 (XEP-0191) - 需 whixp 支持
   - 全文搜索 (FTS) - 可独立实现
   - Entity Caps 缓存 - 可独立实现

---

**最后更新**: 2026-01-01
