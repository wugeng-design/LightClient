# AriseEdx Post-MVP Roadmap (前端)

> 更新时间: 2025-12-22
> 范围: 仅前端功能

---

## 📱 前端功能清单

### IM 功能

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `im-community` | IM-社区 | 调研 WhatsApp 规则；公告群（管理员发言，其他人只读） | P0 | Daniel 负责 |
| `im-announcement` | 通知公告显示 | 公告群消息展示 | P0 | |
| `im-push-handling` | 推送消息处理 | iPhone/Android 推送接收和跳转 | P0 | |
| `im-log-filter` | 日志调试系统 | IM 日志筛选：会话/发送者/阶段 | | 现有功能优化 |
| `im-lifecycle` | 移动端生命周期 | 前后台保活、断连重连、消息重发队列 | | 现有功能优化 |
| `im-mam-recovery` | 消息防丢失 | 短时后台快速检测、长时间 MAM 补齐；消息可靠性 | | 现有功能优化 |
| `im-conversation-discovery` | 会话发现 | 群邀请/踢出、班级进入/踢出 | | |
| `im-group-mgmt` | 群管理 | 重构走业务接口；处理 IM 数据与业务数据双流问题 | | 需重构 |
| `im-media-send` | 消息发送优化 | 图片/视频后台并发、乐观发送、重试队列 | | |
| `im-media-display` | 消息显示优化 | 图片缩放、视频首帧展示 | | |
| `im-system-account` | 系统通知账号 | 新类型单聊：系统账号/公共号 | | 缺失功能 |
| `im-encryption` | 加密消息 | 端到端加密（目前服务器可见） | | 缺失功能 |
| `im-server-retract` | 服务器撤回 | 服务端消息撤回 | | 缺失功能 |

### 推送与通知

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `push-lifecycle` | App 生命周期 | 前后台保活机制 | | |
| `push-im-silent` | IM 静默推送 | IM 消息静默推送 | | |
| `push-business` | 业务推送 | 业务相关推送通知 | | |
| `notification-display` | 通知显示 | | | |
| `notification-click` | 通知点击跳转 | 用户点击通知 → 弹窗/页面 | | |
| `notification-settings` | 通知设置 | | | |

### 资料中心

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `resource-list` | 资料列表 | 新页面，类似文档中心 | | |
| `resource-preview` | 资料预览 | 图片/文件/视频预览 | | |

### 数据看板

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `dashboard-view` | 学习数据看板展示 | | P1 | |
| `video-progress` | 视频播放进度 | 客户端上报视频进度 | | |
| `behavior-report` | 页面行为上报 | 上报用户行为：看了哪些文章、进度 | | |

### 教学管理 (App 端)

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `admin-schedule` | 课表查看 | 管理员/大使查看老师课表 | P0 | |
| `admin-feedback` | 反馈查看 | 管理员/大使查看教学反馈 | P0 | |


### 课程

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `course-calendar` | 课程日历 | 新增日历页面，新接口+新设计 | P1 | |

### 基础设施

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `multi-env` | 多环境配置 | dev/profile/release 配置与打包 | | 现有功能优化 |
| `data-cleanup` | 数据治理 | 用户数据清理、缓存定期清理 | | |
| `token-login` | Token 登录 | | | |

### 宣传视频（开屏广告）

| ID | 功能 | 描述 | 优先级 | 备注 |
|----|------|------|--------|------|
| `splash-ad-local` | 本地开屏广告 | 打包时内置的广告 | P0 | |
| `splash-ad-remote` | 远程开屏广告 | 从服务器拉取广告 | P1 | |
| `splash-ad-validity` | 开屏广告时效 | 广告有效期控制 | P2 | 后续添加 |

---

## 📋 MVP 遗留功能

| ID | 描述 | 完成度 |
|----|------|--------|
| `enhance-group-features` | 群聊核心功能 | 70% |
| `presence-online-status` | 在线状态显示 | 66% |
| `im-notification` | 消息通知系统 | 15% |
| `chat-navigation-stack` | 聊天页导航优化 | 0% |
| `scroll-button-new-message-indicator` | 滚动按钮新消息红点 | 0% |

---

## 🔧 技术债务 - whixp 库问题

> 来源: whixp 事件处理机制分析 (2024-12-30)
> 文档: `docs/knowledge/vendor/whixp/WHIXP_EVENTS.md`

| ID | Bug | 位置 | 影响 | 优先级 | 状态 |
|----|-----|------|------|--------|------|
| `whixp-bug-1` | Handler.match() 不 await async callbacks | `handler.dart:68` | async 异常变成 unhandled Future error | P2 | 待修复 |
| `whixp-bug-2` | Eventius.emit() 检查逻辑错误 | `eventius.dart:128` | 返回 Future 的 handler 不被 await | P2 | 待修复 |
| `whixp-bug-3` | connectionFailure 状态几乎不触发 | `connection.dart:118` | 连接失败时只触发 killed，不触发 connectionFailure | P1 | 已有变通方案 |
| `whixp-bug-4` | once() 清掉同事件所有 handler | `eventius.dart:111` | 一次性事件误删其他 handler | P3 | 我们未使用 once |
| `whixp-bug-5` | Socket error 丢失 stack trace | `transport.dart:168` | 调试困难 | P3 | 待修复 |

**应用层变通方案**:
- Bug 1/2: 所有 async 回调使用 try-catch
- Bug 3: 同时监听 `connectionFailure` 事件和 `killed` 状态
- Bug 4: 避免使用 `once()` 方法

---

## ❓ 待补充

1. 各功能优先级 (P0/P1/P2)
2. 需要删除/合并的功能
3. 其他遗漏功能

