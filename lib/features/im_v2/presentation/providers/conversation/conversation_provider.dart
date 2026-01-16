import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/im_config.dart';
import '../../../core/logging/im_logger.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceProvider;
import 'conversation_usecase_providers.dart';
import '../../../domain/usecases/conversation/conversation_usecases.dart'
    show PinConversationParams;
import '../../../data/repositories/contact_repository_impl.dart';
import '../../../data/repositories/conversation_repository_impl.dart';
import '../../../domain/entities/conversation.dart';
import '../../../domain/repositories/contact_repository.dart';
import '../../../domain/repositories/conversation_repository.dart';
import '../../../domain/usecases/contact/get_contact_info_usecase.dart';
import '../infrastructure/api_data_providers.dart' show imApiClientProvider;

// P3/P4 重构：Database 和 DAO Providers 已迁移到 data 层
// import 用于本文件内部使用，export 保持向后兼容
import '../../../data/providers/dao_providers.dart';
export '../../../data/providers/database_providers.dart';
export '../../../data/providers/dao_providers.dart';

// ===========================================================================
// Auth → IM 账号映射
// ===========================================================================
//
// v21 更新：
// - 数据库隔离改为基于业务用户 ID（imUserIdProvider）
// - 一个用户对应一个 IM 账号，不同用户使用不同数据库
// - 未登录时返回 null，上层需要处理
//
// 依赖链：
// imUserIdProvider → appDatabaseProvider → DAO Providers → Repository
//
// 目录结构：
// - AppDatabase: users/{userId}/im/db/im.db
// - SharedDatabase: users/{userId}/db/shared.db
// ===========================================================================
import '../user/im_session_provider.dart' show imUserIdProvider, imUserBareJidProvider, imXmppDomainRequiredProvider;
import '../user/im_user_info_provider.dart' show imUserInfoServiceProvider;
import '../../services/im_user_info_service.dart' show ImUserInfoService;

/// IM 配置 Provider
///
/// 提供 IM 模块统一配置，包括 xmppDomain 等
final imConfigProvider = Provider<ImConfig>((ref) {
  return ImConfig.forCurrentEnvironment();
});

// ===========================================================================
// 数据库单例管理（简化版 v22）
// ===========================================================================
//
// 设计原则：一个用户 = 一个 IM 账号 = 一个数据库
//
// 生命周期：
// - 用户登录 → 创建数据库（立即打开）
// - 断网重连 → 数据库保持打开（无需处理）
// - 用户登出 → 关闭数据库
//
// 边界情况处理：
// 1. 用户切换：登出时调用 closeDatabase()
// 2. App 被杀：下次启动重新创建
// 3. 数据库损坏：删除重建（由 Drift 处理）
// 4. 热重载（开发）：顶层变量保持原值，Provider 复用已有实例
// 5. 多窗口（iPad）：Flutter 单 isolate，单例足够
// 6. 数据库版本升级：迁移逻辑在 AppDatabase，此处不涉及
// ===========================================================================

// Database 和 DAO Providers 已迁移到 data/providers/
// 通过 import/export 语句保持向后兼容

/// GetContactInfoUseCase Provider
///
/// 使用 Shared 的 UserRepository 获取用户信息
/// xmppDomain 从 ImSession（用户 JID）动态获取
///
/// v18: 使用 ApiUsersDao 查询业务用户数据
final getContactInfoUseCaseProvider = Provider<GetContactInfoUseCase>((ref) {
  final xmppDomain = ref.watch(imXmppDomainRequiredProvider);
  final apiUsersDao = ref.watch(apiUsersDaoProvider);

  return GetContactInfoUseCase(
    xmppDomain: xmppDomain,
    apiUsersDao: apiUsersDao, // v18: 业务用户数据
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

/// ContactRepository Provider
///
/// v7 重构：使用新表结构
/// v18 重构：分离 XMPP 和业务数据
/// v19 重构：使用 ImApiClient 替换 Datasource
///
/// - ApiUsersDao: 业务用户信息（bareJid, uid, name, avatar, role, gender）
/// - VCardsDao: XMPP vCard 数据（可选，用于补充显示）
/// - RosterDao: XMPP 好友关系（预留）
/// - ImApiClient: 统一 API 客户端（端点直接返回 Domain Entity）
///
/// 数据优先级：业务数据（ApiUsers）> XMPP 数据（VCards）
final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  final apiUsersDao = ref.watch(apiUsersDaoProvider);
  final vCardsDao = ref.watch(vCardsDaoProvider);
  final getContactInfoUseCase = ref.watch(getContactInfoUseCaseProvider);
  final apiClient = ref.watch(imApiClientProvider);
  final rosterDao = ref.watch(rosterDaoProvider);

  return ContactRepositoryImpl(
    apiUsersDao: apiUsersDao,
    vCardsDao: vCardsDao,
    getContactInfoUseCase: getContactInfoUseCase,
    apiClient: apiClient,
    rosterDao: rosterDao,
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

  /// 删除会话（隐藏，不退出群）
  ///
  /// - 从本地数据库删除会话记录
  /// - 从会话列表中隐藏（API 缓存移除）
  /// - 用户仍在群中，收到新消息时会话重新出现
  Future<void> delete(String conversationBareJid) async {
    final useCase = _ref.read(deleteConversationUseCaseProvider);
    final result = await useCase.execute(conversationBareJid);
    result.fold(
      onSuccess: (_) {
        // 从 DataSource 缓存中隐藏会话（立即更新 UI）
        final dataSource = _ref.read(conversationListDataSourceProvider);
        dataSource.hideConversation(conversationBareJid);
        imLog('会话已隐藏: $conversationBareJid', tag: 'ConvOps');
      },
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
