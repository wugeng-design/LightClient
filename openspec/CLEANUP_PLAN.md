# OpenSpec 清理方案

> 创建时间: 2025-12-22
> 目的: 在开始新阶段开发前，整理现有 Changes、Docs、Specs，建立规范的开发流程

---

## 一、当前状态总览

### 1.1 OpenSpec 目录状态

| 目录 | 状态 | 问题 |
|------|------|------|
| `openspec/changes/` | 8 个活跃 changes | 部分需归档、部分需拆分 |
| `openspec/specs/` | **不存在** | 缺少基线规格 |
| `openspec/archive/` | **不存在** | 已完成的 changes 无处归档 |

### 1.2 文档目录状态

| 目录 | 文件数 | 问题 |
|------|--------|------|
| `docs/` | 2 个状态文档 | 重复率 85% |
| `docs/knowledge/modules/im/` | 13 个文档 | 设计文档混杂、重复率高 |
| `docs/knowledge/architecture/` | 4 个文档 | 缺少 IM 跨模块说明 |
| `docs/knowledge/guides/` | 6 个文档 | 缺少 IM 开发指南 |

---

## 二、Changes 处理方案

### 2.1 需要归档的 Changes（已完成/过时）

| Change ID | 原因 | 处理方式 |
|-----------|------|---------|
| 无 | 当前 8 个 changes 都有活跃任务 | - |

### 2.2 需要继续的 Changes（MVP 遗留）

| Change ID | 完成度 | 剩余工时 | 优先级 | 建议 |
|-----------|--------|----------|--------|------|
| `presence-online-status` | 30% | 2h | P1 | **立即完成** Phase 2-3 |  产品业务层面不需要，只需要xmpp上报即可
| `chat-navigation-stack` | 0% | 3h | P2 | 保留，下阶段开始 |  //这个属于优化，放进v3 pool
| `im-notification` | 0% | 12h | P2 | 保留，需拆分 Phase |    //这个是本期新需求，重新整体规划，旧任务可清理
| `add-server-side-message-deletion` | 0% | 3h | P3 | 阻塞，等后端确认 XEP-0424 | //这个是本期新需求，重新整体规划

### 2.3 上线前必做的 Changes

| Change ID | 状态 | 阻塞原因 | 处理建议 |
|-----------|------|---------|---------|
| `ios-review-checklist` | 待开始 | 无 | **P0**，提交 App Store 前必须完成 |  //这个其它分支在处理了

### 2.4 Post-MVP 新增的 Changes（需审批）

这 3 个 change 是刚创建的草稿，**需要你确认是否进入设计阶段**：

| Change ID | 描述 | 依赖 | 问题 | 我的建议 |
|-----------|------|------|------|---------|
| `im-community` | IM 社区模块 | 后端群组接口 | 需求有 2 个开放问题未解决 | **推迟**，先澄清需求 |  
| `resource-center` | 资料中心 | Cloudflare 存储 | 前后端工作未拆分 | **保留**，但需拆分为短期+长期 |
| `system-notification-infra` | 系统通知基础设施 | 推送服务注册 | 太大，7 个 Phase | **需要拆分**为多个独立 changes |  这个清理一下，然后分phase 从接入sdk，上报，接收普通，小红点处理，不能样式的通知显示，挂件显示等等(不是太了解，只是示例)

---

## 三、Specs 建立方案

### 3.1 问题：缺少 specs/ 目录

根据 OpenSpec 规范：
- `specs/` = 当前真相（已构建的能力）
- `changes/` = 变更提案（待构建的能力）

**当前缺少 specs/**，意味着没有"基线"来对比变更。

### 3.2 建议：创建基线 Specs

根据已实现的功能，建议创建以下 specs：

```
openspec/specs/
├── im-core/
│   └── spec.md           # IM 核心架构（消息收发、会话管理）
├── im-messaging/
│   └── spec.md           # 消息功能（发送、接收、回执、撤回、编辑）
├── im-group/
│   └── spec.md           # 群聊功能（创建、设置、公告、成员管理）
├── im-media/
│   └── spec.md           # 媒体功能（图片、视频、文件上传下载）
├── im-mam/
│   └── spec.md           # MAM 同步（消息历史、增量同步）
├── auth/
│   └── spec.md           # 认证授权
└── user-profile/
    └── spec.md           # 用户资料
```

**你的决策**：
- [ ] 同意创建基线 specs（我来执行）  同意，希望逐个分小任务的进行细致审查代码，发现问题点
- [ ] 暂不创建，先完成 MVP 遗留功能
- [ ] 只创建 IM 相关的 specs

---

## 四、Docs 整理方案

### 4.1 需要删除的文档

| 文件 | 原因 | 处理方式 |
|------|------|---------|
| `docs/knowledge/modules/im/IM_CLASS_OVERVIEW.md` | 与 IM_ARCHITECTURE.md 重复 70% | 删除 |  可以 
| `docs/knowledge/modules/im/INIT_PERFORMANCE_DESIGN.md` | 设计文档应在 openspec | 删除或迁移 |  可以

### 4.2 需要合并/轻量化的文档

| 文件 | 问题 | 处理方式 |
|------|------|---------|
| `docs/PROJECT_STATUS.md` | 与 FEATURE_STATUS.md 重复 85% | 轻量化为导航页 | 可以

### 4.3 需要重命名/标注版本的文档

| 文件 | 问题 | 处理方式 |
|------|------|---------|
| `docs/knowledge/modules/im/CLASS_HIERARCHY.md` | 是 v7 迁移指南，标题不明确 | 标题加 "(v7 迁移指南)" |  v7标号不对，这块需要整理一下

### 4.4 设计文档归属问题

以下设计文档应该在 `openspec/` 而非 `docs/`：

| 当前位置 | 对应功能 | 建议处理 |
|---------|---------|---------|
| `MAM_SYNC_DESIGN.md` | MAM 同步（已完成） | 迁移到 `openspec/archive/` 或保留作参考 |  可以
| `MEDIA_UPLOAD_DESIGN.md` | 乐观媒体上传（已完成） | 同上 | 可以
| `MESSAGE_SEARCH_DESIGN.md` | 消息搜索优化（已完成） | 同上 | 可以

**你的决策**：
- [ ] 将设计文档迁移到 openspec/archive/  可以
- [ ] 保留在 docs/，作为长期架构参考 保留一份相关链接，这样有总览，去查看，还有任务的上下文
- [ ] 不处理，优先级低

---

## 五、建议的执行计划

### Phase 1: 快速清理（30 分钟）

```bash
# 1. 创建缺失的目录
mkdir -p openspec/specs
mkdir -p openspec/archive

# 2. 删除重复文档
rm docs/knowledge/modules/im/IM_CLASS_OVERVIEW.md
rm docs/knowledge/modules/im/INIT_PERFORMANCE_DESIGN.md

# 3. 轻量化 PROJECT_STATUS.md（保留导航功能）
# [需要手动编辑]
```

### Phase 2: 完成 MVP 遗留（本周）  这个在其它worktree单独处理，不在本分支处理

| 任务 | 工时 | 优先级 |
|------|------|--------|
| `presence-online-status` Phase 2-3 | 2h | P1 |
| `ios-review-checklist` P0 项（账号删除+隐私政策） | 3h | P0 |

### Phase 3: 建立基线 Specs（下周）

为已完成功能创建 specs，确保后续变更有对比基准。

### Phase 4: 新功能设计（后续） 执行到这里时暂停，我需要和你沟通完整的任务，现在不全

| 功能 | 前置条件 | 设计方式 |
|------|---------|---------|
| `im-community` | 需求澄清完成 | 创建正式 proposal + design.md |
| `resource-center` | 后端 API 确定 | 拆分为 Phase 1-3 |
| `system-notification-infra` | 拆分为多个 changes | 分别创建 proposal |

---

## 六、你需要决策的问题

### 问题 1: 基线 Specs 创建

> 是否需要我创建 `openspec/specs/` 下的基线规格？

- [ ] 是，创建 IM 核心 + 消息 + 群聊 + 媒体 + MAM 的 specs  yes
- [ ] 否，先不创建，MVP 遗留功能优先
- [ ] 部分创建（请指定哪些）

### 问题 2: 设计文档处理

> `docs/knowledge/modules/im/` 下的 4 个设计文档如何处理？

- [ ] 迁移到 `openspec/archive/`（符合规范）  迁
- [ ] 保留在 `docs/`，作为长期参考（不移动）    保留文档链接
- [ ] 删除，只保留代码注释

### 问题 3: Post-MVP Changes 审批   先处理完基线，看是否有遗留历史问题，统一再处理

> 3 个新增的 Post-MVP changes 如何处理？

**im-community**:
- [ ] 继续完善 proposal，进入设计阶段
- [ ] 推迟，先澄清开放问题
- [ ] 拆分为更小的 changes

**resource-center**:
- [ ] 继续，拆分为 Phase 1（列表+预览） + Phase 2（下载+视频）
- [ ] 推迟，等后端 API
- [ ] 其他

**system-notification-infra**:
- [ ] 拆分为 4 个独立 changes（推送基础/IM通知/确认提醒/邮件）
- [ ] 保持一个大 change，按 Phase 逐步交付
- [ ] 推迟

### 问题 4: 文档删除确认

> 是否确认删除以下重复文档？  删

- [ ] 确认删除 `IM_CLASS_OVERVIEW.md`（内容已在 IM_ARCHITECTURE.md）
- [ ] 确认删除 `INIT_PERFORMANCE_DESIGN.md`（功能已完成）
- [ ] 确认轻量化 `PROJECT_STATUS.md`

---

## 七、下一步

请 review 上述方案，并回复：

1. **Phase 1 清理**：是否执行？有哪些文件不要删除？
2. **Specs 创建**：是否需要？创建哪些？
3. **Post-MVP Changes**：如何处理？
4. **其他意见**

我会根据你的反馈，执行具体操作。
