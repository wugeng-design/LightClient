part of 'im_event.dart';

// =============================================================================
// PubSub 发布订阅事件
// =============================================================================
//
// 使用场景:
// - PubSubEventReceived: 通用发布订阅事件（用户动态、设备列表等）
// - BookmarksUpdated: 群聊书签管理（收藏的群聊房间）
// - HistorySyncCompleted: MAM历史消息同步完成
//
// PubSub用途:
// - 用户头像 (XEP-0084)
// - OMEMO设备列表 (XEP-0384)
// - 用户活动/心情 (XEP-0108/0107)
// - 群聊书签 (XEP-0048 via PEP)
//
// 典型流程:
// 1. 应用启动 → HistorySyncCompleted(messageCount, hasMore)
// 2. 需要更多历史 → 请求更多 → HistorySyncCompleted
// 3. 添加群聊书签 → BookmarksUpdated(added)
// 4. 群聊设为自动加入 → BookmarksUpdated(updated, autoJoin: true)
// =============================================================================

/// PubSub event received (XEP-0060)
class PubSubEventReceived extends IMEvent {
  final String serviceJid;
  final String node;
  final PubSubEventType pubSubEventType;
  final Map<String, dynamic> payload;
  final DateTime _timestamp;

  PubSubEventReceived(
    this.serviceJid,
    this.node,
    this.pubSubEventType,
    this.payload,
  ) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'PubSubEventReceived(service: $serviceJid, node: $node, type: $pubSubEventType)';
}

/// PubSub event types
enum PubSubEventType {
  itemPublished,
  itemRetracted,
  nodeDeleted,
  nodeConfigured,
  subscriptionChanged,
}

/// Bookmarks changed (XEP-0048 saved rooms)
class BookmarksUpdated extends IMEvent {
  final BookmarkUpdateType updateType;
  final String roomJid;
  final String? roomName;
  final bool? autoJoin;
  final DateTime _timestamp;

  BookmarksUpdated(
    this.updateType,
    this.roomJid, {
    this.roomName,
    this.autoJoin,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'BookmarksUpdated(type: $updateType, room: $roomJid)';
}

/// Bookmark update types
enum BookmarkUpdateType {
  added,
  removed,
  updated,
}

/// Message archive sync completed (XEP-0313 MAM)
class HistorySyncCompleted extends IMEvent {
  final String? withJid; // null = all conversations
  final int messageCount;
  final bool hasMore;
  final DateTime _timestamp;

  HistorySyncCompleted({
    this.withJid,
    required this.messageCount,
    this.hasMore = false,
  }) : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'HistorySyncCompleted(jid: $withJid, count: $messageCount, hasMore: $hasMore)';
}
