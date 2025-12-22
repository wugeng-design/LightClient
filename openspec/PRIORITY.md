# OpenSpec 优先级排序

> 更新时间: 2025-12-22
> 排序原则: Bug > 核心功能 > 体验优化 > 未来版本

---

## 📊 当前状态

| 类别 | 数量 |
|------|------|
| 活跃 Changes | 14 |
| 已归档 | 0 |

---

## 🔴 P1: 核心功能（高优先级）

| Change ID | 描述 | 完成度 | 剩余工时 |
|-----------|------|--------|----------|
| `enhance-group-features` | 群聊核心功能（设置/管理/公告） | 70% | 5h |
| `presence-online-status` | 在线状态显示和订阅 | 66% | 2h |

---

## 🟡 P2: 重要功能（本迭代）

| Change ID | 描述 | 完成度 | 剩余工时 |
|-----------|------|--------|----------|
| `im-notification` | 消息通知系统（本地/远程） | 15% | 12h |
| `chat-navigation-stack` | 聊天页导航栈优化 | 0% | 3h |
| `refactor-im-user-tables` | 用户表重构（渐进迁移中） | 85% | 2h |

---

## 🟢 P3: 体验优化

| Change ID | 描述 | 完成度 | 剩余工时 |
|-----------|------|--------|----------|
| `scroll-button-new-message-indicator` | 滚动按钮新消息红点 | 0% | 1h |
| `add-server-side-message-deletion` | 服务端消息删除 (XEP-0424) | 0% | 3h |

---

## 📦 未来版本 (Backlog)

| Change ID | 描述 | 状态 | 触发条件 |
|-----------|------|------|----------|
| `add-voice-message` | 语音消息 | 未开始 | 用户需求 |
| `optimize-video-compression` | 视频压缩库优化 | 跳过 | 50MB限制反馈 |
| `video-metadata-cache-cleanup` | 视频元数据缓存清理 | 未开始 | 存储问题 |
| `add-messages-dao-performance-tests` | 消息 DAO 性能测试 | 未开始 | 性能问题 |

---

## ⏸️ 上线前任务

| Change ID | 描述 | 状态 | 阻塞原因 |
|-----------|------|------|----------|
| `pre-release-im-account-mapping` | 从后端获取 IM 账号映射 | 阻塞 | 需后端 API |
| `ui-review` | 全面 UI 走查 | 阻塞 | 等待 IM 稳定 |
| `im-quality-review` | IM 模块质量验收 | 部分完成 | P0+P1 待验证 |
| `ios-review-checklist` | iOS 审核检查清单 | 阻塞 | 缺账号删除+隐私政策 |

---

## 📋 执行顺序建议

```
当前 (P1):
  ├─ presence-online-status 剩余 2h (订阅过滤)
  └─ enhance-group-features 剩余 5h (测试+UI完善)

后续 (P2):
  ├─ refactor-im-user-tables 2h (清理验证)
  ├─ chat-navigation-stack 3h
  └─ im-notification 12h (可拆分)

体验优化 (P3):
  ├─ scroll-button-new-message-indicator 1h
  └─ add-server-side-message-deletion 3h (需后端确认)

上线前 (阻塞项):
  ├─ pre-release-im-account-mapping (等后端)
  ├─ ios-review-checklist P0 8h (账号删除+隐私)
  ├─ im-quality-review 4h (功能验证)
  └─ ui-review 6h (等IM稳定)
```

---

## ✅ 已完成功能

历史归档已清理，设计文档保留在 `docs/knowledge/modules/im/`:
- `MEDIA_UPLOAD_DESIGN.md` - 乐观媒体上传架构
- `MAM_SYNC_DESIGN.md` - MAM 完整性同步系统
- `MESSAGE_SEARCH_DESIGN.md` - 消息搜索优化
- `INIT_PERFORMANCE_DESIGN.md` - 初始化性能优化
