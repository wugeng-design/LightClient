# 群聊功能增强

> 整合群详情页设置、群管理操作、群公告编辑功能

---

## Summary

统一增强群聊相关功能，包括三个主要模块：
1. **群详情页设置**: 静音、置顶、Bookmark（保存到通讯录）、搜索、清空记录
2. **群管理操作**: 邀请成员、移除成员、设置管理员、转让群主、解散群组
3. **群公告编辑**: 管理员编辑群公告，可选通知成员

---

## Why

### 问题

1. **群详情页功能单一**: 仅支持查看群信息和退出群聊，缺少常用设置
2. **管理入口缺失**: Domain 层 UseCase 已实现，但 UI 无操作入口
3. **群公告只读**: 当前只能展示公告，无法编辑

### 价值

- 提供微信级别的群聊管理体验
- 复用已有的单聊设置逻辑（静音/置顶）
- 群主/管理员可完整管理群组

---

## What Changes

### Phase 1: 群详情页设置

| 功能 | 实现方式 | 复用程度 |
|------|---------|---------|
| 静音（免打扰） | 复用 `ConversationRepository.setMuted()` | 100% |
| 置顶聊天 | 复用 `ConversationRepository.togglePin()` | 100% |
| 保存到通讯录 | 新增 Bookmark UseCase (XEP-0048) | 新功能 |
| 查找聊天记录 | 复用 `MessageSearchPage`（增加会话过滤） | 80% |
| 清空聊天记录 | 调用 `messagesDao.deleteByConversation` | 100% |

### Phase 2: 群管理操作

| 功能 | 入口位置 | 操作者 |
|------|----------|--------|
| 邀请成员 | 群详情页 "+" 按钮 | owner/admin |
| 移除成员 | 成员列表长按/右滑 | owner/admin |
| 设置管理员 | 成员详情页/长按菜单 | owner |
| 转让群主 | 群详情页设置区 | owner |
| 解散群组 | 群详情页底部（群主专属） | owner |

**新增 UseCase**:
- `DisbandGroupUseCase` - 解散群组
- `TransferOwnershipUseCase` - 转让群主
- `SetMemberRoleUseCase` - 设置/取消管理员

### Phase 3: 群公告编辑

| 功能 | 描述 |
|------|------|
| 编辑群公告 UI | 群详情页点击公告卡片进入编辑界面 |
| 发送公告 UseCase | 通过 XMPP subject 消息设置群公告 |
| 可选通知 | 编辑时选择是否发送系统消息通知 |

---

## Impact

### 影响范围

| 层 | 变更 |
|----|------|
| Domain | 新增 6 个 UseCase（Bookmark、Disband、Transfer、SetRole、SetAnnouncement、ClearHistory） |
| Data | 扩展 GroupRepositoryImpl、新增 BookmarkRepository |
| Presentation | 修改 GroupDetailPage、新增设置组件、邀请页面、公告编辑页面 |

### 依赖

- whixp `BookmarksManager` ✅ 已实现
- ejabberd MUC Admin API ✅ 已知
- 现有 `RemoveMemberUseCase`, `InviteMemberUseCase` ✅

### 风险

| 风险 | 缓解措施 |
|------|----------|
| Bookmark 操作失败 | 捕获异常，UI 恢复状态 |
| 群主误解散 | 二次确认弹窗 |
| 非管理员尝试编辑公告 | 前端隐藏入口 + 后端权限校验 |

---

## Not Included

- ❌ 群成员禁言功能
- ❌ 群名称/头像修改
- ❌ 公告历史记录
- ❌ 富文本公告

---

## Open Questions

1. 清空聊天记录后是否保留会话？
   → 建议：保留会话（群还在）

2. Bookmark 同步时机？
   → 建议：操作后立即同步

3. 历史消息可见性配置？
   → 建议：房间配置（`mam`选项），延后到 Phase 4

---

## References

- 合并自: `enhance-group-detail-page`, `enhance-group-management`, `add-group-announcement`
- [XEP-0048 Bookmarks](https://xmpp.org/extensions/xep-0048.html)
- [XEP-0045 MUC Admin](https://xmpp.org/extensions/xep-0045.html#admin)
