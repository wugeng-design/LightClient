import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../../domain/entities/conversation.dart';
import '../../../../domain/repositories/conversation_repository.dart';
import '../../../infrastructure/database/daos/groups_dao.dart';
import '../../../infrastructure/database/daos/vcards_dao.dart';
import 'conversation_dto.dart';
import 'conversation_list_data_source.dart';
import 'data_source_mode.dart';
import 'member_dto.dart';

/// 纯 XMPP 数据源实现
///
/// 完全基于 XMPP 协议数据，不依赖业务 API：
/// - 会话来源：Conversations 表（由 Bookmarks 同步）
/// - 群组信息：Groups 表（XMPP disco#info）
/// - 用户信息：VCards 表（XEP-0054 vCard）
/// - 成员来源：GroupMembers 表（XMPP Presence）
///
/// 适用场景：
/// - 纯 IM 场景，无业务系统集成
/// - 数据一致性验证的参考数据源
/// - 离线模式（无网络时的本地数据展示）
///
/// 局限性：
/// - 用户信息依赖 vCard 同步，可能不完整
/// - 群成员依赖 Presence 发现，可能有延迟
/// - 无法获取业务扩展字段（classId, communityId 等）
class XmppConversationListSource implements ConversationListDataSource {
  XmppConversationListSource({
    required ConversationRepository conversationRepository,
    required VCardsDao vCardsDao,
    required GroupsDao groupsDao,
  })  : _conversationRepository = conversationRepository,
        _vCardsDao = vCardsDao,
        _groupsDao = groupsDao;

  final ConversationRepository _conversationRepository;
  final VCardsDao _vCardsDao;
  final GroupsDao _groupsDao;

  /// 缓存上一次的会话列表（用于差异检测）
  List<Conversation>? _previousConversations;

  @override
  DataSourceMode get mode => DataSourceMode.xmpp;

  // ===========================================================================
  // 会话列表操作
  // ===========================================================================

  @override
  Future<List<ConversationDto>> fetchConversations() async {
    imLog('📋 XmppSource: fetchConversations', tag: 'DataSource');

    // 获取基础会话列表
    final conversations = await _conversationRepository.getAllConversations();

    // 使用纯 XMPP 数据增强
    final enriched = await _enrichWithXmppData(conversations);

    // 转换为 DTO
    return enriched.map(_conversationToDto).toList();
  }

  @override
  Stream<List<ConversationDto>> watchConversations() {
    imLog('📋 XmppSource: watchConversations', tag: 'DataSource');

    return _conversationRepository.watchConversations().asyncMap((newConversations) async {
      // 判断是否是结构性变化
      final isStructural = _isStructuralChange(_previousConversations, newConversations);

      if (isStructural) {
        // 结构变化：重新增强数据
        imLog('📋 XmppSource: 结构性变化，重新增强数据', tag: 'DataSource');
        final enriched = await _enrichWithXmppData(newConversations);
        _previousConversations = enriched;
        return enriched.map(_conversationToDto).toList();
      } else {
        // 元数据变化：合并之前增强的数据
        imLog('📋 XmppSource: 元数据变化，合并增强数据', tag: 'DataSource');

        if (_previousConversations != null) {
          final enrichedMap = <String, Conversation>{
            for (var conv in _previousConversations!) conv.id: conv,
          };

          final merged = newConversations.map((newConv) {
            final enriched = enrichedMap[newConv.id];
            if (enriched != null) {
              return enriched.copyWith(
                lastMessage: newConv.lastMessage,
                lastMessageTime: newConv.lastMessageTime,
                unreadCount: newConv.unreadCount,
                isPinned: newConv.isPinned,
                isMuted: newConv.isMuted,
                draft: newConv.draft,
              );
            }
            return newConv;
          }).toList();

          _previousConversations = merged;
          return merged.map(_conversationToDto).toList();
        } else {
          _previousConversations = newConversations;
          return newConversations.map(_conversationToDto).toList();
        }
      }
    });
  }

  @override
  Future<ConversationDto?> fetchConversationByJid(String roomBareJid) async {
    final conversation = await _conversationRepository.getConversationByJid(roomBareJid);
    if (conversation == null) return null;

    // 单个会话也需要增强
    final enriched = await _enrichWithXmppData([conversation]);

    return enriched.isNotEmpty ? _conversationToDto(enriched.first) : null;
  }

  // ===========================================================================
  // 群成员操作
  // ===========================================================================

  @override
  Future<MemberSyncResult> fetchMembers({
    required int conversationId,
    int? version,
    int page = 1,
    int pageSize = 20,
  }) async {
    // 纯 XMPP 模式：成员信息来自 GroupMembers 表（Presence 发现）
    // 此处返回空结果，实际成员数据由 GroupMembersDao 提供
    //
    // TODO(xmpp-members): 可以实现从 GroupMembersDao 获取成员列表
    imLog('📋 XmppSource: fetchMembers (XMPP mode uses GroupMembersDao)', tag: 'DataSource');
    return MemberSyncResult.empty;
  }

  // ===========================================================================
  // 同步操作
  // ===========================================================================

  @override
  Future<DataSourceSyncResult> syncToLocal(List<ConversationDto> conversations) async {
    // 纯 XMPP 模式：数据已在本地，由 BookmarksSyncService 同步
    imLog('📋 XmppSource: syncToLocal (no-op in XMPP mode)', tag: 'DataSource');
    return DataSourceSyncResult.empty;
  }

  @override
  Future<List<ConversationDto>> forceRefresh() async {
    // 清除缓存并重新获取
    _previousConversations = null;
    return fetchConversations();
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    _previousConversations = null;
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 使用纯 XMPP 数据增强会话列表
  ///
  /// 与 HybridConversationListSource 的区别：
  /// - 不调用 ImUserInfoService（不触发 API 请求）
  /// - 只使用本地 VCards 和 Groups 表的数据
  Future<List<Conversation>> _enrichWithXmppData(List<Conversation> conversations) async {
    if (conversations.isEmpty) return conversations;

    // 分类：单聊 vs 群聊
    final singleChatJids = conversations
        .where((conv) => !JidHelper.isGroupJid(conv.id))
        .map((conv) => conv.id)
        .toList();

    final groupBareJids = conversations
        .where((conv) => JidHelper.isGroupJid(conv.id))
        .map((conv) => conv.id)
        .toList();

    // 获取 vCard 信息（单聊）
    Map<String, dynamic> vCardsMap = {};
    if (singleChatJids.isNotEmpty) {
      try {
        final vCards = await _vCardsDao.getByJids(singleChatJids);
        vCardsMap = vCards;
      } catch (e) {
        imLogWarn('📋 XmppSource: 获取 vCards 失败: $e', tag: 'DataSource');
      }
    }

    // 获取群组信息（群聊）
    final groupsMap = <String, dynamic>{};
    if (groupBareJids.isNotEmpty) {
      try {
        for (final roomBareJid in groupBareJids) {
          final group = await _groupsDao.getGroup(roomBareJid);
          if (group != null) {
            groupsMap[roomBareJid] = group;
          }
        }
      } catch (e) {
        imLogWarn('📋 XmppSource: 获取群组信息失败: $e', tag: 'DataSource');
      }
    }

    // 重新映射，填充 vCard/群组信息
    return conversations.map((conv) {
      final vCard = vCardsMap[conv.id];
      final groupInfo = groupsMap[conv.id];

      // 如果没有额外信息，直接返回原对象
      if (vCard == null && groupInfo == null) {
        return conv;
      }

      // 有额外信息，更新 name 和 avatarUrl
      String name = conv.name;
      String? avatarUrl = conv.avatarUrl;

      if (vCard != null) {
        // vCard 信息：优先使用 nickname，其次 fullName
        final nickname = vCard.nickname;
        final fullName = vCard.fullName;
        if (nickname != null && nickname.isNotEmpty) {
          name = nickname;
        } else if (fullName != null && fullName.isNotEmpty) {
          name = fullName;
        }
        avatarUrl = vCard.avatar ?? avatarUrl;
      }

      if (groupInfo != null) {
        // 群组信息：使用 Groups.name
        name = groupInfo.name;
        // Groups 表没有 avatar 字段，群头像由 GroupAvatarService 处理
      }

      return conv.copyWith(
        name: name,
        avatarUrl: avatarUrl,
      );
    }).toList();
  }

  /// 判断是否是结构性变化
  bool _isStructuralChange(List<Conversation>? old, List<Conversation> newList) {
    // 首次加载：视为结构变化
    if (old == null) {
      return true;
    }

    // 数量变化：结构变化
    if (old.length != newList.length) {
      return true;
    }

    // 比较会话 ID 集合是否变化
    final oldIds = old.map((c) => c.id).toSet();
    final newIds = newList.map((c) => c.id).toSet();

    // ID 集合不同 → 结构变化
    if (!oldIds.containsAll(newIds) || !newIds.containsAll(oldIds)) {
      return true;
    }

    // ID 集合相同 → 元数据变化
    return false;
  }

  /// 将 Domain Conversation 转换为 ConversationDto
  ///
  /// 注意：纯 XMPP 模式下，业务字段不可用
  ConversationDto _conversationToDto(Conversation conv) {
    // 判断会话类型
    final isGroup = JidHelper.isGroupJid(conv.id);

    return ConversationDto(
      // API 字段（XMPP 模式下不可用）
      id: 0,
      communityId: null,
      name: conv.name,
      type: isGroup
          ? ConversationType.normalGroup.value
          : ConversationType.singleChat.value,
      source: ConversationSource.none.value,
      sourceId: null,
      avatar: conv.avatarUrl,
      memberCount: null,
      memberVersion: null,
      roomBareJid: conv.id,
      muteAll: false,
      myRole: 0,
      myMuted: conv.isMuted,
      // 本地数据
      lastMessage: conv.lastMessage,
      lastMessageTime: conv.lastMessageTime,
      unreadCount: conv.unreadCount,
      isPinned: conv.isPinned,
      draft: conv.draft,
    );
  }
}
