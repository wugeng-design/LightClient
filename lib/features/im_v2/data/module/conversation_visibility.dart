/// 会话可见性服务
///
/// 判断群会话在 UI 中的显示状态
///
/// 状态判断流程：
/// ```
/// 群组 roomBareJid
///        ↓
/// ┌─────────────────────────────────┐
/// │ 在业务 API 群列表中？             │
/// ├─────────────────────────────────┤
/// │ ✅ 在列表 → active（正常显示）   │
/// │ ❌ 不在列表                      │
/// │    ├─ 有历史消息 → frozen（冻结）│
/// │    └─ 无历史消息 → hidden（隐藏）│
/// └─────────────────────────────────┘
/// ```
library;

import '../infrastructure/database/daos/api_groups_dao.dart';
import '../infrastructure/database/daos/messages_dao.dart';
import '../features/groups/datasources/group_status.dart';

/// 会话可见性服务
///
/// 职责：
/// - 判断群会话的显示状态
/// - 同步后批量更新状态
class ConversationVisibility {
  final ApiGroupsDao _apiGroupsDao;
  final MessagesDao _messagesDao;

  ConversationVisibility({
    required ApiGroupsDao apiGroupsDao,
    required MessagesDao messagesDao,
  })  : _apiGroupsDao = apiGroupsDao,
        _messagesDao = messagesDao;

  /// 判断群会话状态
  ///
  /// [roomBareJid] 群组 JID
  /// 返回群状态：active/frozen/hidden
  Future<GroupStatus> getGroupStatus(String roomBareJid) async {
    // 1. 检查是否在业务 API 群列表中
    final apiGroup = await _apiGroupsDao.getGroup(roomBareJid);

    if (apiGroup != null && apiGroup.status == 'active') {
      // 在列表中且状态为 active
      return GroupStatus.active;
    }

    // 2. 不在列表或状态已是 frozen/hidden，检查是否有历史消息
    final messageCount =
        await _messagesDao.getConversationMessagesCount(roomBareJid);

    if (messageCount > 0) {
      // 有历史消息 → frozen（显示但冻结）
      return GroupStatus.frozen;
    }

    // 无历史消息 → hidden（不显示）
    return GroupStatus.hidden;
  }

  /// 批量判断群状态
  ///
  /// [roomBareJids] 群组 JID 列表
  /// 返回 Map<roomBareJid, GroupStatus>
  Future<Map<String, GroupStatus>> getGroupStatuses(
    List<String> roomBareJids,
  ) async {
    final result = <String, GroupStatus>{};

    for (final jid in roomBareJids) {
      result[jid] = await getGroupStatus(jid);
    }

    return result;
  }

  /// 同步后更新群状态
  ///
  /// 在群列表同步完成后调用
  /// 检查不在 API 列表中的群，根据是否有历史消息更新状态
  ///
  /// [activeJids] 当前 API 返回的活跃群列表
  /// 返回状态变更数量
  Future<int> updateStatusesAfterSync(List<String> activeJids) async {
    // 获取所有本地群（包括 active 和 frozen）
    final allGroups = await _apiGroupsDao.getVisibleGroups();

    final activeSet = activeJids.toSet();
    int changedCount = 0;

    for (final group in allGroups) {
      final jid = group.roomBareJid;

      if (activeSet.contains(jid)) {
        // 在 API 列表中，确保状态为 active
        if (group.status != 'active') {
          await _apiGroupsDao.updateStatus(jid, 'active');
          changedCount++;
        }
      } else {
        // 不在 API 列表中，判断应该是 frozen 还是 hidden
        final newStatus = await getGroupStatus(jid);

        if (group.status != newStatus.value) {
          await _apiGroupsDao.updateStatus(jid, newStatus.value);
          changedCount++;
        }
      }
    }

    return changedCount;
  }

  /// 检查群是否应该显示在会话列表中
  ///
  /// 快捷方法，等价于 getGroupStatus() != hidden
  Future<bool> shouldShowInList(String roomBareJid) async {
    final status = await getGroupStatus(roomBareJid);
    return status.isVisible;
  }

  /// 检查群是否可以发送消息
  ///
  /// 快捷方法，等价于 getGroupStatus() == active
  Future<bool> canSendMessage(String roomBareJid) async {
    final status = await getGroupStatus(roomBareJid);
    return status.canSendMessage;
  }
}

/// 群状态变更事件
///
/// 用于通知 UI 刷新
class GroupStatusChanged {
  final String roomBareJid;
  final GroupStatus oldStatus;
  final GroupStatus newStatus;

  const GroupStatusChanged({
    required this.roomBareJid,
    required this.oldStatus,
    required this.newStatus,
  });

  @override
  String toString() =>
      'GroupStatusChanged($roomBareJid: ${oldStatus.value} → ${newStatus.value})';
}
