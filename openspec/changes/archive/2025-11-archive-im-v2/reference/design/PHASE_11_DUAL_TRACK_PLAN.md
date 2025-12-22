# Phase 11 双轨并行实施计划

> **目标**: UI轨道和Repository轨道并行开发，最后集成
> **创建时间**: 2025-11-21
> **基于**: IM_UI_DESIGN.md + IM_FEATURE_CHECKLIST.md

---

## 1. 双轨架构

```
┌─────────────────────────────────────────────────────────────┐
│                     Phase 11 双轨并行                        │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│   UI 轨道 (Mock Data)          Repository 轨道 (Real Data)  │
│   ─────────────────            ────────────────────────     │
│                                                             │
│   ┌─────────────────┐          ┌─────────────────┐         │
│   │ MockProviders   │          │ Repository接口   │         │
│   │ (假数据)         │          │ (契约定义)       │         │
│   └────────┬────────┘          └────────┬────────┘         │
│            │                            │                   │
│   ┌────────▼────────┐          ┌────────▼────────┐         │
│   │ UI Widgets      │          │ XMPP DataSource │         │
│   │ (独立测试)       │          │ (协议实现)       │         │
│   └────────┬────────┘          └────────┬────────┘         │
│            │                            │                   │
│            └──────────┬─────────────────┘                   │
│                       │                                     │
│              ┌────────▼────────┐                           │
│              │  集成 & 联调     │                           │
│              │  (替换Mock为Real)│                           │
│              └─────────────────┘                           │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

---

## 2. P0 核心页面清单

| 序号 | 页面 | UI复杂度 | Repo复杂度 | 依赖 |
|------|------|---------|-----------|------|
| 1 | ConversationListPage | ⭐⭐⭐ | ⭐⭐⭐ | 无 |
| 2 | ChatDetailPage | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐ | Conversation |
| 3 | ContactListPage | ⭐⭐ | ⭐⭐ | 无 |
| 4 | GroupDetailPage | ⭐⭐⭐ | ⭐⭐⭐ | Chat |
| 5 | SettingsPage | ⭐⭐ | ⭐ | 无 |
| 6 | DebugPage | ⭐⭐ | ⭐ | 无 |

---

## 3. UI 轨道详细计划

### 3.1 Sprint 结构

```
Sprint UI-1: 基础组件 + ConversationList
Sprint UI-2: ChatDetail (消息展示)
Sprint UI-3: ChatDetail (消息输入) + Contact
Sprint UI-4: GroupDetail + Settings + Debug
Sprint UI-5: 响应式适配 + 主题 + i18n
```

### 3.2 Sprint UI-1: 基础组件 + 会话列表

**目标**: 会话列表页面可运行，使用假数据

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 设计Token定义 | `im_design_tokens.dart` | 1h |
| 基础组件: Avatar | `im_avatar.dart` | 0.5h |
| 基础组件: Badge | `im_badge.dart` | 0.5h |
| 基础组件: TimeLabel | `im_time_label.dart` | 0.5h |
| Mock: ConversationProvider | `mock_conversation_provider.dart` | 1h |
| 业务组件: ConversationTile | `conversation_tile.dart` | 1.5h |
| 页面: ConversationListPage | `conversation_list_page.dart` | 2h |
| 交互: 置顶/删除滑动操作 | 集成到 ConversationTile | 1h |

**验收标准**:
- [ ] 会话列表展示10条假数据
- [ ] 置顶/删除滑动操作可用
- [ ] 未读角标正确显示
- [ ] 支持Light/Dark主题切换

### 3.3 Sprint UI-2: 聊天详情(消息展示)

**目标**: 聊天页面消息列表可滚动查看

| 任务 | 产出物 | 预估 |
|------|-------|------|
| Mock: MessageProvider | `mock_message_provider.dart` | 1h |
| 基础组件: MessageBubble | `message_bubble.dart` | 2h |
| 业务组件: TextMessage | `text_message_widget.dart` | 0.5h |
| 业务组件: ImageMessage | `image_message_widget.dart` | 1h |
| 业务组件: SystemMessage | `system_message_widget.dart` | 0.5h |
| 业务组件: MessageStatus | `message_status_widget.dart` | 0.5h |
| 业务组件: DateSeparator | `date_separator_widget.dart` | 0.5h |
| 页面: ChatDetailPage (展示) | `chat_detail_page.dart` | 2h |
| 性能: 虚拟滚动 | ListView.builder优化 | 1h |

**验收标准**:
- [ ] 消息气泡样式正确（发送蓝/接收白）
- [ ] 时间分隔线显示
- [ ] 消息状态图标显示
- [ ] 滚动流畅（100条消息）

### 3.4 Sprint UI-3: 聊天详情(输入) + 联系人

**目标**: 可发送文本消息，联系人列表可用

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 业务组件: MessageInput | `message_input.dart` | 2h |
| 业务组件: EmojiPicker | `emoji_picker.dart` | 1.5h |
| 业务组件: AttachmentPicker | `attachment_picker.dart` (P1) | 1h |
| 交互: 发送消息流程 | Mock实现 | 1h |
| Mock: ContactProvider | `mock_contact_provider.dart` | 0.5h |
| 业务组件: ContactTile | `contact_tile.dart` | 1h |
| 页面: ContactListPage | `contact_list_page.dart` | 1.5h |
| 权限: 角色过滤 | 学生/教师/管理员 | 0.5h |

**验收标准**:
- [ ] 文本输入框可用
- [ ] 发送消息后列表更新
- [ ] Emoji选择器可用
- [ ] 联系人列表按角色过滤

### 3.5 Sprint UI-4: 群详情 + 设置 + Debug

**目标**: 群管理功能完整，设置和Debug页可用

| 任务 | 产出物 | 预估 |
|------|-------|------|
| Mock: GroupProvider | `mock_group_provider.dart` | 1h |
| 页面: GroupDetailPage | `group_detail_page.dart` | 2h |
| 页面: GroupMembersPage | `group_members_page.dart` | 1h |
| 交互: 退出/解散群 | 弹窗确认 | 0.5h |
| 页面: SettingsPage | `settings_page.dart` | 1.5h |
| 页面: DebugPage | `debug_page.dart` | 1h |
| 集成: 页面导航 | GoRouter配置 | 1h |

**验收标准**:
- [ ] 群信息展示完整
- [ ] 群成员列表可查看
- [ ] 主题切换生效
- [ ] Debug信息展示

### 3.6 Sprint UI-5: 适配 + 主题 + i18n

**目标**: 多平台适配，完整主题和国际化

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 响应式: Tablet布局 | 双栏布局实现 | 2h |
| 响应式: Desktop布局 | 三栏布局实现 | 2h |
| 主题: Light Theme | 完整调色板 | 1h |
| 主题: Dark Theme | 完整调色板 | 1h |
| i18n: 中文 | `app_zh.arb` | 1h |
| i18n: 英文 | `app_en.arb` | 1h |
| 测试: Widget Tests | 核心组件测试 | 2h |

**验收标准**:
- [ ] Mobile/Tablet/Desktop 三种布局
- [ ] Light/Dark 主题完整
- [ ] 中英文切换

---

## 4. Repository 轨道详细计划

### 4.1 Sprint 结构

```
Sprint R-1: 接口定义 + 本地存储
Sprint R-2: XMPP连接 + 消息收发
Sprint R-3: 会话管理 + 联系人
Sprint R-4: 群聊管理
Sprint R-5: 离线同步 + 缓存
```

### 4.2 Sprint R-1: 接口定义 + 本地存储

**目标**: Repository接口契约定义完成，Drift数据库可用

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 接口: ConversationRepository | `conversation_repository.dart` | 1h |
| 接口: MessageRepository | `message_repository.dart` | 1h |
| 接口: ContactRepository | `contact_repository.dart` | 0.5h |
| 接口: GroupRepository | `group_repository.dart` | 1h |
| Entity: Conversation | `conversation_entity.dart` | 0.5h |
| Entity: Message | `message_entity.dart` | 0.5h |
| Entity: Contact | `contact_entity.dart` | 0.5h |
| Entity: Group | `group_entity.dart` | 0.5h |
| Drift: Tables定义 | `im_database.dart` | 2h |
| Drift: DAO实现 | `conversation_dao.dart` 等 | 2h |

**验收标准**:
- [ ] 所有Repository接口定义完成
- [ ] Drift数据库可创建/迁移
- [ ] DAO CRUD操作可用

### 4.3 Sprint R-2: XMPP连接 + 消息收发

**目标**: XMPP连接稳定，消息可收发

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 重构: XmppConnection | 基于现有代码优化 | 2h |
| 实现: 消息发送 | `sendMessage()` | 1.5h |
| 实现: 消息接收 | Stream监听 | 1.5h |
| 实现: 消息状态 | 发送中/已送达/已读 | 1h |
| 实现: InboundPipeline | 消息处理管道 | 1h |
| 测试: 连接稳定性 | 断线重连测试 | 1h |

**验收标准**:
- [ ] 登录/登出正常
- [ ] 消息发送/接收正常
- [ ] 断线自动重连

### 4.4 Sprint R-3: 会话管理 + 联系人

**目标**: 会话列表和联系人数据完整

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 实现: ConversationRepositoryImpl | XMPP + Drift | 2h |
| 实现: 会话排序 | 置顶+时间 | 0.5h |
| 实现: 未读计数 | 本地+远程同步 | 1h |
| 实现: ContactRepositoryImpl | Roster管理 | 1.5h |
| 实现: 在线状态 | Presence监听 | 1h |
| 实现: 权限过滤 | 角色判断 | 0.5h |

**验收标准**:
- [ ] 会话列表数据正确
- [ ] 未读数同步正确
- [ ] 联系人列表按角色过滤

### 4.5 Sprint R-4: 群聊管理

**目标**: 群聊创建/管理功能完整

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 实现: GroupRepositoryImpl | MUC协议 | 2h |
| 实现: 创建群聊 | MUC创建流程 | 1h |
| 实现: 群成员管理 | 邀请/踢出/退出 | 1.5h |
| 实现: 群信息修改 | 名称/公告/头像 | 1h |
| 实现: 系统消息 | 入群/退群等 | 1h |
| 实现: 群主转让/解散 | MUC销毁 | 1h |

**验收标准**:
- [ ] 创建群聊成功
- [ ] 群成员增删改查
- [ ] 系统消息正确生成

### 4.6 Sprint R-5: 离线同步 + 缓存

**目标**: 离线消息同步，缓存策略完善

| 任务 | 产出物 | 预估 |
|------|-------|------|
| 实现: MAM同步 | 历史消息拉取 | 2h |
| 实现: 消息缓存 | 本地优先策略 | 1h |
| 实现: 图片缓存 | 缩略图+原图 | 1h |
| 实现: 离线队列 | 断线消息暂存 | 1h |
| 优化: 分页加载 | 消息列表分页 | 1h |
| 测试: 同步测试 | 多设备场景 | 1h |

**验收标准**:
- [ ] 离线消息正确同步
- [ ] 图片缓存生效
- [ ] 分页加载流畅

---

## 5. 集成阶段

### 5.1 集成顺序

```
Week 1: UI-1 + R-1 并行
Week 2: UI-2 + R-2 并行
Week 3: UI-3 + R-3 并行 → 集成会话列表
Week 4: UI-4 + R-4 并行 → 集成聊天页面
Week 5: UI-5 + R-5 并行 → 集成群聊+联系人
Week 6: 全量集成 + Bug修复 + 性能优化
```

### 5.2 集成检查清单

| 页面 | UI Ready | Repo Ready | 集成状态 |
|------|----------|------------|---------|
| ConversationListPage | [ ] | [ ] | [ ] |
| ChatDetailPage | [ ] | [ ] | [ ] |
| ContactListPage | [ ] | [ ] | [ ] |
| GroupDetailPage | [ ] | [ ] | [ ] |
| SettingsPage | [ ] | [ ] | [ ] |
| DebugPage | [ ] | [ ] | [ ] |

---

## 6. Mock Provider 设计

### 6.1 文件结构

```
lib/features/im/presentation/
├── providers/
│   ├── mock/                      # Mock实现
│   │   ├── mock_conversation_provider.dart
│   │   ├── mock_message_provider.dart
│   │   ├── mock_contact_provider.dart
│   │   ├── mock_group_provider.dart
│   │   └── mock_data.dart         # 假数据定义
│   │
│   ├── real/                      # 真实实现（集成时）
│   │   ├── conversation_provider.dart
│   │   ├── message_provider.dart
│   │   └── ...
│   │
│   └── provider_config.dart       # 切换配置
```

### 6.2 切换机制

```dart
// provider_config.dart
enum ProviderMode { mock, real }

final providerModeProvider = StateProvider<ProviderMode>(
  (ref) => kDebugMode ? ProviderMode.mock : ProviderMode.real,
);

// 使用示例
final conversationProvider = Provider<ConversationProvider>((ref) {
  final mode = ref.watch(providerModeProvider);
  return switch (mode) {
    ProviderMode.mock => MockConversationProvider(),
    ProviderMode.real => RealConversationProvider(ref),
  };
});
```

---

## 7. 风险与缓解

| 风险 | 影响 | 缓解措施 |
|------|------|---------|
| UI/Repo 接口不匹配 | 集成返工 | 提前定义接口契约，双方评审 |
| XMPP协议兼容性 | 功能缺失 | 早期验证核心协议 |
| 性能瓶颈 | 用户体验差 | 虚拟滚动、懒加载、缓存 |
| 规模膨胀 | 维护困难 | 严格执行300行红线 |

---

## 8. 里程碑

| 里程碑 | 目标 | 验收 |
|--------|------|------|
| M1 | UI骨架可运行 | 假数据页面完整 |
| M2 | Repo接口完成 | 单元测试通过 |
| M3 | 会话+聊天集成 | 端到端可用 |
| M4 | 全功能集成 | P0功能100% |
| M5 | 质量达标 | 测试覆盖>60% |

---

## 9. 每日同步机制

```
每日结束时:
1. 更新 DEVLOG.md
2. 标记完成的任务
3. 记录遇到的问题
4. 确认下一步任务

每周回顾:
1. 检查进度 vs 计划
2. 调整优先级
3. 识别阻塞项
```

---

**下一步**: 确认计划后，从 Sprint UI-1 和 Sprint R-1 开始并行开发
