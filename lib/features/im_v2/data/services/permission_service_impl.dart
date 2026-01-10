/// 权限服务实现
///
/// 基于 [ApiGroupsDao] 查询业务角色并判断权限。
///
/// @see PermissionService 接口定义和职责说明
/// @see ConversationPermission 聊天页 UI 权限（同步判断）
library;

import '../infrastructure/database/daos/api_groups_dao.dart';
import 'permission_service.dart';
import '../models/business_role.dart';
import '../features/groups/datasources/group_status.dart';

/// 权限服务实现
///
/// 使用 ApiGroupsDao 作为数据源
/// 权限判断完全基于业务角色（BusinessRole）
class PermissionServiceImpl implements PermissionService {
  final ApiGroupsDao _apiGroupsDao;

  PermissionServiceImpl({
    required ApiGroupsDao apiGroupsDao,
  }) : _apiGroupsDao = apiGroupsDao;

  @override
  Future<BusinessRole> getMyRole(String roomBareJid) async {
    final roleStr = await _apiGroupsDao.getMyBusinessRole(roomBareJid);
    return BusinessRole.fromString(roleStr);
  }

  @override
  Future<bool> canStartDirectChat(String roomBareJid) async {
    final role = await getMyRole(roomBareJid);
    return role.canStartDirectChat;
  }

  @override
  Future<bool> canManageGroup(String roomBareJid) async {
    final role = await getMyRole(roomBareJid);
    return role.canManageGroup;
  }

  @override
  Future<bool> canManageMembers(String roomBareJid) async {
    final role = await getMyRole(roomBareJid);
    return role.canManageMembers;
  }

  @override
  Future<bool> canSendMessage(String roomBareJid) async {
    // 检查群状态，只有 active 状态可以发消息
    final group = await _apiGroupsDao.getGroup(roomBareJid);
    if (group == null) {
      // 群不在业务列表中，检查是否在 XMPP 已加入
      // 这里简化处理：不在 API 列表 = 不能发消息
      return false;
    }

    final status = GroupStatus.fromString(group.status);
    return status.canSendMessage;
  }

  @override
  Future<bool> canViewMembers(String roomBareJid) async {
    // 所有群成员都可以查看成员列表
    final group = await _apiGroupsDao.getGroup(roomBareJid);
    return group != null;
  }

  /// 详细权限检查（带原因）
  ///
  /// 用于 UI 显示拒绝原因
  Future<PermissionCheckResult> checkStartDirectChat(String roomBareJid) async {
    final role = await getMyRole(roomBareJid);

    if (role.canStartDirectChat) {
      return const PermissionCheckResult.allow();
    }

    return PermissionCheckResult.deny(
      '只有管理员可以发起单聊',
      required: BusinessRole.admin,
    );
  }

  /// 详细权限检查：发送消息
  Future<PermissionCheckResult> checkSendMessage(String roomBareJid) async {
    final group = await _apiGroupsDao.getGroup(roomBareJid);

    if (group == null) {
      return const PermissionCheckResult.deny('您不在此群组中');
    }

    final status = GroupStatus.fromString(group.status);

    if (status == GroupStatus.frozen) {
      return const PermissionCheckResult.deny('群组已冻结，无法发送消息');
    }

    if (status == GroupStatus.hidden) {
      return const PermissionCheckResult.deny('群组不存在');
    }

    return const PermissionCheckResult.allow();
  }
}
