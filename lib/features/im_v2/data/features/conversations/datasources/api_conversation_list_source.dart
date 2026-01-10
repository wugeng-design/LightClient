import 'dart:async';

import '../../../../core/logging/im_logger.dart';
import '../../../../domain/repositories/conversation_repository.dart';
import '../../communities/community_dto.dart';
import 'conversation_api_datasource.dart';
import 'conversation_dto.dart';
import 'conversation_list_data_source.dart';
import 'data_source_mode.dart';
import 'member_dto.dart';

/// API 增量数据源实现
///
/// 全 API 增量混合模式（目标模式）：
/// - 初始列表：API /api/v2/im/conversations
/// - 实时更新：XMPP 消息/Presence + 本地数据库
/// - 新群发现：XMPP → by-jid API 补充
/// - 成员同步：API /api/v2/im/conversations/:id/members（支持 version 增量）
///
/// 数据流:
/// ```
/// API (初始列表)
///     ↓
/// 本地缓存 (ApiGroups 表)
///     ↓
/// XMPP 实时更新 (消息/Presence)
///     ↓
/// Stream<List<ConversationDto>>
/// ```
///
/// 适用场景：
/// - 完整业务信息需求（communityId, sourceId, memberVersion 等）
/// - 成员列表增量同步
/// - 社区群管理
class ApiConversationListSource implements ConversationListDataSource {
  ApiConversationListSource({
    required ConversationApiDatasource conversationApiDatasource,
    required ConversationRepository conversationRepository,
  })  : _apiDatasource = conversationApiDatasource,
        _conversationRepository = conversationRepository;

  final ConversationApiDatasource _apiDatasource;
  final ConversationRepository _conversationRepository;

  /// API 获取的会话缓存（业务信息）
  final Map<String, ConversationDto> _apiConversationsCache = {};

  /// API 获取的社区缓存
  ///
  /// key: communityId, value: CommunityDto
  /// 用于社区聚合显示（仅 apiIncremental 模式使用）
  final Map<int, CommunityDto> _communitiesCache = {};

  /// 是否已完成首次 API 加载
  bool _initialLoaded = false;

  /// Stream 控制器
  StreamController<List<ConversationDto>>? _streamController;

  /// XMPP 订阅
  StreamSubscription<dynamic>? _xmppSubscription;

  @override
  DataSourceMode get mode => DataSourceMode.apiIncremental;

  // ===========================================================================
  // 社区信息访问
  // ===========================================================================

  /// 获取所有缓存的社区信息
  ///
  /// 用于社区聚合显示
  List<CommunityDto> get communities => _communitiesCache.values.toList();

  /// 通过 communityId 获取社区信息
  CommunityDto? getCommunity(int communityId) => _communitiesCache[communityId];

  // ===========================================================================
  // 会话列表操作
  // ===========================================================================

  @override
  Future<List<ConversationDto>> fetchConversations() async {
    imLog('📋 ApiSource: fetchConversations', tag: 'DataSource');

    try {
      // 1. 从 API 获取会话列表（分页获取全部）
      final apiConversations = await _fetchAllFromApi();

      // 2. 缓存 API 数据
      _apiConversationsCache.clear();
      for (final conv in apiConversations) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }

      // 3. 获取本地数据（lastMessage、unreadCount 等）
      final localConversations =
          await _conversationRepository.getAllConversations();

      // 4. 合并 API 业务数据 + 本地实时数据
      final merged = _mergeApiAndLocalData(apiConversations, localConversations);

      _initialLoaded = true;
      imLog(
        '📋 ApiSource: fetchConversations success, count=${merged.length}',
        tag: 'DataSource',
      );
      return merged;
    } catch (e) {
      imLogError('📋 ApiSource: fetchConversations failed: $e',
          tag: 'DataSource');
      rethrow;
    }
  }

  @override
  Stream<List<ConversationDto>> watchConversations() {
    imLog('📋 ApiSource: watchConversations', tag: 'DataSource');

    // 如果已有 Stream，直接返回
    if (_streamController != null && !_streamController!.isClosed) {
      return _streamController!.stream;
    }

    // 创建新的 Stream 控制器
    _streamController = StreamController<List<ConversationDto>>.broadcast(
      onListen: _onStreamListen,
      onCancel: _onStreamCancel,
    );

    return _streamController!.stream;
  }

  @override
  Future<ConversationDto?> fetchConversationByJid(String roomBareJid) async {
    imLog('📋 ApiSource: fetchConversationByJid($roomBareJid)',
        tag: 'DataSource');

    // 1. 先检查缓存
    if (_apiConversationsCache.containsKey(roomBareJid)) {
      return _apiConversationsCache[roomBareJid];
    }

    // 2. 从 API 获取
    final conversation = await _apiDatasource.getConversationByJid(roomBareJid);

    // 3. 缓存并返回
    if (conversation != null) {
      _apiConversationsCache[roomBareJid] = conversation;
      imLog(
        '📋 ApiSource: fetched new conversation: ${conversation.name}',
        tag: 'DataSource',
      );
    }

    return conversation;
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
    imLog(
      '📋 ApiSource: fetchMembers(id=$conversationId, version=$version)',
      tag: 'DataSource',
    );

    return _apiDatasource.getMembers(
      conversationId: conversationId,
      version: version,
      page: page,
      pageSize: pageSize,
    );
  }

  // ===========================================================================
  // 同步操作
  // ===========================================================================

  @override
  Future<DataSourceSyncResult> syncToLocal(
      List<ConversationDto> conversations) async {
    imLog('📋 ApiSource: syncToLocal(${conversations.length} items)',
        tag: 'DataSource');

    final stopwatch = Stopwatch()..start();

    try {
      // TODO(api-sync): 实现 API 数据同步到 ApiGroups 表
      // 当前阶段只做缓存，后续实现持久化
      for (final conv in conversations) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }

      stopwatch.stop();
      return DataSourceSyncResult.success(
        totalCount: conversations.length,
        newCount: conversations.length,
        updatedCount: 0,
        deletedCount: 0,
        duration: stopwatch.elapsed,
      );
    } catch (e) {
      stopwatch.stop();
      return DataSourceSyncResult.failure(
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    }
  }

  @override
  Future<List<ConversationDto>> forceRefresh() async {
    imLog('📋 ApiSource: forceRefresh', tag: 'DataSource');

    // 清除缓存
    _apiConversationsCache.clear();
    _communitiesCache.clear();
    _initialLoaded = false;

    // 重新获取
    final conversations = await fetchConversations();

    // 通知 Stream 订阅者
    _streamController?.add(conversations);

    return conversations;
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    imLog('📋 ApiSource: dispose', tag: 'DataSource');
    _xmppSubscription?.cancel();
    _streamController?.close();
    _apiConversationsCache.clear();
    _communitiesCache.clear();
    _initialLoaded = false;
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 从 API 获取所有会话（分页）
  ///
  /// 同时缓存返回的社区信息（用于社区聚合显示）
  Future<List<ConversationDto>> _fetchAllFromApi() async {
    final allConversations = <ConversationDto>[];
    int page = 1;
    const pageSize = 50;
    bool hasMore = true;

    // 清除社区缓存，准备重新收集
    _communitiesCache.clear();

    while (hasMore) {
      final response = await _apiDatasource.getConversations(
        page: page,
        pageSize: pageSize,
      );

      if (!response.isSuccess) {
        imLogWarn(
          '📋 ApiSource: API error at page $page: ${response.message}',
          tag: 'DataSource',
        );
        break;
      }

      allConversations.addAll(response.data);

      // 缓存社区信息（通常只在第一页返回，但做增量收集更安全）
      for (final community in response.communities) {
        _communitiesCache[community.id] = community;
      }

      hasMore = response.hasMore;
      page++;

      // 安全限制：最多 20 页（1000 条）
      if (page > 20) {
        imLogWarn('📋 ApiSource: reached max pages limit', tag: 'DataSource');
        break;
      }
    }

    if (_communitiesCache.isNotEmpty) {
      imLog(
        '📋 ApiSource: cached ${_communitiesCache.length} communities',
        tag: 'DataSource',
      );
    }

    return allConversations;
  }

  /// 合并 API 业务数据和本地实时数据
  List<ConversationDto> _mergeApiAndLocalData(
    List<ConversationDto> apiData,
    List<dynamic> localData,
  ) {
    // 创建本地数据映射（id → 本地数据）
    final localMap = <String, dynamic>{};
    for (final local in localData) {
      localMap[local.id] = local;
    }

    // 合并：API 数据 + 本地实时数据
    return apiData.map((api) {
      final local = localMap[api.roomBareJid];
      if (local != null) {
        return api.copyWith(
          lastMessage: local.lastMessage,
          lastMessageTime: local.lastMessageTime,
          unreadCount: local.unreadCount,
          isPinned: local.isPinned,
          draft: local.draft,
        );
      }
      return api;
    }).toList();
  }

  /// Stream 开始监听时
  void _onStreamListen() {
    imLog('📋 ApiSource: Stream listener added', tag: 'DataSource');

    // 订阅 XMPP 本地数据变化
    _xmppSubscription?.cancel();
    _xmppSubscription =
        _conversationRepository.watchConversations().listen((localData) {
      _onLocalDataChanged(localData);
    });

    // 如果尚未加载，触发首次加载
    if (!_initialLoaded) {
      fetchConversations().then((data) {
        _streamController?.add(data);
      }).catchError((e) {
        imLogError('📋 ApiSource: Initial load failed: $e', tag: 'DataSource');
      });
    }
  }

  /// Stream 取消监听时
  void _onStreamCancel() {
    imLog('📋 ApiSource: Stream listener removed', tag: 'DataSource');
    // 保持 XMPP 订阅，以便下次监听时能立即获取数据
  }

  /// 本地数据变化时
  void _onLocalDataChanged(List<dynamic> localData) {
    if (!_initialLoaded || _apiConversationsCache.isEmpty) {
      return;
    }

    imLog('📋 ApiSource: Local data changed, merging...', tag: 'DataSource');

    // 合并 API 缓存 + 新的本地数据
    final merged = _mergeApiAndLocalData(
      _apiConversationsCache.values.toList(),
      localData,
    );

    // 检查是否有新的会话（XMPP 发现但 API 缓存没有的）
    final localJids = localData.map((e) => e.id as String).toSet();
    final apiJids = _apiConversationsCache.keys.toSet();
    final newJids = localJids.difference(apiJids);

    if (newJids.isNotEmpty) {
      imLog(
        '📋 ApiSource: Found ${newJids.length} new conversations from XMPP',
        tag: 'DataSource',
      );
      // 异步获取新会话的业务信息
      _fetchNewConversations(newJids.toList());
    }

    // 推送合并后的数据
    _streamController?.add(merged);
  }

  /// 获取新发现的会话信息
  Future<void> _fetchNewConversations(List<String> jids) async {
    for (final jid in jids) {
      try {
        final conversation = await fetchConversationByJid(jid);
        if (conversation != null) {
          // 更新缓存后，重新推送数据
          final localData =
              await _conversationRepository.getAllConversations();
          final merged = _mergeApiAndLocalData(
            _apiConversationsCache.values.toList(),
            localData,
          );
          _streamController?.add(merged);
        }
      } catch (e) {
        imLogWarn(
          '📋 ApiSource: Failed to fetch conversation $jid: $e',
          tag: 'DataSource',
        );
      }
    }
  }
}
