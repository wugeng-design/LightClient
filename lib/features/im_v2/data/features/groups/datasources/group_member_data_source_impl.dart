/// 群成员数据源实现
///
/// 分为两个实现：
/// - [ApiGroupMemberDataSourceImpl]: 调用 v2 API 获取群成员
/// - [LocalGroupMemberDataSourceImpl]: 本地 DAO 封装（用于查询缓存）
library;

import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../infrastructure/database/app_database.dart';
import '../../../infrastructure/database/daos/api_group_members_dao.dart';
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/api_users_dao.dart';
import '../../../infrastructure/database/daos/vcards_dao.dart';
import '../../conversations/datasources/conversation_api_datasource.dart';
import 'group_member_data_source.dart';
import 'api_group_info.dart';
import '../../../models/business_role.dart';
import '../../../models/member_sync_result.dart';

/// API 群成员数据源实现
///
/// 使用 v2 API 获取群成员:
/// - `/api/v2/im/conversations/:id/members`
///
/// 数据流:
/// 1. 通过 JID 查找 conversationId
/// 2. 调用 v2 API 获取成员
/// 3. 转换为 ApiGroupMemberInfo 返回
class ApiGroupMemberDataSourceImpl implements GroupMemberDataSource {
  final ApiGroupMembersDao _membersDao;
  final ApiGroupsDao _groupsDao;
  final VCardsDao _userCacheDao;
  final ApiUsersDao _apiUsersDao;
  final ConversationApiDatasource _apiDatasource;

  ApiGroupMemberDataSourceImpl({
    required ApiGroupMembersDao membersDao,
    required ApiGroupsDao groupsDao,
    required VCardsDao userCacheDao,
    required ApiUsersDao apiUsersDao,
    required ConversationApiDatasource apiDatasource,
  })  : _membersDao = membersDao,
        _groupsDao = groupsDao,
        _userCacheDao = userCacheDao,
        _apiUsersDao = apiUsersDao,
        _apiDatasource = apiDatasource;

  @override
  Future<List<ApiGroupMemberInfo>> fetchMembersByJid(String roomBareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);

    imLog('📡 ApiGroupMemberDataSource: fetchMembersByJid($normalizedJid)', tag: 'GroupMember');

    try {
      // 1. 通过 JID 查找 conversationId
      final conversation = await _apiDatasource.getConversationByJid(normalizedJid);

      if (conversation == null) {
        imLogWarn('📡 ApiGroupMemberDataSource: 未找到会话 $normalizedJid，使用本地缓存', tag: 'GroupMember');
        return _getFromLocalCache(normalizedJid);
      }

      // 2. 获取当前本地 memberVersion
      final apiGroup = await _groupsDao.getGroup(normalizedJid);
      final localVersion = apiGroup?.memberVersion ?? 0;

      // 3. 调用 v2 API 获取成员（分页获取全部）
      final allMembers = <ApiGroupMemberInfo>[];
      int page = 1;
      const pageSize = 50;
      bool hasMore = true;
      int latestVersion = localVersion;

      while (hasMore) {
        final result = await _apiDatasource.getMembers(
          conversationId: conversation.id,
          version: localVersion > 0 ? localVersion : null,
          page: page,
          pageSize: pageSize,
        );

        // 转换 MemberDto → ApiGroupMemberInfo
        for (final m in result.members) {
          allMembers.add(ApiGroupMemberInfo(
            memberJid: JidHelper.normalizeBareJid(m.bareJid),
            uid: m.userId,
            businessRole: BusinessRole.fromInt(m.role),
            nickname: m.userName,
            avatarUrl: m.userAvatar,
          ));
        }

        latestVersion = result.version;
        hasMore = result.hasMore;
        page++;

        // 安全限制：最多 20 页
        if (page > 20) {
          imLogWarn('📡 ApiGroupMemberDataSource: 成员数量过多，达到分页上限', tag: 'GroupMember');
          break;
        }
      }

      imLogSuccess(
        '📡 ApiGroupMemberDataSource: 获取成员完成 - ${allMembers.length} 个成员，version=$latestVersion',
        tag: 'GroupMember',
      );

      return allMembers;
    } catch (e) {
      imLogError('📡 ApiGroupMemberDataSource: 获取成员失败: $e', tag: 'GroupMember');
      // API 失败时回退到本地缓存
      return _getFromLocalCache(normalizedJid);
    }
  }

  /// 从本地缓存获取成员（API 失败时的 fallback）
  ///
  /// v2.9.1: 改用 ApiUsers 的 name 字段
  Future<List<ApiGroupMemberInfo>> _getFromLocalCache(String roomBareJid) async {
    final membersWithInfo =
        await _membersDao.getActiveMembersWithDetails(roomBareJid);
    return membersWithInfo.map((record) {
      final member = record.member;
      final userInfo = record.userInfo;
      return ApiGroupMemberInfo(
        memberJid: member.memberJid,
        uid: member.uid,
        businessRole: BusinessRole.fromString(member.businessRole),
        nickname: userInfo?.name,
        avatarUrl: userInfo?.avatar,
        joinedAt: member.joinedAt,
      );
    }).toList();
  }

  @override
  Future<List<ApiGroupMemberInfo>> fetchMembersByClassId(int classId) async {
    // TODO: 调用现有班级成员 API
    // final response = await _apiClient.getClassMembers(classId);
    // return response.map((e) => ApiGroupMemberInfo.fromJson(e)).toList();

    imLogWarn('📡 ApiGroupMemberDataSource: fetchMembersByClassId() 使用占位实现', tag: 'GroupMember');

    // 占位：返回空列表
    return [];
  }

  @override
  Future<MemberSyncResult> syncMembers(
    String roomBareJid,
    List<ApiGroupMemberInfo> members,
    int newVersion,
  ) async {
    final bareJid = JidHelper.normalizeBareJid(roomBareJid);

    // v18: businessRole 存在 ApiGroupMembers 表
    final companions = <ApiGroupMembersCompanion>[];
    for (final member in members) {
      companions.add(ApiGroupMembersCompanion(
        roomBareJid: Value(bareJid),
        memberJid: Value(JidHelper.normalizeBareJid(member.memberJid)),
        uid: Value(member.uid),
        businessRole: Value(member.businessRole.value),
        joinedAt: Value(member.joinedAt),
        isActive: const Value(true),
        syncedAt: Value(DateTime.now()),
      ));

      // v2.9.2: 同时写入 ApiUsers 和 VCards（确保查询时能找到用户信息）
      // - ApiUsers: 主要数据源，用于 DAO JOIN 查询
      // - VCards: 兼容旧逻辑，XMPP vCard 缓存
      final normalizedMemberJid = JidHelper.normalizeBareJid(member.memberJid);
      if (member.nickname != null || member.avatarUrl != null) {
        // 写入 ApiUsers（主要数据源）
        await _apiUsersDao.upsertFromApi(
          bareJid: normalizedMemberJid,
          uid: member.uid,
          name: member.nickname,
          avatar: member.avatarUrl,
        );

        // 写入 VCards（兼容旧逻辑）
        await _userCacheDao.upsertVCard(
          bareJid: normalizedMemberJid,
          nickname: member.nickname,
          avatar: member.avatarUrl,
        );
      }
    }

    // 检查是否需要跳过软删除：如果新获取的成员数量明显少于本地现有成员，可能是 API 返回不完整
    final currentActiveCount = await _membersDao.getActiveMemberCount(bareJid);
    final skipSoftDelete = currentActiveCount > 0 && members.length < currentActiveCount * 0.5;

    if (skipSoftDelete) {
      imLogWarn(
        '📡 成员获取可能不完整 (获取 ${members.length}，本地 $currentActiveCount)，仅更新不删除',
        tag: 'GroupMember',
      );
    }

    // 3. 同步到本地（可选跳过软删除）
    final result = await _membersDao.syncMembers(bareJid, companions, skipSoftDelete: skipSoftDelete);

    // 4. 更新版本号
    await _groupsDao.updateMemberVersion(bareJid, newVersion);

    imLogInfo('📡 MemberSync: $bareJid - 新增 ${result.added}，'
        '更新 ${result.updated}，移除 ${result.removed}', tag: 'GroupMember');

    return MemberSyncResult(
      addedCount: result.added,
      updatedCount: result.updated,
      removedCount: result.removed,
      newVersion: newVersion,
      syncedAt: DateTime.now(),
    );
  }

  @override
  Future<bool> needsSync(String roomBareJid, int serverVersion) async {
    return await _groupsDao.needsMemberSync(roomBareJid, serverVersion);
  }

  @override
  Future<MemberSyncResult> refreshAndSync(
    String roomBareJid,
    int newVersion,
  ) async {
    final members = await fetchMembersByJid(roomBareJid);
    return await syncMembers(roomBareJid, members, newVersion);
  }

  @override
  Future<MemberSyncResult> refreshClassMembers(
    String roomBareJid,
    int classId,
    int newVersion,
  ) async {
    final members = await fetchMembersByClassId(classId);
    return await syncMembers(roomBareJid, members, newVersion);
  }
}

/// 本地群成员数据源实现
///
/// 封装 ApiGroupMembersDao，提供本地缓存查询
/// v2.9.1: 改为 JOIN ApiUsers 获取用户信息（apiIncremental 模式）
/// v2.9.3: 添加 VCards fallback（当 ApiUsers.name 为空时）
class LocalGroupMemberDataSourceImpl implements GroupMemberLocalDataSource {
  final ApiGroupMembersDao _membersDao;

  LocalGroupMemberDataSourceImpl({
    required ApiGroupMembersDao membersDao,
  }) : _membersDao = membersDao;

  /// 解析昵称（带 VCards fallback）
  ///
  /// 优先级：
  /// 1. ApiUsers.name（HTTP API 数据）
  /// 2. VCards.nickname（XMPP vCard 数据）
  /// 3. null（无数据）
  String? _resolveNickname(String? apiUserName, String? vcardNickname) {
    // 优先使用 API 数据
    if (apiUserName != null && apiUserName.isNotEmpty) {
      return apiUserName;
    }
    // fallback 到 vCard 数据
    if (vcardNickname != null && vcardNickname.isNotEmpty) {
      return vcardNickname;
    }
    return null;
  }

  @override
  Future<List<ApiGroupMemberInfo>> getActiveMembers(String roomBareJid) async {
    final membersWithInfo =
        await _membersDao.getActiveMembersWithDetails(roomBareJid);

    return membersWithInfo.map((record) {
      final member = record.member;
      final userInfo = record.userInfo;
      final vcard = record.vcard;

      return ApiGroupMemberInfo(
        memberJid: member.memberJid,
        uid: member.uid,
        // v18: businessRole 存在 ApiGroupMembers 表
        businessRole: BusinessRole.fromString(member.businessRole),
        // v2.9.3: 添加 VCards fallback
        nickname: _resolveNickname(userInfo?.name, vcard?.nickname),
        avatarUrl: userInfo?.avatar,
        joinedAt: member.joinedAt,
      );
    }).toList();
  }

  @override
  Future<List<ApiGroupMemberInfo>> getAllMembers(String roomBareJid) async {
    final membersWithInfo =
        await _membersDao.getAllMembersWithDetails(roomBareJid);

    return membersWithInfo.map((record) {
      final member = record.member;
      final userInfo = record.userInfo;

      return ApiGroupMemberInfo(
        memberJid: member.memberJid,
        uid: member.uid,
        // v18: businessRole 存在 ApiGroupMembers 表
        businessRole: BusinessRole.fromString(member.businessRole),
        // v2.9.1: 改用 ApiUsers.name
        nickname: userInfo?.name,
        avatarUrl: userInfo?.avatar,
        joinedAt: member.joinedAt,
      );
    }).toList();
  }

  @override
  Future<int> getMemberCount(String roomBareJid) async {
    return await _membersDao.getActiveMemberCount(roomBareJid);
  }

  @override
  Future<ApiGroupMemberInfo?> getMember(
    String roomBareJid,
    String memberJid,
  ) async {
    // v2.9.1: 使用 JOIN 查询获取用户详情（与 watchActiveMembers 一致）
    final result = await _membersDao.getMemberWithDetails(roomBareJid, memberJid);
    if (result == null) return null;

    final member = result.member;
    final userInfo = result.userInfo;

    return ApiGroupMemberInfo(
      memberJid: member.memberJid,
      uid: member.uid,
      // v18: businessRole 存在 ApiGroupMembers 表
      businessRole: BusinessRole.fromString(member.businessRole),
      // v2.9.1: 改用 ApiUsers.name（与 watchActiveMembers 一致）
      nickname: userInfo?.name,
      avatarUrl: userInfo?.avatar,
      joinedAt: member.joinedAt,
    );
  }

  @override
  Future<ApiGroupMemberInfo?> getMemberByUid(
    String roomBareJid,
    int uid,
  ) async {
    // v2.9.1: 使用 JOIN 查询获取用户详情（与 watchActiveMembers 一致）
    final result = await _membersDao.getMemberByUidWithDetails(roomBareJid, uid);
    if (result == null) return null;

    final member = result.member;
    final userInfo = result.userInfo;

    return ApiGroupMemberInfo(
      memberJid: member.memberJid,
      uid: member.uid,
      // v18: businessRole 存在 ApiGroupMembers 表
      businessRole: BusinessRole.fromString(member.businessRole),
      // v2.9.1: 改用 ApiUsers.name（与 watchActiveMembers 一致）
      nickname: userInfo?.name,
      avatarUrl: userInfo?.avatar,
      joinedAt: member.joinedAt,
    );
  }

  @override
  Stream<List<ApiGroupMemberInfo>> watchActiveMembers(String roomBareJid) {
    return _membersDao.watchActiveMembersWithDetails(roomBareJid).map(
      (records) {
        imLog(
          '📁 LocalGroupMemberDataSource: watchActiveMembers($roomBareJid) 返回 ${records.length} 个成员',
          tag: 'GroupMember',
        );
        return records.map((record) {
          final member = record.member;
          final userInfo = record.userInfo;
          final vcard = record.vcard;

          return ApiGroupMemberInfo(
            memberJid: member.memberJid,
            uid: member.uid,
            // v18: businessRole 存在 ApiGroupMembers 表
            businessRole: BusinessRole.fromString(member.businessRole),
            // v2.9.3: 添加 VCards fallback
            nickname: _resolveNickname(userInfo?.name, vcard?.nickname),
            avatarUrl: userInfo?.avatar,
            joinedAt: member.joinedAt,
          );
        }).toList();
      },
    );
  }
}
