part of 'parsed_xmpp_stanza.dart';

/// 解析后的 Presence Stanza
///
/// 使用场景:
/// - 用户上线/下线通知
/// - 好友订阅请求（加好友）
/// - 在线状态更新（忙碌、离开等）
/// - 群聊成员进出通知
///
/// 支持的 XEP 扩展:
/// - XEP-0115: Entity Capabilities (实体能力)
/// - XEP-0153: vCard-Based Avatars (头像更新)
/// - XEP-0045: Multi-User Chat (群聊在线状态)
/// - XEP-0012: Last Activity (最后活动时间)
///
/// Presence 类型说明:
/// - null (available): 用户在线
/// - 'unavailable': 用户下线
/// - 'subscribe': 请求订阅（加好友）
/// - 'subscribed': 同意订阅
/// - 'unsubscribe': 取消订阅
/// - 'unsubscribed': 拒绝订阅
/// - 'probe': 探测在线状态
/// - 'error': 错误
///
/// Show 状态说明:
/// - null (available): 在线
/// - 'away': 离开
/// - 'chat': 有空聊天
/// - 'dnd': 请勿打扰 (Do Not Disturb)
/// - 'xa': 长时间离开 (Extended Away)
class ParsedPresence extends ParsedXmppStanza {
  // =============================================================================
  // 基础字段 (RFC 6121)
  // =============================================================================

  /// 发送者 JID
  final String from;

  /// 接收者 JID（可选）
  final String? to;

  /// Presence 类型
  /// - null: 在线 (available)
  /// - 'unavailable': 下线
  /// - 'subscribe': 订阅请求
  /// - 'subscribed': 订阅确认
  /// - 'unsubscribe': 取消订阅
  /// - 'unsubscribed': 拒绝订阅
  /// - 'probe': 探测状态
  /// - 'error': 错误
  final String? type;

  /// 在线状态显示
  /// - null: 在线 (available)
  /// - 'away': 离开
  /// - 'chat': 有空聊天
  /// - 'dnd': 请勿打扰
  /// - 'xa': 长时间离开
  final String? show;

  /// 状态文本（自定义状态消息）
  final String? status;

  /// 优先级 (-128 ~ +127)
  /// 数值越大优先级越高，用于多设备场景
  final int? priority;

  // =============================================================================
  // XEP-0115: Entity Capabilities
  // =============================================================================

  /// Capabilities 哈希算法（如：'sha-1'）
  final String? capsHash;

  /// Capabilities 节点（如：'http://example.com/client'）
  final String? capsNode;

  /// Capabilities 版本字符串
  final String? capsVer;

  // =============================================================================
  // XEP-0153: vCard-Based Avatars
  // =============================================================================

  /// 头像照片的 SHA-1 哈希值
  /// 当哈希值变化时，表示用户更新了头像
  final String? photoHash;

  // =============================================================================
  // XEP-0045: Multi-User Chat (MUC)
  // =============================================================================

  /// 群聊中的角色
  /// - 'moderator': 主持人（可踢人、禁言）
  /// - 'participant': 参与者（可发言）
  /// - 'visitor': 访客（只能看）
  /// - 'none': 无角色
  final String? mucRole;

  /// 群聊中的归属
  /// - 'owner': 群主（最高权限）
  /// - 'admin': 管理员
  /// - 'member': 成员
  /// - 'outcast': 被禁止（黑名单）
  /// - 'none': 无归属
  final String? mucAffiliation;

  /// MUC 状态码列表
  /// 常见状态码:
  /// - 110: 这是你自己的 presence
  /// - 100: 房间非匿名
  /// - 101: 你的 JID 对所有人可见
  /// - 102: 房间配置已更改
  /// - 103: 房间非持久化
  /// - 104: 房间持久化
  /// - 170: 房间日志已启用
  /// - 171: 房间日志已禁用
  /// - 201: 新房间已创建
  /// - 210: 你的昵称已被更改
  /// - 301: 被踢出（banned）
  /// - 303: 昵称已更改
  /// - 307: 被踢出（kicked）
  /// - 321: 因技术原因被移除
  /// - 322: 房间不再存在
  final List<int>? mucStatusCodes;

  /// MUC 真实 JID（如果房间配置允许）
  final String? mucJid;

  // =============================================================================
  // XEP-0012: Last Activity
  // =============================================================================

  /// 最后活动时间（秒，相对于当前）
  final int? lastActivitySeconds;

  // =============================================================================
  // 错误处理
  // =============================================================================

  /// 错误类型
  final String? errorType;

  /// 错误条件
  final String? errorCondition;

  /// 错误描述
  final String? errorText;

  // =============================================================================
  // 构造函数
  // =============================================================================

  const ParsedPresence({
    required this.from,
    this.to,
    this.type,
    this.show,
    this.status,
    this.priority,
    this.capsHash,
    this.capsNode,
    this.capsVer,
    this.photoHash,
    this.mucRole,
    this.mucAffiliation,
    this.mucStatusCodes,
    this.mucJid,
    this.lastActivitySeconds,
    this.errorType,
    this.errorCondition,
    this.errorText,
  });

  // =============================================================================
  // 辅助方法
  // =============================================================================

  /// 是否在线（type 为 null 或非 'unavailable'）
  bool get isOnline => type == null || type != 'unavailable';

  /// 是否下线
  bool get isUnavailable => type == 'unavailable';

  /// 是否是订阅请求
  bool get isSubscribeRequest => type == 'subscribe';

  /// 是否是订阅确认
  bool get isSubscribed => type == 'subscribed';

  /// 是否是取消订阅
  bool get isUnsubscribe => type == 'unsubscribe';

  /// 是否是拒绝订阅
  bool get isUnsubscribed => type == 'unsubscribed';

  /// 是否是错误
  bool get isError => type == 'error';

  /// 是否是群聊 presence（包含 MUC 信息）
  ///
  /// 检测条件（任一满足）：
  /// - mucRole 不为空
  /// - mucAffiliation 不为空
  /// - mucStatusCodes 不为空（服务器发送了状态码）
  bool get isMucPresence =>
      mucRole != null ||
      mucAffiliation != null ||
      (mucStatusCodes != null && mucStatusCodes!.isNotEmpty);

  /// 是否是自己的 presence（MUC 状态码 110）
  bool get isSelfPresence =>
      mucStatusCodes != null && mucStatusCodes!.contains(110);

  /// 是否是新创建的房间（MUC 状态码 201）
  bool get isNewRoom =>
      mucStatusCodes != null && mucStatusCodes!.contains(201);

  /// 是否是昵称变更（MUC 状态码 303）
  bool get isNicknameChange =>
      mucStatusCodes != null && mucStatusCodes!.contains(303);

  /// 是否被踢出（MUC 状态码 301 或 307）
  bool get isKicked =>
      mucStatusCodes != null &&
      (mucStatusCodes!.contains(301) || mucStatusCodes!.contains(307));

  /// 是否房间已解散（MUC 状态码 322）
  ///
  /// 当群主解散房间时，所有成员会收到带有状态码 322 的 unavailable presence
  bool get isRoomDestroyed =>
      mucStatusCodes != null && mucStatusCodes!.contains(322);

  /// 是否有能力信息
  bool get hasCapabilities =>
      capsHash != null && capsNode != null && capsVer != null;

  /// 是否有头像更新
  bool get hasPhotoUpdate => photoHash != null;

  @override
  String toString() {
    return 'ParsedPresence(from: $from, type: $type, show: $show, status: $status)';
  }
}
