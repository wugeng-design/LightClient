/// IM消息实体
///
/// 在Clean Architecture中的作用：
/// - Domain层的核心实体，代表业务领域中的消息概念
/// - 独立于外部框架和实现细节
/// - 纯Dart对象，不包含任何框架依赖
///
/// 注意：Drift 数据库映射已移至 Data 层的 MessageMapper
/// 参见: data/mappers/message_mapper.dart

// 导入拆分出的类型定义
export 'message_enums.dart';
export 'message_media_info.dart';
export 'message_reply_info.dart';

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/shared/debug/debuggable.dart';
import 'message_enums.dart';
import 'message_media_info.dart';
import 'message_reply_info.dart';

/// IM消息实体
class ImMessage with Debuggable {
  final String id;
  final String fromJid;
  final String toJid;
  final String body;
  final DateTime timestamp;
  final String type; // 'chat', 'groupchat', 'normal', 'headline'
  final bool isRead;
  final bool isSentByMe;

  /// 消息状态（仅对发送的消息有效）
  final MessageStatus status;

  /// 发送失败时的错误信息
  final String? errorMessage;

  /// 发送者昵称（群组消息中使用）
  /// 格式：room@conference.server/nickname 中的 nickname 部分
  final String? senderNickname;

  /// 消息内容类型
  final MessageContentType contentType;

  /// 媒体消息信息（图片、文件、音频、视频）
  final MessageMediaInfo? media;

  /// 是否是编辑后的消息
  final bool isEdited;

  /// 原始消息ID（如果是编辑后的消息）
  final String? originalMessageId;

  /// 是否已被撤回
  final bool isRetracted;

  /// 最后编辑时间
  final DateTime? lastEditedAt;

  /// 回复消息信息（XEP-0461: Message Replies）
  final MessageReplyInfo? reply;

  /// MAM stanza-id（用于历史消息分页）
  ///
  /// 仅 MAM 返回的消息有此字段，实时消息为 null。
  /// 用于精确的 MAM 分页查询（before 参数）。
  final String? stanzaId;

  /// stanza-id 的 'by' 属性（生成 stanza-id 的实体地址）
  ///
  /// XEP-0359: stanza-id 的唯一性在 (id, by) 元组范围内保证
  /// Phase 6 改进: 记录 'by' 属性以符合 XEP-0359 规范
  final String? stanzaIdBy;

  /// 消息创建时间（本地接收时间）
  ///
  /// 与 timestamp（消息发送时间）不同，用于追踪消息实际到达本地的时间。
  /// 对于离线消息或延迟消息特别有用。
  final DateTime createdAt;

  /// 是否已本地删除（软删除标记）
  ///
  /// 软删除机制：删除消息时不从数据库移除，而是标记为已删除。
  /// 用途：防止 MAM 历史同步时重新显示已删除消息。
  final bool isDeleted;

  ImMessage({
    required this.id,
    required this.fromJid,
    required this.toJid,
    required this.body,
    required this.timestamp,
    required this.type,
    this.isRead = false,
    this.isSentByMe = false,
    this.status = MessageStatus.sent,
    this.errorMessage,
    this.senderNickname,
    this.contentType = MessageContentType.text,
    this.media,
    this.isEdited = false,
    this.originalMessageId,
    this.isRetracted = false,
    this.lastEditedAt,
    this.reply,
    this.stanzaId,
    this.stanzaIdBy,
    DateTime? createdAt,
    this.isDeleted = false,
  }) : createdAt = createdAt ?? DateTime.now();

  /// 是否是群组消息
  bool get isGroupMessage => type == 'groupchat';

  /// 群组JID（如果是群组消息）
  ///
  /// 注意：群聊消息的 JID 位置取决于消息来源：
  /// - 自己发送的群消息：群 JID 在 toJid
  /// - 收到的群消息：群 JID 在 fromJid（格式：room@conference.server/nickname）
  String? get groupBareJid {
    if (!isGroupMessage) return null;

    // 处理空 JID 的情况（收到的群消息 toJid 可能为空）
    final fromBareJid = fromJid.isNotEmpty ? JidHelper.toBareJid(fromJid) : '';
    final toBareJid = toJid.isNotEmpty ? JidHelper.toBareJid(toJid) : '';

    // 找到包含 conference 的 JID
    if (toBareJid.isNotEmpty && JidHelper.isGroupJid(toBareJid)) {
      return toBareJid;
    } else if (fromBareJid.isNotEmpty && JidHelper.isGroupJid(fromBareJid)) {
      return fromBareJid;
    }
    // 兜底：返回非空的那个
    return fromBareJid.isNotEmpty ? fromBareJid : toBareJid;
  }

  /// 获取消息所属的会话 bare JID
  ///
  /// - 群聊消息：找到包含 conference 的 JID（fromJid 或 toJid）
  ///   - 自己发送的群消息：群 JID 在 toJid（fromJid 是自己的 JID）
  ///   - 收到的群消息：群 JID 在 fromJid（格式：room@conference.server/nickname）
  /// - 单聊消息：
  ///   - 自己发送的：使用 toJid（对方的 bare JID）
  ///   - 对方发送的：使用 fromJid 的 bare JID
  String get conversationBareJid {
    if (isGroupMessage) {
      // 群聊消息：找到包含 conference 的 JID
      // 处理空 JID 的情况（收到的群消息 toJid 可能为空）
      final fromBareJid = fromJid.isNotEmpty ? JidHelper.toBareJid(fromJid) : '';
      final toBareJid = toJid.isNotEmpty ? JidHelper.toBareJid(toJid) : '';

      if (toBareJid.isNotEmpty && JidHelper.isGroupJid(toBareJid)) {
        return toBareJid;
      } else if (fromBareJid.isNotEmpty && JidHelper.isGroupJid(fromBareJid)) {
        return fromBareJid;
      }
      // 兜底：返回非空的那个
      return fromBareJid.isNotEmpty ? fromBareJid : toBareJid;
    }
    // 单聊消息：自己发的用 toJid，对方发的用 fromJid
    final targetJid = isSentByMe ? toJid : fromJid;
    return targetJid.isNotEmpty ? JidHelper.toBareJid(targetJid) : '';
  }

  /// 获取发送者显示名称
  /// - 群组消息：使用 senderNickname
  /// - 单聊消息：使用 fromJid 的用户名部分
  ///
  /// 兜底：业务名称通过 ImUserInfoService 获取，此处为缓存未命中时的 fallback
  String get senderDisplayName {
    if (isGroupMessage && senderNickname != null) {
      return senderNickname!;
    }
    return JidHelper.getJidLocalpart(fromJid) ?? fromJid;
  }

  /// 是否是文件消息（包括图片、文件、音频、视频）
  bool get isFileMessage => contentType != MessageContentType.text;

  /// 是否是图片消息
  bool get isImageMessage => contentType == MessageContentType.image;

  /// 是否是纯文件消息
  bool get isDocumentMessage => contentType == MessageContentType.file;

  /// 是否是音频消息
  bool get isAudioMessage => contentType == MessageContentType.audio;

  /// 是否是视频消息
  bool get isVideoMessage => contentType == MessageContentType.video;

  /// 获取显示文本（撤回消息显示特殊文本）
  String get displayBody {
    if (isRetracted) {
      return isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
    }
    return body;
  }

  /// 是否是回复消息
  bool get isReplyMessage => reply != null;

  ImMessage copyWith({
    String? id,
    String? fromJid,
    String? toJid,
    String? body,
    DateTime? timestamp,
    String? type,
    bool? isRead,
    bool? isSentByMe,
    MessageStatus? status,
    String? errorMessage,
    String? senderNickname,
    MessageContentType? contentType,
    MessageMediaInfo? media,
    bool? isEdited,
    String? originalMessageId,
    bool? isRetracted,
    DateTime? lastEditedAt,
    MessageReplyInfo? reply,
    String? stanzaId,
    String? stanzaIdBy,
    DateTime? createdAt,
    bool? isDeleted,
  }) {
    return ImMessage(
      id: id ?? this.id,
      fromJid: fromJid ?? this.fromJid,
      toJid: toJid ?? this.toJid,
      body: body ?? this.body,
      timestamp: timestamp ?? this.timestamp,
      type: type ?? this.type,
      isRead: isRead ?? this.isRead,
      isSentByMe: isSentByMe ?? this.isSentByMe,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      senderNickname: senderNickname ?? this.senderNickname,
      contentType: contentType ?? this.contentType,
      media: media ?? this.media,
      isEdited: isEdited ?? this.isEdited,
      originalMessageId: originalMessageId ?? this.originalMessageId,
      isRetracted: isRetracted ?? this.isRetracted,
      lastEditedAt: lastEditedAt ?? this.lastEditedAt,
      reply: reply ?? this.reply,
      stanzaId: stanzaId ?? this.stanzaId,
      stanzaIdBy: stanzaIdBy ?? this.stanzaIdBy,
      createdAt: createdAt ?? this.createdAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fromJid': fromJid,
      'toJid': toJid,
      'body': body,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'type': type,
      'isRead': isRead,
      'isSentByMe': isSentByMe,
      'status': status.name,
      if (errorMessage != null) 'errorMessage': errorMessage,
      if (senderNickname != null) 'senderNickname': senderNickname,
      'contentType': contentType.name,
      if (media != null) 'media': media!.toJson(),
      'isEdited': isEdited,
      if (originalMessageId != null) 'originalMessageId': originalMessageId,
      'isRetracted': isRetracted,
      if (lastEditedAt != null)
        'lastEditedAt': lastEditedAt!.millisecondsSinceEpoch,
      if (reply != null) 'reply': reply!.toJson(),
      if (stanzaId != null) 'stanzaId': stanzaId,
      if (stanzaIdBy != null) 'stanzaIdBy': stanzaIdBy,
    };
  }

  factory ImMessage.fromJson(Map<String, dynamic> json) {
    // 安全获取枚举值，避免 byName 抛出异常
    MessageStatus status = MessageStatus.sending;
    final statusStr = json['status'] as String?;
    if (statusStr != null) {
      for (final s in MessageStatus.values) {
        if (s.name == statusStr) {
          status = s;
          break;
        }
      }
    }

    MessageContentType contentType = MessageContentType.text;
    final contentTypeStr = json['contentType'] as String?;
    if (contentTypeStr != null) {
      for (final c in MessageContentType.values) {
        if (c.name == contentTypeStr) {
          contentType = c;
          break;
        }
      }
    }

    // 安全解析时间戳
    DateTime timestamp = DateTime.now();
    final ts = json['timestamp'];
    if (ts is int && ts > 0) {
      timestamp = DateTime.fromMillisecondsSinceEpoch(ts);
    }

    DateTime? lastEditedAt;
    final editTs = json['lastEditedAt'];
    if (editTs is int && editTs > 0) {
      lastEditedAt = DateTime.fromMillisecondsSinceEpoch(editTs);
    }

    return ImMessage(
      id: json['id'] as String? ?? '',
      fromJid: json['fromJid'] as String? ?? '',
      toJid: json['toJid'] as String? ?? '',
      body: json['body'] as String? ?? '',
      timestamp: timestamp,
      type: json['type'] as String? ?? 'chat',
      isRead: json['isRead'] as bool? ?? false,
      isSentByMe: json['isSentByMe'] as bool? ?? false,
      status: status,
      errorMessage: json['errorMessage'] as String?,
      senderNickname: json['senderNickname'] as String?,
      contentType: contentType,
      media: json['media'] != null
          ? MessageMediaInfo.fromJson(json['media'] as Map<String, dynamic>)
          : null,
      isEdited: json['isEdited'] as bool? ?? false,
      originalMessageId: json['originalMessageId'] as String?,
      isRetracted: json['isRetracted'] as bool? ?? false,
      lastEditedAt: lastEditedAt,
      reply: json['reply'] != null
          ? MessageReplyInfo.fromJson(json['reply'] as Map<String, dynamic>)
          : null,
      stanzaId: json['stanzaId'] as String?,
      stanzaIdBy: json['stanzaIdBy'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ImMessage && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'ImMessage(id: $id, from: $fromJid, to: $toJid, body: $body, timestamp: $timestamp)';
  }

  // =========================================================================
  // Debuggable 实现
  // =========================================================================

  @override
  String get debugTitle => 'Message: ${id.substring(0, 8)}...';

  @override
  Map<String, dynamic> get debugInfo => {
        'id': id,
        'fromJid': fromJid,
        'toJid': toJid,
        'type': type,
        'contentType': contentType.name,
        'status': status.name,
        'isSentByMe': isSentByMe,
        'isRead': isRead,
        'isEdited': isEdited,
        'isRetracted': isRetracted,
        'timestamp': timestamp.toIso8601String(),
        'body': body.length > 50 ? '${body.substring(0, 50)}...' : body,
        'hasMedia': media != null,
        'hasReply': reply != null,
      };
}
