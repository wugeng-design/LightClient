/// v2 API 群同步服务
///
/// 职责：
/// - 会话数据同步：将 v2 API 返回的会话数据同步到 ApiGroups 表
/// - 成员数据同步：将 v2 API 返回的成员数据同步到 ApiGroupMembers 表
/// - 用户信息同步：将成员的用户信息保存到 ApiUsers 表
/// - 增量同步：支持 memberVersion 版本号增量同步
///
/// 仅在 [DataSourceMode.apiIncremental] 模式下使用
library;

import 'dart:async';

import 'package:drift/drift.dart' show Value;

import '../../../../core/async/cancellation_token.dart';
import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../conversations/datasources/conversation_api_datasource.dart';
import '../../conversations/datasources/conversation_dto.dart';
import '../../conversations/datasources/member_dto.dart';
import '../../../infrastructure/database/app_database.dart'
    show ApiGroupsCompanion, ApiGroupMembersCompanion;
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/api_group_members_dao.dart';
import '../../../infrastructure/database/daos/api_users_dao.dart';
import '../services/sync_service.dart';

/// v2 API 群同步服务
///
/// 将 v2 API 数据持久化到本地数据库，确保：
/// - 会话列表数据保存到 ApiGroups
/// - 群成员数据保存到 ApiGroupMembers
/// - 用户信息保存到 ApiUsers
///
/// 使用场景：
/// - 首次加载会话列表后（syncConversationsToLocal）
/// - 进入群详情页时（syncGroupMembers）
/// - 下拉刷新时（syncAllGroupMembersBackground）
class ApiGroupSyncService implements SyncService {
  ApiGroupSyncService({
    required ConversationApiDatasource apiDatasource,
    required ApiGroupsDao apiGroupsDao,
    required ApiGroupMembersDao apiGroupMembersDao,
    required ApiUsersDao apiUsersDao,
  })  : _apiDatasource = apiDatasource,
        _apiGroupsDao = apiGroupsDao,
        _apiGroupMembersDao = apiGroupMembersDao,
        _apiUsersDao = apiUsersDao;

  final ConversationApiDatasource _apiDatasource;
  final ApiGroupsDao _apiGroupsDao;
  final ApiGroupMembersDao _apiGroupMembersDao;
  final ApiUsersDao _apiUsersDao;

  @override
  String get name => 'ApiGroupSync';

  // ===========================================================================
  // SyncService 接口实现
  // ===========================================================================

  @override
  Future<bool> sync(CancellationToken token) async {
    // 此服务不用于主同步流程，返回 true
    // 实际同步通过 syncConversationsToLocal 和 syncGroupMembers 触发
    return true;
  }

  @override
  void dispose() {
    // 无需清理资源
  }

  // ===========================================================================
  // 会话数据同步
  // ===========================================================================

  /// 同步会话列表到 ApiGroups 表
  ///
  /// 将 v2 API 返回的会话数据持久化到本地数据库。
  ///
  /// 同步策略：
  /// 1. 遍历所有会话，转换为 ApiGroupsCompanion
  /// 2. 使用 upsert 保存到 ApiGroups 表
  /// 3. 返回需要同步成员的群列表（memberVersion 变化的）
  ///
  /// [conversations] API 返回的会话列表
  /// 返回同步成功的数量
  Future<int> syncConversationsToLocal(List<ConversationDto> conversations) async {
    if (conversations.isEmpty) {
      imLog('📁 ApiGroupSyncService: 无会话需要同步', tag: 'ApiGroupSync');
      return 0;
    }

    imLog(
      '📁 ApiGroupSyncService: 开始同步 ${conversations.length} 个会话到 ApiGroups',
      tag: 'ApiGroupSync',
    );

    final stopwatch = Stopwatch()..start();
    int syncedCount = 0;
    int failedCount = 0;

    for (final conv in conversations) {
      try {
        // 只同步群聊（单聊不需要保存到 ApiGroups）
        if (!conv.isGroup) continue;

        final companion = _toApiGroupsCompanion(conv);
        await _apiGroupsDao.upsertGroup(companion);
        syncedCount++;
      } catch (e) {
        failedCount++;
        imLogWarn(
          '📁 ApiGroupSyncService: 同步会话失败 ${conv.roomBareJid}: $e',
          tag: 'ApiGroupSync',
        );
      }
    }

    stopwatch.stop();
    imLogSuccess(
      '📁 ApiGroupSyncService: 会话同步完成 - 成功 $syncedCount，失败 $failedCount，耗时 ${stopwatch.elapsedMilliseconds}ms',
      tag: 'ApiGroupSync',
    );

    return syncedCount;
  }

  /// 将 ConversationDto 转换为 ApiGroupsCompanion
  ApiGroupsCompanion _toApiGroupsCompanion(ConversationDto dto) {
    final normalizedJid = JidHelper.normalizeBareJid(dto.roomBareJid);

    return ApiGroupsCompanion(
      roomBareJid: Value(normalizedJid),
      conversationId: Value(dto.id), // v21: 保存业务会话 ID
      title: Value(dto.name),
      communityId: dto.communityId != null
          ? Value(dto.communityId)
          : const Value.absent(),
      memberVersion: dto.memberVersion != null
          ? Value(dto.memberVersion!)
          : const Value.absent(),
      myBusinessRole: Value(_mapRoleToString(dto.myRole)),
      status: const Value('active'),
      classId: dto.classId != null ? Value(dto.classId) : const Value.absent(),
      syncedAt: Value(DateTime.now()),
    );
  }

  /// 将角色数值映射为字符串
  String _mapRoleToString(int role) {
    switch (role) {
      case 2:
        return 'owner';
      case 1:
        return 'admin';
      default:
        return 'member';
    }
  }

  // ===========================================================================
  // 成员数据同步
  // ===========================================================================

  /// 同步特定群的成员
  ///
  /// 从 v2 API 获取群成员并同步到本地数据库。
  /// 支持 memberVersion 增量同步：
  /// - 传入 currentVersion 时，只获取版本号之后的变更
  /// - 不传时，获取全量成员
  ///
  /// [conversationId] 业务系统会话 ID
  /// [roomBareJid] 群 JID（用于保存到数据库）
  /// [currentVersion] 当前本地版本号（可选）
  ///
  /// 返回同步结果
  Future<MemberSyncResult> syncGroupMembers({
    required int conversationId,
    required String roomBareJid,
    int? currentVersion,
  }) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);

    imLog(
      '📁 ApiGroupSyncService: 同步群成员 conversationId=$conversationId, version=$currentVersion',
      tag: 'ApiGroupSync',
    );

    try {
      // 1. 获取所有成员（分页）
      final allMembers = <MemberDto>[];
      int page = 1;
      const pageSize = 50;
      bool hasMore = true;
      int latestVersion = currentVersion ?? 0;
      int expectedTotal = 0; // 服务端返回的预期总数
      bool fetchIncomplete = false; // 标记分页获取是否不完整

      while (hasMore) {
        final result = await _apiDatasource.getMembers(
          conversationId: conversationId,
          version: currentVersion,
          page: page,
          pageSize: pageSize,
        );

        // 检查是否为空结果（可能是 API 调用失败）
        if (result.members.isEmpty && page > 1 && hasMore) {
          // 中间页返回空，说明分页获取不完整
          imLogWarn(
            '📁 ApiGroupSyncService: 分页获取中断 (page=$page，已获取 ${allMembers.length} 个)',
            tag: 'ApiGroupSync',
          );
          fetchIncomplete = true;
          break;
        }

        allMembers.addAll(result.members);
        latestVersion = result.version;
        hasMore = result.hasMore;

        // 记录服务端返回的预期总数（取最大值，因为可能有增量）
        if (result.total > expectedTotal) {
          expectedTotal = result.total;
        }

        page++;

        // 安全限制：最多 20 页（1000 个成员）
        if (page > 20) {
          imLogWarn(
            '📁 ApiGroupSyncService: 成员数量过多，达到分页上限',
            tag: 'ApiGroupSync',
          );
          fetchIncomplete = true;
          break;
        }
      }

      if (allMembers.isEmpty) {
        imLog(
          '📁 ApiGroupSyncService: 无成员需要同步 (conversationId=$conversationId)',
          tag: 'ApiGroupSync',
        );
        return MemberSyncResult.empty;
      }

      // 检查获取是否完整：如果获取到的成员数量明显少于预期，不执行软删除
      // 允许 10% 的误差（因为可能有并发变化）
      final isPartialFetch = fetchIncomplete ||
          (expectedTotal > 0 && allMembers.length < expectedTotal * 0.9);

      if (isPartialFetch) {
        imLogWarn(
          '📁 ApiGroupSyncService: 成员获取不完整 (获取 ${allMembers.length}，预期 $expectedTotal)，仅更新不删除',
          tag: 'ApiGroupSync',
        );
      }

      // 2. 保存成员到数据库（传入 isPartialFetch 参数控制是否执行软删除）
      await _saveMembersToLocal(normalizedJid, allMembers, skipSoftDelete: isPartialFetch);

      // 验证：查询数据库中实际的活跃成员数量
      final actualCount = await _apiGroupMembersDao.getActiveMemberCount(normalizedJid);
      if (actualCount != allMembers.length) {
        imLogWarn(
          '📁 ApiGroupSyncService: ⚠️ 数据库验证失败！写入 ${allMembers.length} 个，查询到 $actualCount 个活跃成员',
          tag: 'ApiGroupSync',
        );
      } else {
        imLog(
          '📁 ApiGroupSyncService: ✅ 数据库验证通过，$actualCount 个活跃成员',
          tag: 'ApiGroupSync',
        );
      }

      // 3. 更新 ApiGroups.memberVersion（API 返回的版本）
      await _apiGroupsDao.updateMemberVersion(normalizedJid, latestVersion);

      // 4. 更新 ApiGroups.syncedMemberVersion（v22: 本地已同步版本）
      await _apiGroupsDao.updateSyncedMemberVersion(normalizedJid, latestVersion);

      imLogSuccess(
        '📁 ApiGroupSyncService: 成员同步完成 - ${allMembers.length} 个成员，version=$latestVersion (synced)',
        tag: 'ApiGroupSync',
      );

      return MemberSyncResult(
        total: allMembers.length,
        version: latestVersion,
        hasMore: false,
        members: allMembers,
      );
    } catch (e) {
      imLogError(
        '📁 ApiGroupSyncService: 成员同步失败 (conversationId=$conversationId): $e',
        tag: 'ApiGroupSync',
      );
      return MemberSyncResult.empty;
    }
  }

  /// 保存成员到本地数据库
  ///
  /// [skipSoftDelete] 为 true 时，不执行软删除（不将缺失的成员标记为 inactive）
  /// 用于分页获取不完整时，避免误删成员
  Future<void> _saveMembersToLocal(
    String roomBareJid,
    List<MemberDto> members, {
    bool skipSoftDelete = false,
  }) async {
    imLog(
      '📁 ApiGroupSyncService: 保存成员到本地 - API返回 ${members.length} 个成员',
      tag: 'ApiGroupSync',
    );

    // 1. 转换为 ApiGroupMembersCompanion 列表
    final companions = members.map((m) => _toApiGroupMembersCompanion(roomBareJid, m)).toList();

    // 检查 JID 是否有重复（规范化后）
    final jidSet = <String>{};
    final duplicates = <String>[];
    for (final m in members) {
      final normalizedJid = JidHelper.normalizeBareJid(m.bareJid);
      if (jidSet.contains(normalizedJid)) {
        duplicates.add('${m.userName}($normalizedJid)');
      } else {
        jidSet.add(normalizedJid);
      }
    }
    if (duplicates.isNotEmpty) {
      imLogWarn(
        '📁 ApiGroupSyncService: 发现重复 JID: $duplicates',
        tag: 'ApiGroupSync',
      );
    }

    imLog(
      '📁 ApiGroupSyncService: 转换后 companions=${companions.length}，去重后 jidSet=${jidSet.length}',
      tag: 'ApiGroupSync',
    );

    // 2. 批量同步到 ApiGroupMembers
    await _apiGroupMembersDao.syncMembers(
      roomBareJid,
      companions,
      skipSoftDelete: skipSoftDelete,
    );

    // 3. 保存用户信息到 ApiUsers
    await _saveUserProfiles(members);
  }

  /// 将 MemberDto 转换为 ApiGroupMembersCompanion
  ApiGroupMembersCompanion _toApiGroupMembersCompanion(
    String roomBareJid,
    MemberDto dto,
  ) {
    final normalizedMemberJid = JidHelper.normalizeBareJid(dto.bareJid);

    return ApiGroupMembersCompanion(
      roomBareJid: Value(roomBareJid),
      memberJid: Value(normalizedMemberJid),
      uid: Value(dto.userId),
      businessRole: Value(_mapMemberRoleToString(dto.role)),
      isActive: const Value(true),
      syncedAt: Value(DateTime.now()),
    );
  }

  /// 将成员角色数值映射为字符串
  String _mapMemberRoleToString(int role) {
    switch (role) {
      case 2:
        return 'owner';
      case 1:
        return 'admin';
      default:
        return 'member';
    }
  }

  /// 保存用户信息到 ApiUsers
  Future<void> _saveUserProfiles(List<MemberDto> members) async {
    try {
      for (final m in members) {
        final normalizedJid = JidHelper.normalizeBareJid(m.bareJid);
        await _apiUsersDao.upsertFromApi(
          bareJid: normalizedJid,
          uid: m.userId,
          name: m.userName,
          avatar: m.userAvatar,
          role: _mapMemberRoleToString(m.role),
        );
      }
      imLog(
        '👤 ApiGroupSyncService: 已保存 ${members.length} 个用户信息到 ApiUsers',
        tag: 'ApiGroupSync',
      );
    } catch (e) {
      imLogWarn('👤 ApiGroupSyncService: 保存用户信息失败: $e', tag: 'ApiGroupSync');
    }
  }

  // ===========================================================================
  // 批量成员同步
  // ===========================================================================

  /// 后台批量同步所有群的成员
  ///
  /// 遍历所有需要同步的群，执行成员同步。
  /// 同步判断基于 memberVersion：
  /// - 本地 version < 服务器 version → 需要同步
  /// - memberVersion = 0 → 从未同步过，需要同步
  ///
  /// [token] 取消令牌
  /// [conversations] 会话列表（用于获取 conversationId 和 memberVersion）
  Future<void> syncAllGroupMembersBackground(
    CancellationToken token,
    List<ConversationDto> conversations,
  ) async {
    imLog(
      '📁 ApiGroupSyncService: 开始后台成员同步 (${conversations.length} 个群)',
      tag: 'ApiGroupSync',
    );

    final stopwatch = Stopwatch()..start();
    int syncedCount = 0;
    int skippedCount = 0;
    int failedCount = 0;

    for (final conv in conversations) {
      // 检查取消
      if (token.isCancelled) {
        imLog('📁 ApiGroupSyncService: 成员同步已取消', tag: 'ApiGroupSync');
        break;
      }

      // 只同步群聊
      if (!conv.isGroup) {
        skippedCount++;
        continue;
      }

      try {
        final normalizedJid = JidHelper.normalizeBareJid(conv.roomBareJid);

        // v22: 使用 syncedMemberVersion 判断是否需要同步
        // 先更新 memberVersion（API 返回的版本），再判断是否需要同步
        final serverVersion = conv.memberVersion ?? 0;
        if (serverVersion > 0) {
          await _apiGroupsDao.updateMemberVersion(normalizedJid, serverVersion);
        }

        // 检查是否需要同步：syncedMemberVersion == null 或 < memberVersion
        final needsSync = await _apiGroupsDao.needsMemberSyncV2(normalizedJid);
        if (!needsSync) {
          skippedCount++;
          continue;
        }

        // 执行同步
        await syncGroupMembers(
          conversationId: conv.id,
          roomBareJid: normalizedJid,
          currentVersion: null, // 全量同步，因为 syncedMemberVersion 表明需要同步
        );
        syncedCount++;

        // 避免过快请求
        await Future.delayed(const Duration(milliseconds: 100));
      } catch (e) {
        failedCount++;
        imLogWarn(
          '📁 ApiGroupSyncService: 群成员同步失败 ${conv.name}: $e',
          tag: 'ApiGroupSync',
        );
      }
    }

    stopwatch.stop();
    imLogSuccess(
      '📁 ApiGroupSyncService: 后台成员同步完成 - 同步 $syncedCount，跳过 $skippedCount，失败 $failedCount，耗时 ${stopwatch.elapsedMilliseconds}ms',
      tag: 'ApiGroupSync',
    );
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 检查群是否需要同步成员
  ///
  /// 返回 true 如果：
  /// - 本地无记录
  /// - 本地 memberVersion < 服务器版本
  Future<bool> needsMemberSync(String roomBareJid, int serverVersion) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    return await _apiGroupsDao.needsMemberSync(normalizedJid, serverVersion);
  }

  /// 获取本地存储的 memberVersion
  Future<int?> getLocalMemberVersion(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
    final group = await _apiGroupsDao.getGroup(normalizedJid);
    return group?.memberVersion;
  }

  // ===========================================================================
  // 按 JID 同步单个会话
  // ===========================================================================

  /// 通过 JID 同步单个会话
  ///
  /// 调用 GET /api/v2/im/conversations/by-jid/:jid
  /// 并同步到 ApiGroups 表（群聊）或返回 DTO（单聊）
  ///
  /// 使用场景：
  /// - 从搜索结果进入聊天页（本地无数据）
  /// - 创建群后同步数据
  /// - 从联系人进入新会话
  ///
  /// [roomBareJid] 会话 JID
  /// 返回 ConversationDto 或 null（未找到）
  Future<ConversationDto?> syncConversationByJid(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);

    imLog(
      '📁 ApiGroupSyncService: 按 JID 同步会话 $normalizedJid',
      tag: 'ApiGroupSync',
    );

    try {
      // 1. 调用 API
      final conversation = await _apiDatasource.getConversationByJid(normalizedJid);
      if (conversation == null) {
        imLog('📁 by-jid API 未找到会话: $normalizedJid', tag: 'ApiGroupSync');
        return null;
      }

      // 2. 群聊：同步到 ApiGroups
      if (conversation.isGroup) {
        await syncConversationsToLocal([conversation]);

        // 3. 后台异步同步成员（不阻塞主流程）
        if (conversation.id > 0) {
          _syncMembersBackground(conversation);
        }
      }

      imLogSuccess(
        '📁 ApiGroupSyncService: 会话同步成功 - ${conversation.name} (isGroup=${conversation.isGroup})',
        tag: 'ApiGroupSync',
      );

      return conversation;
    } catch (e) {
      imLogError('📁 ApiGroupSyncService: 按 JID 同步失败: $e', tag: 'ApiGroupSync');
      return null;
    }
  }

  /// 后台异步同步成员（不阻塞主流程）
  void _syncMembersBackground(ConversationDto conversation) {
    Future.microtask(() async {
      try {
        await syncGroupMembers(
          conversationId: conversation.id,
          roomBareJid: conversation.roomBareJid,
        );
        imLog(
          '📁 后台成员同步完成: ${conversation.roomBareJid}',
          tag: 'ApiGroupSync',
        );
      } catch (e) {
        imLogWarn('📁 后台成员同步失败: $e', tag: 'ApiGroupSync');
      }
    });
  }
}
