# Tasks: 群聊功能增强

> 合并自: enhance-group-detail-page, enhance-group-management, add-group-announcement
>
> **Phase 1 (设置) 已完成** | **Phase 3 (群公告) 已完成** | **Phase 4 (i18n) 已完成**

---

## Phase 1: 群详情页设置（静音/置顶/Bookmark） ✅ DONE

### 1.1 创建群设置组件
- [x] 新建 `group_settings_section.dart`
- [x] 包含静音开关（复用 `_buildSwitchTile` 模式）
- [x] 包含置顶开关
- [x] 遵循现有设计语言（`ImColorScheme`）

### 1.2 创建 Bookmark Provider
- [x] 新建 `bookmark_provider.dart`
- [x] `bookmarkedGroupsProvider` - 已收藏的群 JID 列表
- [x] `isGroupBookmarkedProvider(groupJid)` - 判断是否已收藏
- [x] `bookmarkActionsProvider` - 添加/移除操作

### 1.3 集成到群详情页
- [x] 在 `group_detail_page.dart` 中添加设置区域
- [x] 从 `conversationByIdProvider` 获取静音/置顶状态
- [x] 集成 Bookmark 开关

### 1.4 查找聊天记录入口
- [x] 添加 `MessageSearchPage` 的 `conversationJid` 参数支持
- [x] 在群详情页添加"查找聊天记录"入口

### 1.5 清空群聊记录
- [x] 在操作区域添加"清空聊天记录"按钮
- [x] 弹出确认对话框
- [x] 调用 `messagesDao.deleteByConversation(groupJid)`
- [x] **不删除会话**（与单聊行为区分）

---

## Phase 2: 群管理操作 ⚠️ 部分完成

### 2.1 Domain 层 UseCase
- [x] 创建 `DisbandGroupUseCase` - 解散群组
- [ ] 创建 `TransferOwnershipUseCase` - 转让群主
- [ ] 创建 `SetMemberRoleUseCase` - 设置/取消管理员

### 2.2 Data 层实现
- [x] 实现 `disbandGroup()` - 调用 ejabberd `destroy_room` API
- [ ] 实现 `transferOwnership()` - 调用 `set_room_affiliation`
- [ ] 实现 `updateMemberRole()` - 设置 admin/member

### 2.3 群详情页增强
- [x] 添加群主专属操作区（转让群主、解散群组）
- [x] 添加邀请成员入口（"+" 按钮）
- [x] 仅 `myRole == owner` 显示群主操作

### 2.4 成员管理 UI
- [ ] 创建 `MemberSelectPage` - 邀请成员选择
- [ ] 成员列表长按菜单（设置管理员、移除成员）
- [ ] 权限控制（admin 不能移除其他 admin）

---

## Phase 3: 群公告编辑 ✅ DONE (commit 862841f)

### 3.1 Domain/Data 层
- [x] 创建 `SetAnnouncementUseCase`
- [x] ~~扩展 `GroupRepository` 接口~~ (已有 `updateGroupInfo(subject:)`)
- [x] 实现通过 XMPP subject 消息发送公告

### 3.2 Presentation 层
- [x] 创建 `AnnouncementEditPage`
- [x] 修改 `GroupAnnouncementCard` 支持点击编辑
- [x] ~~添加"通知群成员"选项~~ (XMPP subject 自动通知)

### 3.3 接收公告变更
- [x] ~~扩展 MessageProcessor 处理 subject 消息~~ (已由现有 GroupSubjectProcessor 处理)
- [x] ~~更新 Groups 表的 subject 字段~~ (已实现)

---

## Phase 4: 国际化 ✅ DONE

- [x] 添加 i18n 文案（已在 app_en.arb / app_zh.arb 中定义）
  - 静音: `muteGroupNotifications` / 群消息免打扰
  - 置顶: `pinGroupChat` / 置顶聊天
  - 保存到通讯录: `saveToContacts` / 保存到通讯录
  - 查找: `searchGroupHistory` / 查找聊天记录
  - 清空: `clearGroupHistory` / 清空聊天记录
  - 解散: `disbandGroup` / 解散群聊
  - 转让: `transferOwnership` / 转让群主
  - 设管理员: `setAsAdmin` / 设为管理员
  - 编辑公告: `editAnnouncement` / 编辑公告

---

## Phase 5: 测试验证

- [ ] UseCase 单元测试（Bookmark、Disband、Transfer、SetRole、SetAnnouncement）
- [ ] Widget 测试（权限控制、按钮显示逻辑）
- [ ] 集成测试（完整流程）

---

## Validation Checklist

### 群详情页设置
- [ ] 静音/置顶开关状态与会话列表同步
- [ ] Bookmark 保存后重新安装仍恢复
- [ ] 会话内搜索仅返回该群消息
- [ ] 清空记录后会话保留、消息清空

### 群管理操作
- [ ] 群主可解散群组（二次确认）
- [ ] 群主可转让群主身份
- [ ] 群主可设置/取消管理员
- [ ] 管理员可邀请/移除成员
- [ ] 普通成员看不到管理入口

### 群公告
- [ ] 群主/管理员可编辑公告
- [ ] 普通成员看不到编辑入口
- [ ] 编辑后群内成员收到更新

### 通用
- [ ] Light/Dark 主题正常显示
- [ ] i18n 中英文显示正确

---

## Dependencies Graph

```
Phase 1 (设置)     Phase 2 (管理)       Phase 3 (公告)
    │                  │                   │
    ▼                  ▼                   ▼
1.1 ─→ 1.3         2.1 ─→ 2.2          3.1 ─→ 3.2
1.2 ─→ 1.3              ↓                   ↓
1.4 (独立)         2.3 ─→ 2.4          3.3 (独立)
1.5 (独立)

Phase 4 (i18n) - 可并行
Phase 5 (测试) - 依赖对应实现
```

---

## Estimates

| Phase | 状态 | 原预估 | 剩余 |
|-------|------|--------|------|
| Phase 1 (设置) | ✅ 完成 | 3h | 0h |
| Phase 2 (管理) | ⚠️ 部分完成 | 5h | 3h |
| Phase 3 (公告) | ✅ 完成 | 2h | 0h |
| Phase 4 (i18n) | ✅ 完成 | 0.5h | 0h |
| Phase 5 (测试) | ❌ 待做 | 2h | 2h |
| **总计** | | **12.5h** | **~5h** |

### 剩余工作明细
- Phase 2.1: TransferOwnershipUseCase (~1h)
- Phase 2.1: SetMemberRoleUseCase (~1h)
- Phase 2.4: MemberSelectPage + 长按菜单 (~1h)
- Phase 5: 单元测试/集成测试 (~2h)
