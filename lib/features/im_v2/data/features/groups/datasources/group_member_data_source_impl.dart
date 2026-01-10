/// 群成员数据源实现
///
/// 分为两个实现：
/// - [ApiGroupMemberDataSourceImpl]: 调用业务 API（API 就绪后使用）
/// - [LocalGroupMemberDataSourceImpl]: 本地 DAO 封装（用于查询缓存）
library;

import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../infrastructure/database/app_database.dart';
import '../../../infrastructure/database/daos/api_group_members_dao.dart';
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/vcards_dao.dart';
import 'group_member_data_source.dart';
import 'api_group_info.dart';
import '../../../models/business_role.dart';
import '../../../models/member_sync_result.dart';

/// API 群成员数据源实现
///
/// 调用业务 API 获取群成员
/// 目前使用占位实现，待 API 就绪后替换
class ApiGroupMemberDataSourceImpl implements GroupMemberDataSource {
  final ApiGroupMembersDao _membersDao;
  final ApiGroupsDao _groupsDao;
  final VCardsDao _userCacheDao;
  // TODO: 添加 API Client 依赖
  // final GroupApiClient _apiClient;

  ApiGroupMemberDataSourceImpl({
    required ApiGroupMembersDao membersDao,
    required ApiGroupsDao groupsDao,
    required VCardsDao userCacheDao,
    // required GroupApiClient apiClient,
  })  : _membersDao = membersDao,
        _groupsDao = groupsDao,
        _userCacheDao = userCacheDao;
  // _apiClient = apiClient;

  @override
  Future<List<ApiGroupMemberInfo>> fetchMembersByJid(String roomBareJid) async {
    // TODO: 替换为真实 API 调用
    // final response = await _apiClient.getGroupMembers(roomBareJid);
    // return response.map((e) => ApiGroupMemberInfo.fromJson(e)).toList();

    imLogWarn('📡 ApiGroupMemberDataSource: fetchMembersByJid() 使用占位实现', tag: 'GroupMember');

    // 占位：返回本地缓存数据（v16: 使用 WithDetails 获取 role）
    final membersWithCache =
        await _membersDao.getActiveMembersWithDetails(roomBareJid);
    return membersWithCache.map((record) {
      final member = record.member;
      final cache = record.userCache;
      return ApiGroupMemberInfo(
        memberJid: member.memberJid,
        uid: member.uid,
        // v18: businessRole 存在 ApiGroupMembers 表
        businessRole: BusinessRole.fromString(member.businessRole ?? 'member'),
        nickname: cache?.nickname,
        avatarUrl: cache?.avatar,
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

      // v18: VCards 只存 XMPP vCard 数据（无 role）
      if (member.nickname != null || member.avatarUrl != null) {
        await _userCacheDao.upsertVCard(
          bareJid: member.memberJid,
          nickname: member.nickname,
          avatar: member.avatarUrl,
        );
      }
    }

    // 3. 同步到本地（包含软删除）
    final result = await _membersDao.syncMembers(bareJid, companions);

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
/// v18: 从 VCards 获取用户信息
class LocalGroupMemberDataSourceImpl implements GroupMemberLocalDataSource {
  final ApiGroupMembersDao _membersDao;
  final VCardsDao _userCacheDao;

  LocalGroupMemberDataSourceImpl({
    required ApiGroupMembersDao membersDao,
    required VCardsDao userCacheDao,
  })  : _membersDao = membersDao,
        _userCacheDao = userCacheDao;

  @override
  Future<List<ApiGroupMemberInfo>> getActiveMembers(String roomBareJid) async {
    final membersWithCache =
        await _membersDao.getActiveMembersWithDetails(roomBareJid);

    return membersWithCache.map((record) {
      final member = record.member;
      final cache = record.userCache;

      return ApiGroupMemberInfo(
        memberJid: member.memberJid,
        uid: member.uid,
        // v18: businessRole 存在 ApiGroupMembers 表
        businessRole: BusinessRole.fromString(member.businessRole ?? 'member'),
        nickname: cache?.nickname,
        avatarUrl: cache?.avatar,
        joinedAt: member.joinedAt,
      );
    }).toList();
  }

  @override
  Future<List<ApiGroupMemberInfo>> getAllMembers(String roomBareJid) async {
    final membersWithCache =
        await _membersDao.getAllMembersWithDetails(roomBareJid);

    return membersWithCache.map((record) {
      final member = record.member;
      final cache = record.userCache;

      return ApiGroupMemberInfo(
        memberJid: member.memberJid,
        uid: member.uid,
        // v18: businessRole 存在 ApiGroupMembers 表
        businessRole: BusinessRole.fromString(member.businessRole ?? 'member'),
        nickname: cache?.nickname,
        avatarUrl: cache?.avatar,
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
    final member = await _membersDao.getMember(roomBareJid, memberJid);
    if (member == null) return null;

    final cache = await _userCacheDao.getByBareJid(memberJid);

    return ApiGroupMemberInfo(
      memberJid: member.memberJid,
      uid: member.uid,
      // v18: businessRole 存在 ApiGroupMembers 表
      businessRole: BusinessRole.fromString(member.businessRole ?? 'member'),
      nickname: cache?.nickname,
      avatarUrl: cache?.avatar,
      joinedAt: member.joinedAt,
    );
  }

  @override
  Future<ApiGroupMemberInfo?> getMemberByUid(
    String roomBareJid,
    int uid,
  ) async {
    final member = await _membersDao.getMemberByUid(roomBareJid, uid);
    if (member == null) return null;

    final cache = await _userCacheDao.getByBareJid(member.memberJid);

    return ApiGroupMemberInfo(
      memberJid: member.memberJid,
      uid: member.uid,
      // v18: businessRole 存在 ApiGroupMembers 表
      businessRole: BusinessRole.fromString(member.businessRole ?? 'member'),
      nickname: cache?.nickname,
      avatarUrl: cache?.avatar,
      joinedAt: member.joinedAt,
    );
  }

  @override
  Stream<List<ApiGroupMemberInfo>> watchActiveMembers(String roomBareJid) {
    return _membersDao.watchActiveMembersWithDetails(roomBareJid).map(
      (records) {
        return records.map((record) {
          final member = record.member;
          final cache = record.userCache;

          return ApiGroupMemberInfo(
            memberJid: member.memberJid,
            uid: member.uid,
            // v18: businessRole 存在 ApiGroupMembers 表
            businessRole: BusinessRole.fromString(member.businessRole ?? 'member'),
            nickname: cache?.nickname,
            avatarUrl: cache?.avatar,
            joinedAt: member.joinedAt,
          );
        }).toList();
      },
    );
  }
}
