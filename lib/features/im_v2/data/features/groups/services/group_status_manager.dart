/// 群状态管理器
///
/// 协调群列表同步和状态更新
///
/// 职责：
/// - 同步业务 API 群列表
/// - 更新群状态（active/frozen/hidden）
/// - 触发成员同步（版本变化时）
library;

import '../../../../core/logging/im_logger.dart';
import '../../../infrastructure/database/daos/api_groups_dao.dart';
import '../../../infrastructure/database/daos/api_group_members_dao.dart';
import '../datasources/group_list_data_source.dart';
import '../datasources/group_member_data_source.dart';
import '../../../models/member_sync_result.dart';
import '../../../module/conversation_visibility.dart';

/// 群状态管理器
///
/// 整合群列表同步、状态更新、成员同步的完整流程
class GroupStatusManager {
  final GroupListDataSource _groupListDataSource;
  final GroupMemberDataSource _groupMemberDataSource;
  final ConversationVisibility _conversationVisibility;
  final ApiGroupsDao _apiGroupsDao;
  final ApiGroupMembersDao _apiGroupMembersDao;

  static const String _tag = 'GroupStatusManager';

  GroupStatusManager({
    required GroupListDataSource groupListDataSource,
    required GroupMemberDataSource groupMemberDataSource,
    required ConversationVisibility conversationVisibility,
    required ApiGroupsDao apiGroupsDao,
    required ApiGroupMembersDao apiGroupMembersDao,
  })  : _groupListDataSource = groupListDataSource,
        _groupMemberDataSource = groupMemberDataSource,
        _conversationVisibility = conversationVisibility,
        _apiGroupsDao = apiGroupsDao,
        _apiGroupMembersDao = apiGroupMembersDao;

  /// 完整同步流程
  ///
  /// 步骤：
  /// 1. 拉取业务 API 群列表
  /// 2. 同步到本地（标记不在列表的群为 frozen/hidden）
  /// 3. 对版本变化的群同步成员
  ///
  /// 返回同步结果
  Future<FullSyncResult> fullSync() async {
    imLog('📡 开始完整同步...', tag: _tag);

    try {
      // 1. 同步群列表
      final listResult = await _groupListDataSource.refreshAndSync();
      imLog(
        '📡 群列表同步完成: 新增 ${listResult.addedCount}，'
        '更新 ${listResult.updatedCount}，冻结 ${listResult.frozenCount}',
        tag: _tag,
      );

      // 2. 更新会话状态
      final statusChanges = await _conversationVisibility.updateStatusesAfterSync(
        listResult.needsMemberSync,
      );
      if (statusChanges > 0) {
        imLog('📡 更新了 $statusChanges 个群的状态', tag: _tag);
      }

      // 3. 同步需要更新的成员
      final memberResults = <String, MemberSyncResult>{};

      for (final jid in listResult.needsMemberSync) {
        final group = await _apiGroupsDao.getGroup(jid);
        if (group == null) continue;

        final result = await _groupMemberDataSource.refreshAndSync(
          jid,
          group.memberVersion,
        );

        memberResults[jid] = result;
      }

      if (memberResults.isNotEmpty) {
        final totalAdded = memberResults.values
            .fold<int>(0, (sum, r) => sum + r.addedCount);
        final totalUpdated = memberResults.values
            .fold<int>(0, (sum, r) => sum + r.updatedCount);
        final totalRemoved = memberResults.values
            .fold<int>(0, (sum, r) => sum + r.removedCount);

        imLog(
          '📡 成员同步完成 (${memberResults.length} 个群): '
          '新增 $totalAdded，更新 $totalUpdated，移除 $totalRemoved',
          tag: _tag,
        );
      }

      imLogSuccess('📡 完整同步完成', tag: _tag);

      return FullSyncResult(
        groupListResult: listResult,
        memberResults: memberResults,
        statusChanges: statusChanges,
      );
    } catch (e, stack) {
      imLogError('📡 同步失败', tag: _tag, error: e, stackTrace: stack);
      rethrow;
    }
  }

  /// 仅同步群列表（不同步成员）
  ///
  /// 用于快速刷新群列表显示
  Future<GroupListSyncResult> syncGroupListOnly() async {
    return await _groupListDataSource.refreshAndSync();
  }

  /// 同步指定群的成员
  ///
  /// [roomBareJid] 群组 JID
  /// [newVersion] 新版本号（如果已知），否则使用本地版本+1
  Future<MemberSyncResult> syncGroupMembers(
    String roomBareJid, {
    int? newVersion,
  }) async {
    final version = newVersion ?? (await _getCurrentVersion(roomBareJid)) + 1;
    return await _groupMemberDataSource.refreshAndSync(roomBareJid, version);
  }

  /// 获取群当前版本号
  Future<int> _getCurrentVersion(String roomBareJid) async {
    final group = await _apiGroupsDao.getGroup(roomBareJid);
    return group?.memberVersion ?? 0;
  }

  /// 清理隐藏的群数据
  ///
  /// 删除状态为 hidden 的群及其成员数据
  /// 注意：ImUserCache 保留（历史消息需要）
  Future<int> cleanupHiddenGroups() async {
    final hiddenGroups = await _apiGroupsDao.getGroupsByStatus('hidden');

    for (final group in hiddenGroups) {
      await _apiGroupMembersDao.deleteAllMembers(group.roomBareJid);
      await _apiGroupsDao.deleteGroup(group.roomBareJid);
    }

    if (hiddenGroups.isNotEmpty) {
      imLog('🗑️ 清理了 ${hiddenGroups.length} 个隐藏群', tag: _tag);
    }

    return hiddenGroups.length;
  }
}

/// 完整同步结果
class FullSyncResult {
  /// 群列表同步结果
  final GroupListSyncResult groupListResult;

  /// 成员同步结果（按群 JID）
  final Map<String, MemberSyncResult> memberResults;

  /// 状态变更数量
  final int statusChanges;

  const FullSyncResult({
    required this.groupListResult,
    required this.memberResults,
    required this.statusChanges,
  });

  /// 是否有任何变更
  bool get hasChanges =>
      groupListResult.hasChanges ||
      memberResults.isNotEmpty ||
      statusChanges > 0;

  @override
  String toString() {
    return 'FullSyncResult(groups: ${groupListResult.totalProcessed}, '
        'members: ${memberResults.length} groups, '
        'statusChanges: $statusChanges)';
  }
}
