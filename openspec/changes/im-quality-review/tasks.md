# IM 质量审查 - 任务整合

> **整合来源**: fix-im-v3-gaps, add-im-v3 (未完成部分)
> **整理时间**: 2025-12-01
> **更新时间**: 2025-12-01 (代码审查)
> **核心目标**: 让 IM 模块达到可用状态
>
> ⚠️ **注意**: 部分任务代码已存在，需验证功能是否可用
>
> **M0 基础验证 (2025-12-01)**: ✅ XMPP 连接正常，文本消息收发正常

---

## 代码审查发现 (2025-12-01)

> **目的**: 在手动验证前，通过检查代码确认功能是否被正常集成，用户是否能触达

### ✅ 已验证可用的用户入口

| 功能 | 入口位置 | 验证状态 |
|------|---------|---------|
| 会话置顶/删除 | `conversation_list_page.dart:250` Slidable 滑动操作 | ✅ 已实现 |
| 会话静音 | `ChatSettingsPage` → `handleMorePressed` (单聊设置) | ✅ 入口存在 |
| 群详情 | `GroupDetailPage` → `handleMorePressed` (群聊设置) | ✅ 入口存在 |

### ✅ 图片发送 - 代码存在两处

> **发现 (2025-12-01)**: 图片发送有两个实现，真正的在 data 层

| 文件 | 位置 | 状态 |
|------|------|------|
| `data/coordinators/senders/image_message_sender.dart` | 248 行 | ✅ **真正实现** - 完整流程 |
| `presentation/widgets/message_senders/image_message_sender.dart` | 96 行 | ⚠️ 占位类 (旧代码，可清理) |

**结论**: P1 图片消息功能代码已完成，presentation 占位类为历史遗留

### ✅ data 层服务 - 已完成

> **发现 (2025-12-01)**: 多媒体处理服务已完整实现

| 文件 | 行数 | 功能 | 状态 |
|------|------|------|------|
| `data/services/audio_processor.dart` | 264 | 音频时长、波形生成、序列化 | ✅ 完整 |
| `data/services/video_processor.dart` | 298 | 视频压缩、缩略图、元数据 | ✅ 完整 |
| `data/services/file_cache_service.dart` | 285 | 文件下载缓存、LRU 清理 | ✅ 完整 |
| `presentation/pages/media/video_player_page.dart` | 199 | chewie 视频全屏播放 | ✅ 完整 |

### ✅ 媒体消息渲染 - 已完成 (2025-12-01)

> **更新 (2025-12-01)**: 已整合 data 层服务，原地播放功能完成

| 文件 | 行数 | 状态 | 说明 |
|------|------|------|------|
| `im_file_message_widget.dart` | 162 | ✅ 完成 | 跳转 AttachmentViewerPage 下载 |
| `im_audio_message_widget.dart` | 255 | ✅ 完成 | 原地播放 + 声波动画 |
| `im_video_message_widget.dart` | 153 | ✅ 完成 | 跳转 AttachmentViewerPage 播放 |
| `audio_playback_provider.dart` | 新增 | ✅ 完成 | 全局音频播放管理 |
| `voice_panel.dart` | 270 | ⬜ 待做 | 实际录制逻辑 (发送功能) |
| `more_panel.dart` | 209 | ⬜ 待做 | 各功能实现 (Phase 15+) |

### ⬜ 需要新增 - Message Sender (P3)

> 类似 ImageMessageSender，需要完整的发送流程

| 缺失组件 | 参考 | 说明 |
|---------|------|------|
| `audio_message_sender.dart` | ImageMessageSender | 录制→压缩→上传→发送 |
| `video_message_sender.dart` | ImageMessageSender | 压缩→缩略图→上传→发送 |
| `file_message_sender.dart` | ImageMessageSender | 验证→上传→发送 |

**P3 工作量评估**:
- 原预估: 10h (从零实现)
- 实际: ~4h (整合已有服务)

### 🔶 TODO 统计 (共 163 个)

> **分布**: i18n 硬编码 117 个 + 功能性 TODO 46 个

#### 功能性 TODO - 核心 (P2)

| 位置 | 问题 | 优先级 |
|------|------|--------|
| `chat_event_handlers_mixin.dart:144-145` | @mention 点击未跳转联系人详情 | P2 |
| `group_members_page.dart:205` | 群成员点击未实现查看资料/发起私聊 | P2 |
| `chat_event_handlers_mixin.dart:134` | 转发不支持图片/文件等媒体消息 | P2 |
| `message_search_page.dart:291` | 搜索结果点击未跳转到具体消息 | P2 |
| `chat_settings_page.dart:272` | 会话内搜索未实现（用全局搜索代替） | P2 |
| `media_list_page.dart:189,196` | 图片预览/文件下载未实现 | P2 |
| `group_invitation_provider.dart:128` | 拒绝邀请逻辑未实现 | P2 |

#### 功能性 TODO - 数据层 (P2)

| 位置 | 问题 | 优先级 |
|------|------|--------|
| `connection_repository_impl.dart:118` | XMPP Ping (XEP-0199) 未实现 | P2 |
| `message_repository_impl.dart:217` | 总未读数查询未实现 | P2 |
| `message_repository_impl.dart:258` | 批量同步未实现 | P2 |
| `auth_im_mapper.dart:61,67,125,148` | 后端 API 映射关系获取 (4处) | P2 |

#### Mock 数据待替换 (P2) - ✅ 已完成

| 位置 | 问题 | 状态 |
|------|------|------|
| `contacts_api_datasource_mock.dart` | 需替换为真实 HTTP 实现 | ✅ 已迁移到 mock server |
| `conversation_provider.dart:179` | 需替换为真实 HTTP 实现 | ✅ 已使用 HTTP 实现 |

**变更记录 (2025-12-01)**:
- 创建 `contacts_api_datasource_http.dart` 使用 Dio 调用 API
- 删除 `contacts_api_datasource_mock.dart` 硬编码数据
- Mock 数据迁移到 `tools/mock_server/data/` 目录
- 新增 JSON 数据文件: users.json, classes.json, courses.json, im_groups.json

#### ⚠️ 发布前必须修改

| 位置 | 问题 |
|------|------|
| `im_permission_provider.dart:31` | `kImDebugBypassPermissions = true` 需改为 `false` |

#### i18n 硬编码 (117 处，低优先级)

主要分布在以下文件:
- `group_invitations_page.dart` - 20+ 处
- `device_management_page.dart` - 15+ 处
- `message_long_press_menu.dart` - 8 处
- `contact_list_page.dart` - 5 处
- `chat_multi_select_mixin.dart` - 10+ 处
- 其他 UI 文件

### 🧹 待清理 (低优先级)

> `presentation/widgets/message_senders/` 目录下的占位类，真正实现应在 `data/coordinators/senders/`

| 文件 | 行数 | 问题 |
|------|------|------|
| `image_message_sender.dart` | 96 | 与 data 层重复，可删除 |
| `file_message_sender.dart` | 151 | 占位类，需移到 data 层实现 |
| `audio_message_sender.dart` | 118 | 占位类，需移到 data 层实现 |
| `video_message_sender.dart` | 106 | 占位类，需移到 data 层实现 |
| `message_sender_base.dart` | 141 | 基类，可能需要重构 |
| `message_senders.dart` | 17 | 导出文件 |

**建议**: P3 阶段在 data 层创建真正的 sender，然后清理 presentation 层占位类

---

## 依赖关系图

```
┌─────────────────────────────────────────────────────────┐
│  P0: 基础可用 (阻塞一切)                                  │
│  ├─ 1. 数据初始化 (Roster/Bookmarks/MAM)                 │
│  └─ 2. 群聊修复 (邀请/解散)                              │
└─────────────────────┬───────────────────────────────────┘
                      ↓
┌─────────────────────────────────────────────────────────┐
│  P1: 核心体验                                            │
│  └─ 3. 媒体消息 (图片发送/显示)                          │
└─────────────────────┬───────────────────────────────────┘
                      ↓
┌─────────────────────────────────────────────────────────┐
│  P2: 功能完善 (可延后)                                   │
│  ├─ 4. 消息增强 II (转发/多选)                           │
│  ├─ 5. 通知系统                                         │
│  └─ 6. 架构改进                                         │
└─────────────────────┬───────────────────────────────────┘
                      ↓
┌─────────────────────────────────────────────────────────┐
│  P3: 体验优化 (二期)                                     │
│  └─ 7. UI 细节 (文件消息/语音等)                         │
└─────────────────────────────────────────────────────────┘
```

---

## P0: 基础可用 - 代码已完成，待功能验证

### 1. 数据初始化 - ✅ 代码完成

> **原问题**: 重装/切换账号后会话列表为空
> **代码审查 (2025-12-01)**: DataSyncCoordinator 已完整实现 (408行)

| # | 任务 | 代码状态 | 验证状态 |
|---|------|---------|---------|
| 1.1 | `requestRoster()` 拉取联系人 | ✅ RosterSender 已实现 | 🔶 待验证 |
| 1.2 | `requestBookmarks()` 拉取群聊 | ✅ BookmarksSender 已实现 | 🔶 待验证 |
| 1.3 | MAM 每会话同步最近消息 | ✅ SyncSender + 单聊/群聊分离 | 🔶 待验证 |
| 1.4 | `DataSyncCoordinator` 协调同步 | ✅ 事件驱动+超时机制 (408行) | 🔶 待验证 |

**验收**: 连接后自动加载联系人、群聊、历史消息

### 2. 群聊管理 - ✅ 代码完成

> **原问题**: 创建群无法添加成员，群主无法解散群
> **代码审查 (2025-12-01)**: GroupRepositoryImpl 已实现

| # | 任务 | 代码状态 | 验证状态 |
|---|------|---------|---------|
| 2.1 | `inviteMembers()` 邀请成员 | ✅ 已实现 (第266-272行) | 🔶 待验证 |
| 2.2 | `disbandGroup()` 解散群 | ✅ 已实现 (第194-211行) | 🔶 待验证 |

**验收**: 创建群可添加成员，群主可解散群

---

## P1: 核心体验 - 代码已完成，待功能验证

### 3. 媒体消息 - ✅ 代码完成

> **原问题**: 用户无法发送图片
> **代码审查 (2025-12-01)**: Upload 模块完整 (1523行) + ImageMessageSender (248行)

| # | 任务 | 代码状态 | 验证状态 |
|---|------|---------|---------|
| 3.1 | 图片选择 | ✅ AttachmentPanel 已集成 image_picker | 🔶 待验证 |
| 3.2 | 图片上传 | ✅ HttpUploadService + ImageProcessor (1523行) | 🔶 待验证 |
| 3.3 | 图片消息发送 | ✅ ImageMessageSender 完整流程 (248行) | 🔶 待验证 |
| 3.4 | 图片消息显示 | ✅ ImageMessageBubble + CachedNetworkImage | 🔶 待验证 |

**验收**: 能发送和查看图片消息

---

## P2: 功能完善 (36h) - 可延后

### 4. 消息增强 II (16h) - from add-im-v3 Phase 17

| # | 任务 | 预估 | 状态 |
|---|------|------|------|
| 4.1 | 消息转发 (ForwardMessageUseCase + UI) | 8h | ⬜ |
| 4.2 | 多选模式 (批量删除/转发) | 5h | ⬜ |
| 4.3 | 群解散完善 (DisbandGroupUseCase + UI) | 3h | ⬜ |

### 5. 通知系统 (12h) - from add-im-v3 Phase 18

| # | 任务 | 预估 | 状态 |
|---|------|------|------|
| 5.1 | 本地通知 (flutter_local_notifications) | 6h | ⬜ |
| 5.2 | 推送服务 (FCM/APNs) | 6h | ⬜ |

### 6. 架构改进 (8h) - from ARCHITECTURE_IMPROVEMENT_TASKS.md

| # | 任务 | 预估 | 状态 |
|---|------|------|------|
| 6.1 | 统一错误类型 (ImError + ImErrorCode) | 1.5h | ⬜ |
| 6.2 | 错误脱敏过滤 (ImErrorFilter) | 1.5h | ⬜ |
| 6.3 | 连接状态聚合 (XmppStateAggregator) | 3h | ⬜ |
| 6.4 | 重试增强 (RetryPolicy) | 2h | ⬜ |

---

## P3: 体验优化 (12h) - 二期

### 7. UI 细节 (12h) - from add-im-v3 Phase 19

| # | 任务 | 预估 | 状态 |
|---|------|------|------|
| 7.1 | 会话列表增强 (置顶排序/分组) | 4h | ⬜ |
| 7.2 | 文件消息 (发送/显示/下载) | 4h | ✅ 显示/下载已完成 |
| 7.3 | 语音消息 (录制/播放) | 2h | ✅ 原地播放已完成 |
| 7.4 | 音频播放：听筒/扬声器自动切换 (proximity sensor) | 2h | ⬜ |

---

## 已关闭/不做

| 任务 | 来源 | 原因 |
|------|------|------|
| whixp 插件整合 | add-im-v3 | 架构决策：保持现有实现 |

---

## 总计

| 优先级 | 原预估 | 实际状态 | 剩余工作 |
|--------|--------|---------|---------|
| P0 | 16h | ✅ 代码完成 | 功能验证 (~2h) |
| P1 | 12h | ✅ 代码完成 | 功能验证 (~2h) |
| P2 | 36h | ⬜ 未开始 | 36h |
| P3 | 12h | 🔶 部分完成 | ~6h (7.1+7.4+发送功能) |
| **总计** | **76h** | | **~46h** (P0+P1验证+P2+P3剩余) |

> **发现 (2025-12-01)**: P0+P1 代码已存在，需要功能验证而非重新实现

---

## 验收检查

执行完 P0+P1 后，使用 `reference/IM_ACCEPTANCE_CHECKLIST.md` 验收核心功能。
