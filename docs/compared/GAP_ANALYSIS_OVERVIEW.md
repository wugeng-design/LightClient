# XMPP 实现差距分析全景图

> 整体视角对比 Conversations、whixp、arise_edx 的功能覆盖和实现差异

---

## 1. 功能域矩阵

### 1.1 核心连接层

| 功能 | XEP | Conversations | whixp | arise_edx | 差距 |
|------|-----|--------------|-------|-----------|------|
| TCP/TLS 连接 | - | ✅ 完整 | ✅ 完整 | ✅ 依赖whixp | - |
| SASL 认证 | RFC 4422 | ✅ 多机制 | ✅ 多机制 | ✅ | - |
| Stream Management | XEP-0198 | ✅ 完整 | ⚠️ 部分 | ⚠️ 依赖whixp | **P0** |
| Stream Resume | XEP-0198 | ✅ +消息重发 | ❌ 无重发 | ❌ | **P0** |
| 资源绑定 | RFC 6120 | ✅ | ✅ | ✅ | - |
| 心跳检测 | XEP-0199 | ✅ 自适应 | ✅ 基础 | ⚠️ 改进中 | **P1** |
| 断线重连 | - | ✅ 智能退避 | ⚠️ 基础 | ✅ 多层 | - |
| DNS SRV | RFC 2782 | ✅ | ⚠️ 部分 | - | P2 |

### 1.2 消息处理层

| 功能 | XEP | Conversations | whixp | arise_edx | 差距 |
|------|-----|--------------|-------|-----------|------|
| 基础消息收发 | - | ✅ | ✅ | ✅ | - |
| 消息编辑 | XEP-0308 | ✅ 完整 | ⚠️ stanza定义 | ⚠️ 待完善 | **P1** |
| 消息撤回 | XEP-0424 | ✅ 完整 | ⚠️ stanza定义 | ⚠️ 待完善 | **P1** |
| 消息引用 | XEP-0461 | ✅ 完整 | ⚠️ stanza定义 | ⚠️ 待完善 | **P1** |
| 消息转发 | XEP-0297 | ✅ | ⚠️ 部分 | ⚠️ 待实现 | **P1** |
| 送达回执 | XEP-0184 | ✅ | ✅ | ✅ | - |
| 已读回执 | XEP-0333 | ✅ | ✅ markers | ⚠️ 部分 | P2 |
| 输入状态 | XEP-0085 | ✅ | ✅ chatstates | ⚠️ 未集成 | P2 |
| 消息同步 | XEP-0280 | ✅ | ✅ carbons | ✅ | - |
| 历史同步 | XEP-0313 | ✅ 完整 | ✅ mam | ✅ | - |
| 消息反应 | XEP-0444 | ✅ | ❌ 缺失 | ❌ | P2 |

### 1.3 群聊功能层

| 功能 | XEP | Conversations | whixp | arise_edx | 差距 |
|------|-----|--------------|-------|-----------|------|
| MUC 基础 | XEP-0045 | ✅ 完整 | ✅ muc | ✅ | - |
| 房间创建/加入 | XEP-0045 | ✅ | ✅ | ✅ | - |
| 成员管理 | XEP-0045 | ✅ | ⚠️ 基础 | ⚠️ | P2 |
| 角色/权限 | XEP-0045 | ✅ | ⚠️ | ⚠️ | P2 |
| 房间配置 | XEP-0045 | ✅ | ⚠️ | ⚠️ | P2 |
| 历史同步 | XEP-0313 | ✅ | ✅ | ✅ | - |

### 1.4 用户与联系人层

| 功能 | XEP | Conversations | whixp | arise_edx | 差距 |
|------|-----|--------------|-------|-----------|------|
| Roster 管理 | XEP-0083 | ✅ 完整 | ✅ roster | ✅ | - |
| Presence 状态 | - | ✅ | ✅ | ⚠️ 部分 | P2 |
| vCard | XEP-0054 | ✅ | ⚠️ vcard_update | ⚠️ | P2 |
| 头像 | XEP-0084 | ✅ | ⚠️ 部分 | ⚠️ API代替 | - |
| 黑名单 | XEP-0191 | ✅ | ❌ | ❌ | P3 |
| 书签 | XEP-0048 | ✅ | ✅ bookmarks | ⚠️ | P2 |

### 1.5 媒体与文件层

| 功能 | XEP | Conversations | whixp | arise_edx | 差距 |
|------|-----|--------------|-------|-----------|------|
| HTTP 上传 | XEP-0363 | ✅ | ✅ http_upload | ✅ 自有服务 | - |
| 文件传输 | XEP-0234 | ✅ | ⚠️ jingle | ⚠️ | P3 |
| OOB 链接 | XEP-0066 | ✅ | ✅ oob | ✅ | - |
| SIMS | XEP-0385 | ✅ | ⚠️ sims | ⚠️ | P2 |

### 1.6 安全与加密层

| 功能 | XEP | Conversations | whixp | arise_edx | 差距 |
|------|-----|--------------|-------|-----------|------|
| OMEMO | XEP-0384 | ✅ 完整 | ⚠️ omemo (stub) | ❌ 暂不需要 | - |
| TLS | - | ✅ | ✅ starttls | ✅ | - |

---

## 2. 问题清单（高层次）

### 2.1 P0 - 数据丢失风险

| ID | 问题 | 位置 | 影响 |
|----|------|------|------|
| P0-1 | Stream Resume 不重发消息 | whixp/session.dart | 网络切换时消息丢失 |
| P0-2 | 不处理服务器 h 值 | whixp/session.dart | 消息确认状态不正确 |

### 2.2 P1 - 功能缺失/不完整

| ID | 问题 | 位置 | 影响 |
|----|------|------|------|
| P1-1 | 消息编辑流程不完整 | arise_edx/im_v2 | 用户编辑消息可能失败 |
| P1-2 | 消息撤回流程不完整 | arise_edx/im_v2 | 撤回状态不同步 |
| P1-3 | 消息引用跳转不工作 | arise_edx/im_v2 | 点击引用无响应 |
| P1-4 | 消息转发功能缺失 | arise_edx/im_v2 | 无法转发消息 |
| P1-5 | 心跳机制不够健壮 | arise_edx/heartbeat | 可能假死检测不及时 |

### 2.3 P2 - 体验优化

| ID | 问题 | 位置 | 影响 |
|----|------|------|------|
| P2-1 | 输入状态未显示 | arise_edx/im_v2 | 看不到对方正在输入 |
| P2-2 | 已读状态不完整 | arise_edx/im_v2 | 已读同步不及时 |
| P2-3 | Presence 状态不实时 | arise_edx/im_v2 | 在线状态不准确 |
| P2-4 | 消息反应未实现 | whixp + arise_edx | 无法点赞/表情回应 |

### 2.4 P3 - 待规划功能

| ID | 问题 | 位置 | 影响 |
|----|------|------|------|
| P3-1 | 黑名单功能 | whixp + arise_edx | 无法屏蔽用户 |
| P3-2 | 端到端加密 | whixp omemo | 暂不需要 |
| P3-3 | Jingle 文件传输 | whixp jingle | P2P 传输 |

---

## 3. 代码位置索引

### 3.1 arise_edx IM 模块

```
lib/features/im_v2/
├── core/                  # 核心工具
│   ├── jid_helper.dart    # JID 处理
│   ├── event_bus.dart     # 事件总线
│   └── im_logger.dart     # 日志
├── data/
│   ├── datasources/
│   │   ├── xmpp_connection.dart      # XMPP 连接管理
│   │   ├── xmpp_heartbeat_manager.dart  # 心跳
│   │   └── xmpp_reconnect_manager.dart  # 重连
│   ├── database/
│   │   ├── app_database.dart   # Drift 数据库
│   │   └── daos/               # 数据访问对象
│   ├── repositories/           # Repository 实现
│   └── coordinators/           # 协调器
├── domain/
│   ├── entities/               # 领域实体
│   ├── repositories/           # Repository 接口
│   └── usecases/               # 用例
└── presentation/
    ├── providers/              # Riverpod Provider
    ├── pages/                  # 页面
    └── widgets/                # 组件
```

### 3.2 whixp 插件目录

```
whixp/lib/src/plugins/
├── sm/              # Stream Management (XEP-0198)
├── mam/             # Message Archive (XEP-0313)
├── muc/             # Multi-User Chat (XEP-0045)
├── carbons/         # Message Carbons (XEP-0280)
├── receipts/        # Delivery Receipts (XEP-0184)
├── markers/         # Chat Markers (XEP-0333)
├── chatstates/      # Chat States (XEP-0085)
├── corrections/     # Message Corrections (XEP-0308)
├── retraction/      # Message Retraction (XEP-0424)
├── replies/         # Message Replies (XEP-0461)
├── roster/          # Roster Management
├── http_upload/     # HTTP File Upload (XEP-0363)
├── bookmarks/       # Bookmarks (XEP-0048)
├── disco/           # Service Discovery (XEP-0030)
└── ...
```

### 3.3 Conversations 对应类

| 功能 | Conversations 类 | 行数 |
|------|-----------------|------|
| 连接核心 | XmppConnection.java | 133,657 |
| 消息解析 | MessageParser.java | 56,739 |
| 消息实体 | Message.java | 35,600 |
| 会话实体 | Conversation.java | 40,748 |
| 数据库 | DatabaseBackend.java | 111,678 |
| MAM 同步 | MessageArchiveManager.java | 28,973 |
| 群聊管理 | MultiUserChatManager.java | 63,719 |
| 头像管理 | AvatarManager.java | 42,976 |
| 消息撤回 | ModerationManager.java | 5,550 |
| 消息反应 | ReactionManager.java | 11,105 |

---

## 4. 问题分组

### Group A: Stream Management (P0)
- P0-1: Resume 不重发
- P0-2: h 值处理

**共同根因**: whixp session.dart 的 resume() 实现不完整
**修复策略**: 统一在 whixp 层修复

### Group B: 消息操作 (P1)
- P1-1: 消息编辑
- P1-2: 消息撤回
- P1-3: 消息引用
- P1-4: 消息转发

**共同根因**: arise_edx 层对 whixp stanza 的业务处理不完整
**修复策略**: 需要检查 whixp stanza 定义 → arise_edx 业务层 → UI 层

### Group C: 实时状态 (P2)
- P2-1: 输入状态
- P2-2: 已读状态
- P2-3: Presence 状态

**共同根因**: 状态同步机制未完整集成
**修复策略**: 按功能逐个补齐

---

## 5. 详细分析文档

| 问题组 | 文档 | 状态 |
|--------|------|------|
| Group A: Stream Management | `blocks/01_stream_resume.md` | ✅ 已创建 |
| Group B: 消息操作 | `blocks/02_message_operations.md` | 待创建 |
| Group C: 实时状态 | `blocks/03_realtime_status.md` | 待创建 |

---

## 6. 优先级路线图

```
Phase 1 (P0 修复) - 预计 1 天
├── 修复 whixp resume 消息重发
└── 验证 Stream Management 完整性

Phase 2 (P1 功能) - 预计 3 天
├── 消息编辑流程完善
├── 消息撤回流程完善
├── 消息引用跳转修复
└── 消息转发功能实现

Phase 3 (P2 优化) - 预计 2 天
├── 输入状态显示
├── 已读状态同步
└── Presence 实时更新

Phase 4 (P3 扩展) - 按需
├── 黑名单功能
└── 其他
```

---

**最后更新**: 2026-01-01
