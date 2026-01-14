import '../../../data/features/communities/community_dto.dart';
import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../entities/conversation_list_item.dart';

/// 会话列表聚合用例
///
/// 将相同 communityId 的会话聚合为社区项，其他会话保持为普通会话项。
///
/// 聚合规则：
/// 1. 有 communityId 且 source=3（社区群）的会话，按 communityId 分组
/// 2. 每个社区组内：type=2 为公告群，type=1 为普通群
/// 3. 无 communityId 或社区信息缺失的会话，保持为普通会话项
///
/// 使用方式：
/// ```dart
/// final useCase = AggregateConversationsUseCase();
/// final items = useCase.execute(conversations, communities);
/// ```
class AggregateConversationsUseCase {
  /// 执行聚合
  ///
  /// 参数：
  /// - [conversations]: 原始会话列表
  /// - [communities]: 社区信息列表
  ///
  /// 返回：
  /// - 聚合后的列表项，包含 [SingleConversationItem] 和 [CommunityAggregateItem]
  List<ConversationListItem> execute(
    List<ConversationDto> conversations,
    List<CommunityDto> communities,
  ) {
    final result = <ConversationListItem>[];
    final communityGroups = <int, List<ConversationDto>>{};
    final communityMap = <int, CommunityDto>{};

    // 1. 构建社区信息映射
    for (final community in communities) {
      communityMap[community.id] = community;
    }

    // 2. 分类会话：社区群 vs 普通会话
    for (final conv in conversations) {
      // 判断是否为社区群（有 communityId 且 source=3）
      if (conv.communityId != null && conv.isCommunityGroup) {
        communityGroups.putIfAbsent(conv.communityId!, () => []).add(conv);
      } else {
        // 普通会话（单聊/班级群/临时群等）
        result.add(SingleConversationItem(conversation: conv));
      }
    }

    // 3. 处理社区分组
    for (final entry in communityGroups.entries) {
      final communityId = entry.key;
      final groups = entry.value;
      final community = communityMap[communityId];

      if (community != null) {
        // 有社区信息：创建聚合项
        ConversationDto? announcementGroup;
        final otherGroups = <ConversationDto>[];

        for (final group in groups) {
          if (group.isAnnouncementGroup) {
            // 公告群（type=2）
            announcementGroup = group;
          } else {
            // 普通群（type=1）
            otherGroups.add(group);
          }
        }

        // 社区内群聊排序：置顶优先 -> 时间降序
        otherGroups.sort(_compareConversations);

        result.add(CommunityAggregateItem(
          community: community,
          announcementGroup: announcementGroup,
          otherGroups: otherGroups,
        ));
      } else {
        // 社区信息缺失：降级为普通显示
        for (final group in groups) {
          result.add(SingleConversationItem(conversation: group));
        }
      }
    }

    // 4. 排序：置顶优先，然后按最后活动时间降序
    result.sort(_compareItems);

    return result;
  }

  /// 比较两个列表项（用于顶层排序）
  ///
  /// 排序规则：
  /// 1. 置顶项优先（仅 SingleConversationItem 支持置顶）
  /// 2. 按最后活动时间降序（最新的在前）
  /// 3. 无活动时间的排在最后
  int _compareItems(ConversationListItem a, ConversationListItem b) {
    // 置顶项优先
    final aPinned = a is SingleConversationItem && a.isPinned;
    final bPinned = b is SingleConversationItem && b.isPinned;

    if (aPinned && !bPinned) return -1;
    if (!aPinned && bPinned) return 1;

    // 按最后活动时间降序
    final aTime = a.lastActivityTime;
    final bTime = b.lastActivityTime;

    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;

    return bTime.compareTo(aTime);
  }

  /// 比较两个会话（用于社区内排序）
  ///
  /// 排序规则：
  /// 1. 置顶优先
  /// 2. 按最后消息时间降序（最新的在前）
  /// 3. 无消息时间的排在最后
  int _compareConversations(ConversationDto a, ConversationDto b) {
    // 置顶优先
    if (a.isPinned && !b.isPinned) return -1;
    if (!a.isPinned && b.isPinned) return 1;

    // 按最后消息时间降序
    final aTime = a.lastMessageTime;
    final bTime = b.lastMessageTime;

    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;

    return bTime.compareTo(aTime);
  }
}
