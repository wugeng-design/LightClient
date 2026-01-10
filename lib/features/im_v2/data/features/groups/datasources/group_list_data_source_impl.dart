/// 群列表数据源实现
///
/// 分为两个实现：
/// - [ApiGroupListDataSourceImpl]: 调用业务 API（API 就绪后使用）
/// - [LocalGroupListDataSourceImpl]: 本地 DAO 封装（用于查询缓存）
library;

import 'package:drift/drift.dart';

import '../../../../core/logging/im_logger.dart';
import '../../../../core/utils/jid_helper.dart';
import '../../../infrastructure/database/app_database.dart';
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import 'group_list_data_source.dart';
import 'api_group_info.dart';
import '../../../models/business_role.dart';
import '../../../models/member_sync_result.dart';

/// API 群列表数据源实现
///
/// 调用业务 API 获取群列表
/// 目前使用占位实现，待 API 就绪后替换
class ApiGroupListDataSourceImpl implements GroupListDataSource {
  final ApiGroupsDao _apiGroupsDao;
  // TODO: 添加 API Client 依赖
  // final GroupApiClient _apiClient;

  ApiGroupListDataSourceImpl({
    required ApiGroupsDao apiGroupsDao,
    // required GroupApiClient apiClient,
  }) : _apiGroupsDao = apiGroupsDao;
  // _apiClient = apiClient;

  @override
  Future<List<ApiGroupInfo>> fetchGroups() async {
    // TODO: 替换为真实 API 调用
    // final response = await _apiClient.getGroups();
    // return response.map((e) => ApiGroupInfo.fromJson(e)).toList();

    imLogWarn('📡 ApiGroupListDataSource: fetchGroups() 使用占位实现', tag: 'GroupList');

    // 占位：返回本地缓存数据
    final localGroups = await _apiGroupsDao.getAllGroups();
    return localGroups.map(_mapToApiGroupInfo).toList();
  }

  @override
  Future<ApiGroupInfo?> fetchGroup(String bareJid) async {
    // TODO: 替换为真实 API 调用
    imLogWarn('📡 ApiGroupListDataSource: fetchGroup() 使用占位实现', tag: 'GroupList');

    final group = await _apiGroupsDao.getGroup(bareJid);
    return group != null ? _mapToApiGroupInfo(group) : null;
  }

  @override
  Future<GroupListSyncResult> syncToLocal(List<ApiGroupInfo> groups) async {
    final activeJids = <String>[];
    int added = 0, updated = 0;
    final needsMemberSync = <String>[];

    for (final group in groups) {
      final bareJid = JidHelper.normalizeBareJid(group.bareJid);
      activeJids.add(bareJid);

      // 检查是否已存在
      final existing = await _apiGroupsDao.getGroup(bareJid);

      // 保存群组
      final companion = ApiGroupsCompanion(
        roomBareJid: Value(bareJid),
        title: Value(group.title),
        communityId: Value(group.communityId),
        communityName: Value(group.communityName),
        memberVersion: Value(group.memberVersion),
        myBusinessRole: Value(group.myRole.value),
        status: const Value('active'),
        syncedAt: Value(DateTime.now()),
      );

      await _apiGroupsDao.upsertGroup(companion);

      if (existing == null) {
        added++;
      } else {
        updated++;
        // 版本变化 → 需要同步成员
        if (group.memberVersion > existing.memberVersion) {
          needsMemberSync.add(bareJid);
        }
      }
    }

    // 标记不在列表中的群为 frozen
    final frozenCount = await _apiGroupsDao.markMissingAsFrozen(activeJids);

    imLogInfo('📡 GroupListSync: 新增 $added，更新 $updated，冻结 $frozenCount，'
        '待同步成员 ${needsMemberSync.length} 个群', tag: 'GroupList');

    return GroupListSyncResult(
      addedCount: added,
      updatedCount: updated,
      frozenCount: frozenCount,
      needsMemberSync: needsMemberSync,
      syncedAt: DateTime.now(),
    );
  }

  @override
  Future<GroupListSyncResult> refreshAndSync() async {
    final groups = await fetchGroups();
    return await syncToLocal(groups);
  }

  /// 将数据库模型转换为 API 模型
  ApiGroupInfo _mapToApiGroupInfo(ApiGroup group) {
    return ApiGroupInfo(
      bareJid: group.roomBareJid,
      title: group.title,
      communityId: group.communityId,
      communityName: group.communityName,
      memberVersion: group.memberVersion,
      myRole: BusinessRole.fromString(group.myBusinessRole),
    );
  }
}

/// 本地群列表数据源实现
///
/// 封装 ApiGroupsDao，提供本地缓存查询
class LocalGroupListDataSourceImpl implements GroupListLocalDataSource {
  final ApiGroupsDao _apiGroupsDao;

  LocalGroupListDataSourceImpl({
    required ApiGroupsDao apiGroupsDao,
  }) : _apiGroupsDao = apiGroupsDao;

  @override
  Future<List<ApiGroupInfo>> getVisibleGroups() async {
    final groups = await _apiGroupsDao.getVisibleGroups();
    return groups.map(_mapToApiGroupInfo).toList();
  }

  @override
  Future<Map<String?, List<ApiGroupInfo>>> getGroupsByCommunity() async {
    final allGroups = await getVisibleGroups();

    final result = <String?, List<ApiGroupInfo>>{};
    for (final group in allGroups) {
      final key = group.communityId;
      result.putIfAbsent(key, () => []).add(group);
    }

    return result;
  }

  @override
  Future<ApiGroupInfo?> getGroup(String bareJid) async {
    final group = await _apiGroupsDao.getGroup(bareJid);
    return group != null ? _mapToApiGroupInfo(group) : null;
  }

  @override
  Stream<List<ApiGroupInfo>> watchVisibleGroups() {
    return _apiGroupsDao.watchVisibleGroups().map(
          (groups) => groups.map(_mapToApiGroupInfo).toList(),
        );
  }

  @override
  Stream<List<ApiGroupInfo>> watchGroupsByCommunity(String communityId) {
    return _apiGroupsDao.watchGroupsByCommunity(communityId).map(
          (groups) => groups.map(_mapToApiGroupInfo).toList(),
        );
  }

  /// 将数据库模型转换为 API 模型
  ApiGroupInfo _mapToApiGroupInfo(ApiGroup group) {
    return ApiGroupInfo(
      bareJid: group.roomBareJid,
      title: group.title,
      communityId: group.communityId,
      communityName: group.communityName,
      memberVersion: group.memberVersion,
      myRole: BusinessRole.fromString(group.myBusinessRole),
    );
  }
}
