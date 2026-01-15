/// API 数据层 Provider
///
/// v15: 提供业务 API 数据源的依赖注入
///
/// 包含：
/// - ImApiClient（统一 API 客户端）
/// - ApiGroupsDao / ApiGroupMembersDao（数据访问）
/// - GroupListDataSource / GroupMemberDataSource（数据源）
/// - PermissionService（权限服务）
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../shared/providers/shared_providers.dart' show dioProvider;
import '../../../data/api/im_api_client.dart';
import '../../../data/infrastructure/database/daos/api_group_members_dao.dart';
import '../../../data/infrastructure/database/daos/api_groups_dao.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationApiDatasourceProvider;
import '../../../data/features/groups/datasources/datasources.dart';
import '../../../data/module/conversation_visibility.dart';
import '../../../data/features/groups/services/group_status_manager.dart';
import '../../../data/services/permission_service.dart';
import '../../../data/services/permission_service_impl.dart';
import '../../../data/models/business_role.dart';
import '../conversation/conversation_provider.dart' show appDatabaseProvider, vCardsDaoProvider, apiUsersDaoProvider;
import '../message/messages_provider.dart' show messagesDaoProvider;
import '../user/im_session_provider.dart' show imXmppDomainRequiredProvider;

// ===========================================================================
// API Client Provider
// ===========================================================================

/// 统一的 IM API 客户端
///
/// 用于执行所有 IM 相关的 API 请求
/// 端点直接返回 Domain Entity，内部处理字段映射
///
/// 依赖：
/// - dioProvider: HTTP 客户端
/// - imXmppDomainRequiredProvider: XMPP 域名（用于构建 bareJid）
///
/// 注意：需要 IM 会话已初始化（登录后才可用）
final imApiClientProvider = Provider<ImApiClient>((ref) {
  final dio = ref.watch(dioProvider);
  final xmppDomain = ref.watch(imXmppDomainRequiredProvider);
  return ImApiClient(dio, xmppDomain);
});

// ===========================================================================
// DAO Providers
// ===========================================================================

/// ApiGroupsDao Provider
///
/// 业务 API 群组数据访问
/// 依赖 appDatabaseProvider，未连接时返回 null
final apiGroupsDaoProvider = Provider<ApiGroupsDao?>((ref) {
  // Phase R27.1: appDatabaseProvider 现在是 StreamProvider，使用 valueOrNull
  final db = ref.watch(appDatabaseProvider).valueOrNull;
  if (db == null) return null;
  return ApiGroupsDao(db);
});

/// ApiGroupsDao Required Provider
///
/// 同上，但未连接时抛出异常
final apiGroupsDaoRequiredProvider = Provider<ApiGroupsDao>((ref) {
  final dao = ref.watch(apiGroupsDaoProvider);
  if (dao == null) {
    throw StateError('ApiGroupsDao 未初始化：IM 未连接');
  }
  return dao;
});

/// ApiGroupMembersDao Provider
///
/// 业务 API 群成员数据访问
final apiGroupMembersDaoProvider = Provider<ApiGroupMembersDao?>((ref) {
  // Phase R27.1: appDatabaseProvider 现在是 StreamProvider，使用 valueOrNull
  final db = ref.watch(appDatabaseProvider).valueOrNull;
  if (db == null) return null;
  return ApiGroupMembersDao(db);
});

/// ApiGroupMembersDao Required Provider
final apiGroupMembersDaoRequiredProvider = Provider<ApiGroupMembersDao>((ref) {
  final dao = ref.watch(apiGroupMembersDaoProvider);
  if (dao == null) {
    throw StateError('ApiGroupMembersDao 未初始化：IM 未连接');
  }
  return dao;
});

// ===========================================================================
// DataSource Providers
// ===========================================================================

/// GroupListDataSource Provider（API 版本）
///
/// 从业务 API 获取群列表
final apiGroupListDataSourceProvider = Provider<GroupListDataSource?>((ref) {
  final dao = ref.watch(apiGroupsDaoProvider);
  if (dao == null) return null;

  return ApiGroupListDataSourceImpl(apiGroupsDao: dao);
});

/// GroupListLocalDataSource Provider
///
/// 本地群列表查询
final localGroupListDataSourceProvider =
    Provider<GroupListLocalDataSource?>((ref) {
  final dao = ref.watch(apiGroupsDaoProvider);
  if (dao == null) return null;

  return LocalGroupListDataSourceImpl(apiGroupsDao: dao);
});

/// GroupMemberDataSource Provider（API 版本）
///
/// 使用 v2 API 获取群成员
///
/// 数据流:
/// 1. 通过 JID 查找 conversationId
/// 2. 调用 v2 API `/api/v2/im/conversations/:id/members`
/// 3. 转换为 ApiGroupMemberInfo 返回
final apiGroupMemberDataSourceProvider = Provider<GroupMemberDataSource?>((ref) {
  final membersDao = ref.watch(apiGroupMembersDaoProvider);
  final groupsDao = ref.watch(apiGroupsDaoProvider);
  final userCacheDao = ref.watch(vCardsDaoProvider);
  final apiUsersDao = ref.watch(apiUsersDaoProvider);
  final apiDatasource = ref.watch(conversationApiDatasourceProvider);

  if (membersDao == null || groupsDao == null || userCacheDao == null) {
    return null;
  }

  return ApiGroupMemberDataSourceImpl(
    membersDao: membersDao,
    groupsDao: groupsDao,
    userCacheDao: userCacheDao,
    apiUsersDao: apiUsersDao,
    apiDatasource: apiDatasource,
  );
});

/// GroupMemberLocalDataSource Provider
///
/// 本地群成员查询
final localGroupMemberDataSourceProvider =
    Provider<GroupMemberLocalDataSource?>((ref) {
  final membersDao = ref.watch(apiGroupMembersDaoProvider);
  if (membersDao == null) {
    return null;
  }

  return LocalGroupMemberDataSourceImpl(
    membersDao: membersDao,
  );
});

// ===========================================================================
// Permission Service Provider
// ===========================================================================

/// PermissionService Provider
///
/// 基于业务角色的权限判断
final permissionServiceProvider = Provider<PermissionService?>((ref) {
  final dao = ref.watch(apiGroupsDaoProvider);
  if (dao == null) return null;

  return PermissionServiceImpl(apiGroupsDao: dao);
});

/// PermissionService Required Provider
final permissionServiceRequiredProvider = Provider<PermissionService>((ref) {
  final service = ref.watch(permissionServiceProvider);
  if (service == null) {
    throw StateError('PermissionService 未初始化：IM 未连接');
  }
  return service;
});

// ===========================================================================
// 便捷查询 Providers
// ===========================================================================

/// 检查是否可以发起单聊
///
/// 用于 UI 按钮显隐
/// 返回 (canStart, reason)
final canStartDirectChatProvider =
    FutureProvider.family<bool, String>((ref, roomBareJid) async {
  final service = ref.watch(permissionServiceProvider);
  if (service == null) return false;

  return await service.canStartDirectChat(roomBareJid);
});

/// 获取我在群中的业务角色
final myBusinessRoleProvider =
    FutureProvider.family<BusinessRole, String>((ref, roomBareJid) async {
  final service = ref.watch(permissionServiceProvider);
  if (service == null) return BusinessRole.member;

  return await service.getMyRole(roomBareJid);
});

/// 监听可见群组列表
final visibleGroupsProvider = StreamProvider<List<ApiGroupInfo>>((ref) {
  final dataSource = ref.watch(localGroupListDataSourceProvider);
  if (dataSource == null) {
    return Stream.value([]);
  }

  return dataSource.watchVisibleGroups();
});

/// 监听指定群的活跃成员
final activeMembersProvider =
    StreamProvider.family<List<ApiGroupMemberInfo>, String>((ref, roomBareJid) {
  final dataSource = ref.watch(localGroupMemberDataSourceProvider);
  if (dataSource == null) {
    return Stream.value([]);
  }

  return dataSource.watchActiveMembers(roomBareJid);
});

// ===========================================================================
// 会话可见性服务 Providers
// ===========================================================================

/// ConversationVisibility Provider
///
/// 判断群会话的显示状态
final conversationVisibilityProvider =
    Provider<ConversationVisibility?>((ref) {
  final apiGroupsDao = ref.watch(apiGroupsDaoProvider);
  final messagesDao = ref.watch(messagesDaoProvider);

  if (apiGroupsDao == null || messagesDao == null) return null;

  return ConversationVisibility(
    apiGroupsDao: apiGroupsDao,
    messagesDao: messagesDao,
  );
});

/// GroupStatusManager Provider
///
/// 群状态管理和同步
final groupStatusManagerProvider = Provider<GroupStatusManager?>((ref) {
  final groupListDs = ref.watch(apiGroupListDataSourceProvider);
  final groupMemberDs = ref.watch(apiGroupMemberDataSourceProvider);
  final visibility = ref.watch(conversationVisibilityProvider);
  final apiGroupsDao = ref.watch(apiGroupsDaoProvider);
  final apiMembersDao = ref.watch(apiGroupMembersDaoProvider);

  if (groupListDs == null ||
      groupMemberDs == null ||
      visibility == null ||
      apiGroupsDao == null ||
      apiMembersDao == null) {
    return null;
  }

  return GroupStatusManager(
    groupListDataSource: groupListDs,
    groupMemberDataSource: groupMemberDs,
    conversationVisibility: visibility,
    apiGroupsDao: apiGroupsDao,
    apiGroupMembersDao: apiMembersDao,
  );
});

/// 获取群会话状态
///
/// 用于 UI 显示群会话的状态标识
final groupStatusProvider =
    FutureProvider.family<GroupStatus, String>((ref, roomBareJid) async {
  final visibility = ref.watch(conversationVisibilityProvider);
  if (visibility == null) return GroupStatus.active;

  return await visibility.getGroupStatus(roomBareJid);
});

/// 检查群是否可以发送消息
///
/// 用于输入框禁用状态
final canSendMessageProvider =
    FutureProvider.family<bool, String>((ref, roomBareJid) async {
  final visibility = ref.watch(conversationVisibilityProvider);
  if (visibility == null) return false;

  return await visibility.canSendMessage(roomBareJid);
});
