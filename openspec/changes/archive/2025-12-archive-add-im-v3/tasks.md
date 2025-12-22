# Implementation Tasks

> **状态**: 🔶 部分完成
> **更新时间**: 2025-12-01
>
> **已完成**: Phase 12-16 (M1-M5 达成)
> **未完成任务已迁移**: Phase 17-19 → `im-quality-review`

---

## 1. Phase 12: 聊天核心功能 (26h) ✅

### 1.1 ChatDetailPage (8h)
- [x] 1.1.1 创建 ChatDetailPage 骨架 (页面结构、AppBar) ✅ chat_detail_page.dart + chat_app_bar.dart
- [x] 1.1.2 集成 messagesProvider (加载会话消息) ✅ conversationMessagesProvider
- [x] 1.1.3 实现消息列表 (flutter_chat_ui) ✅ 使用 Chat widget
- [x] 1.1.4 添加日期分隔线 (按日期分组) ✅ DateSeparatorHelper
- [x] 1.1.5 实现滚动到底部 (新消息自动滚动) ✅ ScrollToBottomButton
- [x] 1.1.6 实现下拉加载更多 (历史消息分页) ✅ ChatPaginationMixin

### 1.2 MessageBubble (6h)
- [x] 1.2.1 基础气泡布局 (左右区分、圆角) ✅ flutter_chat_ui 内置
- [x] 1.2.2 消息状态图标 (sending→sent→delivered→read) ✅ flutter_chat_ui 支持
- [x] 1.2.3 时间显示 ✅ TimeFormatter + MessageMapper
- [x] 1.2.4 文本消息渲染 (支持换行、长文本) ✅ flutter_chat_ui 内置
- [x] 1.2.5 长按菜单 (复制、撤回、回复入口) ✅ MessageLongPressMenu 组件
- [x] 1.2.6 发送失败状态 ✅ 长按菜单"重试" + OutboundPipeline.resendMessage

### 1.3 MessageInputWidget (8h)
- [x] 1.3.1 输入框基础布局 (TextField + 发送按钮) ✅ MessageInputArea
- [x] 1.3.2 发送按钮状态 (有内容时高亮) ✅ 已实现
- [x] 1.3.3 集成 SendMessageUseCase ✅ messageActionsProvider
- [x] 1.3.4 输入状态同步 (发送 composing/paused) ✅ ChatTypingStateMixin
- [x] 1.3.5 草稿保存 (离开页面保存草稿) ✅ ChatDraftMixin
- [x] 1.3.6 Emoji 面板集成 ✅ EmojiPanel + InputController + KeyboardManager

### 1.4 Phase 12 集成测试 (4h)
- [x] 1.4.1 InputController 测试 ✅ 19 tests
- [x] 1.4.2 KeyboardManager 测试 ✅ 15 tests
- [x] 1.4.3 EmojiPanel Widget 测试 ✅ 12 tests
- [x] 1.4.4 flutter_chat_ui 集成文档 ✅ FLUTTER_CHAT_UI_INTEGRATION.md

### 1.5 架构优化 (已完成)
- [x] 1.5.1 提取 ChatAppBar 组件 ✅ 防止 ChatDetailPage 膨胀
- [x] 1.5.2 JID 配置集中到 ImConfig ✅ xmppDomain
- [x] 1.5.3 创建 currentUserJidProvider ✅ 使用 JidHelper

---

## 2. Phase 13: 群聊功能 (22h)

### 2.0 群聊基础层 (已完成)
- [x] 2.0.1 创建 ImGroup/ImGroupMember Entity ✅ domain/entities/group.dart + group_member.dart
- [x] 2.0.2 创建 GroupRepository 接口 ✅ domain/repositories/group_repository.dart
- [x] 2.0.3 创建 GroupMapper ✅ data/mappers/group_mapper.dart
- [x] 2.0.4 创建 GroupRepositoryImpl ✅ data/repositories/group_repository_impl.dart
- [x] 2.0.5 配置 groupRepositoryProvider ✅ usecase_providers.dart

### 2.1 群聊 UseCase (8h) ✅ 已完成
- [x] 2.1.1 CreateGroupUseCase ✅ 含权限检查、参数验证
- [x] 2.1.2 JoinGroupUseCase ✅ 含重复检查
- [x] 2.1.3 LeaveGroupUseCase ✅ 群主不可直接离开
- [x] 2.1.4 InviteMemberUseCase ✅ 仅管理员可邀请
- [x] 2.1.5 RemoveMemberUseCase ✅ 群主不可被移除
- [x] 2.1.6 GetGroupMembersUseCase ✅ 含 watch Stream
- [x] 2.1.7 配置 UseCase Providers ✅ usecase_providers.dart

### 2.2 群聊 UI (11h)
- [x] 2.2.1 ChatDetailPage 群聊模式 (显示发送者昵称) ✅ groupMembersProvider + resolveUser
- [x] 2.2.2 群聊头像 (多头像组合) ✅ ImGroupAvatar + ConversationTile/ChatAppBar 集成
- [x] 2.2.3 @提及输入 (弹出成员列表) ✅ MentionOverlay + detectMention + MessageInputArea 集成
- [x] 2.2.4 GroupDetailPage (群名称、成员列表、退出按钮) ✅ 群详情页 + 退出群功能
- [x] 2.2.5 CreateGroupPage (选择成员、设置群名) ✅ create_group_page.dart

### 2.3 群聊权限 (3h) ✅ 已内置于 UseCase
- [x] 2.3.1 CreateGroupUseCase 权限检查 ✅ 仅管理员可创建
- [x] 2.3.2 群主解散群权限 ✅ LeaveGroupUseCase 阻止群主离开
- [x] 2.3.3 管理员移除成员权限 ✅ RemoveMemberUseCase 角色检查

### 2.4 XMPP MUC 协议实现 (6h) ✅ 已完成
> **调查结论**: whixp 已有完整 MUC 插件支持 (Muc, MucX, MucUserX, MucAffiliation, MucRole)
> 只需在 arise_edx 中调用 whixp API 并处理响应

- [x] 2.4.1 GroupRepositoryImpl.joinGroup() - 调用 SendCoordinator.joinRoom() ✅
- [x] 2.4.2 GroupRepositoryImpl.leaveGroup() - 调用 SendCoordinator.leaveRoom() ✅
- [x] 2.4.3 GroupRepositoryImpl.createGroup() - 生成 JID + joinRoom + 保存 DB ✅
- [x] 2.4.4 PresenceProcessor 处理 MUC presence - 已有完整实现 ✅
- [x] 2.4.5 GroupRepositoryImpl.inviteMembers() - 调用 SendCoordinator.inviteToRoom() ✅
- [x] 2.4.6 GroupRepositoryImpl.removeMember() - 调用 SendCoordinator.kickFromRoom() ✅

---

## 3. Phase 14: 消息增强 (19h)

### 3.1 消息撤回 (6h) ✅ 已完成
- [x] 3.1.1 RetractMessageUseCase (2分钟限制) ✅ retract_message_usecase.dart
- [x] 3.1.2 撤回消息发送 (XMPP retract stanza) ✅ 已有 SendCoordinator.retractMessage + MessageSerializer
- [x] 3.1.3 本地消息更新 (标记 isRetracted=true) ✅ 已有 RetractMessage action + MessagesDao
- [x] 3.1.4 UI 显示"消息已撤回" ✅ 灰色斜体样式 + MessageMapper metadata
- [x] 3.1.5 接收撤回处理 ✅ 已有 MessageProcessor._processRetraction

### 3.2 消息编辑 (6h) ✅ 已完成
- [x] 3.2.1 EditMessageUseCase ✅ edit_message_usecase.dart
- [x] 3.2.2 编辑 UI 入口 (长按菜单) ✅ MessageLongPressMenu
- [x] 3.2.3 编辑模式输入框 ✅ MessageInputArea + EditingMessageInfo
- [x] 3.2.4 UI 显示"已编辑"标记 ✅ EditedMessageBubble

### 3.3 消息回复 (7h) ✅ 已完成
- [x] 3.3.1 发送回复消息 ✅ SendMessageUseCase + MessageReplyInfo
- [x] 3.3.2 回复 UI 入口 (长按菜单) ✅ ChatMessageActionsMixin.onStartReplying
- [x] 3.3.3 输入框显示引用预览 ✅ MessageInputArea + ReplyingMessageInfo
- [x] 3.3.4 消息气泡显示引用 ✅ ReplyMessageBubble

---

## 4. Phase 15: 系统集成 (15h)

### 4.1 多用户数据隔离 (5h) ✅ 已完成
- [x] 4.1.1 修改 openDatabaseConnection 接收 userId ✅ database_connection_native.dart
- [x] 4.1.2 AuthSession 集成获取当前用户 ✅ appDatabaseProvider watch authProvider
- [x] 4.1.3 Provider 初始化传入 userId ✅ appDatabaseRequiredProvider + DAO Providers
- [x] 4.1.4 logout 时关闭数据库连接 ✅ ref.onDispose() + db.close()
- [x] 4.1.5 测试用户切换场景 ✅ Provider 自动失效重建

### 4.2 联系人 API 对接 (6h) ✅ 已完成
- [x] 4.2.1 确认 API 规格 ✅ GET /api/users/batch (Shared.UserRepository)
- [x] 4.2.2 UserInfoRemoteDataSource 实现 ✅ GetContactInfoUseCase 使用 Shared.UserRepository
- [x] 4.2.3 联系人同步逻辑 ✅ ContactRepositoryImpl.syncContactsByJids() 带缓存策略
- [x] 4.2.4 头像加载和缓存 ✅ ImAvatar + CachedNetworkImage (内存+磁盘缓存)

### 4.3 权限控制集成 (4h) ✅ 已完成
- [x] 4.3.1 CheckCanStartConversationUseCase ✅ im_permission_provider.dart
- [x] 4.3.2 UI 按钮可见性控制 ✅ conversation_list_page FloatingActionButton
- [x] 4.3.3 创建群聊权限检查 ✅ imPermissionsProvider.isTeacherOrAdmin

---

## 5. Phase 16: 完善 (15h)

### 5.1 联系人列表页 (8h) ✅ 已完成
- [x] 5.1.1 ContactListPage 创建 ✅ contact_list_page.dart
- [x] 5.1.2 联系人分组显示 ✅ groupedContactsProvider
- [x] 5.1.3 字母索引 ✅ AlphabetIndex 组件
- [x] 5.1.4 点击进入聊天 ✅ getOrCreateConversationProvider
- [x] 5.1.5 搜索功能 ✅ contactSearchQueryProvider

### 5.2 消息搜索 (7h) ✅ 已完成
- [x] 5.2.1 SearchMessagesUseCase ✅ search_messages_usecase.dart
- [x] 5.2.2 搜索 UI 页面 ✅ message_search_page.dart
- [x] 5.2.3 搜索结果高亮 ✅ _buildHighlightedText()
- [x] 5.2.4 跳转到消息位置 ✅ 导航到会话页面

---

## 6. Phase 17: 消息增强 II (16h)

### 6.1 消息转发 (8h)
- [ ] 6.1.1 ForwardMessageUseCase ✏️ forward_message_usecase.dart
- [ ] 6.1.2 转发目标选择器 UI ✏️ forward_target_picker.dart
- [ ] 6.1.3 转发消息发送 (保留原始发送者信息)
- [ ] 6.1.4 转发消息气泡样式 ✏️ ForwardedMessageBubble

### 6.2 多选模式 (5h)
- [ ] 6.2.1 消息列表多选状态管理
- [ ] 6.2.2 多选 UI (复选框、底部操作栏)
- [ ] 6.2.3 批量删除功能
- [ ] 6.2.4 批量转发功能

### 6.3 群管理完善 (3h)
- [ ] 6.3.1 DisbandGroupUseCase (仅群主)
- [ ] 6.3.2 群解散确认 UI
- [ ] 6.3.3 解散后清理会话和消息

---

## 7. Phase 18: 通知系统 (12h)

### 7.1 本地通知 (6h)
- [ ] 7.1.1 flutter_local_notifications 集成
- [ ] 7.1.2 新消息通知显示 (头像、发送者、预览)
- [ ] 7.1.3 通知点击跳转到会话
- [ ] 7.1.4 免打扰会话不显示通知

### 7.2 推送服务 (6h)
- [ ] 7.2.1 Firebase Cloud Messaging 集成 (Android)
- [ ] 7.2.2 APNs 集成 (iOS)
- [ ] 7.2.3 推送 Token 上报服务端
- [ ] 7.2.4 离线推送测试

---

## 8. Phase 19: UI 细节 (10h)

### 8.1 会话列表增强 (4h)
- [ ] 8.1.1 拖拽排序 (置顶会话)
- [ ] 8.1.2 分组标签 (置顶/普通)
- [ ] 8.1.3 长按菜单完善 (标记已读、删除确认)
- [ ] 8.1.4 空状态优化

### 8.2 消息列表增强 (4h)
- [ ] 8.2.1 图片消息发送和显示
- [ ] 8.2.2 文件消息发送和显示
- [ ] 8.2.3 媒体预览 (图片大图、视频播放)
- [ ] 8.2.4 语音消息 (录制、播放)

### 8.3 文件处理 (2h)
- [ ] 8.3.1 文件上传进度显示
- [ ] 8.3.2 文件下载进度显示
- [ ] 8.3.3 文件打开 (调用系统应用)

---

## Milestones (更新)

| 里程碑 | 验收标准 | 依赖 |
|--------|----------|------|
| M1: 单聊可用 | 能发送接收文本消息 | Phase 12 ✅ |
| M2: 群聊可用 | 能创建群、群内聊天 | Phase 13 ✅ |
| M3: 消息完整 | 撤回/编辑/回复可用 | Phase 14 ✅ |
| M4: 生产就绪 | 多用户、权限、API对接 | Phase 15 ✅ |
| M5: 功能完善 | 联系人、搜索完成 | Phase 16 ✅ |
| M6: 消息增强 | 转发/多选/群解散 | Phase 17 |
| M7: 通知完善 | 本地通知、推送服务 | Phase 18 |
| M8: 体验优化 | 多媒体消息、文件处理 | Phase 19 |

---

## 9. 技术债务: whixp 插件整合 (后续)

> **背景**: arise_edx 重复实现了 whixp 已有的 ~350 行解析代码
> **优先级**: 低 (不影响功能，仅代码质量优化)
>
> **决策 (2025-11-27)**:
> - 保持 arise_edx 统一架构（SendCoordinator → Serializer → ReceiveCoordinator）
> - 不迁移到 whixp 插件，避免打破一致性处理流程
> - 可借鉴 whixp 代码完善 arise_edx 实现
> - 总重复代码 ~350 行，架构统一性 > 代码量
>
> **评估结论**:
> - R1 (Delay/Markers/Version): 代码量差异小，不整合
> - R2 (Roster/Disco/RSM): 价值低，不整合
> - R3 (MAM/MUC): 会破坏架构统一性，不整合
>
> **代码对比分析 (2025-11-27)**:
>
> | 功能 | arise_edx | whixp | 结论 |
> |------|-----------|-------|------|
> | Roster | ✅ 完全一致 | RosterQuery | 无需修改 |
> | MUC Presence | ✅ 正确解析 | MucUserX | 无需修改 |
> | MAM Fin | ✅ 正确解析 | MAMFin | 无需修改 |
> | MAM RSM | ✅ 已修复 | 支持 after/before | bf56967 |
> | MUC Join | ✅ 已修复 | 支持 history/password | bf56967 |
> | RSM Index | ✅ 已修复 | 支持 firstIndex | bf56967 |
>
> **结论**: arise_edx 实现总体正确，已完善少量差距
>
> **迁移决策**: 待定 (详见 docs/journey/im-v2/WHIXP_ARCHITECTURE_REVIEW.md)
> - 当前保持现有架构，功能已完整可用
> - 后续根据需要再决定是否迁移到 whixp 插件

### 6.1 Phase R1: 低风险整合 ~~(3-4h)~~ ❌ 不整合
- [x] 6.1.1 XEP-0203 Delay → 代码量差异小，保持现有实现
- [x] 6.1.2 XEP-0333 Markers → whixp 不支持解析，保持现有实现
- [x] 6.1.3 XEP-0092 Version → 保持现有实现

### 6.2 Phase R2: 中等风险整合 ~~(8-10h)~~ ❌ 不整合
- [x] 6.2.1 XEP-0237 Roster → 价值低，保持现有实现
- [x] 6.2.2 XEP-0030 Disco → 价值低，保持现有实现
- [x] 6.2.3 XEP-0059 RSM → 价值低，保持现有实现

### 6.3 Phase R3: 高价值整合 ~~(15h+)~~ ❌ 不整合
- [x] 6.3.1 XEP-0313 MAM → 会破坏架构统一性，保持现有实现
- [x] 6.3.2 XEP-0045 MUC → 会破坏架构统一性，保持现有实现
- [x] 6.3.3 统一架构 → 决策：保持 arise_edx 自有架构
