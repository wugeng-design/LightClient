part of 'parsed_xmpp_stanza.dart';

/// 解析后的 Message Stanza
///
/// 使用场景:
/// - 单聊消息 (type='chat')
/// - 群聊消息 (type='groupchat')
/// - 系统消息 (type='normal', 'headline')
/// - 错误消息 (type='error')
///
/// 支持的 XEP 扩展:
/// - XEP-0203: Delayed Delivery (消息延迟)
/// - XEP-0085: Chat State Notifications (输入状态)
/// - XEP-0184: Message Delivery Receipts (回执)
/// - XEP-0308: Last Message Correction (消息编辑)
/// - XEP-0461: Message Replies (消息回复)
/// - XEP-0333: Chat Markers (已读标记)
/// - XEP-0425: Message Moderation (消息撤回)
/// - XEP-0363: HTTP File Upload (文件传输)
/// - XEP-0334: Message Processing Hints (处理提示)
/// - XEP-0313: Message Archive Management (MAM 历史消息)
///
/// 一对多关系示例:
/// ```dart
/// // 一个 Message Stanza 可能产生多个事件:
/// ParsedMessage(
///   body: "Hello",
///   chatState: ChatState.composing,
///   requestReceipt: true,
/// )
/// // 可能产生:
/// // 1. MessageReceived 事件
/// // 2. ChatStateChanged 事件
/// // 3. 需要发送 Receipt
/// ```
class ParsedMessage extends ParsedXmppStanza {
  // =============================================================================
  // 基础字段 (RFC 6121)
  // =============================================================================

  /// 消息ID（唯一标识）
  final String id;

  /// 发送者 JID（完整格式：user@domain/resource）
  final String from;

  /// 接收者 JID
  final String to;

  /// 消息类型
  /// - 'chat': 单聊消息
  /// - 'groupchat': 群聊消息
  /// - 'normal': 普通消息（类似邮件）
  /// - 'headline': 通知消息（不期望回复）
  /// - 'error': 错误消息
  final String type;

  // =============================================================================
  // 消息内容
  // =============================================================================

  /// 消息正文
  final String? body;

  /// 消息主题（群聊或邮件式消息）
  final String? subject;

  /// 会话线程ID（用于关联多条消息）
  final String? thread;

  // =============================================================================
  // 时间戳 (XEP-0203: Delayed Delivery)
  // =============================================================================

  /// 延迟投递的原始时间戳
  /// 如果存在，说明这是离线消息或历史消息
  final DateTime? delayedTimestamp;

  /// 延迟原因（如：'offline storage'）
  final String? delayReason;

  // =============================================================================
  // 群聊相关
  // =============================================================================

  /// 发送者昵称（群聊中从 from JID 的 resource 部分提取）
  /// 例如：room@conference.server/Alice → "Alice"
  final String? senderNickname;

  // =============================================================================
  // XEP-0085: Chat State Notifications
  // =============================================================================

  /// 聊天状态（对方正在输入、暂停等）
  final ChatState? chatState;

  // =============================================================================
  // XEP-0184: Message Delivery Receipts
  // =============================================================================

  /// 回执ID（`<received id="..."/>`）
  /// 表示这是对某条消息的送达确认
  final String? receiptId;

  /// 是否请求回执（`<request/>`）
  /// true 表示发送者希望收到送达确认
  final bool requestReceipt;

  // =============================================================================
  // XEP-0308: Last Message Correction
  // =============================================================================

  /// 要替换的消息ID（`<replace id="..."/>`）
  /// 表示这是对之前消息的编辑
  final String? replaceId;

  // =============================================================================
  // XEP-0461: Message Replies
  // =============================================================================

  /// 回复的消息ID（`<reply to="..."/>`）
  /// 表示这条消息是回复某条消息
  final String? replyToId;

  // =============================================================================
  // XEP-0333: Chat Markers
  // =============================================================================

  /// 标记的消息ID（`<displayed id="..."/>`）
  final String? markerId;

  /// 标记类型
  /// - 'received': 已收到
  /// - 'displayed': 已显示
  /// - 'acknowledged': 已确认
  final String? markerType;

  // =============================================================================
  // XEP-0425: Message Moderation (撤回)
  // =============================================================================

  /// 被撤回的消息ID（`<retract id="..."/>`）
  final String? retractedId;

  /// 撤回原因
  final String? retractReason;

  // =============================================================================
  // XEP-0363: HTTP File Upload
  // =============================================================================

  /// 文件 URL
  final String? fileUrl;

  /// 文件名
  final String? fileName;

  /// 文件大小（字节）
  final int? fileSize;

  /// MIME 类型（如：image/jpeg）
  final String? mimeType;

  /// 缩略图 URL（可选）
  final String? thumbnailUrl;

  /// 媒体宽度（图片/视频）
  final int? mediaWidth;

  /// 媒体高度（图片/视频）
  final int? mediaHeight;

  /// 媒体时长（音频/视频，毫秒）
  final int? mediaDuration;

  // =============================================================================
  // XEP-0334: Message Processing Hints
  // =============================================================================

  /// 处理提示列表
  /// - 'no-copy': 不要复制到其他设备
  /// - 'no-store': 不要存储（离线消息）
  /// - 'no-permanent-store': 不要永久存储（MAM）
  /// - 'store': 必须存储
  final List<String>? hints;

  // =============================================================================
  // XEP-0313: Message Archive Management
  // =============================================================================

  /// MAM 归档 ID（`<result id="..."/>`）
  /// 表示这是从服务器历史归档中获取的消息
  final String? mamArchiveId;

  // =============================================================================
  // XEP-0359: Unique and Stable Stanza IDs
  // =============================================================================

  /// 服务器分配的 Stanza ID（`<stanza-id id="..."/>`）
  ///
  /// 用于 MAM 增量同步的锚点：
  /// - 每条消息由服务器分配唯一且稳定的 stanzaId
  /// - MAM 请求使用 RSM 的 `<after>` 参数引用此 ID
  /// - 比时间戳更可靠，避免时钟偏移和重复问题
  ///
  /// 注意：stanzaId 与消息 ID 不同
  /// - message.id: 客户端生成的消息 ID
  /// - stanzaId: 服务器分配的归档 ID
  final String? stanzaId;

  /// stanza-id 的 'by' 属性（`<stanza-id id="..." by="..."/>`）
  ///
  /// XEP-0359: stanza-id 的唯一性在 (id, by) 元组范围内保证
  /// - 'by' 属性标识生成 stanza-id 的实体地址（通常是服务器或MUC房间）
  /// - 用于更严格的去重：同一 stanzaId 可能在不同 'by' 实体下重复
  ///
  /// Phase 6 改进: 记录 'by' 属性以符合 XEP-0359 规范
  final String? stanzaIdBy;

  // =============================================================================
  // XEP-0045: MUC Invitations
  // =============================================================================

  /// MUC 邀请 - 房间 JID
  final String? mucInviteRoomJid;

  /// MUC 邀请 - 邀请者 JID
  final String? mucInviteFromJid;

  /// MUC 邀请 - 邀请原因
  final String? mucInviteReason;

  /// MUC 邀请 - 房间密码（如果需要）
  final String? mucInvitePassword;

  // =============================================================================
  // 错误处理
  // =============================================================================

  /// 错误类型（'auth', 'cancel', 'continue', 'modify', 'wait'）
  final String? errorType;

  /// 错误条件（如：'recipient-unavailable', 'service-unavailable'）
  final String? errorCondition;

  /// 错误描述文本
  final String? errorText;

  // =============================================================================
  // 构造函数
  // =============================================================================

  const ParsedMessage({
    required this.id,
    required this.from,
    required this.to,
    required this.type,
    this.body,
    this.subject,
    this.thread,
    this.delayedTimestamp,
    this.delayReason,
    this.senderNickname,
    this.chatState,
    this.receiptId,
    this.requestReceipt = false,
    this.replaceId,
    this.replyToId,
    this.markerId,
    this.markerType,
    this.retractedId,
    this.retractReason,
    this.fileUrl,
    this.fileName,
    this.fileSize,
    this.mimeType,
    this.thumbnailUrl,
    this.mediaWidth,
    this.mediaHeight,
    this.mediaDuration,
    this.hints,
    this.errorType,
    this.errorCondition,
    this.errorText,
    this.mamArchiveId,
    this.stanzaId,
    this.stanzaIdBy,
    this.mucInviteRoomJid,
    this.mucInviteFromJid,
    this.mucInviteReason,
    this.mucInvitePassword,
  });

  // =============================================================================
  // 辅助方法
  // =============================================================================

  /// 是否是错误消息
  bool get isError => type == 'error';

  /// 是否是群聊消息
  bool get isGroupChat => type == 'groupchat';

  /// 是否是延迟消息（离线/历史）
  bool get isDelayed => delayedTimestamp != null;

  /// 是否是编辑消息
  bool get isCorrection => replaceId != null;

  /// 是否是回复消息
  bool get isReply => replyToId != null;

  /// 是否是撤回通知
  bool get isRetraction => retractedId != null;

  /// 是否是回执消息
  bool get isReceipt => receiptId != null;

  /// 是否是标记消息（已读等）
  bool get isMarker => markerId != null;

  /// 是否是文件消息
  bool get isFileTransfer => fileUrl != null;

  /// 是否是 MAM 归档消息
  bool get isMamMessage => mamArchiveId != null;

  /// 是否只是聊天状态通知（无实际内容）
  bool get isChatStateOnly => chatState != null && body == null;

  /// 是否是 MUC 邀请消息
  bool get isMucInvitation => mucInviteRoomJid != null;

  /// 是否是群主题变更消息（只有 subject，没有 body）
  ///
  /// 群主题变更消息特征：
  /// - type = 'groupchat'
  /// - subject 不为空
  /// - body 为空
  bool get isSubjectOnly => isGroupChat && subject != null && body == null;

  /// 获取有效时间戳（优先使用 delayedTimestamp）
  DateTime get effectiveTimestamp => delayedTimestamp ?? DateTime.now();

  @override
  String toString() {
    return 'ParsedMessage(id: $id, from: $from, type: $type, body: ${body?.substring(0, body!.length > 20 ? 20 : body!.length)}...)';
  }
}
