# 在线状态显示 - 任务清单

> **状态**: Phase 1 已完成，Phase 2-3 待完成
> 预估工时: 剩余 1-2 小时

## Phase 1: UI 显示在线状态 ✅ 已完成

### 1.1 ConversationTile 修改

- [x] 使用 `userPresenceProvider` 获取在线状态
- [x] 传递 `isOnline` 给 `ImAvatar`
- [x] 仅单聊会话显示（群聊不显示）

### 1.2 验证 ImAvatar 支持

- [x] 确认 `ImAvatar` 已支持 `showOnlineStatus` 和 `isOnline` 参数
- [x] 确认在线状态绿点样式正确

## Phase 2: 自动订阅

### 2.1 订阅检查逻辑

- [ ] 创建 `ensureSubscribed(peerJid)` 方法
- [ ] 检查 Contacts 表的 subscription 字段
- [ ] 未订阅时调用 `RosterSender.sendSubscribe()`

### 2.2 集成到发送流程

- [ ] 在 `SendCoordinator.sendMessage()` 中调用 `ensureSubscribed()`
- [ ] 或在创建会话时调用

### 2.3 自动接受订阅

- [ ] 处理收到的订阅请求 Presence（type="subscribe"）
- [ ] 自动回复 subscribed

## Phase 3: 订阅状态同步

### 3.1 Roster 推送处理

- [ ] 确认 `IqProcessor` 正确处理 Roster 推送
- [ ] 更新 Contacts 表的 subscription 字段

### 3.2 订阅状态过滤

- [ ] 仅 subscription="both" 或 "to" 时显示在线状态
- [ ] subscription="from" 或 "none" 时不显示

---

## 依赖关系

```
Phase 1 (UI)
    ↓
Phase 2 (自动订阅)
    ↓
Phase 3 (状态同步)
```

## 现有代码位置

### 在线状态获取（已实现）

```
presentation/providers/transient_state_provider.dart
├── userPresenceProvider(jid) → ImPresence?
└── TransientStateNotifier.getPresence(jid)
```

### Roster 发送（已实现）

```
data/coordinators/senders/roster_sender.dart
├── sendSubscribe(to) - 发送订阅请求
├── sendSubscribed(to) - 接受订阅请求
├── sendUnsubscribe(to) - 取消订阅
└── sendUnsubscribed(to) - 拒绝订阅
```

### UI 组件

```
presentation/widgets/business/conversation_tile.dart - 需要修改
presentation/widgets/base/im_avatar.dart - 已支持 isOnline
```

## 注意事项

1. **仅单聊显示**：群聊不显示在线状态（群有多个成员）
2. **性能考虑**：`userPresenceProvider` 已是内存缓存，性能无问题
3. **订阅静默处理**：Phase 1 不做 UI 提示，后台自动处理
