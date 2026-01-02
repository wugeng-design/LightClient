# arise_edx 改进建议清单

> 基于 Conversations 源码对比分析，汇总 arise_edx 的改进建议

**生成日期**: 2026-01-01
**分析范围**: 17 个 Blocks（协议层、数据层、实体设计）

---

## 目录

1. [改进优先级总览](#1-改进优先级总览)
2. [P0 - 阻塞问题（立即修复）](#2-p0---阻塞问题立即修复)
3. [P1 - 高优先级（MVP 必需）](#3-p1---高优先级mvp-必需)
4. [P2 - 中优先级（体验优化）](#4-p2---中优先级体验优化)
5. [P3 - 低优先级（Post-MVP）](#5-p3---低优先级post-mvp)
6. [依赖 whixp 的改进](#6-依赖-whixp-的改进)
7. [可独立实现的改进](#7-可独立实现的改进)
8. [实施路线图](#8-实施路线图)

---

## 1. 改进优先级总览

| 优先级 | 数量 | 说明 |
|--------|------|------|
| **P0** | 2 项 | 阻塞问题，影响核心功能 |
| **P1** | 10 项 | MVP 必需，用户可感知 |
| **P2** | 10 项 | 体验优化，锦上添花 |
| **P3** | 8 项 | Post-MVP，长期规划 |

---

## 2. P0 - 阻塞问题（立即修复）

### 2.1 连接恢复后的 Gap Detection

**来源**: Block 04 (MAM)、Block 06 (心跳)

**问题描述**:
- 网络断开重连后，可能存在消息间隙
- 当前仅在会话打开时触发 MAM 同步
- 可能导致新消息通知丢失

**现状**:
```dart
// 当前：只在进入会话页时同步
void enterConversation(String conversationBareJid) {
  _mamSyncService.syncConversation(conversationBareJid);
}
```

**建议实现**:
```dart
// 改进：连接恢复时检测间隙
void onConnectionRestored() {
  // 1. 获取离线时间段
  final offlineDuration = DateTime.now().difference(_lastOnlineTime);

  // 2. 如果离线超过阈值，触发全局 MAM 检查
  if (offlineDuration > const Duration(minutes: 5)) {
    for (final conversation in _activeConversations) {
      _checkAndFillGap(conversation.bareJid);
    }
  }
}

Future<void> _checkAndFillGap(String conversationBareJid) async {
  final meta = await _syncMetaDao.get(conversationBareJid);
  if (meta?.lastOnlineStanzaId != null) {
    // 使用 lastOnlineStanzaId 作为起点同步
    await _mamSyncService.syncFrom(
      conversationBareJid,
      afterStanzaId: meta.lastOnlineStanzaId,
    );
  }
}
```

**工作量**: 2-3 天
**依赖**: 无

---

### 2.2 Stream Resume 失败后的状态重置

**来源**: Block 01 (Stream Resume)

**问题描述**:
- SM Resume 失败后需要重发未确认消息
- 当前可能丢失 `h` 计数器同步

**现状**:
```dart
// whixp 已支持 SM，但 arise_edx 需要处理失败场景
```

**建议实现**:
```dart
void onSmResumeFailed() {
  // 1. 标记所有 status=sending 的消息为 failed
  _messagesDao.markAllSendingAsFailed();

  // 2. 获取失败消息列表供用户重发
  final failedMessages = await _messagesDao.getFailedMessages();

  // 3. 触发重连并重发
  for (final msg in failedMessages) {
    await _messageSender.resend(msg);
  }
}
```

**工作量**: 1-2 天
**依赖**: 无

---

## 3. P1 - 高优先级（MVP 必需）

### 3.1 Carbons 启用检测

**来源**: Block 05 (Carbons)

**问题描述**:
- 服务器不一定支持 Carbons
- 需要先检测再启用

**建议实现**:
```dart
Future<void> enableCarbonsIfSupported() async {
  // 1. 检查服务器是否支持
  final serverFeatures = await _discoService.queryServerFeatures();
  if (!serverFeatures.contains('urn:xmpp:carbons:2')) {
    imLogWarn('服务器不支持 Carbons');
    return;
  }

  // 2. 发送启用请求
  await _carbonsSender.enable();
  imLogSuccess('Carbons 已启用');
}
```

**工作量**: 0.5 天
**依赖**: 无

---

### 3.2 心跳超时后的主动重连

**来源**: Block 06 (心跳)

**问题描述**:
- Ping 超时后应主动断开并重连
- 避免假死状态

**建议实现**:
```dart
void _onPingTimeout() {
  imLogWarn('Ping 超时，触发重连');

  // 1. 关闭当前连接
  _connection.disconnect();

  // 2. 指数退避重连
  _scheduleReconnect(
    initialDelay: const Duration(seconds: 1),
    maxDelay: const Duration(minutes: 2),
    maxAttempts: 10,
  );
}
```

**工作量**: 1 天
**依赖**: 无

---

### 3.3 消息去重优化（origin-id）

**来源**: Block 07 (去重)

**问题描述**:
- 目前主要依赖 stanzaId 去重
- 应增加 origin-id 作为备用

**建议实现**:
```dart
// 消息表添加 origin_id 字段
TextColumn get originId => text().nullable()();

// 去重查询优化
Future<bool> isDuplicate(String conversationBareJid, ParsedMessage msg) async {
  // 1. stanzaId 去重（优先）
  if (msg.stanzaId != null) {
    final exists = await _findByStanzaId(conversationBareJid, msg.stanzaId!);
    if (exists != null) return true;
  }

  // 2. origin-id 去重（备用）
  if (msg.originId != null) {
    final exists = await _findByOriginId(conversationBareJid, msg.originId!);
    if (exists != null) return true;
  }

  return false;
}
```

**工作量**: 1 天
**依赖**: 数据库迁移

---

### 3.4 DiscoCache 功能缓存

**来源**: Block 13 (服务发现)

**问题描述**:
- 缺少服务器/用户功能缓存
- 每次需要重新查询 disco#info

**建议实现**:
```dart
class DiscoCache {
  final Map<String, Set<String>> _serverFeatures = {};
  final Map<String, Set<String>> _userCapabilities = {};

  bool hasServerFeature(String serverDomain, String feature) {
    return _serverFeatures[serverDomain]?.contains(feature) ?? false;
  }

  bool hasUserCapability(String userBareJid, String feature) {
    return _userCapabilities[userBareJid]?.contains(feature) ?? false;
  }

  // 便捷方法
  bool supportsReceipts(String userBareJid) =>
      hasUserCapability(userBareJid, 'urn:xmpp:receipts');

  bool supportsCorrections(String userBareJid) =>
      hasUserCapability(userBareJid, 'urn:xmpp:message-correct:0');

  bool serverSupportsMAM() =>
      hasServerFeature(_serverDomain, 'urn:xmpp:mam:2');
}
```

**工作量**: 1-2 天
**依赖**: 无

---

### 3.5 PubSubService 封装

**来源**: Block 14 (发布订阅)

**问题描述**:
- 主动发布操作需要直接调用 whixp
- 缺少便捷封装

**建议实现**:
```dart
class PubSubService {
  final Whixp _whixp;

  /// 发布到 PEP 节点
  Future<void> publishToPep(String node, String itemId, XmlElement content) async {
    final jid = _whixp.jid;
    if (jid == null) return;

    final iq = _whixp.makeIQSet(ito: jid.bare);
    // ... 构建 PubSub stanza
    await _whixp.sendIQ(iq);
  }

  /// 获取 PEP 节点条目
  Future<List<XmlElement>> fetchFromPep(String node, {List<String>? itemIds}) async {
    // ...
  }

  /// 撤回 PEP 条目
  Future<void> retractFromPep(String node, String itemId) async {
    // ...
  }
}
```

**工作量**: 1-2 天
**依赖**: 无

---

### 3.6 会话归档状态

**来源**: Block 22 (会话实体)

**问题描述**:
- 缺少会话归档功能
- 无法隐藏不常用会话

**建议实现**:
```dart
// 数据库表添加字段
BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

// DAO 方法
Future<void> archiveConversation(String conversationBareJid) async {
  await (update(conversations)
    ..where((c) => c.bareJid.equals(conversationBareJid)))
    .write(const ConversationsCompanion(isArchived: Value(true)));
}

// 查询时过滤
Stream<List<Conversation>> watchActiveConversations() {
  return (select(conversations)
    ..where((c) => c.isArchived.equals(false))
    ..orderBy([(c) => OrderingTerm.desc(c.lastMessageTimestamp)]))
    .watch();
}
```

**工作量**: 0.5 天
**依赖**: 数据库迁移

---

### 3.7 清空聊天历史

**来源**: Block 22 (会话实体)

**问题描述**:
- 缺少清空会话历史功能
- 无法保护隐私

**建议实现**:
```dart
// 数据库表添加字段
IntColumn get lastClearHistoryAt => integer().nullable()();

// 清空历史（软删除）
Future<void> clearHistory(String conversationBareJid) async {
  final now = DateTime.now().millisecondsSinceEpoch;

  // 1. 标记消息为已删除
  await (update(messages)
    ..where((m) => m.toJid.equals(conversationBareJid)))
    .write(const MessagesCompanion(isDeleted: Value(true)));

  // 2. 记录清空时间
  await (update(conversations)
    ..where((c) => c.bareJid.equals(conversationBareJid)))
    .write(ConversationsCompanion(lastClearHistoryAt: Value(now)));
}

// 查询时过滤
Future<List<Message>> getMessages(String conversationBareJid) {
  final clearTime = await _getClearHistoryTime(conversationBareJid);

  return (select(messages)
    ..where((m) => m.toJid.equals(conversationBareJid))
    ..where((m) => m.isDeleted.equals(false))
    ..where((m) => clearTime == null || m.timestamp.isBiggerThan(clearTime)))
    .get();
}
```

**工作量**: 1 天
**依赖**: 数据库迁移

---

### 3.8 XEP-0402 Native Bookmarks

**来源**: Block 12 (书签)

**问题描述**:
- 当前使用 XEP-0048 Private Storage
- 不支持实时推送更新

**建议实现**:
```dart
class BookmarksService {
  /// 多协议策略（优先使用 Native）
  Future<void> syncBookmarks() async {
    // 1. 尝试 Native Bookmarks (XEP-0402)
    if (await _serverSupportsNativeBookmarks()) {
      await _syncNativeBookmarks();
      return;
    }

    // 2. 降级到 Private Storage (XEP-0048)
    await _syncPrivateStorageBookmarks();
  }

  Future<bool> _serverSupportsNativeBookmarks() async {
    return _discoCache.hasServerFeature(
      _serverDomain,
      'urn:xmpp:bookmarks:1#compat',
    );
  }
}
```

**工作量**: 2-3 天
**依赖**: whixp 添加 XEP-0402 支持

---

### 3.9 消息引用跳转修复

**来源**: Block 02 (消息操作)

**问题描述**:
- 点击引用区域无响应
- `onReplyTap` 回调未传递到 UI 组件

**现状**:
```dart
// message_bubble_builders.dart:242-246
if (isReply) {
  return ReplyMessageBubble(
    message: message,
    isSentByMe: isSentByMe,
    onRetry: retryCallback,
    // ❌ 缺少: onReplyTap
  );
}
```

**建议实现**:
```dart
// 1. 传递 onReplyTap 回调
if (isReply) {
  final replyToId = message.metadata?['replyToId'] as String?;
  return ReplyMessageBubble(
    message: message,
    isSentByMe: isSentByMe,
    onRetry: retryCallback,
    onReplyTap: replyToId != null
        ? () => scrollToMessage(replyToId)
        : null,
  );
}

// 2. 实现 scrollToMessage 方法
void scrollToMessage(String messageId) {
  final index = _messages.indexWhere((m) => m.id == messageId);
  if (index != -1) {
    _scrollController.animateTo(
      index * estimatedItemHeight,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
    _highlightMessage(messageId);
  }
}
```

**工作量**: 2-4 小时
**依赖**: 无

---

### 3.10 消息转发功能

**来源**: Block 02 (消息操作)

**问题描述**:
- 转发 UI (`forward_message_sheet.dart`) 存在但不完整
- 无转发消息序列化逻辑

**建议实现**:
```dart
// 1. whixp 添加 ForwardedStanza
class ForwardedStanza extends XmlElement {
  // XEP-0297 Stanza Forwarding
}

// 2. 序列化转发消息
XmlElement serializeForward(ImMessage original, String targetBareJid) {
  final forward = ForwardedStanza()
    ..addDelay(original.timestamp)
    ..addMessage(original.toXml());
  return forward;
}

// 3. 完善 UI 流程
class ForwardMessageSheet extends StatelessWidget {
  final ImMessage messageToForward;

  void _forwardTo(String targetBareJid) async {
    await _messageRepository.forwardMessage(
      messageToForward,
      targetBareJid,
    );
    Navigator.pop(context);
  }
}
```

**工作量**: 4 小时
**依赖**: whixp 添加 XEP-0297 支持

---

## 4. P2 - 中优先级（体验优化）

### 4.1 消息编辑历史链

**来源**: Block 21 (消息实体)

**问题描述**:
- 当前只记录 isEdited 和 lastEditedAt
- 无法查看完整编辑历史

**建议实现**:
```dart
class EditRecord {
  final String editedMessageId;
  final DateTime editedAt;
  final String? previousBody;
}

// 数据库新增表
class MessageEditHistory extends Table {
  TextColumn get messageId => text()();
  TextColumn get previousBody => text()();
  IntColumn get editedAt => integer()();
}
```

**工作量**: 1-2 天

---

### 4.2 occupantId 支持

**来源**: Block 21 (消息实体)

**问题描述**:
- 群聊中无法准确识别匿名用户
- XEP-0421 定义了 occupant-id

**建议实现**:
```dart
class ImMessage {
  final String? occupantId;  // XEP-0421

  // MUC 身份识别
  String get mucIdentifier => occupantId ?? senderNickname ?? fromJid;
}
```

**工作量**: 0.5 天
**依赖**: 数据库迁移

---

### 4.3 Entity Capabilities 缓存表

**来源**: Block 20 (数据库设计)

**问题描述**:
- 每次启动需要重新查询 disco#info
- 浪费带宽和时间

**建议实现**:
```dart
class CapsCache extends Table {
  TextColumn get capsHash => text()();    // XEP-0115 hash
  TextColumn get caps2Hash => text()();   // XEP-0390 hash
  TextColumn get discoInfo => text()();   // 序列化的功能列表

  @override
  Set<Column> get primaryKey => {capsHash};
}
```

**工作量**: 1 天
**依赖**: 数据库迁移

---

### 4.4 全文搜索 (FTS)

**来源**: Block 20 (数据库设计)

**问题描述**:
- 无法快速搜索聊天记录
- LIKE 查询效率低

**建议实现**:
```dart
// 创建 FTS5 虚拟表
await executor.runCustom('''
  CREATE VIRTUAL TABLE IF NOT EXISTS messages_fts
  USING fts5(body, content=messages, content_rowid=rowid);
''');

// 搜索方法
Future<List<Message>> searchMessages(String query) async {
  return customSelect('''
    SELECT m.* FROM messages m
    INNER JOIN messages_fts fts ON m.rowid = fts.rowid
    WHERE messages_fts MATCH ?
    ORDER BY m.timestamp DESC
    LIMIT 100
  ''', variables: [Variable.withString(query)]).get();
}
```

**工作量**: 2-3 天
**依赖**: 无

---

### 4.5 Carbons 消息标记

**来源**: Block 05 (Carbons)

**问题描述**:
- 无法区分 Carbons 复制的消息
- 可能影响消息统计

**建议实现**:
```dart
// 消息表添加字段
BoolColumn get isCarbon => boolean().withDefault(const Constant(false))();

// 解析时标记
if (message.isFromCarbon) {
  messageCompanion = messageCompanion.copyWith(isCarbon: const Value(true));
}
```

**工作量**: 0.5 天
**依赖**: 数据库迁移

---

### 4.6 正在编辑追踪

**来源**: Block 22 (会话实体)

**问题描述**:
- 编辑消息时切换会话会丢失状态
- 无法恢复正在编辑的消息

**建议实现**:
```dart
// 数据库表添加字段
TextColumn get correctingMessageId => text().nullable()();

// 保存编辑状态
Future<void> setCorrectingMessage(
    String conversationBareJid,
    String? messageId) async {
  await (update(conversations)
    ..where((c) => c.bareJid.equals(conversationBareJid)))
    .write(ConversationsCompanion(
      correctingMessageId: Value(messageId),
    ));
}
```

**工作量**: 0.5 天
**依赖**: 数据库迁移

---

### 4.7 花名册推送处理

**来源**: Block 10 (花名册)

**问题描述**:
- 仅支持主动获取花名册
- 不处理服务器推送

**建议实现**:
```dart
void _handleRosterPush(IQ iq) {
  final rosterQuery = iq.getExtension(RosterQuery.class);
  if (rosterQuery == null) return;

  for (final item in rosterQuery.items) {
    if (item.subscription == 'remove') {
      _rosterDao.delete(item.jid);
    } else {
      _rosterDao.upsert(item);
    }
  }

  // 确认推送
  _connection.sendResult(iq);
}
```

**工作量**: 1 天
**依赖**: 无

---

### 4.8 订阅请求 UI

**来源**: Block 10 (花名册)

**问题描述**:
- 收到订阅请求无 UI 提示
- 用户无法处理好友请求

**建议实现**:
```dart
// 事件
class SubscriptionRequestReceived extends IMEvent {
  final String fromBareJid;
  final String? nickname;
}

// UI 处理
void _showSubscriptionDialog(SubscriptionRequestReceived event) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('好友请求'),
      content: Text('${event.nickname ?? event.fromBareJid} 请求添加您为好友'),
      actions: [
        TextButton(
          onPressed: () => _rejectSubscription(event.fromBareJid),
          child: Text('拒绝'),
        ),
        ElevatedButton(
          onPressed: () => _acceptSubscription(event.fromBareJid),
          child: Text('接受'),
        ),
      ],
    ),
  );
}
```

**工作量**: 1-2 天
**依赖**: 无

---

### 4.9 已读标记聚合

**来源**: Block 21 (消息实体)

**问题描述**:
- 只有简单的 isRead 布尔值
- 群聊无法知道谁已读

**建议实现**:
```dart
// 群聊已读标记表
class MessageReadBy extends Table {
  TextColumn get messageId => text()();
  TextColumn get readerBareJid => text()();
  IntColumn get readAt => integer()();

  @override
  Set<Column> get primaryKey => {messageId, readerBareJid};
}

// 查询已读人数
Future<int> getReadCount(String messageId) async {
  return (select(messageReadBy)
    ..where((r) => r.messageId.equals(messageId)))
    .get()
    .then((list) => list.length);
}
```

**工作量**: 1-2 天
**依赖**: 数据库迁移

---

### 4.10 媒体消息预览优化

**来源**: Block 21 (消息实体)

**问题描述**:
- 缩略图加载不够智能
- 大文件无进度显示

**建议实现**:
```dart
class MessageMediaInfo {
  // 添加预览状态
  final ThumbnailStatus thumbnailStatus;
  final double? downloadProgress;

  // 智能缩略图 URL
  String? getThumbnailUrl({int maxWidth = 200}) {
    if (thumbnailUrl != null) return thumbnailUrl;
    if (fileUrl != null && isImage) {
      // 使用 CDN 缩略图服务
      return '$fileUrl?w=$maxWidth&q=80';
    }
    return null;
  }
}
```

**工作量**: 1-2 天
**依赖**: 无

---

## 5. P3 - 低优先级（Post-MVP）

### 5.1 消息反应 (XEP-0444)

**来源**: Block 09 (消息反应)

**问题描述**:
- 不支持 emoji 反应
- 社交功能缺失

**建议实现**:
```dart
class MessageReaction {
  final String emoji;
  final String senderBareJid;
  final DateTime timestamp;
}

// 聚合显示
Map<String, int> get reactionCounts {
  final counts = <String, int>{};
  for (final r in reactions) {
    counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
  }
  return counts;
}
```

**工作量**: 3-5 天
**依赖**: whixp 添加 XEP-0444 支持

---

### 5.2 黑名单 (XEP-0191)

**来源**: Block 11 (黑名单)

**问题描述**:
- 无法拉黑骚扰用户
- 隐私保护缺失

**建议实现**:
```dart
class BlockingService {
  Future<void> blockUser(String bareJid) async {
    // 1. 发送 block IQ
    await _blockingSender.block(bareJid);

    // 2. 本地缓存
    _blocklist.add(bareJid);

    // 3. 隐藏会话
    await _conversationsDao.hideConversation(bareJid);

    // 4. 过滤消息
    _messageFilter.addBlockedJid(bareJid);
  }
}
```

**工作量**: 3-5 天
**依赖**: whixp 添加 XEP-0191 支持

---

### 5.3 垃圾举报 (XEP-0377)

**来源**: Block 11 (黑名单)

**问题描述**:
- 拉黑时无法举报垃圾用户
- 无法协助服务器过滤

**建议实现**:
```dart
Future<void> blockAndReport(String bareJid, {String? messageId}) async {
  final iq = makeIQSet();
  final block = iq.addExtension(Block());
  final item = block.addExtension(Item(jid: bareJid));

  // 添加举报
  final report = item.addExtension(Report(
    reason: 'urn:xmpp:reporting:spam',
    stanzaId: messageId,
  ));

  await sendIQ(iq);
}
```

**工作量**: 1 天
**依赖**: whixp 添加 XEP-0377 支持

---

### 5.4 Entity Capabilities 2 (XEP-0390)

**来源**: Block 13 (服务发现)

**问题描述**:
- 只支持 XEP-0115
- XEP-0390 更安全

**建议实现**:
```dart
// 同时支持两种 hash
class EntityCapabilities {
  final String? caps115Hash;  // XEP-0115
  final String? caps390Hash;  // XEP-0390

  String? get preferredHash => caps390Hash ?? caps115Hash;
}
```

**工作量**: 2-3 天
**依赖**: 无

---

### 5.5 MUC 封禁/发言权控制

**来源**: Block 08 (群聊管理)

**问题描述**:
- whixp 已支持但 arise_edx 未使用
- 群管理功能不完整

**建议实现**:
```dart
class MucAdminService {
  /// 封禁成员
  Future<void> banMember(String roomBareJid, String memberBareJid) async {
    await _mucService.setAffiliation(
      roomBareJid,
      memberBareJid,
      affiliation: 'outcast',
    );
  }

  /// 禁言成员
  Future<void> muteMember(String roomBareJid, String memberBareJid) async {
    await _mucService.setRole(
      roomBareJid,
      memberBareJid,
      role: 'visitor',
    );
  }
}
```

**工作量**: 1-2 天
**依赖**: 无

---

### 5.6 MUC 房间配置

**来源**: Block 08 (群聊管理)

**问题描述**:
- 无法修改群聊设置
- 如群名、描述、是否公开等

**建议实现**:
```dart
class MucConfigService {
  Future<void> updateRoomConfig(
    String roomBareJid, {
    String? name,
    String? description,
    bool? membersOnly,
    bool? moderated,
  }) async {
    // 1. 获取当前配置
    final currentConfig = await _mucService.getRoomConfig(roomBareJid);

    // 2. 修改配置
    final newConfig = currentConfig.copyWith(
      name: name,
      description: description,
      membersOnly: membersOnly,
      moderated: moderated,
    );

    // 3. 提交配置
    await _mucService.setRoomConfig(roomBareJid, newConfig);
  }
}
```

**工作量**: 2-3 天
**依赖**: 无

---

### 5.7 版本查询响应

**来源**: Block 13 (服务发现)

**问题描述**:
- 无法响应其他客户端的版本查询
- 不符合 XMPP 规范

**建议实现**:
```dart
void _handleVersionQuery(IQ iq) {
  final response = makeIQResult(iq);
  final version = response.addExtension(Version(
    name: 'AriseEdx',
    version: packageInfo.version,
    os: Platform.operatingSystem,
  ));
  sendIQ(response);
}
```

**工作量**: 0.5 天
**依赖**: 无

---

### 5.8 disco#info 响应

**来源**: Block 13 (服务发现)

**问题描述**:
- 无法响应其他客户端的功能查询
- 其他客户端无法检测我们的能力

**建议实现**:
```dart
void _handleDiscoInfoQuery(IQ iq) {
  final response = makeIQResult(iq);
  final infoQuery = response.addExtension(InfoQuery(
    identities: [
      Identity(category: 'client', type: 'phone', name: 'AriseEdx'),
    ],
    features: [
      'urn:xmpp:receipts',
      'urn:xmpp:chat-markers:0',
      'urn:xmpp:message-correct:0',
      // ...
    ],
  ));
  sendIQ(response);
}
```

**工作量**: 1 天
**依赖**: 无

---

## 6. 依赖 whixp 的改进

以下改进需要先在 whixp 库中添加支持：

| 功能 | 涉及 XEP | 工作量 | 优先级 |
|------|----------|--------|--------|
| 消息反应 | XEP-0444 | 3-5 天 | P3 |
| 黑名单 | XEP-0191 | 2-3 天 | P3 |
| 垃圾举报 | XEP-0377 | 1 天 | P3 |
| Native Bookmarks | XEP-0402 | 2-3 天 | P1 |

**whixp 新增支持的建议顺序**:
1. XEP-0402 Native Bookmarks（实时推送）
2. XEP-0191 Blocking（用户隐私）
3. XEP-0444 Reactions（社交功能）
4. XEP-0377 Reporting（安全增强）

---

## 7. 可独立实现的改进

以下改进可以直接在 arise_edx 中实现，无需等待 whixp：

| 功能 | 工作量 | 优先级 |
|------|--------|--------|
| Gap Detection | 2-3 天 | P0 |
| SM 失败重置 | 1-2 天 | P0 |
| Carbons 检测 | 0.5 天 | P1 |
| 心跳重连 | 1 天 | P1 |
| DiscoCache | 1-2 天 | P1 |
| PubSubService | 1-2 天 | P1 |
| 会话归档 | 0.5 天 | P1 |
| 清空历史 | 1 天 | P1 |
| 全文搜索 | 2-3 天 | P2 |
| 花名册推送 | 1 天 | P2 |

---

## 8. 实施路线图

### Phase 1: 修复阻塞问题（1 周）

```
Week 1:
├── P0: Gap Detection (2-3 天)
├── P0: SM 失败重置 (1-2 天)
└── P1: Carbons 检测 (0.5 天)
```

### Phase 2: MVP 必需功能（2 周）

```
Week 2:
├── P1: 心跳重连 (1 天)
├── P1: DiscoCache (1-2 天)
├── P1: 去重优化 (1 天)
└── P1: PubSubService (1-2 天)

Week 3:
├── P1: 会话归档 (0.5 天)
├── P1: 清空历史 (1 天)
├── P2: 花名册推送 (1 天)
└── P2: 订阅请求 UI (1-2 天)
```

### Phase 3: 体验优化（2 周）

```
Week 4:
├── P2: 全文搜索 (2-3 天)
├── P2: Entity Caps 缓存 (1 天)
└── P2: occupantId (0.5 天)

Week 5:
├── P2: 编辑历史链 (1-2 天)
├── P2: Carbons 标记 (0.5 天)
├── P2: 正在编辑追踪 (0.5 天)
└── P2: 已读标记聚合 (1-2 天)
```

### Phase 4: Post-MVP（按需）

```
待 whixp 支持后:
├── P1: Native Bookmarks (2-3 天)
├── P3: 消息反应 (3-5 天)
├── P3: 黑名单 (3-5 天)
└── P3: 垃圾举报 (1 天)

独立实现:
├── P3: Entity Caps 2 (2-3 天)
├── P3: MUC 封禁/禁言 (1-2 天)
├── P3: MUC 房间配置 (2-3 天)
└── P3: disco#info 响应 (1 天)
```

---

## 附录：改进项索引

| 编号 | 功能 | 优先级 | 来源 Block | 依赖 |
|------|------|--------|------------|------|
| 2.1 | Gap Detection | P0 | 04, 06 | 无 |
| 2.2 | SM 失败重置 | P0 | 01 | 无 |
| 3.1 | Carbons 检测 | P1 | 05 | 无 |
| 3.2 | 心跳重连 | P1 | 06 | 无 |
| 3.3 | origin-id 去重 | P1 | 07 | DB 迁移 |
| 3.4 | DiscoCache | P1 | 13 | 无 |
| 3.5 | PubSubService | P1 | 14 | 无 |
| 3.6 | 会话归档 | P1 | 22 | DB 迁移 |
| 3.7 | 清空历史 | P1 | 22 | DB 迁移 |
| 3.8 | Native Bookmarks | P1 | 12 | whixp |
| 3.9 | 消息引用跳转 | P1 | 02 | 无 |
| 3.10 | 消息转发 | P1 | 02 | whixp |
| 4.1 | 编辑历史链 | P2 | 21 | DB 迁移 |
| 4.2 | occupantId | P2 | 21 | DB 迁移 |
| 4.3 | Entity Caps 缓存 | P2 | 20 | DB 迁移 |
| 4.4 | 全文搜索 | P2 | 20 | 无 |
| 4.5 | Carbons 标记 | P2 | 05 | DB 迁移 |
| 4.6 | 正在编辑追踪 | P2 | 22 | DB 迁移 |
| 4.7 | 花名册推送 | P2 | 10 | 无 |
| 4.8 | 订阅请求 UI | P2 | 10 | 无 |
| 4.9 | 已读标记聚合 | P2 | 21 | DB 迁移 |
| 4.10 | 媒体预览优化 | P2 | 21 | 无 |
| 5.1 | 消息反应 | P3 | 09 | whixp |
| 5.2 | 黑名单 | P3 | 11 | whixp |
| 5.3 | 垃圾举报 | P3 | 11 | whixp |
| 5.4 | Entity Caps 2 | P3 | 13 | 无 |
| 5.5 | MUC 封禁/禁言 | P3 | 08 | 无 |
| 5.6 | MUC 房间配置 | P3 | 08 | 无 |
| 5.7 | 版本查询响应 | P3 | 13 | 无 |
| 5.8 | disco#info 响应 | P3 | 13 | 无 |

---

**文档结束**

*基于 Conversations 源码对比分析生成，共 30 项改进建议*
