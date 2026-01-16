import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../../domain/entities/conversation.dart';
import '../../../../domain/repositories/contact_repository.dart';
import '../../../../domain/repositories/conversation_repository.dart';
import '../../../infrastructure/database/daos/groups_dao.dart';
import '../../../repositories/conversation_repository_impl.dart';
import 'conversation_dto.dart';
import 'conversation_list_data_source.dart';
import 'data_source_mode.dart';
import 'member_dto.dart';

/// 混合数据源实现（ClassId + XMPP）
///
/// 当前默认数据源模式，封装 Phase 26 的实现逻辑：
/// - 会话来源：XMPP Bookmarks（通过 ConversationRepository）
/// - 班级群成员：业务 API（/api/classes/{classId}/members）
/// - 用户信息：ApiUsers + VCards
///
/// 设计目标：
/// - 封装现有 conversationProvider 逻辑
/// - 提供统一的数据源抽象接口
/// - 支持未来切换到其他数据源模式
///
/// 依赖注入：
/// - ConversationRepository: 基础会话数据访问
/// - ContactRepository: 联系人信息（用于单聊）
/// - GroupsDao: 群组信息（用于群聊）
/// - ImUserInfoService: 用户信息同步服务
/// - currentUserUid: 当前用户 UID
class HybridConversationListSource implements ConversationListDataSource {
  HybridConversationListSource({
    required ConversationRepository conversationRepository,
    required ContactRepository? contactRepository,
    required GroupsDao? groupsDao,
    required dynamic imUserInfoService,
    required int currentUserUid,
  })  : _conversationRepository = conversationRepository,
        _contactRepository = contactRepository,
        _groupsDao = groupsDao,
        _imUserInfoService = imUserInfoService,
        _currentUserUid = currentUserUid;

  final ConversationRepository _conversationRepository;
  final ContactRepository? _contactRepository;
  final GroupsDao? _groupsDao;
  final dynamic _imUserInfoService;
  final int _currentUserUid;

  /// 缓存上一次的会话列表（用于差异检测）
  List<Conversation>? _previousConversations;

  @override
  DataSourceMode get mode => DataSourceMode.hybridClassId;

  // ===========================================================================
  // 会话列表操作
  // ===========================================================================

  @override
  Future<List<ConversationDto>> fetchConversations() async {
    imLog('📋 HybridSource: fetchConversations', tag: 'DataSource');

    // 获取基础会话列表
    final conversations = await _conversationRepository.getAllConversations();

    // 异步增强（联系人/群组信息）
    final enriched = await ConversationRepositoryImpl.enrichConversations(
      conversations: conversations,
      contactRepository: _contactRepository,
      groupsDao: _groupsDao,
      imUserInfoService: _imUserInfoService,
      currentUserUid: _currentUserUid,
    );

    // 转换为 DTO
    return enriched.map(_conversationToDto).toList();
  }

  @override
  Stream<List<ConversationDto>> watchConversations() {
    imLog('📋 HybridSource: watchConversations', tag: 'DataSource');

    // 复用 conversation_provider.dart 的 asyncMap 逻辑
    return _conversationRepository.watchConversations().asyncMap((newConversations) async {
      // 判断是否是结构性变化
      final isStructural = _isStructuralChange(_previousConversations, newConversations);

      if (isStructural) {
        // 结构变化：调用 enrichConversations
        imLog('📋 HybridSource: 结构性变化，调用 enrichConversations', tag: 'DataSource');
        final enriched = await ConversationRepositoryImpl.enrichConversations(
          conversations: newConversations,
          contactRepository: _contactRepository,
          groupsDao: _groupsDao,
          imUserInfoService: _imUserInfoService,
          currentUserUid: _currentUserUid,
        );
        _previousConversations = enriched;
        return enriched.map(_conversationToDto).toList();
      } else {
        // 元数据变化：合并之前增强的数据
        imLog('📋 HybridSource: 元数据变化，合并增强数据', tag: 'DataSource');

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
    final enriched = await ConversationRepositoryImpl.enrichConversations(
      conversations: [conversation],
      contactRepository: _contactRepository,
      groupsDao: _groupsDao,
      imUserInfoService: _imUserInfoService,
      currentUserUid: _currentUserUid,
    );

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
    // HybridClassId 模式：班级群成员通过班级 API 获取
    // 此方法在该模式下不直接使用，成员同步由 ImUserInfoService 处理
    //
    // TODO(api-groups): 实现 ApiGroups 获取 classId 后，集成班级成员同步
    imLog('📋 HybridSource: fetchMembers not implemented in hybrid mode', tag: 'DataSource');
    return MemberSyncResult.empty;
  }

  // ===========================================================================
  // 同步操作
  // ===========================================================================

  @override
  Future<DataSourceSyncResult> syncToLocal(List<ConversationDto> conversations) async {
    // HybridClassId 模式：数据已经在本地，无需额外同步
    // 会话数据由 BookmarksSyncService 同步
    imLog('📋 HybridSource: syncToLocal (no-op in hybrid mode)', tag: 'DataSource');
    return DataSourceSyncResult.empty;
  }

  @override
  Future<List<ConversationDto>> forceRefresh() async {
    // 清除缓存并重新获取
    _previousConversations = null;
    return fetchConversations();
  }

  @override
  void hideConversation(String conversationBareJid) {
    // HybridClassId 模式：会话列表直接来自本地数据库
    // 删除会话后数据库 Stream 会自动触发更新，无需额外操作
    imLog('📋 HybridSource: hideConversation($conversationBareJid)', tag: 'DataSource');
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

  /// 判断是否是结构性变化
  ///
  /// 从 conversation_provider.dart 提取的逻辑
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
  /// 注意：HybridClassId 模式下，部分 API 字段无法填充
  /// 这些字段（id, communityId, source, sourceId, memberVersion, myRole, muteAll）
  /// 需要从 ApiGroups 表获取，但当前模式下不可用
  ConversationDto _conversationToDto(Conversation conv) {
    // 判断会话类型
    final isGroup = JidHelper.isGroupJid(conv.id);

    return ConversationDto(
      // API 字段（HybridClassId 模式下部分不可用）
      id: 0, // 业务 ID 不可用，使用 roomBareJid 作为主键
      communityId: null,
      name: conv.name,
      type: isGroup
          ? ConversationType.normalGroup.value
          : ConversationType.singleChat.value,
      sourceId: null,
      avatar: conv.avatarUrl,
      memberCount: null,
      memberVersion: null,
      roomBareJid: conv.id,
      muteAll: false, // 全员禁言信息不可用
      myRole: 0, // 角色信息不可用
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
