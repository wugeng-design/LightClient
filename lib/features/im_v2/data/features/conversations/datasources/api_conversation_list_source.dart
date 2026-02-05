import 'dart:async';

import '../../../../core/async/cancellation_token.dart';
import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../../domain/repositories/conversation_repository.dart';
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/api_users_dao.dart';
import '../../../infrastructure/database/daos/conversations_dao.dart';
import '../../../infrastructure/database/daos/messages_dao.dart';
import '../../../infrastructure/database/daos/vcards_dao.dart';
import '../../communities/community_dto.dart';
import '../../sync/api/api_group_sync_service.dart';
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
    required ApiGroupSyncService apiGroupSyncService,
    required ApiGroupsDao apiGroupsDao,
    required ApiUsersDao apiUsersDao,
    required VCardsDao vCardsDao,
    required ConversationsDao conversationsDao,
    required MessagesDao messagesDao,
  })  : _apiDatasource = conversationApiDatasource,
        _conversationRepository = conversationRepository,
        _apiGroupSyncService = apiGroupSyncService,
        _apiGroupsDao = apiGroupsDao,
        _apiUsersDao = apiUsersDao,
        _vCardsDao = vCardsDao,
        _conversationsDao = conversationsDao,
        _messagesDao = messagesDao;

  final ConversationApiDatasource _apiDatasource;
  final ConversationRepository _conversationRepository;
  final ApiGroupSyncService _apiGroupSyncService;
  final ApiGroupsDao _apiGroupsDao;
  final ApiUsersDao _apiUsersDao;
  final VCardsDao _vCardsDao;
  final ConversationsDao _conversationsDao;
  final MessagesDao _messagesDao;

  /// API 获取的会话缓存（业务信息）
  final Map<String, ConversationDto> _apiConversationsCache = {};

  /// API 获取的社区缓存
  ///
  /// key: communityId, value: CommunityDto
  /// 用于社区聚合显示（仅 apiIncremental 模式使用）
  final Map<int, CommunityDto> _communitiesCache = {};

  /// 用户主动隐藏的会话（内存缓存）
  ///
  /// key: 规范化后的 JID（小写）
  /// value: 隐藏时间
  ///
  /// 持久化到数据库的 conversations.hiddenAt 字段：
  /// - 启动时从数据库加载
  /// - 隐藏时写入数据库
  /// - 收到晚于 hiddenAt 的新消息时从数据库清除
  final Map<String, DateTime> _hiddenJidsCache = {};

  /// 是否已完成首次 API 加载
  bool _initialLoaded = false;

  /// 是否已触发后台成员同步
  bool _memberSyncTriggered = false;

  /// 取消令牌（用于后台成员同步）
  CancellationToken _cancellationToken = CancellationToken();

  /// Stream 控制器
  StreamController<List<ConversationDto>>? _streamController;

  /// XMPP 订阅
  StreamSubscription<dynamic>? _xmppSubscription;

  /// 标记是否有待处理的本地数据更新
  ///
  /// 解决竞态条件：MAM 消息持久化可能在 fetchConversations 执行期间完成，
  /// 此时 _initialLoaded = false，导致 _onLocalDataChanged 被跳过。
  /// 设置此标志后，在 fetchConversations 完成时会重新获取最新的本地数据。
  bool _hasPendingLocalUpdate = false;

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
      // 重置待处理更新标志
      _hasPendingLocalUpdate = false;

      // 1. 从 API 获取会话列表（分页获取全部）
      final fetchResult = await _fetchAllFromApi();

      // 2. 获取本地数据（lastMessage、unreadCount 等）
      var localConversations =
          await _conversationRepository.getAllConversations();

      // 3. 过滤掉用户隐藏的会话
      final filteredApiConversations = fetchResult.conversations.where((conv) {
        final normalizedJid = conv.roomBareJid.toLowerCase();
        return !_hiddenJidsCache.containsKey(normalizedJid);
      }).toList();

      // 4. 合并 API 业务数据 + 本地实时数据
      var merged = _mergeApiAndLocalData(filteredApiConversations, localConversations);

      // 4.1 🔧 修复：保留本地会话（API 可能未返回某些会话）
      // 同时保留本地单聊和群聊，避免初始加载时群聊消失
      final apiJids = filteredApiConversations
          .map((c) => c.roomBareJid.toLowerCase())
          .toSet();
      final localChatsToPreserve = <ConversationDto>[];
      for (final local in localConversations) {
        final jid = local.id.toLowerCase();
        // 本地有但 API 没有的会话（且未被用户隐藏）
        if (!apiJids.contains(jid) && !_hiddenJidsCache.containsKey(jid)) {
          if (!JidHelper.isGroupJid(jid)) {
            // 单聊：从 VCards/ApiUsers 获取信息
            final singleChatDto = await _createSingleChatDto(jid);
            if (singleChatDto != null) {
              localChatsToPreserve.add(singleChatDto);
              imLog(
                '📋 ApiSource: [初始加载] 保留本地单聊: ${singleChatDto.name}',
                tag: 'DataSource',
              );
            }
          } else {
            // 群聊：使用本地数据创建临时 DTO
            final groupDto = await _createLocalGroupDto(local);
            if (groupDto != null) {
              localChatsToPreserve.add(groupDto);
              imLog(
                '📋 ApiSource: [初始加载] 保留本地群聊: ${groupDto.name}',
                tag: 'DataSource',
              );
            }
          }
        }
      }
      merged.addAll(localChatsToPreserve);

      // 5. 成功后才更新缓存
      _apiConversationsCache.clear();
      for (final conv in filteredApiConversations) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }
      // 5.1 本地会话也加入缓存（避免后续更新时丢失）
      for (final conv in localChatsToPreserve) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }
      _communitiesCache
        ..clear()
        ..addAll(fetchResult.communities);

      _initialLoaded = true;

      // 6. 检查是否有待处理的本地更新（MAM 消息在 API 请求期间到达）
      // 如果有，重新获取本地数据并合并，确保使用最新数据
      if (_hasPendingLocalUpdate) {
        imLog(
          '📋 ApiSource: 检测到待处理的本地更新，重新获取最新数据',
          tag: 'DataSource',
        );
        _hasPendingLocalUpdate = false;
        localConversations = await _conversationRepository.getAllConversations();
        merged = _mergeApiAndLocalData(
          filteredApiConversations,
          localConversations,
        );

        // 🔧 修复：重新执行"保留本地会话"逻辑
        // MAM 消息可能带来新的本地群聊，需要保留
        localChatsToPreserve.clear();
        for (final local in localConversations) {
          final jid = local.id.toLowerCase();
          if (!apiJids.contains(jid) && !_hiddenJidsCache.containsKey(jid)) {
            if (!JidHelper.isGroupJid(jid)) {
              final singleChatDto = await _createSingleChatDto(jid);
              if (singleChatDto != null) {
                localChatsToPreserve.add(singleChatDto);
                _apiConversationsCache[singleChatDto.roomBareJid] = singleChatDto;
              }
            } else {
              final groupDto = await _createLocalGroupDto(local);
              if (groupDto != null) {
                localChatsToPreserve.add(groupDto);
                _apiConversationsCache[groupDto.roomBareJid] = groupDto;
                imLog(
                  '📋 ApiSource: [待处理更新] 保留本地群聊: ${groupDto.name}',
                  tag: 'DataSource',
                );
              }
            }
          }
        }
        merged.addAll(localChatsToPreserve);
      }

      imLog(
        '📋 ApiSource: fetchConversations success, count=${merged.length}',
        tag: 'DataSource',
      );
      return merged;
    } catch (e) {
      imLogError('📋 ApiSource: fetchConversations failed: $e',
          tag: 'DataSource');
      // 失败时不清除缓存，保留旧数据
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
      // 1. 调用 ApiGroupSyncService 持久化到数据库
      final syncedCount = await _apiGroupSyncService.syncConversationsToLocal(conversations);

      // 2. 更新内存缓存
      for (final conv in conversations) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }

      stopwatch.stop();
      return DataSourceSyncResult.success(
        totalCount: conversations.length,
        newCount: syncedCount,
        updatedCount: 0,
        deletedCount: 0,
        duration: stopwatch.elapsed,
      );
    } catch (e) {
      stopwatch.stop();
      imLogError('📋 ApiSource: syncToLocal failed: $e', tag: 'DataSource');
      return DataSourceSyncResult.failure(
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    }
  }

  @override
  Future<List<ConversationDto>> forceRefresh() async {
    imLog('📋 ApiSource: forceRefresh', tag: 'DataSource');

    // 取消当前的后台同步，重新创建 token
    _cancellationToken.cancel();
    _cancellationToken = CancellationToken();

    try {
      // 1. 从 API 获取会话列表（不清除旧缓存，失败时保留旧数据）
      final fetchResult = await _fetchAllFromApi();

      // 2. 获取本地数据
      final localConversations =
          await _conversationRepository.getAllConversations();

      // 3. 过滤掉用户隐藏的群聊
      final filteredApiConversations = fetchResult.conversations.where((conv) {
        final normalizedJid = conv.roomBareJid.toLowerCase();
        return !_hiddenJidsCache.containsKey(normalizedJid);
      }).toList();

      // 4. 合并数据
      final merged = _mergeApiAndLocalData(filteredApiConversations, localConversations);

      // 4.1 保留本地会话（API 可能未返回某些会话）
      // 🔧 修复：同时保留本地单聊和群聊，避免下拉刷新后群聊消失
      final apiJids = filteredApiConversations
          .map((c) => c.roomBareJid.toLowerCase())
          .toSet();
      final localChatsToPreserve = <ConversationDto>[];
      for (final local in localConversations) {
        final jid = local.id.toLowerCase();
        // 本地有但 API 没有的会话（且未被用户隐藏）
        if (!apiJids.contains(jid) && !_hiddenJidsCache.containsKey(jid)) {
          if (!JidHelper.isGroupJid(jid)) {
            // 单聊：从 VCards/ApiUsers 获取信息
            final singleChatDto = await _createSingleChatDto(jid);
            if (singleChatDto != null) {
              localChatsToPreserve.add(singleChatDto);
              imLog(
                '📋 ApiSource: Preserved local single chat: ${singleChatDto.name}',
                tag: 'DataSource',
              );
            }
          } else {
            // 🔧 修复：群聊也保留，使用本地数据创建临时 DTO
            // 防止群聊因 API 未返回而消失
            final groupDto = await _createLocalGroupDto(local);
            if (groupDto != null) {
              localChatsToPreserve.add(groupDto);
              imLog(
                '📋 ApiSource: Preserved local group chat: ${groupDto.name}',
                tag: 'DataSource',
              );
            }
          }
        }
      }
      merged.addAll(localChatsToPreserve);

      // 5. 成功后才更新缓存
      _apiConversationsCache.clear();
      for (final conv in filteredApiConversations) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }
      // 5.1 本地会话也加入缓存（避免刷新后丢失）
      for (final conv in localChatsToPreserve) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }
      _communitiesCache
        ..clear()
        ..addAll(fetchResult.communities);
      _initialLoaded = true;

      // 5. 同步到本地数据库
      await syncToLocal(merged);

      // 6. 触发后台成员同步（forceRefresh 时强制重新同步）
      _triggerBackgroundMemberSync(merged, force: true);

      // 8. 通知 Stream 订阅者
      _streamController?.add(merged);

      imLog(
        '📋 ApiSource: forceRefresh success, count=${merged.length}',
        tag: 'DataSource',
      );
      return merged;
    } catch (e) {
      imLogError('📋 ApiSource: forceRefresh failed: $e', tag: 'DataSource');
      // 失败时不清除缓存，保留旧数据
      rethrow;
    }
  }

  /// 刷新特定社区的会话
  ///
  /// 仅获取指定社区的会话，更新缓存并通知 UI
  ///
  /// 参数:
  /// - communityId: 社区 ID
  ///
  /// 返回:
  /// - 该社区下的所有会话（已合并本地数据）
  Future<List<ConversationDto>> refreshCommunity(int communityId) async {
    imLog('📋 ApiSource: refreshCommunity($communityId)', tag: 'DataSource');

    try {
      // 1. 从 API 获取该社区的会话
      final response = await _apiDatasource.getConversations(
        page: 1,
        pageSize: 100, // 社区内群数量通常较少
        communityId: communityId,
      );

      if (!response.isSuccess) {
        throw Exception('API error: ${response.message}');
      }

      final communityConversations = response.data;
      imLog(
        '📋 ApiSource: refreshCommunity got ${communityConversations.length} conversations',
        tag: 'DataSource',
      );

      // 2. 更新社区信息缓存
      for (final community in response.communities) {
        _communitiesCache[community.id] = community;
      }

      // 3. 更新会话缓存（替换该社区的会话）
      // 先移除旧的该社区会话
      _apiConversationsCache.removeWhere((_, conv) => conv.communityId == communityId);
      // 添加新的会话
      for (final conv in communityConversations) {
        _apiConversationsCache[conv.roomBareJid] = conv;
      }

      // 4. 获取本地数据并合并
      final localConversations = await _conversationRepository.getAllConversations();
      final merged = _mergeApiAndLocalData(
        _apiConversationsCache.values.toList(),
        localConversations,
      );

      // 5. 通知 Stream 订阅者
      _streamController?.add(merged);

      // 6. 触发后台成员同步（仅该社区的群）
      _triggerBackgroundMemberSyncForCommunity(communityConversations);

      // 7. 返回该社区的会话（已合并本地数据）
      return merged.where((c) => c.communityId == communityId).toList();
    } catch (e) {
      imLogError('📋 ApiSource: refreshCommunity failed: $e', tag: 'DataSource');
      rethrow;
    }
  }

  @override
  void hideConversation(String conversationBareJid) {
    final normalizedJid = conversationBareJid.toLowerCase();
    imLog('📋 ApiSource: hideConversation($normalizedJid)', tag: 'DataSource');

    final now = DateTime.now();

    // 1. 更新内存缓存
    _hiddenJidsCache[normalizedJid] = now;

    // 2. 持久化到数据库（异步，不阻塞 UI）
    _conversationsDao.hideConversation(normalizedJid).catchError((e) {
      imLogError('📋 ApiSource: 持久化隐藏状态失败: $e', tag: 'DataSource');
    });

    // 3. 从 API 缓存移除
    _apiConversationsCache.remove(normalizedJid);
    // 也尝试移除原始大小写的 key（以防万一）
    _apiConversationsCache.remove(conversationBareJid);

    // 4. 立即推送更新后的列表（乐观更新）
    if (_streamController != null && !_streamController!.isClosed) {
      _conversationRepository.getAllConversations().then((localData) {
        final merged = _mergeApiAndLocalData(
          _apiConversationsCache.values.toList(),
          localData,
        );
        _streamController?.add(merged);
        imLog(
          '📋 ApiSource: 会话已隐藏，列表更新 count=${merged.length}',
          tag: 'DataSource',
        );
      });
    }
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    imLog('📋 ApiSource: dispose', tag: 'DataSource');

    // 取消后台成员同步
    _cancellationToken.cancel();
    _cancellationToken = CancellationToken();

    _xmppSubscription?.cancel();
    _streamController?.close();
    _apiConversationsCache.clear();
    _communitiesCache.clear();
    _hiddenJidsCache.clear();
    _initialLoaded = false;
    _memberSyncTriggered = false;
    _hasPendingLocalUpdate = false;
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 从 API 获取所有会话（分页）
  ///
  /// 同时返回社区信息（用于社区聚合显示）
  /// 注意：此方法不直接更新缓存，由调用者在成功后更新
  ///
  /// 🔧 修复：添加基于 JID 的去重，防止分页边界或 API 返回重复数据
  Future<_FetchResult> _fetchAllFromApi() async {
    final allConversations = <ConversationDto>[];
    final seenJids = <String>{}; // 🔧 去重：已添加的 JID 集合
    final communities = <int, CommunityDto>{};
    int page = 1;
    const pageSize = 50;
    bool hasMore = true;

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
        // 第一页失败则抛出异常，后续页失败则返回已获取的数据
        if (page == 1) {
          throw Exception('API error: ${response.message}');
        }
        break;
      }

      // 🔧 去重：只添加未见过的会话
      for (final conv in response.data) {
        final normalizedJid = conv.roomBareJid.toLowerCase();
        if (!seenJids.contains(normalizedJid)) {
          seenJids.add(normalizedJid);
          allConversations.add(conv);
        } else {
          imLogWarn(
            '📋 ApiSource: 跳过重复会话 jid=$normalizedJid',
            tag: 'DataSource',
          );
        }
      }

      // 收集社区信息（通常只在第一页返回，但做增量收集更安全）
      for (final community in response.communities) {
        communities[community.id] = community;
      }

      hasMore = response.hasMore;
      page++;

      // 安全限制：最多 20 页（1000 条）
      if (page > 20) {
        imLogWarn('📋 ApiSource: reached max pages limit', tag: 'DataSource');
        break;
      }
    }

    if (communities.isNotEmpty) {
      imLog(
        '📋 ApiSource: fetched ${communities.length} communities',
        tag: 'DataSource',
      );
    }

    return _FetchResult(
      conversations: allConversations,
      communities: communities,
    );
  }

  /// 合并 API 业务数据和本地实时数据
  ///
  /// 注意：JID 需要规范化（小写）后进行匹配，因为：
  /// - API 返回的 roomBareJid 可能包含大写字母
  /// - 本地数据库的 bareJid 已规范化为小写
  List<ConversationDto> _mergeApiAndLocalData(
    List<ConversationDto> apiData,
    List<dynamic> localData,
  ) {
    // 创建本地数据映射（规范化的 id → 本地数据）
    final localMap = <String, dynamic>{};
    for (final local in localData) {
      // local.id 已经是规范化的 bareJid
      localMap[local.id] = local;
    }

    // 🔍 诊断：输出本地数据和 API 数据的匹配情况
    imLog(
      '📋 Merge: API会话=${apiData.length}, 本地会话=${localData.length}',
      tag: 'DataSource',
    );

    int matchedCount = 0;
    int unmatchedCount = 0;

    // 合并：API 数据 + 本地实时数据
    final result = apiData.map((api) {
      // 规范化 API 的 roomBareJid 以匹配本地数据
      final normalizedJid = api.roomBareJid.toLowerCase();
      final local = localMap[normalizedJid];
      if (local != null) {
        matchedCount++;
        return api.copyWith(
          lastMessage: local.lastMessage,
          lastMessageTime: local.lastMessageTime,
          unreadCount: local.unreadCount,
          isPinned: local.isPinned,
          draft: local.draft,
        );
      } else {
        unmatchedCount++;
        // 🔍 诊断：输出未匹配的群（非社区群）
        if (!api.isCommunityGroup) {
          imLog(
            '📋 Merge: 非社区群未匹配本地数据 name=${api.name}, jid=$normalizedJid, type=${api.type}',
            tag: 'DataSource',
          );
        }
      }
      return api;
    }).toList();

    imLog(
      '📋 Merge: 匹配=$matchedCount, 未匹配=$unmatchedCount',
      tag: 'DataSource',
    );

    return result;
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
    // 先加载隐藏会话列表，再获取会话数据（确保过滤正确）
    if (!_initialLoaded) {
      _loadHiddenConversations().then((_) => fetchConversations()).then((data) {
        _streamController?.add(data);

        // 首次加载后，同步会话数据到本地数据库
        syncToLocal(data);

        // 触发后台成员同步（不阻塞 UI）
        _triggerBackgroundMemberSync(data);
      }).catchError((e) async {
        imLogError('📋 ApiSource: Initial load failed: $e', tag: 'DataSource');

        // 🔧 修复：API 失败时回退到本地缓存，避免 UI 永远 loading
        // 优先从 ApiGroups 表加载完整业务数据（之前 API 成功时已持久化）
        imLog('📋 ApiSource: 回退到本地缓存', tag: 'DataSource');
        try {
          final cachedDtos = await _loadFromLocalCache();

          if (cachedDtos.isNotEmpty) {
            _streamController?.add(cachedDtos);
            imLog(
              '📋 ApiSource: 使用本地缓存 (${cachedDtos.length} 条，含业务数据)',
              tag: 'DataSource',
            );

            // 更新内存缓存
            for (final dto in cachedDtos) {
              _apiConversationsCache[dto.roomBareJid] = dto;
            }
            _initialLoaded = true;
          } else {
            // 本地缓存也没数据，返回空列表（避免永久 loading）
            _streamController?.add([]);
            imLog('📋 ApiSource: 本地无缓存数据，返回空列表', tag: 'DataSource');
          }
        } catch (localError) {
          // 本地缓存也获取失败，将错误传递给 Stream
          imLogError(
            '📋 ApiSource: 本地缓存获取也失败: $localError',
            tag: 'DataSource',
          );
          _streamController?.addError(e);
        }
      });
    }
  }

  /// 触发后台成员同步
  ///
  /// 首次加载会话列表后，在后台同步所有群的成员信息。
  ///
  /// 参数：
  /// - [force]: 是否强制同步（用于 forceRefresh）
  ///
  /// 防抖机制：
  /// - 同步进行中时，新的非强制请求会被忽略
  /// - 强制请求会取消当前同步并开始新的同步
  void _triggerBackgroundMemberSync(
    List<ConversationDto> conversations, {
    bool force = false,
  }) {
    // 非强制请求：如果已触发过，直接返回
    if (!force && _memberSyncTriggered) return;

    // 强制请求：取消当前同步
    if (force && _memberSyncTriggered) {
      imLog('📋 ApiSource: 取消当前同步，开始新的同步', tag: 'DataSource');
      _cancellationToken.cancel();
      _cancellationToken = CancellationToken();
    }

    _memberSyncTriggered = true;

    imLog('📋 ApiSource: 触发后台成员同步 (force=$force)', tag: 'DataSource');

    // 异步执行，不阻塞
    _apiGroupSyncService
        .syncAllGroupMembersBackground(_cancellationToken, conversations)
        .then((_) {
      // 同步完成后重置标志，允许下次同步
      _memberSyncTriggered = false;
      imLog('📋 ApiSource: 后台成员同步完成', tag: 'DataSource');
    }).catchError((e) {
      // 同步失败也重置标志
      _memberSyncTriggered = false;
      imLogWarn('📋 ApiSource: 后台成员同步失败: $e', tag: 'DataSource');
    });
  }

  /// 触发后台成员同步（仅指定会话）
  ///
  /// 社区刷新时使用，仅同步该社区下的群成员
  /// 每次刷新都会触发（不受 _memberSyncTriggered 限制）
  void _triggerBackgroundMemberSyncForCommunity(List<ConversationDto> conversations) {
    if (conversations.isEmpty) return;

    imLog(
      '📋 ApiSource: 触发社区成员同步 (${conversations.length} groups)',
      tag: 'DataSource',
    );

    // 异步执行，不阻塞
    _apiGroupSyncService
        .syncAllGroupMembersBackground(_cancellationToken, conversations)
        .catchError((e) {
      imLogWarn('📋 ApiSource: 社区成员同步失败: $e', tag: 'DataSource');
    });
  }

  /// Stream 取消监听时
  void _onStreamCancel() {
    imLog('📋 ApiSource: Stream listener removed', tag: 'DataSource');
    // 保持 XMPP 订阅，以便下次监听时能立即获取数据
  }

  /// 本地数据变化时
  void _onLocalDataChanged(List<dynamic> localData) {
    // 如果尚未完成首次加载，标记有待处理的更新
    // 这样 fetchConversations 完成后会重新获取最新数据
    if (!_initialLoaded) {
      _hasPendingLocalUpdate = true;
      imLog(
        '📋 ApiSource: 本地数据变化（首次加载中），标记待处理',
        tag: 'DataSource',
      );
      return;
    }

    if (_apiConversationsCache.isEmpty) {
      return;
    }

    imLog('📋 ApiSource: Local data changed, merging...', tag: 'DataSource');

    // 检查隐藏的会话是否有新消息（需要重新显示）
    // 只有消息时间晚于 hiddenAt 才会取消隐藏
    final localMap = <String, dynamic>{};
    for (final local in localData) {
      localMap[(local.id as String).toLowerCase()] = local;
    }

    final unhiddenJids = <String>[];
    for (final entry in _hiddenJidsCache.entries.toList()) {
      final hiddenJid = entry.key;
      final hiddenAt = entry.value;
      final local = localMap[hiddenJid];

      if (local != null) {
        // 检查消息时间是否晚于隐藏时间
        final lastMessageTime = local.lastMessageTime as DateTime?;
        if (lastMessageTime != null && lastMessageTime.isAfter(hiddenAt)) {
          // 有新消息，取消隐藏
          _hiddenJidsCache.remove(hiddenJid);
          unhiddenJids.add(hiddenJid);

          // 持久化到数据库（异步）
          _conversationsDao.unhideConversation(hiddenJid).catchError((e) {
            imLogError('📋 ApiSource: 持久化取消隐藏失败: $e', tag: 'DataSource');
          });

          imLog(
            '📋 ApiSource: 会话 $hiddenJid 有新消息（$lastMessageTime > $hiddenAt），取消隐藏',
            tag: 'DataSource',
          );
        }
      }
    }
    if (unhiddenJids.isNotEmpty) {
      imLog(
        '📋 ApiSource: ${unhiddenJids.length} 个隐藏会话有新消息，重新显示',
        tag: 'DataSource',
      );
      // 异步获取这些会话的业务信息
      _fetchNewConversations(unhiddenJids);
    }

    // 合并 API 缓存 + 新的本地数据
    final merged = _mergeApiAndLocalData(
      _apiConversationsCache.values.toList(),
      localData,
    );

    // 检查是否有新的会话（XMPP 发现但 API 缓存没有的）
    final localJids = localMap.keys.toSet();
    final apiJids = _apiConversationsCache.keys.map((k) => k.toLowerCase()).toSet();
    final newJids = localJids.difference(apiJids).difference(_hiddenJidsCache.keys.toSet());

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
  ///
  /// 分两类处理：
  /// - 群聊 JID：从 API 获取业务信息
  /// - 单聊 JID：从 VCards 获取联系人信息（API 不支持创建单聊）
  Future<void> _fetchNewConversations(List<String> jids) async {
    bool hasNewConversation = false;

    for (final jid in jids) {
      try {
        // 单聊 JID：从 VCards 获取联系人信息
        if (!JidHelper.isGroupJid(jid)) {
          final singleChatDto = await _createSingleChatDto(jid);
          if (singleChatDto != null) {
            _apiConversationsCache[jid] = singleChatDto;
            hasNewConversation = true;
            imLog(
              '📋 ApiSource: Created single chat from VCard: ${singleChatDto.name}',
              tag: 'DataSource',
            );
          }
          continue;
        }

        // 群聊 JID：从 API 获取
        final conversation = await fetchConversationByJid(jid);
        if (conversation != null) {
          hasNewConversation = true;
        }
      } catch (e) {
        imLogWarn(
          '📋 ApiSource: Failed to fetch conversation $jid: $e',
          tag: 'DataSource',
        );
      }
    }

    // 有新会话时，重新合并并推送数据
    if (hasNewConversation) {
      final localData = await _conversationRepository.getAllConversations();
      final merged = _mergeApiAndLocalData(
        _apiConversationsCache.values.toList(),
        localData,
      );
      _streamController?.add(merged);
    }
  }

  /// 创建单聊会话 DTO
  ///
  /// 用于用户主动创建的单聊，这类单聊不在 API 返回列表中。
  ///
  /// 数据源优先级（apiIncremental 模式）：
  /// 1. ApiUsers 业务数据（name, avatar）
  /// 2. VCards XMPP 数据（nickname, fullName, avatar）
  /// 3. 不允许显示 uid 或 bareJid 作为名称
  Future<ConversationDto?> _createSingleChatDto(String bareJid) async {
    try {
      // 1. 优先从 ApiUsers 获取业务数据
      final apiUser = await _apiUsersDao.getByBareJid(bareJid);

      // 2. 回退到 VCards 获取 XMPP 数据
      final vCard = await _vCardsDao.getByBareJid(bareJid);

      // 从本地 Conversations 获取实时数据
      final localConv = await _conversationRepository.getConversationByJid(bareJid);

      // 构建单聊 DTO
      // 名称优先级：ApiUser name > vCard nickname > vCard fullName
      // 注意：不允许显示 uid 或 bareJid 作为名称
      String? name;
      if (apiUser?.name?.isNotEmpty == true) {
        name = apiUser!.name!;
      } else if (vCard?.nickname?.isNotEmpty == true) {
        name = vCard!.nickname!;
      } else if (vCard?.fullName?.isNotEmpty == true) {
        name = vCard!.fullName!;
      }

      // 头像优先级：ApiUser avatar > vCard avatar
      final avatar = apiUser?.avatar?.isNotEmpty == true
          ? apiUser!.avatar
          : vCard?.avatar;

      // 如果没有有效名称，返回 null（不显示无名称的单聊）
      if (name == null || name.isEmpty) {
        imLogWarn(
          '📋 ApiSource: No valid name for single chat $bareJid, skipping',
          tag: 'DataSource',
        );
        return null;
      }

      return ConversationDto(
        id: 0, // 单聊无 API id
        communityId: null,
        name: name,
        type: ConversationType.singleChat.value, // type=0 单聊
        sourceId: null,
        avatar: avatar,
        memberCount: 2, // 单聊固定 2 人
        memberVersion: null,
        roomBareJid: bareJid,
        muteAll: false,
        myRole: 0, // 单聊无角色概念
        myMuted: localConv?.isMuted ?? false,
        lastMessage: localConv?.lastMessage,
        lastMessageTime: localConv?.lastMessageTime ?? DateTime.now(),
        unreadCount: localConv?.unreadCount ?? 0,
        isPinned: localConv?.isPinned ?? false,
        draft: localConv?.draft,
      );
    } catch (e) {
      imLogWarn(
        '📋 ApiSource: Failed to create single chat DTO for $bareJid: $e',
        tag: 'DataSource',
      );
      return null;
    }
  }

  /// 🔧 修复：从本地 Conversation 数据创建群聊 DTO
  ///
  /// 当 API 未返回某个群聊但本地数据库有记录时使用。
  /// 确保用户发送消息后返回会话列表时，群聊不会消失。
  ///
  /// 数据来源优先级：
  /// 1. ApiGroups 表（如果有）：业务数据（conversationId, communityId 等）
  /// 2. 本地 Conversation 数据：实时数据（lastMessage, unreadCount 等）
  Future<ConversationDto?> _createLocalGroupDto(dynamic localConv) async {
    try {
      final bareJid = localConv.id as String;

      // 0. 获取 lastMessage：优先用本地会话数据，为空则从 Messages 表查询
      String? lastMessage = localConv.lastMessage as String?;
      DateTime lastMessageTime = localConv.lastMessageTime as DateTime? ?? DateTime.now();
      if (lastMessage == null || lastMessage.isEmpty) {
        final lastMsg = await _messagesDao.getLastMessage(bareJid);
        if (lastMsg != null) {
          lastMessage = lastMsg.body;
          lastMessageTime = DateTime.fromMillisecondsSinceEpoch(lastMsg.timestamp, isUtc: true);
          imLog(
            '📋 ApiSource: 从 Messages 表补充 lastMessage for $bareJid',
            tag: 'DataSource',
          );
        }
      }

      // 1. 尝试从 ApiGroups 表获取业务数据
      final apiGroup = await _apiGroupsDao.getGroup(bareJid);

      if (apiGroup != null) {
        // 有 ApiGroups 缓存，使用业务数据
        int type;
        if (apiGroup.classId != null) {
          type = ConversationType.classGroup.value;
        } else {
          type = ConversationType.normalGroup.value;
        }

        int myRole = 0;
        if (apiGroup.myBusinessRole == 'admin' || apiGroup.myBusinessRole == 'teacher') {
          myRole = 1;
        }

        // 🔧 修复：群名优先级 apiGroup.title > localConv.name > 兜底"群聊"
        final localName = localConv.name as String?;
        String groupName;
        if (apiGroup.title.isNotEmpty) {
          groupName = apiGroup.title;
        } else if (localName?.isNotEmpty == true) {
          groupName = localName!;
        } else {
          // 兜底：显示"群聊"（不显示人数，因为可能不准确）
          groupName = '群聊';
          imLog(
            '📋 ApiSource: 使用兜底群名 "$groupName" for $bareJid',
            tag: 'DataSource',
          );
        }

        return ConversationDto(
          id: apiGroup.conversationId ?? 0,
          communityId: apiGroup.communityId,
          name: groupName,
          type: type,
          sourceId: apiGroup.classId,
          avatar: null,
          memberCount: null,
          memberVersion: apiGroup.memberVersion,
          roomBareJid: bareJid,
          muteAll: false,
          myRole: myRole,
          myMuted: localConv.isMuted ?? false,
          lastMessage: lastMessage,
          lastMessageTime: lastMessageTime,
          unreadCount: localConv.unreadCount ?? 0,
          isPinned: localConv.isPinned ?? false,
          draft: localConv.draft,
        );
      }

      // 2. 没有 ApiGroups 缓存，使用本地 Conversation 数据创建基本 DTO
      // 群名使用 localConv.name（可能来自 XMPP presence 或之前的同步）
      final localName = localConv.name as String?;
      String groupName;
      if (localName?.isNotEmpty == true) {
        groupName = localName!;
      } else {
        // 兜底：显示"群聊"
        groupName = '群聊';
        imLog(
          '📋 ApiSource: 使用兜底群名 "$groupName" for $bareJid (no ApiGroups)',
          tag: 'DataSource',
        );
      }

      return ConversationDto(
        id: 0,
        communityId: null,
        name: groupName,
        type: ConversationType.normalGroup.value,
        sourceId: null,
        avatar: localConv.avatarUrl,
        memberCount: null,
        memberVersion: null,
        roomBareJid: bareJid,
        muteAll: false,
        myRole: 0,
        myMuted: localConv.isMuted ?? false,
        lastMessage: lastMessage,
        lastMessageTime: lastMessageTime,
        unreadCount: localConv.unreadCount ?? 0,
        isPinned: localConv.isPinned ?? false,
        draft: localConv.draft,
      );
    } catch (e) {
      imLogWarn(
        '📋 ApiSource: Failed to create local group DTO: $e',
        tag: 'DataSource',
      );
      return null;
    }
  }

  /// 从本地 ApiGroups 表加载业务数据（API 失败回退用）
  ///
  /// 当 API 超时但 XMPP 连接成功时，使用此方法从本地缓存加载完整业务数据。
  /// 数据来源：
  /// - ApiGroups 表：业务数据（conversationId, communityId, memberVersion 等）
  /// - Conversations 表：实时数据（lastMessage, unreadCount 等）
  Future<List<ConversationDto>> _loadFromLocalCache() async {
    // 1. 从 ApiGroups 表读取业务数据
    final apiGroups = await _apiGroupsDao.getVisibleGroups();

    if (apiGroups.isEmpty) {
      imLog('📋 ApiSource: ApiGroups 表无缓存数据', tag: 'DataSource');
      return [];
    }

    // 2. 从 Conversations 表读取实时数据
    final localConversations =
        await _conversationRepository.getAllConversations();
    final localMap = <String, dynamic>{};
    for (final local in localConversations) {
      localMap[local.id] = local;
    }

    // 3. 合并：ApiGroups（业务）+ Conversations（实时）
    final result = apiGroups.map((group) {
      final local = localMap[group.roomBareJid];

      // 推断会话类型
      int type;
      if (group.classId != null) {
        type = ConversationType.classGroup.value; // 班级群
      } else {
        type = ConversationType.normalGroup.value; // 普通群
      }

      // 解析业务角色到 myRole
      int myRole = 0;
      if (group.myBusinessRole == 'admin' || group.myBusinessRole == 'teacher') {
        myRole = 1; // 管理员
      }

      return ConversationDto(
        id: group.conversationId ?? 0,
        communityId: group.communityId,
        name: group.title,
        type: type,
        sourceId: group.classId,
        avatar: null, // ApiGroups 不存头像
        memberCount: null,
        memberVersion: group.memberVersion,
        roomBareJid: group.roomBareJid,
        muteAll: false,
        myRole: myRole,
        myMuted: local?.isMuted ?? false,
        lastMessage: local?.lastMessage,
        lastMessageTime: local?.lastMessageTime,
        unreadCount: local?.unreadCount ?? 0,
        isPinned: local?.isPinned ?? false,
        draft: local?.draft,
      );
    }).toList();

    imLog(
      '📋 ApiSource: 从本地缓存加载 ${result.length} 条会话',
      tag: 'DataSource',
    );

    return result;
  }

  /// 从数据库加载隐藏的会话
  ///
  /// 在 DataSource 启动时调用，恢复持久化的隐藏状态
  /// 必须在 fetchConversations 之前完成，确保过滤正确
  Future<void> _loadHiddenConversations() async {
    try {
      final hiddenMap = await _conversationsDao.getHiddenConversations();
      _hiddenJidsCache.addAll(hiddenMap);
      imLog(
        '📋 ApiSource: 从数据库加载 ${hiddenMap.length} 个隐藏会话',
        tag: 'DataSource',
      );
    } catch (e) {
      imLogError('📋 ApiSource: 加载隐藏会话失败: $e', tag: 'DataSource');
    }
  }
}

/// API 获取结果
///
/// 包含会话列表和社区信息，用于缓存更新
class _FetchResult {
  final List<ConversationDto> conversations;
  final Map<int, CommunityDto> communities;

  const _FetchResult({
    required this.conversations,
    required this.communities,
  });
}
