/// DAO Providers - 数据访问对象的依赖注入
///
/// P3 重构：从 presentation/providers/conversation/conversation_provider.dart 迁移
///
/// 架构位置：Data 层
/// 职责：提供各 DAO 实例，用于数据库操作
///
/// 依赖：
/// - appDatabaseRequiredProvider: 数据库实例（来自 database_providers.dart）
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../infrastructure/database/daos/conversations_dao.dart';
import '../infrastructure/database/daos/groups_dao.dart';
import '../infrastructure/database/daos/vcards_dao.dart';
import '../infrastructure/database/daos/roster_dao.dart';
import '../infrastructure/database/daos/api_users_dao.dart';
import '../infrastructure/database/daos/retracted_originals_dao.dart';
import '../infrastructure/database/daos/mam_sync_tasks_dao.dart';
import '../infrastructure/database/daos/conversation_sync_meta_dao.dart';
import 'database_providers.dart' show appDatabaseRequiredProvider;
import '../../core/logging/im_logger.dart';

// ===========================================================================
// DAO Providers
// ===========================================================================

/// ConversationsDao Provider
///
/// Phase 15.1: 使用 appDatabaseRequiredProvider 确保数据库已初始化
final conversationsDaoProvider = Provider<ConversationsDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  imLog('📋 conversationsDaoProvider 创建新 DAO，database=$database', tag: 'DaoProvider');
  return ConversationsDao(database);
});

/// VCardsDao Provider
///
/// v18 重构：纯 XMPP vCard 数据存储
///
/// 数据来源：
/// - XMPP vCard：用户名片信息
/// - 通讯录 API：作为 fallback
///
/// 使用场景：
/// - 消息显示发送者头像和昵称
/// - 联系人列表展示
/// - 群成员列表展示
/// - @提及选择
final vCardsDaoProvider = Provider<VCardsDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return VCardsDao(database);
});

/// RosterDao Provider
///
/// v18 重构：纯 XMPP Roster 数据存储
///
/// 数据来源：
/// - XMPP Roster Push：服务端推送好友关系变化
/// - XMPP Roster Get：主动获取好友列表
///
/// 使用场景：
/// - 通讯录列表展示
/// - 好友请求处理
/// - XMPP 订阅状态管理
final rosterDaoProvider = Provider<RosterDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return RosterDao(database);
});

/// ApiUsersDao Provider
///
/// v18 新增：业务 API 用户数据存储
///
/// 数据来源：
/// - 业务 API：用户信息接口（uid, name, avatar, role, gender）
///
/// 使用场景：
/// - 用户详情展示（优先于 VCards）
/// - 权限判断（role 字段）
/// - 业务数据查询
final apiUsersDaoProvider = Provider<ApiUsersDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return ApiUsersDao(database);
});

/// GroupsDao Provider
///
/// Phase 17: 群组数据访问
/// 提供群组信息（群名、成员等）
final groupsDaoProvider = Provider<GroupsDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return GroupsDao(database);
});

/// RetractedOriginalsDao Provider
///
/// Phase 24: 撤回消息原文临时存储
/// 用于"重新编辑"功能
final retractedOriginalsDaoProvider = Provider<RetractedOriginalsDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return RetractedOriginalsDao(database);
});

/// MamSyncTasksDao Provider
///
/// MAM 完整性同步系统 - 同步任务管理
/// 管理时间片同步任务的创建、更新、查询
final mamSyncTasksDaoProvider = Provider<MamSyncTasksDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return MamSyncTasksDao(database);
});

/// ConversationSyncMetaDao Provider
///
/// MAM 完整性同步系统 - 同步元数据管理
/// 记录每个会话的同步进度和状态
final conversationSyncMetaDaoProvider = Provider<ConversationSyncMetaDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return ConversationSyncMetaDao(database);
});
