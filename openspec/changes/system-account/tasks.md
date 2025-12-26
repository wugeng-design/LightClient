# 系统账号识别 - 任务列表

> 更新: 2025-12-26
> 范围: 纯前端
> Track: C (IM功能)
> 设计: design.md

---

## Phase 0: 前置验证 (Blocker)

- [ ] **验证 whixp disco 查询能力**
  - 检查 whixp Disco 插件是否支持主动发起 disco#info 查询
  - 如不支持，需先在 whixp 中添加此功能
  - 文件: `whixp/lib/src/plugins/disco/`

---

## Phase 1: 基础设施 (4 tasks)

- [ ] **创建 AccountType 枚举**
  - 文件: `lib/features/im_v2/domain/entities/account_type.dart`
  - 包含: user, platform, announcement, bot, fileTransfer
  - 包含: UI 显示名称、颜色、图标的扩展方法

- [ ] **创建 im_account_types 数据库表**
  - 文件: `lib/features/im_v2/data/database/tables.dart`
  - 字段: bareJid, accountType, identitiesJson, updatedAt
  - 文件: `lib/features/im_v2/data/database/daos/im_account_type_dao.dart`

- [ ] **创建 AccountTypeDataSource**
  - 文件: `lib/features/im_v2/data/datasources/account_type_datasource.dart`
  - 功能: 封装 whixp disco#info 查询
  - 功能: Identity 解析为 AccountType

- [ ] **创建 AccountTypeRepository**
  - 接口: `lib/features/im_v2/domain/repositories/account_type_repository.dart`
  - 实现: `lib/features/im_v2/data/repositories/account_type_repository_impl.dart`
  - 功能: 缓存优先 + 过期刷新 + 错误降级

---

## Phase 2: 数据模型集成 (3 tasks)

- [ ] **ContactInfo 添加 accountType 字段**
  - 文件: `lib/features/im_v2/domain/entities/contact_info.dart`
  - 添加: `AccountType accountType` 字段
  - 添加: `bool get isSystemAccount` 计算属性

- [ ] **Conversation 添加 accountType 字段**
  - 文件: `lib/features/im_v2/domain/entities/conversation.dart`
  - 添加: `AccountType? accountType` 字段（单聊时有效）
  - 添加: `bool get isSystemConversation` 计算属性

- [ ] **创建 AccountTypeProvider**
  - 文件: `lib/features/im_v2/presentation/providers/account_type_provider.dart`
  - 提供: 获取单个/批量账号类型的 Provider
  - 提供: 强制刷新能力

---

## Phase 3: UI 基础组件 (3 tasks)

- [ ] **创建 AccountTypeBadge 组件**
  - 文件: `lib/features/im_v2/presentation/widgets/base/account_type_badge.dart`
  - 功能: 显示账号类型标识（蓝色"官方"、橙色"公告"等）
  - 支持: 不同尺寸 (small, medium)

- [ ] **创建 SystemAccountAvatar 组件**
  - 文件: `lib/features/im_v2/presentation/widgets/base/system_account_avatar.dart`
  - 功能: 系统账号专用头像（固定图标而非用户头像）
  - 支持: 各类型的默认图标

- [ ] **修改 ConversationTile 支持系统账号**
  - 文件: `lib/features/im_v2/presentation/widgets/business/conversation_tile.dart`
  - 集成: AccountTypeBadge
  - 集成: SystemAccountAvatar
  - 处理: 系统账号自动置顶逻辑

---

## Phase 4: 聊天页面适配 (4 tasks)

- [ ] **聊天页面只读模式**
  - 文件: `lib/features/im_v2/presentation/pages/chat_detail_page.dart`
  - platform/announcement 类型隐藏输入框
  - 显示"此账号不支持回复"提示

- [ ] **消息操作菜单适配**
  - 文件: `lib/features/im_v2/presentation/widgets/business/message_long_press_menu.dart`
  - 系统账号消息限制操作（仅复制、转发）

- [ ] **文件传输助手特殊处理**
  - fileTransfer 类型仅显示文件选择按钮
  - 隐藏文本输入、表情等

- [ ] **机器人助手快捷回复（可选）**
  - bot 类型显示快捷回复按钮
  - 预设常用问题

---

## Phase 5: 联系人详情适配 (2 tasks)

- [ ] **联系人详情页系统账号模式**
  - 文件: `lib/features/im_v2/presentation/pages/contact_detail_page.dart`
  - 系统账号显示服务介绍而非个人信息
  - 隐藏不适用的操作按钮

- [ ] **公告号关注/取关功能**
  - announcement 类型显示"关注"/"取消关注"按钮
  - 关联后端订阅接口（如有）

---

## Phase 6: 查询时机集成 (2 tasks)

- [ ] **新会话创建时触发查询**
  - 首次收到未知 JID 消息时查询 disco#info
  - 主动发起会话时查询

- [ ] **后台静默刷新**
  - 会话列表加载时检查缓存过期
  - 过期项后台静默刷新

---

## Phase 7: 测试 (4 tasks)

- [ ] **AccountType 解析单元测试**
  - 测试 Identity 到 AccountType 的映射
  - 测试边界情况和默认值

- [ ] **AccountTypeRepository 单元测试**
  - 测试缓存命中/过期逻辑
  - 测试网络错误降级

- [ ] **UI 组件 Widget 测试**
  - AccountTypeBadge 渲染测试
  - ConversationTile 系统账号显示测试

- [ ] **集成测试**
  - disco 查询到 UI 显示完整流程
  - 缓存持久化验证

---

## Dependencies (非我方任务)

| 依赖项 | 负责方 | 状态 |
|--------|--------|------|
| whixp disco#info 主动查询 | 需确认 | ⚠️ 待验证 |
| XMPP 服务器 Identity 配置 | 运维 | 待配置 |
| 系统账号 JID 列表接口 | 后端 | 可选 |

---

## 验收检查清单

在执行 `openspec archive system-account` 前，必须：

- [ ] Phase 0 前置验证通过
- [ ] 所有功能任务已完成
- [ ] 测试任务已完成
- [ ] CI 测试通过
- [ ] 手动验证系统账号识别和 UI 差异化
