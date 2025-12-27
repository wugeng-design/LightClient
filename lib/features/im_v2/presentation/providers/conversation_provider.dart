import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/im_config.dart';
import '../../core/im_logger.dart';
import 'conversation_usecase_providers.dart';
import '../../domain/usecases/conversation/conversation_usecases.dart'
    show PinConversationParams;
import '../../core/jid_helper.dart';
import '../../data/database/app_database.dart' hide Conversation;
import '../../data/database/daos/conversations_dao.dart';
import '../../data/database/daos/groups_dao.dart';
import '../../data/database/daos/im_user_cache_dao.dart';
import '../../data/database/daos/im_roster_dao.dart';
import '../../data/database/daos/retracted_originals_dao.dart';
import '../../data/database/daos/mam_sync_tasks_dao.dart';
import '../../data/database/daos/conversation_sync_meta_dao.dart';
import '../../data/datasources/contacts_api_datasource.dart';
import '../../data/datasources/contacts_api_datasource_http.dart';
import '../../../../shared/providers/shared_providers.dart' show dioProvider;
import '../../../../shared/data/database/shared_database.dart';
import '../../../../shared/data/database/daos/user_profiles_dao.dart';
import '../../data/repositories/contact_repository_impl.dart';
import '../../data/repositories/conversation_repository_impl.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/conversation_repository.dart';
import '../../domain/usecases/get_contact_info_usecase.dart';

// ===========================================================================
// Auth → IM 账号映射
// ===========================================================================
//
// Phase 15.4 更新：
// - 数据库隔离改为基于 IM JID（connectedImJidProvider）
// - 不同 IM 账号使用不同数据库，确保数据完全隔离
// - 未连接 IM 时返回 null，上层需要处理
//
// 依赖链：
// connectedImJidProvider → appDatabaseProvider → DAO Providers → Repository
//
// 后续打通：
// - 业务登录时自动连接 IM（通过 AuthImMapper）
// - 参考: lib/features/im_v2/core/auth_im_mapper.dart
// ===========================================================================
import 'im_session_provider.dart';
import 'connection_provider.dart' show connectedImJidProvider, pendingImJidProvider;
import 'im_user_info_provider.dart' show imUserInfoServiceProvider;
import '../services/im_user_info_service.dart' show ImUserInfoService;

/// IM 配置 Provider
///
/// 提供 IM 模块统一配置，包括 xmppDomain 等
final imConfigProvider = Provider<ImConfig>((ref) {
  return ImConfig.forCurrentEnvironment();
});

// Phase 16: 移除 _fnv1aHash，数据库现在直接使用 JID
// StorageManager 内部使用 SHA256 生成目录名

/// 数据库实例缓存
///
/// Phase 16: 使用完整 JID（规范化后的 bareJid）作为缓存键
/// 避免同一个 JID 创建多个 AppDatabase 实例
/// 解决 Drift 警告: "It looks like you've created the database class AppDatabase multiple times"
///
/// 生命周期策略：
/// - 数据库创建后缓存，断开连接时不立即关闭（支持快速重连）
/// - 切换到**不同账号**时，关闭所有旧账号的数据库
/// - 只保留当前账号的数据库实例
/// - 主动断开时可调用 closeDatabaseCache() 提前关闭
final Map<String, AppDatabase> _databaseCache = {};

/// 数据库关闭状态标志
///
/// 用于串行化数据库创建/关闭操作：
/// - true: 正在执行关闭操作，此时不应创建新实例
/// - false: 可以正常操作
///
/// 这解决了 Provider 同步执行但 close() 异步的问题
bool _isClosingDatabase = false;

/// 检查数据库缓存是否需要为新用户清理
///
/// 当缓存中存在其他用户的数据库实例时返回 true
/// 用于 connect() 前的预检查，确保切换用户时先清理旧缓存
///
/// [newUserBareJid] 要连接的新用户 JID（已规范化）
/// 返回 true 表示需要调用 closeDatabaseCache() 清理
///
/// 检查条件：
/// 1. 数据库正在关闭中 → 需要等待（返回 true 触发清理流程）
/// 2. 缓存不为空且不包含新用户 → 需要清理
bool needsCleanupForUser(String newUserBareJid) {
  // 如果正在关闭数据库，返回 true 触发等待流程
  if (_isClosingDatabase) {
    imLog(
      'needsCleanupForUser: 数据库正在关闭中，需要等待',
      tag: 'AppDatabase',
    );
    return true;
  }
  if (_databaseCache.isEmpty) return false;
  // 缓存不为空，且不包含新用户 → 需要清理
  return !_databaseCache.containsKey(newUserBareJid);
}

/// 关闭数据库缓存
///
/// 在主动断开连接时调用，提前关闭数据库
/// 这样切换账号时不会出现新旧实例重叠的情况
///
/// 使用 _isClosingDatabase 标志确保操作串行化：
/// - 关闭开始时设置标志
/// - 关闭完成后清除标志
/// - Provider 在此期间不会创建新实例
///
/// 返回 Future，调用方可以 await 等待关闭完成
Future<void> closeDatabaseCache() async {
  if (_databaseCache.isEmpty) {
    imLog('closeDatabaseCache: 缓存为空，无需关闭', tag: 'AppDatabase');
    return;
  }

  // 设置关闭标志，阻止并发创建
  _isClosingDatabase = true;
  imLog('closeDatabaseCache: 开始关闭，设置锁定标志', tag: 'AppDatabase');

  try {
    final keysToRemove = _databaseCache.keys.toList();
    for (final key in keysToRemove) {
      final db = _databaseCache.remove(key);
      if (db != null) {
        imLog('closeDatabaseCache: 关闭 jid=$key', tag: 'AppDatabase');
        await db.close();
      }
    }
    imLog('closeDatabaseCache: 全部关闭完成', tag: 'AppDatabase');
  } finally {
    // 无论成功失败都清除标志
    _isClosingDatabase = false;
    imLog('closeDatabaseCache: 清除锁定标志', tag: 'AppDatabase');
  }
}

/// 数据库 Provider
///
/// Phase 16: 基于 JID 进行数据隔离
/// - 每个 JID 有独立的数据库目录: im/{jidHash}/db/im.db
/// - IM 账号切换时自动关闭旧数据库，打开新数据库
/// - 未连接 IM 时返回 null，上层需要处理
///
/// 数据库目录结构:
/// - StorageManager 使用 SHA256(jid) 的前 16 位作为目录名
/// - 完整路径: Documents/im/{jidHash}/db/im.db
///
/// 数据库预创建优化:
/// - 支持 pendingImJidProvider 实现数据库预创建
/// - 优先级: connectedImJidProvider > pendingImJidProvider
/// - 连接开始时设置 pendingJid，触发数据库提前创建
/// - 连接成功后切换到 connectedJid，数据库无需重建（相同 JID）
final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  // 优先使用已连接 JID，其次使用待连接 JID
  final connectedJid = ref.watch(connectedImJidProvider);
  final pendingJid = ref.watch(pendingImJidProvider);
  final imJid = connectedJid ?? pendingJid;

  // 调试日志：追踪 Provider 评估
  imLog(
    'appDatabaseProvider 评估: '
    'connectedJid=$connectedJid, pendingJid=$pendingJid, '
    'isClosing=$_isClosingDatabase, cacheKeys=${_databaseCache.keys.toList()}',
    tag: 'AppDatabase',
  );

  // 未连接且无待连接 JID 时返回 null
  if (imJid == null || imJid.isEmpty) {
    imLog('返回 null: 无 JID', tag: 'AppDatabase');
    return null;
  }

  // 串行化检查：如果正在关闭数据库，暂时返回 null
  // 关闭完成后，状态变化会触发 Provider 重新评估
  if (_isClosingDatabase) {
    imLogWarn('数据库正在关闭，暂不创建新实例', tag: 'AppDatabase');
    return null;
  }

  // Phase 16: 使用规范化的 bareJid 作为数据库标识
  final userBareJid = JidHelper.normalizeBareJid(imJid);

  // 从缓存获取或创建数据库实例
  AppDatabase db;
  if (_databaseCache.containsKey(userBareJid)) {
    // 相同账号：复用缓存的实例
    db = _databaseCache[userBareJid]!;
    imLog('复用缓存: jid=$userBareJid', tag: 'AppDatabase');
  } else {
    // 新账号：直接创建（主动断开时已通过 closeDatabaseCache() 清空缓存）
    // 如果缓存中还有旧实例（异常情况），不进行同步清理
    // 因为 close() 是异步的，同步调用会导致文件冲突
    if (_databaseCache.isNotEmpty) {
      imLogError(
        '⚠️ 数据库缓存未清空，拒绝创建新实例！'
        '已存在: ${_databaseCache.keys.join(", ")}, 请求: $userBareJid。'
        '请先调用 closeDatabaseCache() 并等待完成。',
        tag: 'AppDatabase',
      );
      // 返回 null，让上层处理（重试或等待）
      // 不进行同步强制清理，避免 "Can't re-open a database after closing it"
      return null;
    }

    // Phase 16: 创建用户专属的数据库实例
    imLog('创建新实例: userBareJid=$userBareJid', tag: 'AppDatabase');
    db = AppDatabase(userBareJid: userBareJid);
    _databaseCache[userBareJid] = db;
  }

  return db;
});

/// 数据库 Provider（非空版本）
///
/// Phase 15.4: 用于已连接 IM 状态下的数据库访问
/// 如果未连接 IM 会抛出异常，调用前应确保 IM 已连接
final appDatabaseRequiredProvider = Provider<AppDatabase>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    throw StateError('数据库未初始化：IM 未连接');
  }
  return db;
});

/// ConversationsDao Provider
///
/// Phase 15.1: 使用 appDatabaseRequiredProvider 确保数据库已初始化
final conversationsDaoProvider = Provider<ConversationsDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  imLog('📋 conversationsDaoProvider 创建新 DAO，database=$database', tag: 'ConvProvider');
  return ConversationsDao(database);
});

/// ImUserCacheDao Provider
///
/// v7 新增：用户详情缓存（仅存储用户信息，不含关系数据）
///
/// 数据来源：
/// - 通讯录 API：同步联系人信息
/// - 班级成员 API：同步群成员信息
///
/// 使用场景：
/// - 消息显示发送者头像和昵称
/// - 联系人列表展示
/// - 群成员列表展示
/// - @提及选择
final imUserCacheDaoProvider = Provider<ImUserCacheDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return ImUserCacheDao(database);
});

/// ImRosterDao Provider
///
/// v7 新增：XMPP 好友关系管理（通讯录）
///
/// 数据来源：
/// - XMPP Roster Push：服务端推送好友关系变化
/// - XMPP Roster Get：主动获取好友列表
///
/// 使用场景：
/// - 通讯录列表展示
/// - 好友请求处理
/// - XMPP 订阅状态管理
final imRosterDaoProvider = Provider<ImRosterDao>((ref) {
  final database = ref.watch(appDatabaseRequiredProvider);
  return ImRosterDao(database);
});

// ===========================================================================
// SharedDatabase 相关 Providers
// ===========================================================================

/// SharedDatabase 缓存
final Map<int, SharedDatabase> _sharedDatabaseCache = {};

/// 关闭 SharedDatabase 缓存
///
/// 与 IM 数据库生命周期同步
Future<void> closeSharedDatabaseCache() async {
  if (_sharedDatabaseCache.isEmpty) {
    imLog('closeSharedDatabaseCache: 缓存为空', tag: 'SharedDatabase');
    return;
  }

  for (final key in _sharedDatabaseCache.keys.toList()) {
    final db = _sharedDatabaseCache.remove(key);
    if (db != null) {
      imLog('closeSharedDatabaseCache: 关闭 userId=$key', tag: 'SharedDatabase');
      await db.close();
    }
  }
}

/// SharedDatabase Provider
///
/// Phase 16: 用户信息统一存储
/// 使用业务系统用户 ID (ImSession.userId) 进行隔离
/// 目录结构: Documents/users/{userId}/db/shared.db
final sharedDatabaseProvider = Provider<SharedDatabase?>((ref) {
  // 从 ImSession 获取用户 ID（由 Auth 注入）
  final userId = ref.watch(imUserIdProvider);

  if (userId <= 0) {
    return null;
  }

  if (_sharedDatabaseCache.containsKey(userId)) {
    imLog('复用 SharedDatabase: userId=$userId', tag: 'SharedDatabase');
    return _sharedDatabaseCache[userId];
  }

  // 如果缓存中还有旧实例（不同用户），不进行同步清理
  // 因为 close() 是异步的，同步调用会导致文件冲突
  if (_sharedDatabaseCache.isNotEmpty) {
    imLogError(
      '⚠️ SharedDatabase 缓存未清空，拒绝创建新实例！'
      '已存在: ${_sharedDatabaseCache.keys.join(", ")}, 请求: $userId。'
      '请先调用 closeSharedDatabaseCache() 并等待完成。',
      tag: 'SharedDatabase',
    );
    // 返回 null，让上层处理
    return null;
  }

  final db = SharedDatabase(userId: userId);
  _sharedDatabaseCache[userId] = db;
  imLog('创建 SharedDatabase: userId=$userId', tag: 'SharedDatabase');

  return db;
});

/// SharedDatabase Provider（非空版本）
final sharedDatabaseRequiredProvider = Provider<SharedDatabase>((ref) {
  final db = ref.watch(sharedDatabaseProvider);
  if (db == null) {
    throw StateError('SharedDatabase 未初始化：IM 未连接');
  }
  return db;
});

/// UserProfilesDao Provider
///
/// v12: 用户信息 DAO
final userProfilesDaoProvider = Provider<UserProfilesDao>((ref) {
  final database = ref.watch(sharedDatabaseRequiredProvider);
  return database.userProfilesDao;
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

/// GetContactInfoUseCase Provider
///
/// 使用 Shared 的 UserRepository 获取用户信息
/// xmppDomain 从 ImConfig 统一获取
///
/// v2.7.1 增强: 注入 ImUserCacheDao，优先查询缓存
final getContactInfoUseCaseProvider = Provider<GetContactInfoUseCase>((ref) {
  final config = ref.watch(imConfigProvider);
  final imUserCacheDao = ref.watch(imUserCacheDaoProvider);

  return GetContactInfoUseCase(
    xmppDomain: config.xmppDomain,
    imUserCacheDao: imUserCacheDao, // v2.7.1: 优先查询缓存
  );
});

/// 业务用户 JID 标识符
///
/// 从 ImSession 获取用户 bareJid（由 Auth 注入）
///
/// 用途：
/// - 检测业务用户切换（触发 IM 缓存清理、EventBus 重建）
/// - 群成员中识别自己身份
///
/// ⚠️ 注意：这不是真正的 XMPP 连接 JID
/// - 实际 IM 登录使用 connectedImJidProvider
///
/// @deprecated 建议直接使用 imUserBareJidProvider
final businessUserBareJidProvider = Provider<String>((ref) {
  return ref.watch(imUserBareJidProvider);
});

/// ContactsApiDatasource Provider
///
/// Phase 22: 联系人 API 数据源
/// 使用 HTTP 实现，连接 mock 服务器或生产 API
final contactsApiDatasourceProvider = Provider<ContactsApiDatasource>((ref) {
  final dio = ref.watch(dioProvider);
  return ContactsApiDatasourceHttp(dio);
});

/// ContactRepository Provider
///
/// v7 重构：使用新表结构
/// - ImUserCacheDao: 用户详情缓存
/// - UserProfilesDao (SharedDatabase): 补充信息（roles, email）
/// - ImRosterDao: XMPP 好友关系（预留）
/// 使用 GetContactInfoUseCase 从 Shared 获取用户数据
/// 使用 ContactsApiDatasource 从业务 API 同步联系人列表
final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  final imUserCacheDao = ref.watch(imUserCacheDaoProvider);
  final userProfilesDao = ref.watch(userProfilesDaoProvider);
  final getContactInfoUseCase = ref.watch(getContactInfoUseCaseProvider);
  final contactsApiDatasource = ref.watch(contactsApiDatasourceProvider);
  final imConfig = ref.watch(imConfigProvider);
  final imRosterDao = ref.watch(imRosterDaoProvider);

  return ContactRepositoryImpl(
    imUserCacheDao: imUserCacheDao,
    userProfilesDao: userProfilesDao,
    getContactInfoUseCase: getContactInfoUseCase,
    contactsApiDatasource: contactsApiDatasource,
    imConfig: imConfig,
    imRosterDao: imRosterDao,
  );
});

/// ConversationRepository Provider
///
/// Phase 11-B: 集成 ContactRepository
/// Phase 17: 集成 GroupsDao 获取群聊名称
/// Phase 26: 简化 Repository 构造，异步增强依赖移至 conversationProvider
final conversationRepositoryProvider = Provider<ConversationRepository>((ref) {
  final dao = ref.watch(conversationsDaoProvider);
  imLog('📋 conversationRepositoryProvider 创建新 Repository，dao=$dao', tag: 'ConvProvider');
  return ConversationRepositoryImpl(dao);
});

/// 会话列表 Provider（响应式）
///
/// **Phase 11 核心 Provider**
/// 替换 mockConversationProvider，使用真实数据库数据
///
/// **Phase 26 架构重构**
/// 异步数据增强（联系人同步、群组信息）从 Repository 移至 Provider 层
/// 这样当数据库重建时，整个 Stream 转换链都会重建，避免旧引用问题
///
/// 特性:
/// - 响应式：数据库变化自动更新 UI
/// - 排序：置顶优先 → 时间降序
/// - 持久化：数据存储在本地 SQLite
/// - 生命周期安全：Provider 失效时，asyncMap 回调也一起失效
///
/// 数据流:
/// 1. Repository.watchConversations() - 返回基础会话列表（同步 map）
/// 2. Provider asyncMap - 异步增强（联系人/群组信息）
/// 3. 使用 ref.watch() 获取依赖 - 确保总是最新实例
///
/// 使用方式:
/// ```dart
/// final conversations = ref.watch(conversationProvider);
/// conversations.when(
///   data: (list) => ListView(...),
///   loading: () => CircularProgressIndicator(),
///   error: (e, s) => ErrorView(e),
/// );
/// ```
final conversationProvider = StreamProvider<List<Conversation>>((ref) {
  imLog('📋 conversationProvider 创建新 Stream', tag: 'ConvProvider');

  // 获取基础依赖
  final repository = ref.watch(conversationRepositoryProvider);

  // Phase 26: 在 Provider 层获取异步增强所需的依赖
  // 使用 ref.watch() 确保总是获取最新实例
  // 当数据库重建时，这些依赖会重新创建，Provider 也会重建
  final contactRepository = ref.watch(contactRepositoryProvider);
  final groupsDao = ref.watch(groupsDaoProvider);
  final currentUserUid = ref.watch(imUserIdProvider);

  // v2.7.1: ImUserInfoService 用于单聊用户信息和班级群成员同步
  // 使用 ref.watch() 建立响应式依赖，确保 service 可用时 provider 会重建
  // 这修复了首次安装时单聊用户信息不显示的问题
  ImUserInfoService? imUserInfoService;
  try {
    imUserInfoService = ref.watch(imUserInfoServiceProvider);
  } catch (e) {
    // Provider 未初始化时（通常不会发生，但保留防御性代码）
    imUserInfoService = null;
  }

  // v2.6.1 优化：差异检测，避免不必要的 enrichConversations 调用
  //
  // 问题根源：
  // - Drift 的 watch 机制：任何对 conversations 表的更新都会触发 stream
  // - 无论是新增/删除会话（结构变化），还是更新未读数/最后消息（元数据变化）
  // - 之前的实现：每次触发都调用 enrichConversations → 遍历所有班级群
  //
  // 优化方案：
  // - 结构性变化（新增/删除会话）→ 调用 enrichConversations（合理）
  // - 元数据变化（未读数、最后消息）→ 直接返回，不调用 enrichConversations（避免扩大化）
  //
  // 实现：
  // - 缓存上一次的会话列表
  // - Stream 触发时，比较新旧列表的 ID 集合
  // - ID 集合变化 → 结构变化 → 调用 enrichConversations
  // - ID 集合不变 → 元数据变化 → 直接返回

  // 缓存上一次的会话列表（闭包变量）
  List<Conversation>? previousConversations;

  return repository.watchConversations().asyncMap((newConversations) async {
    // 判断是否是结构性变化
    final isStructuralChange = _isStructuralChange(previousConversations, newConversations);

    if (isStructuralChange) {
      // 结构变化：调用 enrichConversations（同步班级群成员）
      imLog('📋 结构性变化检测到（新增/删除会话），调用 enrichConversations', tag: 'ConvProvider');
      final enriched = await ConversationRepositoryImpl.enrichConversations(
        conversations: newConversations,
        contactRepository: contactRepository,
        groupsDao: groupsDao,
        imUserInfoService: imUserInfoService,
        currentUserUid: currentUserUid,
      );
      previousConversations = enriched;
      return enriched;
    } else {
      // 元数据变化：合并之前增强的数据（保持 name/avatarUrl）
      // v2.7 修复：避免返回未增强的数据导致显示 localPart
      imLog('📋 元数据变化检测到（未读数/最后消息），合并增强数据', tag: 'ConvProvider');

      if (previousConversations != null) {
        // 创建 ID → Conversation 的映射（增强后的数据）
        final enrichedMap = <String, Conversation>{
          for (var conv in previousConversations!) conv.id: conv,
        };

        // 合并：保留增强的 name/avatarUrl，更新元数据
        final merged = newConversations.map((newConv) {
          final enriched = enrichedMap[newConv.id];
          if (enriched != null) {
            // 保留增强的 name 和 avatarUrl，更新其他字段
            return enriched.copyWith(
              lastMessage: newConv.lastMessage,
              lastMessageTime: newConv.lastMessageTime,
              unreadCount: newConv.unreadCount,
              isPinned: newConv.isPinned,
              isMuted: newConv.isMuted,
              draft: newConv.draft,
            );
          } else {
            // 新会话（不应该出现，因为已经过结构变化检测）
            return newConv;
          }
        }).toList();

        previousConversations = merged;
        return merged;
      } else {
        // 没有缓存（不应该发生），直接返回
        previousConversations = newConversations;
        return newConversations;
      }
    }
  });
});

/// 判断是否是结构性变化
///
/// 结构性变化：新增/删除会话
/// 元数据变化：未读数、最后消息、置顶等
///
/// 判断依据：比较会话 ID 集合是否变化
bool _isStructuralChange(List<Conversation>? old, List<Conversation> newList) {
  // 首次加载：视为结构变化
  if (old == null) {
    imLog('📋 首次加载，视为结构变化', tag: 'ConvProvider');
    return true;
  }

  // 数量变化：结构变化
  if (old.length != newList.length) {
    imLog('📋 会话数量变化 (${old.length} → ${newList.length})，视为结构变化', tag: 'ConvProvider');
    return true;
  }

  // 比较会话 ID 集合是否变化
  final oldIds = old.map((c) => c.id).toSet();
  final newIds = newList.map((c) => c.id).toSet();

  // ID 集合不同 → 结构变化
  if (!oldIds.containsAll(newIds) || !newIds.containsAll(oldIds)) {
    imLog('📋 会话 ID 集合变化，视为结构变化', tag: 'ConvProvider');
    return true;
  }

  // ID 集合相同 → 元数据变化
  return false;
}

/// 单个会话 Provider（响应式）
///
/// 根据会话 ID 获取单个会话，响应式更新
/// 当数据库中的会话数据变化时，UI 自动更新
///
/// 使用方式:
/// ```dart
/// final conversation = ref.watch(conversationByIdProvider(conversationId));
/// if (conversation != null) {
///   print('isMuted: ${conversation.isMuted}');
/// }
/// ```
final conversationByIdProvider =
    Provider.family<Conversation?, String>((ref, conversationId) {
  final conversationsAsync = ref.watch(conversationProvider);
  return conversationsAsync.maybeWhen(
    data: (conversations) {
      return conversations.where((c) => c.id == conversationId).firstOrNull;
    },
    orElse: () => null,
  );
});

/// 会话未读数 Provider
///
/// 获取指定会话的未读消息数，响应式更新
///
/// 使用方式:
/// ```dart
/// final unreadCount = ref.watch(conversationUnreadCountProvider(conversationId));
/// ```
final conversationUnreadCountProvider = Provider.family<int, String>((ref, conversationId) {
  final conversationsAsync = ref.watch(conversationProvider);
  return conversationsAsync.maybeWhen(
    data: (conversations) {
      final conv = conversations.where((c) => c.id == conversationId).firstOrNull;
      return conv?.unreadCount ?? 0;
    },
    orElse: () => 0,
  );
});

/// 会话操作 Provider
///
/// Phase 4.4: 使用 UseCase 替代直接调用 Repository
///
/// 提供置顶、删除等操作方法
///
/// 使用方式:
/// ```dart
/// final ops = ref.read(conversationOperationsProvider);
/// await ops.togglePin(conversationId);
/// ```
final conversationOperationsProvider = Provider<ConversationOperations>((ref) {
  return ConversationOperations(ref);
});

/// 会话操作类
///
/// Phase 4.4: 封装会话操作，统一使用 UseCase
///
/// 架构变化：
/// - Before: Operations → Repository (直接调用)
/// - After:  Operations → UseCase → Repository (通过 UseCase)
///
/// 好处：
/// - 业务逻辑集中在 UseCase，便于测试
/// - Operations 只负责调用和错误处理
/// - 支持 Result<T> 模式的错误处理
class ConversationOperations {
  final Ref _ref;

  ConversationOperations(this._ref);

  /// 切换置顶状态
  ///
  /// 返回新的置顶状态
  Future<bool> togglePin(String conversationBareJid) async {
    final useCase = _ref.read(togglePinConversationUseCaseProvider);
    final params = PinConversationParams(roomBareJid: conversationBareJid);
    final result = await useCase.execute(params);
    return result.fold(
      onSuccess: (isPinned) => isPinned,
      onFailure: (error) {
        imLogError('togglePin 失败: $error', tag: 'ConvOps');
        throw error;
      },
    );
  }

  /// 删除会话
  Future<void> delete(String conversationBareJid) async {
    final useCase = _ref.read(deleteConversationUseCaseProvider);
    final result = await useCase.execute(conversationBareJid);
    result.fold(
      onSuccess: (_) {},
      onFailure: (error) {
        imLogError('delete 失败: $error', tag: 'ConvOps');
        throw error;
      },
    );
  }

  /// 设置免打扰
  Future<void> setMuted(String conversationBareJid, bool isMuted) async {
    if (isMuted) {
      final useCase = _ref.read(muteConversationUseCaseProvider);
      final result = await useCase.execute(conversationBareJid);
      result.fold(
        onSuccess: (_) {},
        onFailure: (error) {
          imLogError('mute 失败: $error', tag: 'ConvOps');
          throw error;
        },
      );
    } else {
      final useCase = _ref.read(unmuteConversationUseCaseProvider);
      final result = await useCase.execute(conversationBareJid);
      result.fold(
        onSuccess: (_) {},
        onFailure: (error) {
          imLogError('unmute 失败: $error', tag: 'ConvOps');
          throw error;
        },
      );
    }
  }

  /// 重置未读数（标记已读）
  Future<void> resetUnreadCount(String conversationBareJid) async {
    final useCase = _ref.read(markConversationAsReadUseCaseProvider);
    final result = await useCase.execute(conversationBareJid);
    result.fold(
      onSuccess: (_) {},
      onFailure: (error) {
        imLogError('resetUnreadCount 失败: $error', tag: 'ConvOps');
        throw error;
      },
    );
  }

  /// 保存草稿
  ///
  /// 注意：草稿功能暂未提取为 UseCase，保持直接调用 Repository
  Future<void> saveDraft(String conversationBareJid, String draft) async {
    final repository = _ref.read(conversationRepositoryProvider);
    await repository.saveDraft(conversationBareJid, draft);
  }

  /// 清除草稿
  ///
  /// 注意：草稿功能暂未提取为 UseCase，保持直接调用 Repository
  Future<void> clearDraft(String conversationBareJid) async {
    final repository = _ref.read(conversationRepositoryProvider);
    await repository.clearDraft(conversationBareJid);
  }
}
