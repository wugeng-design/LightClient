import 'package:arise_edx/shared/debug/debuggable.dart';

/// 会话实体
///
/// 用于会话列表展示
/// Phase 11: 简化版本，仅包含 UI 必需字段
class Conversation with Debuggable {
  const Conversation({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.lastMessage,
    required this.lastMessageTime,
    this.unreadCount = 0,
    this.isPinned = false,
    this.isMuted = false,
    this.isGroup = false,
    this.isSystemChat = false,
    this.isAnnouncementGroup = false,
    this.draft,
    this.updatedAt,
    // 权限相关字段
    this.showInputBar = true,
    this.canSpeak = true,
    this.cannotSpeakReason,
  });

  /// 会话标识（单聊: userBareJid, 群聊: roomBareJid）
  ///
  /// 存储为规范化的小写 bareJid 格式
  /// 示例: "123@xmpp.server.com" 或 "room@conference.server.com"
  final String id;

  /// 名称（用户名/群名）
  final String name;

  /// 头像URL（null时显示占位符）
  final String? avatarUrl;

  /// 最后一条消息内容
  final String? lastMessage;

  /// 最后消息时间（UTC）
  final DateTime lastMessageTime;

  /// 未读消息数
  final int unreadCount;

  /// 是否置顶
  final bool isPinned;

  /// 是否免打扰
  final bool isMuted;

  /// 是否群聊
  final bool isGroup;

  /// 是否系统单聊（type=4）
  final bool isSystemChat;

  /// 是否公告群（type=2）
  final bool isAnnouncementGroup;

  /// 草稿内容（微信风格：显示红色"[草稿]"前缀）
  final String? draft;

  /// 最后更新时间（UTC）
  ///
  /// 数据库自动维护的时间戳，用于追踪会话记录的最后修改时间。
  /// 注意: 与 lastMessageTime 不同，updatedAt 反映的是会话元数据的更新时间
  /// （如置顶、免打扰、草稿等），而非最后消息时间。
  final DateTime? updatedAt;

  // ===========================================================================
  // 权限相关字段（由 ConversationDto.toDomain() 计算）
  // ===========================================================================

  /// 是否显示输入栏
  ///
  /// - 系统单聊（source=4）：不显示
  /// - 公告群（type=2）：不显示（所有人只读）
  /// - 其他：显示
  final bool showInputBar;

  /// 是否可以发言
  ///
  /// - 系统单聊：不能发言
  /// - 公告群：不能发言（所有人只读）
  /// - 被禁言：不能发言
  /// - 全员禁言且非管理员：不能发言
  /// - 其他：可以发言
  final bool canSpeak;

  /// 不能发言的原因（用于显示提示）
  ///
  /// 为 null 表示可以发言
  final String? cannotSpeakReason;

  /// 复制并修改部分字段
  Conversation copyWith({
    String? id,
    String? name,
    String? avatarUrl,
    String? lastMessage,
    DateTime? lastMessageTime,
    int? unreadCount,
    bool? isPinned,
    bool? isMuted,
    bool? isGroup,
    bool? isSystemChat,
    bool? isAnnouncementGroup,
    String? draft,
    DateTime? updatedAt,
    bool? showInputBar,
    bool? canSpeak,
    String? cannotSpeakReason,
  }) {
    return Conversation(
      id: id ?? this.id,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageTime: lastMessageTime ?? this.lastMessageTime,
      unreadCount: unreadCount ?? this.unreadCount,
      isPinned: isPinned ?? this.isPinned,
      isMuted: isMuted ?? this.isMuted,
      isGroup: isGroup ?? this.isGroup,
      isSystemChat: isSystemChat ?? this.isSystemChat,
      isAnnouncementGroup: isAnnouncementGroup ?? this.isAnnouncementGroup,
      draft: draft ?? this.draft,
      updatedAt: updatedAt ?? this.updatedAt,
      showInputBar: showInputBar ?? this.showInputBar,
      canSpeak: canSpeak ?? this.canSpeak,
      cannotSpeakReason: cannotSpeakReason ?? this.cannotSpeakReason,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Conversation &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;

  // =========================================================================
  // Debuggable 实现
  // =========================================================================

  @override
  String get debugTitle => 'Conversation: $name';

  @override
  Map<String, dynamic> get debugInfo => {
        'id': id,
        'name': name,
        'isGroup': isGroup,
        'isSystemChat': isSystemChat,
        'isAnnouncementGroup': isAnnouncementGroup,
        'unreadCount': unreadCount,
        'isPinned': isPinned,
        'isMuted': isMuted,
        'lastMessage': lastMessage,
        'lastMessageTime': lastMessageTime.toIso8601String(),
        'hasDraft': draft != null,
        'showInputBar': showInputBar,
        'canSpeak': canSpeak,
        'cannotSpeakReason': cannotSpeakReason,
      };
}
