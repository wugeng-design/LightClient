/// 回复消息附加信息
///
/// 用于标识当前消息回复了哪条消息（XEP-0461）
class MessageReplyInfo {
  /// 回复的消息ID
  final String replyToId;

  /// 回复消息发送者的 JID（XEP-0461 需要）
  final String? replyToJid;

  /// 回复消息的内容摘要（用于显示）
  final String? replyToBody;

  /// 回复消息的发送者名称（用于显示）
  final String? replyToSenderName;

  const MessageReplyInfo({
    required this.replyToId,
    this.replyToJid,
    this.replyToBody,
    this.replyToSenderName,
  });

  MessageReplyInfo copyWith({
    String? replyToId,
    String? replyToJid,
    String? replyToBody,
    String? replyToSenderName,
  }) {
    return MessageReplyInfo(
      replyToId: replyToId ?? this.replyToId,
      replyToJid: replyToJid ?? this.replyToJid,
      replyToBody: replyToBody ?? this.replyToBody,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'replyToId': replyToId,
      if (replyToJid != null) 'replyToJid': replyToJid,
      if (replyToBody != null) 'replyToBody': replyToBody,
      if (replyToSenderName != null) 'replyToSenderName': replyToSenderName,
    };
  }

  factory MessageReplyInfo.fromJson(Map<String, dynamic> json) {
    return MessageReplyInfo(
      replyToId: json['replyToId'] as String,
      replyToJid: json['replyToJid'] as String?,
      replyToBody: json['replyToBody'] as String?,
      replyToSenderName: json['replyToSenderName'] as String?,
    );
  }
}
