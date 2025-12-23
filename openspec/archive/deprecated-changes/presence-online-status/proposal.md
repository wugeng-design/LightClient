# 在线状态显示功能

> 创建时间: 2025-12-02
> 状态: Draft

## 背景

### 当前问题

1. **UI 未显示在线状态**：会话列表中的头像没有显示对方的在线状态绿点
2. **Roster 订阅缺失**：XMPP 要求双向订阅（subscription="both"）才能收到对方的 Presence 推送
3. **无手动订阅入口**：用户无法手动添加好友或接受订阅请求

### 现有实现

#### 后端（已完成）

Presence 接收链路已完整：
```
XmppConnection → XmppStreamBridge → ReceiveCoordinator
    → PresenceProcessor → PresenceCache → TransientStateNotifier
    → userPresenceProvider(jid) ✅
```

#### Roster 发送器（已完成）

`RosterSender` 已有完整的订阅方法：
- `sendSubscribe(to)` - 发送订阅请求
- `sendSubscribed(to)` - 接受订阅请求
- `sendUnsubscribe(to)` - 取消订阅
- `sendUnsubscribed(to)` - 拒绝订阅
- `addContactAndSubscribe(jid)` - 添加并订阅

#### 缺失部分

1. **UI 层**：`ConversationTile` 没有使用 `userPresenceProvider` 传递 `isOnline` 给 `ImAvatar`
2. **订阅触发**：没有地方调用 `RosterSender.sendSubscribe()` 来建立双向订阅

## 目标

1. 单聊会话列表显示对方在线状态（绿点）
2. 提供 Roster 订阅管理能力（至少能自动订阅）

## 方案设计

### 1. UI 显示在线状态

修改 `ConversationTile`，使用 `userPresenceProvider` 获取在线状态：

```dart
// conversation_tile.dart
@override
Widget build(BuildContext context, WidgetRef ref) {
  // 获取在线状态
  final presence = ref.watch(userPresenceProvider(conversation.id));
  final isOnline = presence?.isAvailable ?? false;

  return ImAvatar.medium(
    userId: conversation.id,
    name: conversation.name,
    avatarUrl: conversation.avatarUrl,
    showOnlineStatus: true,  // 启用在线状态显示
    isOnline: isOnline,      // 传递状态
  );
}
```

### 2. Roster 订阅时机

#### 方案 A：自动订阅（推荐 Phase 1）

在以下时机自动发送订阅请求：
- **新建单聊会话时**：创建会话时自动订阅对方
- **首次发送消息时**：发送消息时检查并自动订阅

```dart
// 在 ConversationRepositoryImpl 或 SendCoordinator 中
Future<void> ensureSubscribed(String peerJid) async {
  // 检查是否已订阅
  final rosterItem = await contactsDao.getByJid(peerJid);
  if (rosterItem?.subscription != 'both' && rosterItem?.subscription != 'to') {
    await rosterSender.sendSubscribe(peerJid);
  }
}
```

#### 方案 B：手动管理（Phase 2）

- 添加「好友请求」页面
- 显示收到的订阅请求
- 提供接受/拒绝按钮

### 3. 订阅状态存储

Contacts 表已有 `subscription` 字段，需要：
- 解析 Roster 推送时更新订阅状态
- 根据订阅状态决定是否显示在线状态

## 影响范围

### 修改文件

1. `presentation/widgets/business/conversation_tile.dart`
   - 使用 `userPresenceProvider` 获取在线状态
   - 传递 `isOnline` 给 `ImAvatar`

2. `data/coordinators/send_coordinator.dart` 或 `data/repositories/conversation_repository_impl.dart`
   - 添加 `ensureSubscribed()` 自动订阅逻辑

3. `data/processors/iq_processor.dart`（可能需要）
   - 确保 Roster 推送正确更新 Contacts 表的 subscription 字段

### 新增文件

无（Phase 1）

## 验收标准

- [ ] 单聊会话列表中，已双向订阅的联系人显示在线状态绿点
- [ ] 发送消息后，自动订阅对方（后台静默处理）
- [ ] 收到对方订阅请求时自动接受（Phase 1 简化处理）
