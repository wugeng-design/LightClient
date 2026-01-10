/// Senders - Barrel Export
///
/// 发送器模块的统一导出文件
///
/// 包含：
/// - SenderTypes: 发送器类型定义
/// - MessageSender: 消息发送
/// - MediaMessageSender: 媒体消息发送
/// - AudioMessageSender: 语音消息发送
/// - RoomSender: 群聊操作
/// - RosterSender: 联系人操作
/// - BookmarksSender: 书签操作
/// - SyncSender: 同步请求
library;

// 类型定义
export 'sender_types.dart';

// 消息发送
export 'message_sender.dart';
export 'media_message_sender.dart';
export 'audio_message_sender.dart';

// 业务操作
export 'room_sender.dart';
export 'roster_sender.dart';
export 'bookmarks_sender.dart';
export 'sync_sender.dart';
