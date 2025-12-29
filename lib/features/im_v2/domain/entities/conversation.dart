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
    this.draft,
    this.updatedAt,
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

  /// 草稿内容（微信风格：显示红色"[草稿]"前缀）
  final String? draft;

  /// 最后更新时间（UTC）
  ///
  /// 数据库自动维护的时间戳，用于追踪会话记录的最后修改时间。
  /// 注意: 与 lastMessageTime 不同，updatedAt 反映的是会话元数据的更新时间
  /// （如置顶、免打扰、草稿等），而非最后消息时间。
  final DateTime? updatedAt;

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
    String? draft,
    DateTime? updatedAt,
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
      draft: draft ?? this.draft,
      updatedAt: updatedAt ?? this.updatedAt,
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
        'unreadCount': unreadCount,
        'isPinned': isPinned,
        'isMuted': isMuted,
        'lastMessage': lastMessage,
        'lastMessageTime': lastMessageTime.toIso8601String(),
        'hasDraft': draft != null,
      };
}
