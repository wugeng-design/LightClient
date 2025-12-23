# OpenSpec 优先级排序

> 更新时间: 2025-12-23
> 阶段: MVP 完成，进入功能扩展

---

## 📊 当前状态

| 类别 | 数量 |
|------|------|
| 活跃 Changes | 19 |
| MVP 遗留 | 14 |
| Post-MVP 新增 | 5 |

**详细规划见**: `openspec/ROADMAP.md`

---

## 🔴 P0: 核心功能 (Post-MVP 新增)

| Change ID | 描述 | 负责 | 依赖 |
|-----------|------|------|------|
| `im-community` | IM 社区模块 (三个社区) | Daniel | 后端群组接口 |
| `resource-center` | 资料中心 | 后端+前端 | Cloudflare |
| `cloudflare-migration` | Cloudflare 存储迁移 | 后端 | 账号配置 |
| `system-notification-infra` | 系统通知基础设施 | 后端+前端 | 推送服务注册 |
| `overseas-deployment` | 海外服务器部署 | 运维 | Linode/Cloudflare |

---

## 🟡 P1: MVP 遗留功能

| Change ID | 描述 | 完成度 | 剩余 |
|-----------|------|--------|------|
| `enhance-group-features` | 群聊核心功能 | 70% | 5h |
| `presence-online-status` | 在线状态显示 | 66% | 2h |
| `refactor-im-user-tables` | 用户表重构 | 85% | 2h |
| `im-notification` | 消息通知系统 | 15% | 12h |
| `chat-navigation-stack` | 聊天页导航优化 | 0% | 3h |

---

## 🟢 P2: 体验优化

| Change ID | 描述 | 剩余 |
|-----------|------|------|
| `scroll-button-new-message-indicator` | 滚动按钮新消息红点 | 1h |
| `add-server-side-message-deletion` | 服务端消息删除 | 3h |

---

## 📦 Backlog

| Change ID | 描述 | 触发条件 |
|-----------|------|----------|
| `add-voice-message` | 语音消息 | 用户需求 |
| `optimize-video-compression` | 视频压缩优化 | 50MB限制反馈 |
| `video-metadata-cache-cleanup` | 视频缓存清理 | 存储问题 |
| `add-messages-dao-performance-tests` | DAO 性能测试 | 性能问题 |

---

## 🔧 技术债务/代码质量

> 来源: 2025-12-23 im-core 代码审查

| 任务 | 描述 | 优先级 | 预估 |
|------|------|--------|------|
| 拆分 im_config.dart | 596行拆为 XmppConfig, MessageConfig, UploadConfig | P3 | 30m |
| timestamp_helper i18n | 移除硬编码英文，添加国际化支持 | P3 | 2h |
| im_metrics 体系规划 | 规划性能/运行时统计的整体采集和展示体系 | P2 | TBD |

---

## ⏸️ 上线前任务

| Change ID | 描述 | 状态 | 阻塞原因 |
|-----------|------|------|----------|
| `pre-release-im-account-mapping` | IM 账号映射 | 阻塞 | 需后端 API |
| `ios-review-checklist` | iOS 审核清单 | 阻塞 | 缺账号删除+隐私 |
| `im-quality-review` | IM 质量验收 | 待验证 | P0+P1 功能 |
| `ui-review` | UI 走查 | 阻塞 | 等 IM 稳定 |

---

## 📋 执行阶段建议

```
Phase 1: 基础设施 (1-2周)
├── overseas-deployment (运维)
├── cloudflare-migration (后端)
├── system-notification-infra Phase 1-2 (后端)
└── 推送服务注册 (极光/APNS/FCM)

Phase 2: 核心功能 (2-3周)
├── resource-center (后端+前端)
├── im-community (Daniel)
├── 完成 enhance-group-features
└── 完成 presence-online-status

Phase 3: 通知系统 (1-2周)
├── system-notification-infra Phase 3-6
├── im-notification 集成
└── 邮件模版功能

Phase 4: 测试发布 (1周)
├── ios-review-checklist P0
├── 功能回归测试
└── 海外部署验证
```

---

## ✅ 已完成功能

历史设计文档已归档到 `openspec/archive/`:
- `2025-12-mam-sync/` - MAM 完整性同步
- `2025-12-media-upload/` - 乐观媒体上传
- `2025-12-message-search/` - 消息搜索优化

索引见: `docs/knowledge/modules/im/ARCHIVED_DESIGNS.md`
