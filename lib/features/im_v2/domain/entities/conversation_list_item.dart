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

  /// 社区类型
  int get type => community.type;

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
    final latestGroup = _findLatestGroup();
    return latestGroup?.lastMessageTime;
  }

  /// 最新消息内容（来自活动时间最晚的群）
  ///
  /// 用于一级项显示最新消息预览
  String? get lastMessage {
    final latestGroup = _findLatestGroup();
    return latestGroup?.lastMessage;
  }

  /// 最新消息来源群名称
  ///
  /// 用于一级项显示消息来源（如 "[物理班]: 今天上课"）
  String? get lastMessageGroupName {
    final latestGroup = _findLatestGroup();
    return latestGroup?.name;
  }

  /// 最新消息来源群的 roomBareJid
  ///
  /// 用于解析消息发送者昵称
  String? get lastMessageGroupRoomBareJid {
    final latestGroup = _findLatestGroup();
    return latestGroup?.roomBareJid;
  }

  /// 查找最新活动的群
  ConversationDto? _findLatestGroup() {
    ConversationDto? latestGroup;
    DateTime? latest;

    if (announcementGroup?.lastMessageTime != null) {
      latestGroup = announcementGroup;
      latest = announcementGroup!.lastMessageTime;
    }

    for (final group in otherGroups) {
      if (group.lastMessageTime != null) {
        if (latest == null || group.lastMessageTime!.isAfter(latest)) {
          latestGroup = group;
          latest = group.lastMessageTime;
        }
      }
    }

    return latestGroup;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommunityAggregateItem &&
          runtimeType == other.runtimeType &&
          community == other.community &&
          _conversationContentEquals(announcementGroup, other.announcementGroup) &&
          _conversationListContentEquals(otherGroups, other.otherGroups);

  /// 比较两个会话的显示内容是否相等
  ///
  /// 用于 UI 更新检测，比较影响显示的字段：
  /// - roomBareJid: 会话标识
  /// - lastMessage: 最后消息
  /// - lastMessageTime: 最后消息时间
  /// - unreadCount: 未读数
  /// - isPinned: 置顶状态
  /// - name: 群名称
  ///
  /// 注意：这不同于 ConversationDto.== 的 identity 比较
  static bool _conversationContentEquals(ConversationDto? a, ConversationDto? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return a == b;

    return a.roomBareJid == b.roomBareJid &&
        a.lastMessage == b.lastMessage &&
        a.lastMessageTime == b.lastMessageTime &&
        a.unreadCount == b.unreadCount &&
        a.isPinned == b.isPinned &&
        a.name == b.name;
  }

  /// 比较两个会话列表的显示内容是否相等
  static bool _conversationListContentEquals(
      List<ConversationDto> a, List<ConversationDto> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!_conversationContentEquals(a[i], b[i])) return false;
    }
    return true;
  }

  @override
  int get hashCode {
    // v2.9.1: hashCode 必须与 == 保持一致（Dart 契约）
    // == 比较的是内容字段，因此 hashCode 也基于内容字段
    int hash = community.hashCode;

    // announcementGroup 的内容 hash
    if (announcementGroup != null) {
      hash = Object.hash(
        hash,
        announcementGroup!.roomBareJid,
        announcementGroup!.lastMessage,
        announcementGroup!.lastMessageTime,
        announcementGroup!.unreadCount,
        announcementGroup!.isPinned,
        announcementGroup!.name,
      );
    }

    // otherGroups 的内容 hash
    for (final group in otherGroups) {
      hash = Object.hash(
        hash,
        group.roomBareJid,
        group.lastMessage,
        group.lastMessageTime,
        group.unreadCount,
        group.isPinned,
        group.name,
      );
    }

    return hash;
  }

  @override
  String toString() =>
      'CommunityAggregateItem(${community.name}, $groupCount groups)';
}

// =============================================================================
// 聚合缓存（用于优化性能）
// =============================================================================

/// 聚合结果缓存
///
/// 用于优化会话列表性能，避免每次数据变化都全量重新聚合。
///
/// 主要功能：
/// - 缓存社区聚合项，支持 O(1) 查找
/// - 缓存普通会话项，支持快速合并更新
/// - 保存排序后的列表，避免重复排序
///
/// 使用场景：
/// - conversationListItemsProvider: 主列表使用 sortedItems
/// - communityAggregateItemProvider: 社区详情页使用 communityItems[id]
class AggregationCache {
  const AggregationCache({
    required this.communityItems,
    required this.singleItems,
    required this.sortedItems,
    required this.conversationIds,
  });

  /// 社区聚合项映射（communityId -> CommunityAggregateItem）
  ///
  /// 用于社区详情页快速查找
  final Map<int, CommunityAggregateItem> communityItems;

  /// 普通会话项映射（roomBareJid -> SingleConversationItem）
  ///
  /// 用于快速更新普通会话
  final Map<String, SingleConversationItem> singleItems;

  /// 排序后的列表（顶层排序结果）
  ///
  /// 用于主列表显示
  final List<ConversationListItem> sortedItems;

  /// 会话 ID 集合（用于结构变化检测）
  ///
  /// 当集合变化时，需要全量重新聚合
  final Set<String> conversationIds;

  /// 是否为空
  bool get isEmpty => sortedItems.isEmpty;

  /// 列表长度
  int get length => sortedItems.length;

  /// 通过 communityId 获取社区聚合项
  CommunityAggregateItem? getCommunity(int communityId) {
    return communityItems[communityId];
  }

  /// 通过 roomBareJid 获取普通会话项
  SingleConversationItem? getSingle(String roomBareJid) {
    return singleItems[roomBareJid];
  }

  @override
  String toString() =>
      'AggregationCache(communities: ${communityItems.length}, singles: ${singleItems.length}, total: ${sortedItems.length})';
}
