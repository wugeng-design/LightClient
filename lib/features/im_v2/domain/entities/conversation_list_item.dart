import '../../data/features/communities/community_dto.dart';
import '../../data/features/conversations/datasources/conversation_dto.dart';

/// 会话列表项（支持单会话和社区聚合）
///
/// 用于会话列表页面的显示，支持两种类型：
/// - [SingleConversationItem]: 普通会话项（单聊/普通群/班级群/临时群）
/// - [CommunityAggregateItem]: 社区聚合项（包含公告群和普通群）
///
/// 仅在 [DataSourceMode.apiIncremental] 模式下支持社区聚合，
/// 其他模式下所有会话都是 [SingleConversationItem]。
sealed class ConversationListItem {
  /// 最后活动时间（用于排序）
  DateTime? get lastActivityTime;

  /// 未读消息数（用于显示红点/数字）
  int get unreadCount;

  /// 是否置顶
  ///
  /// - [SingleConversationItem]: 对应会话的置顶状态
  /// - [CommunityAggregateItem]: 任一子群置顶则整体置顶
  bool get isPinned;
}

/// 普通会话项
///
/// 包含单个会话的所有信息，适用于：
/// - 单聊（type=0）
/// - 班级群（source=1）
/// - 临时群（source=2）
/// - 非社区普通群
class SingleConversationItem implements ConversationListItem {
  const SingleConversationItem({
    required this.conversation,
  });

  /// 会话数据
  final ConversationDto conversation;

  @override
  DateTime? get lastActivityTime => conversation.lastMessageTime;

  @override
  int get unreadCount => conversation.unreadCount;

  /// 会话 ID（用于导航）
  String get roomBareJid => conversation.roomBareJid;

  /// 会话名称
  String get name => conversation.name;

  /// 头像 URL
  String? get avatar => conversation.avatar;

  /// 是否置顶
  @override
  bool get isPinned => conversation.isPinned;

  /// 最后一条消息
  String? get lastMessage => conversation.lastMessage;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SingleConversationItem &&
          runtimeType == other.runtimeType &&
          conversation == other.conversation;

  @override
  int get hashCode => conversation.hashCode;

  @override
  String toString() => 'SingleConversationItem(${conversation.name})';
}

/// 社区聚合项
///
/// 将相同 communityId 的会话聚合为一行显示：
/// - 显示社区名称和群数量
/// - 未读数为所有子群的未读数之和
/// - 点击进入社区详情页，显示公告群和普通群列表
class CommunityAggregateItem implements ConversationListItem {
  const CommunityAggregateItem({
    required this.community,
    this.announcementGroup,
    this.otherGroups = const [],
  });

  /// 社区信息
  final CommunityDto community;

  /// 公告群（type=2 且 source=3）
  ///
  /// 一个社区最多有一个公告群，用于发布社区通知
  final ConversationDto? announcementGroup;

  /// 其他群（type=1 且 source=3）
  ///
  /// 社区下的普通群列表
  final List<ConversationDto> otherGroups;

  /// 社区 ID
  int get communityId => community.id;

  /// 社区名称
  String get name => community.name;

  /// 社区类型名称（如：培训社区）
  String get typeName => community.typeDisplayName;

  /// 头像文字（取名字前1-2个字符）
  String get avatarText => community.avatarText;

  /// 群数量
  int get groupCount => (announcementGroup != null ? 1 : 0) + otherGroups.length;

  /// 是否置顶（任一子群置顶则整体置顶）
  @override
  bool get isPinned {
    if (announcementGroup?.isPinned == true) return true;
    return otherGroups.any((g) => g.isPinned);
  }

  /// 所有会话列表（公告群在前）
  List<ConversationDto> get allConversations {
    final result = <ConversationDto>[];
    if (announcementGroup != null) {
      result.add(announcementGroup!);
    }
    result.addAll(otherGroups);
    return result;
  }

  @override
  int get unreadCount {
    int total = announcementGroup?.unreadCount ?? 0;
    for (final group in otherGroups) {
      total += group.unreadCount;
    }
    return total;
  }

  @override
  DateTime? get lastActivityTime {
    DateTime? latest;

    if (announcementGroup?.lastMessageTime != null) {
      latest = announcementGroup!.lastMessageTime;
    }

    for (final group in otherGroups) {
      if (group.lastMessageTime != null) {
        if (latest == null || group.lastMessageTime!.isAfter(latest)) {
          latest = group.lastMessageTime;
        }
      }
    }

    return latest;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommunityAggregateItem &&
          runtimeType == other.runtimeType &&
          community == other.community;

  @override
  int get hashCode => community.hashCode;

  @override
  String toString() =>
      'CommunityAggregateItem(${community.name}, $groupCount groups)';
}
