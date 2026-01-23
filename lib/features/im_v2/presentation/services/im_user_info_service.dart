/// IM 用户信息统一服务
///
/// 职责：
/// - 统一管理所有 IM 相关的用户信息获取
/// - 提供缓存优先的查询策略
/// - 支持批量获取缺失的用户信息
///
/// 架构位置：
/// ```
/// UI 层 (Widgets/Pages)
///         │
///         ▼
/// Provider 层 (smartUserCacheProvider, groupMemberMapProvider)
///         │
///         ▼
/// ImUserInfoService ← 本服务（统一协调）
///         │
///    ┌────┴────┐
///    ▼         ▼
/// ApiUsersDao    API DataSource
/// (本地缓存)      (远程获取)
/// ```
///
/// 数据来源优先级：
/// 1. ApiUsers 本地缓存（业务用户数据，最快）
/// 2. ApiGroupMembers 表（业务群成员信息）
/// 3. 班级 API：/api/v1/classes/{classId}/members（班级群）
/// 4. 批量用户 API：/api/v1/users/batch（通用）
///
/// 使用场景：
/// - 进入群聊：确保群成员信息可用
/// - 收到消息：解析发送者昵称
/// - 会话列表：显示 lastMessage 发送者
///
/// v18 重构：
/// - VCardsDao → ApiUsersDao（业务用户数据）
/// - GroupsDao.classId → ApiGroupsDao.classId
/// - GroupMembers.uid → ApiGroupMembers.uid
library;

import 'dart:async';

import '../../core/logging/im_logger.dart';
import '../../core/utils/jid_helper.dart';
import '../../core/config/progressive_display_config.dart';
import '../../core/events/event_bus.dart';
import '../../domain/events/im_event.dart' show UserInfoUpdated;
import '../../data/infrastructure/database/app_database.dart' show ApiUsersCompanion, ApiUser;
import '../../data/infrastructure/database/daos/api_users_dao.dart';
import '../../data/infrastructure/database/daos/api_groups_dao.dart';
import '../../data/infrastructure/database/daos/api_group_members_dao.dart';
import 'package:drift/drift.dart' show Value;

/// 群组成员同步模式
enum SyncMode {
  /// 被动同步：会话列表加载时后台同步
  ///
  /// 缓存时间：15 天（v2.7 优化：从 30 分钟延长）
  /// 适用场景：会话列表加载、应用启动
  /// 设计理由：人员信息录入后很少刷新，和班级信息保持一致
  passive,

  /// 主动同步：用户查看群成员列表时
  ///
  /// 缓存时间：5 分钟（v2.7 优化：从 1 分钟调整）
  /// 适用场景：用户打开群成员列表页面
  /// 设计理由：用户期望看到较新数据，单群数据量不大，5分钟平衡新鲜度和性能
  active,

  /// 强制刷新：用户手动下拉刷新
  ///
  /// 缓存时间：0（忽略缓存）
  /// 适用场景：用户下拉刷新
  /// 设计理由：尊重用户主动刷新意图
  force,
}

/// 用户信息获取结果
class UserInfoResult {
  /// bareJid → 用户信息
  final Map<String, ApiUser> users;

  /// 获取失败的 bareJid 列表
  final List<String> failedJids;

  const UserInfoResult({
    required this.users,
    this.failedJids = const [],
  });

  bool get hasFailures => failedJids.isNotEmpty;
}

/// 用户信息（用于批量 API 返回）
///
/// 与 ApiDependency.batchUsersFetcher 返回类型一致
typedef UserBrief = ({
  int uid, // 系统账号为 0
  String bareJid,
  String nickname,
  String? avatar,
  int? gender, // 0=未知, 1=男, 2=女
  bool isSystemAccount, // 是否是系统账号
});

/// 班级成员信息（用于班级成员 API 返回）
///
/// 与 ApiDependency.classMembersFetcher 返回类型一致
typedef ClassMemberBrief = ({
  String memberBareJid,
  int uid,
  String nickname,
  String? avatar,
  int? gender, // 0=未知, 1=男, 2=女
  String role,
});

/// IM 用户信息统一服务
class ImUserInfoService {
  final ApiUsersDao _userCacheDao;
  final ApiGroupsDao _apiGroupsDao;
  final ApiGroupMembersDao _apiGroupMembersDao;
  final String _xmppDomain;

  /// 事件总线（可选）
  ///
  /// 用于在用户信息更新后发送 UserInfoUpdated 事件
  /// 通知 UI 刷新（如聊天页面的昵称/头像）
  final EventBus? _eventBus;

  /// 班级成员获取器
  ///
  /// 从业务 API (/api/v1/classes/{classId}/members) 获取班级成员列表
  /// 返回 ClassMemberBrief 列表（包含 memberBareJid, uid, nickname, avatar, role）
  ///
  /// v11: classId 改为 int 类型
  final Future<List<ClassMemberBrief>> Function(int classId)?
      _classMembersFetcher;

  /// 批量用户获取器（by UID）
  ///
  /// 从业务 API (/api/v1/users/batch) 批量获取用户信息
  /// 输入：uid 列表
  /// 输出：UserBrief 列表
  final Future<List<UserBrief>> Function(List<int> uids)? _batchUsersFetcher;

  /// 批量用户获取器（by bareJid） - v2.7.1 新增
  ///
  /// 从业务 API (/api/v1/users/batch-jid) 批量获取用户信息
  /// 输入：bareJid 列表
  /// 输出：UserBrief 列表
  ///
  /// 用途：懒加载非纯数字 JID 的用户信息（如业务管理员）
  final Future<List<UserBrief>> Function(List<String> bareJids)? _batchUsersByJidsFetcher;

  /// 防抖控制：批量获取用户的延迟时间
  /// 使用 ProgressiveDisplayConfig.batchDebounceDelay
  int get _batchDelayMs => ProgressiveDisplayConfig.batchDebounceDelay.inMilliseconds;

  /// 批量获取的最大数量
  /// 使用 ProgressiveDisplayConfig.batchSize
  int get _batchSize => ProgressiveDisplayConfig.batchSize;

  /// 待批量获取的 uid 队列
  final Set<int> _pendingUids = {};

  /// 待批量获取的 bareJid 队列（v2.7.1 新增，Set 自动去重）
  final Set<String> _pendingBareJids = {};

  /// 批量获取定时器（by UID）
  Timer? _batchTimer;

  /// 批量获取定时器（by bareJid） - v2.7.1 新增
  Timer? _batchTimerByJid;

  /// 批量获取完成的 Completer
  final Map<int, Completer<ApiUser?>> _pendingCompleters = {};

  /// 懒加载时记录的 uid → expectedBareJid 映射
  ///
  /// 用于验证 API 返回的 bareJid 是否与预期一致
  /// 只有匹配时才认为 uid-jid 关系有效并保存到缓存
  final Map<int, String> _expectedBareJidMap = {};

  // 🆕 新增：并发控制
  /// 当前执行中的批次数
  int _activeBatches = 0;

  /// 最大并发批次数
  int get _maxConcurrentBatches => ProgressiveDisplayConfig.maxConcurrentBatches;

  /// 群组成员同步缓存（roomBareJid → 最后同步时间）
  ///
  /// 用于避免短时间内重复同步同一个群组
  final Map<String, DateTime> _groupSyncCache = {};

  /// 被动同步缓存时间（15 天）
  ///
  /// v2.7 优化：人员信息录入后很少刷新，延长缓存时间（和班级信息一致）
  ///
  /// 适用场景：会话列表加载时后台同步
  /// 设计理由：
  /// - 人员信息变化频率低（头像、昵称很少修改）
  /// - 学校环境下人员信息相对稳定
  /// - 和班级信息缓存时间保持一致
  static const Duration _passiveSyncInterval = Duration(days: 15);

  /// 主动同步缓存时间（5 分钟）
  ///
  /// v2.7 优化：用户主动查看群成员列表时，给出较新的数据
  ///
  /// 适用场景：用户查看群成员列表
  /// 设计理由：
  /// - 用户期望看到最新信息，万一有变化用户会觉得奇怪
  /// - 单群数据量不大，5 分钟平衡新鲜度和性能
  /// - 避免像之前 1 分钟那么频繁，但比 15 天更及时
  static const Duration _activeSyncInterval = Duration(minutes: 5);

  ImUserInfoService({
    required ApiUsersDao userCacheDao,
    required ApiGroupsDao apiGroupsDao,
    required ApiGroupMembersDao apiGroupMembersDao,
    required String xmppDomain,
    // v11: classId 改为 int 类型
    Future<List<ClassMemberBrief>> Function(int classId)?
        classMembersFetcher,
    Future<List<UserBrief>> Function(List<int> uids)? batchUsersFetcher,
    // v2.7.1: 新增 batch-jid fetcher
    Future<List<UserBrief>> Function(List<String> bareJids)? batchUsersByJidsFetcher,
    // v25.3: 事件总线（用于通知 UI 刷新）
    EventBus? eventBus,
  })  : _userCacheDao = userCacheDao,
        _apiGroupsDao = apiGroupsDao,
        _apiGroupMembersDao = apiGroupMembersDao,
        _xmppDomain = xmppDomain,
        _classMembersFetcher = classMembersFetcher,
        _batchUsersFetcher = batchUsersFetcher,
        _batchUsersByJidsFetcher = batchUsersByJidsFetcher,
        _eventBus = eventBus;

  // ===========================================================================
  // 核心查询方法
  // ===========================================================================

  /// 获取用户信息（缓存优先）
  ///
  /// 查询策略：
  /// 1. 先查 ApiUsers（本地缓存）
  /// 2. 如果缓存未命中且有 uid，加入批量获取队列
  ///
  /// [bareJid] 用户的 bareJid
  /// [uid] 可选的 uid（用于批量获取）
  ///
  /// 返回用户信息，未找到返回 null
  Future<ApiUser?> getUserInfo(String bareJid, {int? uid}) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);

    // 1. 查询本地缓存
    final cached = await _userCacheDao.getByBareJid(normalizedJid);
    if (cached != null) {
      return cached;
    }

    // 2. 如果有 uid，加入批量获取队列
    if (uid != null && uid > 0) {
      return _queueBatchFetch(uid, normalizedJid);
    }

    return null;
  }

  /// 从 occupant JID 推断并获取用户信息
  ///
  /// 处理群聊消息发送者的 occupant JID（如 `room@conference.domain/nickname`）
  /// 1. 从 occupant JID 提取 nickname
  /// 2. 构造可能的 bareJid：`{nickname}@{xmppDomain}`
  /// 3. 查询用户信息
  ///
  /// [occupantFullJid] 群成员的 occupant JID
  ///
  /// 返回 (resolvedBareJid, userInfo) 元组
  Future<({String? resolvedBareJid, ApiUser? userInfo})>
      getUserInfoFromOccupantJid(String occupantFullJid) async {
    // 提取 nickname
    final nickname = JidHelper.getNickname(occupantFullJid);
    if (nickname == null || nickname.isEmpty) {
      return (resolvedBareJid: null, userInfo: null);
    }

    // 构造 bareJid（从当前用户 JID 的 domain 获取）
    final inferredBareJid = '$nickname@$_xmppDomain';
    final normalizedJid = JidHelper.normalizeBareJid(inferredBareJid);

    // 查询用户信息
    final userInfo = await getUserInfo(normalizedJid);

    return (resolvedBareJid: normalizedJid, userInfo: userInfo);
  }

  /// 批量获取用户信息
  ///
  /// 从缓存和远程 API 获取多个用户的信息
  ///
  /// [bareJids] bareJid 列表
  ///
  /// 返回 UserInfoResult，包含成功获取的用户和失败的 JID
  Future<UserInfoResult> getBatchUserInfo(List<String> bareJids) async {
    if (bareJids.isEmpty) {
      return const UserInfoResult(users: {});
    }

    final normalizedJids =
        bareJids.map((j) => JidHelper.normalizeBareJid(j)).toSet().toList();

    // 1. 批量查询缓存（返回 Map<String, ImContact>）
    final cachedMap = await _userCacheDao.getByJids(normalizedJids);

    // 2. 找出缓存未命中的
    final missingJids =
        normalizedJids.where((j) => !cachedMap.containsKey(j)).toList();

    if (missingJids.isEmpty) {
      return UserInfoResult(users: cachedMap);
    }

    // 3. 尝试从 uid 批量获取（如果有 batchUsersFetcher）
    // 这里需要先知道 uid，通常从 GroupMembers 表获取
    // 暂时返回已有的缓存，缺失的加入 failedJids
    return UserInfoResult(
      users: cachedMap,
      failedJids: missingJids,
    );
  }

  // ===========================================================================
  // 单聊用户信息同步
  // ===========================================================================

  /// 同步获取用户信息（等待 API 返回）
  ///
  /// v2.7.1 新增：用于会话列表首次加载单聊用户信息
  ///
  /// 与 queueUserInfoFetchByJid 不同：
  /// - queueUserInfoFetchByJid: 异步懒加载（防抖队列），不等待结果
  /// - syncUserInfoByJids: 同步等待 API 返回，立即拿到结果
  ///
  /// 流程：
  /// 1. 先查本地缓存
  /// 2. 缓存未命中的 JID 调用 batch-jid API
  /// 3. 保存到 ApiUsers
  /// 4. 返回完整结果（缓存 + 新获取）
  ///
  /// [jids] bareJid 列表
  ///
  /// 返回 bareJid → ApiUser 映射
  Future<Map<String, ApiUser>> syncUserInfoByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    final normalizedJids =
        jids.map((j) => JidHelper.normalizeBareJid(j)).toSet().toList();

    // 1. 先查本地缓存
    final cachedMap = await _userCacheDao.getByJids(normalizedJids);

    // 2. 找出缓存未命中的
    final missingJids =
        normalizedJids.where((j) => !cachedMap.containsKey(j)).toList();

    if (missingJids.isEmpty) {
      // 全部命中缓存
      return cachedMap;
    }

    // 3. 调用 batch-jid API 获取缺失的用户信息
    final fetcher = _batchUsersByJidsFetcher;
    if (fetcher == null) {
      imLogWarn('未配置 batchUsersByJidsFetcher，无法同步单聊用户信息',
          tag: 'ImUserInfoService');
      return cachedMap;
    }

    try {
      imLog('同步获取 ${missingJids.length} 个单聊用户信息', tag: 'ImUserInfoService');

      // 调用 API（带超时）
      final users = await fetcher(missingJids).timeout(
        ProgressiveDisplayConfig.remoteDataTimeout,
        onTimeout: () {
          imLogWarn(
            '单聊用户信息同步超时 (${ProgressiveDisplayConfig.remoteDataTimeout.inSeconds}s)',
            tag: 'ImUserInfoService',
          );
          return <UserBrief>[];
        },
      );

      // 4. 保存到缓存
      if (users.isNotEmpty) {
        await _saveUserBriefs(users);
        imLogSuccess('单聊用户信息同步完成: ${users.length} 人', tag: 'ImUserInfoService');
      }

      // 5. 重新读取缓存（包含新获取的数据）
      return await _userCacheDao.getByJids(normalizedJids);
    } catch (e) {
      imLogWarn('单聊用户信息同步失败: $e', tag: 'ImUserInfoService');
      // 失败时返回已有缓存
      return cachedMap;
    }
  }

  // ===========================================================================
  // 群组用户信息同步
  // ===========================================================================

  /// 确保群组成员信息可用
  ///
  /// 进入群聊时调用，确保群成员的用户信息已加载
  ///
  /// 策略：
  /// 1. 根据同步模式检查缓存
  ///    - passive: 15 天缓存（v2.7 优化：会话列表加载）
  ///    - active: 5 分钟缓存（v2.7 优化：用户主动查看，给出较新数据）
  ///    - force: 忽略缓存（用户下拉刷新）
  /// 2. 检查是否是班级群（有 classId）
  /// 3. 班级群：调用班级成员 API
  /// 4. 非班级群：从 GroupMembers 收集 uid，批量获取缺失的
  /// 5. v2.7 优化：API 失败时使用本地缓存回退
  ///
  /// [roomBareJid] 群组的 bareJid
  /// [mode] 同步模式（默认 passive）
  ///
  /// 返回同步的用户数量
  Future<int> ensureGroupMembersInfo(
    String roomBareJid, {
    SyncMode mode = SyncMode.passive,
  }) async {
    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    // 1. 根据同步模式选择缓存间隔
    Duration? cacheInterval;
    switch (mode) {
      case SyncMode.passive:
        cacheInterval = _passiveSyncInterval;
        break;
      case SyncMode.active:
        cacheInterval = _activeSyncInterval;
        break;
      case SyncMode.force:
        cacheInterval = null; // 强制刷新，忽略缓存
        break;
    }

    // 2. 检查同步缓存
    if (cacheInterval != null) {
      final lastSyncTime = _groupSyncCache[normalizedRoomJid];
      if (lastSyncTime != null) {
        final elapsed = DateTime.now().difference(lastSyncTime);
        if (elapsed < cacheInterval) {
          imLog(
            '群组成员同步缓存命中: $normalizedRoomJid '
            '(模式: $mode, 距离上次同步 ${elapsed.inMinutes}分钟 < ${cacheInterval.inMinutes}分钟)',
            tag: 'ImUserInfoService',
          );
          return 0; // 缓存有效，跳过同步
        }
      }
    }

    // 2. 检查是否是班级群 (v18: 从 ApiGroups 获取 classId)
    final apiGroup = await _apiGroupsDao.getGroup(normalizedRoomJid);
    final classId = apiGroup?.classId;

    int syncedCount;
    if (classId != null) {
      // 3. 班级群：使用班级成员 API
      syncedCount = await _syncClassGroupMembers(normalizedRoomJid, classId);
    } else {
      // 4. 非班级群：从 GroupMembers 收集缺失的 uid，批量获取
      syncedCount = await _syncNonClassGroupMembers(normalizedRoomJid);
    }

    // 3. 更新同步缓存
    if (syncedCount > 0 || mode == SyncMode.force) {
      _groupSyncCache[normalizedRoomJid] = DateTime.now();
    }

    return syncedCount;
  }

  /// 同步班级群成员信息
  ///
  /// 调用 /api/v1/classes/{classId}/members 获取完整成员列表
  ///
  /// v2.7 优化：API 失败时回退到本地缓存
  /// v11: classId 改为 int 类型
  Future<int> _syncClassGroupMembers(
      String roomBareJid, int classId) async {
    final fetcher = _classMembersFetcher;
    if (fetcher == null) {
      imLogWarn('未配置 classMembersFetcher，无法同步班级群成员',
          tag: 'ImUserInfoService');
      return 0;
    }

    try {
      imLog('同步班级群成员: $roomBareJid (classId=$classId)',
          tag: 'ImUserInfoService');

      final members = await fetcher(classId);
      if (members.isEmpty) {
        return 0;
      }

      // 保存到 ImUserCache（使用 ClassMemberBrief）
      await _saveClassMembers(members);

      imLogSuccess('班级群成员同步完成: ${members.length} 人',
          tag: 'ImUserInfoService');
      return members.length;
    } catch (e) {
      imLogWarn('班级群成员同步失败: $e', tag: 'ImUserInfoService');

      // v2.7 优化：API 失败回退 ⛑️
      // 尝试从本地缓存获取群成员信息（即使可能过期）
      try {
        final cachedMembers = await _getCachedGroupMembers(roomBareJid);
        if (cachedMembers.isNotEmpty) {
          imLog(
            '⛑️ API 失败，使用本地缓存回退 (${cachedMembers.length} 人)',
            tag: 'ImUserInfoService',
          );
          return 0; // 返回 0 表示未刷新，但有缓存可用
        }
      } catch (cacheError) {
        imLogWarn('本地缓存读取失败: $cacheError', tag: 'ImUserInfoService');
      }

      return 0; // 无缓存可用
    }
  }

  /// 同步非班级群成员信息
  ///
  /// v18 重构：从 ApiGroupMembers 收集 uid，检查缓存，批量获取缺失的
  Future<int> _syncNonClassGroupMembers(String roomBareJid) async {
    final fetcher = _batchUsersFetcher;
    if (fetcher == null) {
      imLogWarn('未配置 batchUsersFetcher，无法同步非班级群成员',
          tag: 'ImUserInfoService');
      return 0;
    }

    try {
      imLog('同步非班级群成员: $roomBareJid', tag: 'ImUserInfoService');

      // 1. 从 ApiGroupMembers 获取成员 uid 列表 (v18: 使用业务成员表)
      final members = await _apiGroupMembersDao.getActiveMembers(roomBareJid);
      if (members.isEmpty) {
        return 0;
      }

      // 提取有效的 uid (v18: 直接从 ApiGroupMember 获取)
      final uids = members
          .where((m) => m.uid != null && m.uid! > 0)
          .map((m) => m.uid!)
          .toSet()
          .toList();

      if (uids.isEmpty) {
        imLog('群成员没有有效的 uid，跳过同步', tag: 'ImUserInfoService');
        return 0;
      }

      // 2. 检查哪些 uid 已经在缓存中
      final cachedUsersMap = await _userCacheDao.getByUids(uids);
      final cachedUids = cachedUsersMap.keys.toSet();

      // 3. 找出缺失的 uid
      final missingUids = uids.where((uid) => !cachedUids.contains(uid)).toList();

      if (missingUids.isEmpty) {
        imLog('所有成员信息已在缓存中', tag: 'ImUserInfoService');
        return cachedUsersMap.length;
      }

      // 4. 批量获取缺失的用户信息
      imLog('批量获取 ${missingUids.length} 个缺失用户信息',
          tag: 'ImUserInfoService');

      final fetchedUsers = await fetcher(missingUids);
      if (fetchedUsers.isNotEmpty) {
        await _saveUserBriefs(fetchedUsers);
      }

      imLogSuccess(
          '非班级群成员同步完成: 缓存 ${cachedUsersMap.length}，新获取 ${fetchedUsers.length}',
          tag: 'ImUserInfoService');
      return cachedUsersMap.length + fetchedUsers.length;
    } catch (e) {
      imLogWarn('非班级群成员同步失败: $e', tag: 'ImUserInfoService');

      // v2.7 优化：API 失败回退 ⛑️
      // 尝试从本地缓存获取群成员信息（即使可能过期）
      try {
        final cachedMembers = await _getCachedGroupMembers(roomBareJid);
        if (cachedMembers.isNotEmpty) {
          imLog(
            '⛑️ API 失败，使用本地缓存回退 (${cachedMembers.length} 人)',
            tag: 'ImUserInfoService',
          );
          return 0; // 返回 0 表示未刷新，但有缓存可用
        }
      } catch (cacheError) {
        imLogWarn('本地缓存读取失败: $cacheError', tag: 'ImUserInfoService');
      }

      return 0; // 无缓存可用
    }
  }

  // ===========================================================================
  // 批量获取队列（防抖）
  // ===========================================================================

  /// 将 uid 加入批量获取队列
  ///
  /// 使用防抖机制，合并短时间内的多次请求
  Future<ApiUser?> _queueBatchFetch(int uid, String bareJid) async {
    // 如果已有等待中的 completer，直接返回其 future
    if (_pendingCompleters.containsKey(uid)) {
      return _pendingCompleters[uid]!.future;
    }

    // 创建新的 completer
    final completer = Completer<ApiUser?>();
    _pendingCompleters[uid] = completer;
    _pendingUids.add(uid);

    // 重置定时器
    _batchTimer?.cancel();
    _batchTimer = Timer(Duration(milliseconds: _batchDelayMs), _executeBatchFetch);

    return completer.future;
  }

  /// 执行批量获取（带并发控制）
  void _executeBatchFetch() async {
    final fetcher = _batchUsersFetcher;
    if (fetcher == null) {
      // 没有 fetcher，完成所有等待的 completer
      _completeAllPending();
      return;
    }

    // 取出当前待处理的 uid
    final uidsToFetch = _pendingUids.take(_batchSize).toList();
    _pendingUids.removeAll(uidsToFetch);

    if (uidsToFetch.isEmpty) {
      return;
    }

    // 🆕 并发控制：等待可用槽位
    await _waitForAvailableSlot();

    // 🆕 执行批量请求（带监控）
    await _executeBatchWithMetrics(uidsToFetch, fetcher);

    // 如果还有待处理的 uid，继续下一批
    if (_pendingUids.isNotEmpty) {
      _batchTimer = Timer(Duration(milliseconds: _batchDelayMs), _executeBatchFetch);
    }
  }

  /// 等待可用的并发槽位
  Future<void> _waitForAvailableSlot() async {
    while (_activeBatches >= _maxConcurrentBatches) {
      // 等待 50ms 后重试
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  /// 执行单批请求（带性能监控）
  Future<void> _executeBatchWithMetrics(
    List<int> uidsToFetch,
    Future<List<UserBrief>> Function(List<int>) fetcher,
  ) async {
    _activeBatches++;
    final batchId = 'batch_${DateTime.now().millisecondsSinceEpoch}';

    try {
      // 🆕 性能监控：开始
      if (ProgressiveDisplayConfig.enableMetrics) {
        imLog(
          '━━━ 批量请求开始 ━━━\n'
          'ID: $batchId\n'
          'UID数量: ${uidsToFetch.length}\n'
          '当前并发: $_activeBatches/$_maxConcurrentBatches',
          tag: 'Metrics',
        );
      }

      final stopwatch = Stopwatch()..start();

      // 🆕 添加超时控制
      final users = await fetcher(uidsToFetch).timeout(
        ProgressiveDisplayConfig.remoteDataTimeout,
        onTimeout: () {
          imLogWarn(
            '批量请求超时 (${ProgressiveDisplayConfig.remoteDataTimeout.inSeconds}s)',
            tag: 'ImUserInfoService',
          );
          return <UserBrief>[];
        },
      );

      stopwatch.stop();

      // 过滤并保存到缓存（验证 bareJid）
      final validatedUsers = <UserBrief>[];
      final skippedCount = <int>[];

      for (final user in users) {
        final expectedJid = _expectedBareJidMap[user.uid];
        if (expectedJid != null) {
          // 有期望的 bareJid，需要验证
          final returnedJid = JidHelper.normalizeBareJid(user.bareJid);
          if (JidHelper.equalsBareJid(returnedJid, expectedJid)) {
            validatedUsers.add(user);
          } else {
            // bareJid 不匹配，跳过此用户
            imLogWarn(
              '懒加载 bareJid 不匹配: uid=${user.uid}, '
              'expected=$expectedJid, returned=$returnedJid',
              tag: 'ImUserInfoService',
            );
            skippedCount.add(user.uid);
          }
        } else {
          // 没有期望的 bareJid（来自 _queueBatchFetch 的同步调用）
          // 直接保存
          validatedUsers.add(user);
        }
      }

      // 保存验证通过的用户
      if (validatedUsers.isNotEmpty) {
        await _saveUserBriefs(validatedUsers);
      }

      // 🆕 性能监控：结束
      if (ProgressiveDisplayConfig.enableMetrics) {
        final elapsed = stopwatch.elapsedMilliseconds;
        final avgTime = validatedUsers.isNotEmpty
            ? (elapsed / validatedUsers.length).toStringAsFixed(1)
            : '0';

        imLog(
          '━━━ 批量请求完成 ━━━\n'
          'ID: $batchId\n'
          '耗时: ${elapsed}ms\n'
          '成功: ${validatedUsers.length}\n'
          '跳过: ${skippedCount.length}\n'
          '平均: ${avgTime}ms/用户\n'
          '当前并发: ${_activeBatches - 1}/$_maxConcurrentBatches',
          tag: 'Metrics',
        );
      }

      // 完成 completers
      final fetchedUidMap = {for (final u in validatedUsers) u.uid: u};

      for (final uid in uidsToFetch) {
        // 清理期望的 bareJid 映射
        _expectedBareJidMap.remove(uid);

        final completer = _pendingCompleters.remove(uid);
        if (completer != null && !completer.isCompleted) {
          final userBrief = fetchedUidMap[uid];
          if (userBrief != null) {
            // 从缓存读取完整数据
            final cached = await _userCacheDao.getByBareJid(
                JidHelper.normalizeBareJid(userBrief.bareJid));
            completer.complete(cached);
          } else {
            completer.complete(null);
          }
        }
      }
    } catch (e) {
      imLogWarn('批量获取用户信息失败: $e', tag: 'ImUserInfoService');

      // 失败时完成所有等待的 completer 并清理
      for (final uid in uidsToFetch) {
        _expectedBareJidMap.remove(uid);
        final completer = _pendingCompleters.remove(uid);
        if (completer != null && !completer.isCompleted) {
          completer.complete(null);
        }
      }
    } finally {
      _activeBatches--;
    }
  }

  /// 完成所有等待中的 completer
  void _completeAllPending() {
    for (final completer in _pendingCompleters.values) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
    _pendingUids.clear();
    _pendingCompleters.clear();
    _expectedBareJidMap.clear();
  }

  // ===========================================================================
  // 懒加载用户信息（公开方法）
  // ===========================================================================

  /// 将用户加入批量获取队列（Fire-and-forget 模式）
  ///
  /// 用于懒加载场景：UI 显示时发现缓存未命中，触发异步获取
  ///
  /// 验证策略：
  /// - 假设 JID localpart 是 uid，调用 batch API
  /// - API 返回的 bareJid 必须与 expectedBareJid 匹配才会保存
  /// - 不匹配时静默丢弃（可能是旧数据或错误的 uid-jid 假设）
  ///
  /// [uid] 从 bareJid localpart 解析出的用户 ID
  /// [expectedBareJid] 期望的 bareJid（用于验证 API 返回）
  void queueUserInfoFetch(int uid, String expectedBareJid) {
    if (_batchUsersFetcher == null) return;
    if (uid <= 0) return;

    final normalizedJid = JidHelper.normalizeBareJid(expectedBareJid);

    // 已在队列中，更新期望的 bareJid（以最新为准）
    if (_pendingUids.contains(uid)) {
      _expectedBareJidMap[uid] = normalizedJid;
      return;
    }

    // 加入队列
    _pendingUids.add(uid);
    _expectedBareJidMap[uid] = normalizedJid;

    // 重置定时器
    _batchTimer?.cancel();
    _batchTimer = Timer(Duration(milliseconds: _batchDelayMs), _executeBatchFetch);

    imLog('懒加载用户信息: uid=$uid, expectedJid=$normalizedJid',
        tag: 'ImUserInfoService');
  }

  /// 将用户加入批量获取队列（by bareJid） - v2.7.1 新增
  ///
  /// 用于懒加载场景：UI 显示时发现缓存未命中，触发异步获取
  ///
  /// 特点：
  /// - 支持非纯数字 JID（如业务管理员）
  /// - 使用 Set 自动去重（多群加载时防止重复请求）
  /// - 使用防抖机制聚合短时间内的多个请求
  /// - 直接使用 bareJid 调用 /api/v1/users/batch-jid API
  ///
  /// v25.3 优化：
  /// - 只在第一个 JID 加入时启动定时器
  /// - 后续 JID 只加入 Set，不重置定时器
  /// - 确保所有缺失的 JID 在同一批次请求中发送
  ///
  /// [bareJid] 用户的 bareJid
  void queueUserInfoFetchByJid(String bareJid) {
    if (_batchUsersByJidsFetcher == null) {
      imLogWarn('queueUserInfoFetchByJid: fetcher 未配置，跳过 $bareJid',
          tag: 'ImUserInfoService');
      return;
    }

    final normalizedJid = JidHelper.normalizeBareJid(bareJid);

    // Set 自动去重
    final isNew = _pendingBareJids.add(normalizedJid);

    // 🔍 Debug: 追踪 Set 状态
    imLog(
      'queueUserInfoFetchByJid: jid=$normalizedJid, '
      'isNew=$isNew, pendingCount=${_pendingBareJids.length}, '
      'pendingJids=${_pendingBareJids.toList()}',
      tag: 'ImUserInfoService',
    );

    // v25.3 优化：只在第一个 JID 加入时启动定时器
    // 后续 JID 只加入 Set，不重置定时器
    // 这样可以确保所有在定时器触发前加入的 JID 都在同一批次请求中
    if (_batchTimerByJid == null || !_batchTimerByJid!.isActive) {
      _batchTimerByJid = Timer(
        Duration(milliseconds: _batchDelayMs),
        _executeBatchFetchByJids,
      );
      imLog('queueUserInfoFetchByJid: 启动定时器，${_batchDelayMs}ms 后执行批量请求',
          tag: 'ImUserInfoService');
    }
  }

  /// 执行批量获取（by bareJids） - v2.7.1 新增
  ///
  /// 批量获取用户信息（通过 bareJid 列表）
  ///
  /// 流程：
  /// 1. 取出待处理的 bareJids（最多 _batchSize 个）
  /// 2. 调用 batch-jid API
  /// 3. 保存到 ImUserCache
  /// 4. ⭐ v2.7.2: 为请求成功但无数据的 JID 创建空记录（防止重复请求）
  /// 5. 如果还有待处理的，继续下一批
  ///
  /// 超时处理：
  /// - 使用 ProgressiveDisplayConfig.remoteDataTimeout
  /// - 超时返回空列表，不影响后续批次
  ///
  /// 空记录策略 (v2.7.2)：
  /// - 请求成功但 API 未返回数据的 JID，说明用户可能已被移除或不存在
  /// - 为这些 JID 创建空记录（仅 bareJid + updatedAt），防止重复请求
  /// - UI 层根据空记录显示占位信息
  Future<void> _executeBatchFetchByJids() async {
    final fetcher = _batchUsersByJidsFetcher;
    if (fetcher == null) {
      _pendingBareJids.clear();
      return;
    }

    // 🔍 Debug: 追踪定时器触发时的 Set 状态
    imLog(
      '_executeBatchFetchByJids: 定时器触发, pendingCount=${_pendingBareJids.length}, '
      'pendingJids=${_pendingBareJids.toList()}',
      tag: 'ImUserInfoService',
    );

    // 取出当前待处理的 bareJids
    final jidsToFetch = _pendingBareJids.take(_batchSize).toList();
    _pendingBareJids.removeAll(jidsToFetch);

    if (jidsToFetch.isEmpty) {
      imLog('_executeBatchFetchByJids: 无待处理 JID，跳过', tag: 'ImUserInfoService');
      return;
    }

    // 🔍 Debug: 追踪即将发送的 JIDs
    imLog(
      '_executeBatchFetchByJids: 准备调用 API, jidsToFetch=$jidsToFetch',
      tag: 'ImUserInfoService',
    );

    try {
      imLog('批量获取用户信息（by bareJid）: ${jidsToFetch.length} 个',
          tag: 'ImUserInfoService');

      // 调用 batch-jid API（带超时）
      final users = await fetcher(jidsToFetch).timeout(
        ProgressiveDisplayConfig.remoteDataTimeout,
        onTimeout: () {
          imLogWarn(
            '批量请求超时（bareJid）(${ProgressiveDisplayConfig.remoteDataTimeout.inSeconds}s)',
            tag: 'ImUserInfoService',
          );
          return <UserBrief>[];
        },
      );

      // 保存到缓存
      if (users.isNotEmpty) {
        await _saveUserBriefs(users);
        imLogSuccess('批量获取成功（bareJid）: ${users.length} 人',
            tag: 'ImUserInfoService');
      }

      // ⭐ v2.7.2: 为请求成功但无数据的 JID 创建空记录（仅新 JID）
      // 找出哪些 JID 没有返回数据
      final returnedJids = users
          .map((u) => JidHelper.normalizeBareJid(u.bareJid))
          .toSet();
      final notFoundJids = jidsToFetch
          .map((jid) => JidHelper.normalizeBareJid(jid))
          .where((jid) => !returnedJids.contains(jid))
          .toList();

      if (notFoundJids.isNotEmpty) {
        // 只为缓存中不存在的 JID 创建空记录
        // 已有数据的保持不变（可能是临时问题，保持缓存有效性）
        await _saveEmptyRecordsForNewJids(notFoundJids);
      }
    } catch (e) {
      imLogWarn('批量获取用户信息失败（bareJid）: $e', tag: 'ImUserInfoService');
    }

    // 继续处理剩余的
    if (_pendingBareJids.isNotEmpty) {
      _batchTimerByJid = Timer(
        Duration(milliseconds: _batchDelayMs),
        _executeBatchFetchByJids,
      );
    }
  }

  /// 为新的未找到 JID 创建空记录
  ///
  /// v2.7.2 新增：请求成功但 API 未返回数据的 JID
  /// - 只为缓存中**不存在**的 JID 创建空记录
  /// - 已有数据的 JID 保持不变（保持缓存有效性，后续定时清理）
  /// - 空记录防止重复请求，UI 显示占位信息
  Future<void> _saveEmptyRecordsForNewJids(List<String> jids) async {
    if (jids.isEmpty) return;

    // 1. 查询哪些 JID 已经在缓存中
    final existingMap = await _userCacheDao.getByJids(jids);

    // 2. 过滤出缓存中不存在的 JID
    final newJids = jids.where((jid) => !existingMap.containsKey(jid)).toList();

    if (newJids.isEmpty) {
      imLog(
        '所有未找到的 JID 已有缓存，跳过创建空记录',
        tag: 'ImUserInfoService',
      );
      return;
    }

    // 3. 只为新 JID 创建空记录 (v18: 使用 ApiUsersCompanion)
    final companions = newJids.map((jid) {
      return ApiUsersCompanion(
        bareJid: Value(jid), // 已经是 normalized
        // 不设置其他字段，使用 Value.absent()
        // 表示"已查询过但无数据"
        updatedAt: Value(DateTime.now()),
      );
    }).toList();

    await _userCacheDao.batchUpsert(companions);

    imLog(
      '为 ${newJids.length} 个新 JID 创建空记录（防止重复请求），'
      '${existingMap.length} 个已有缓存保持不变',
      tag: 'ImUserInfoService',
    );
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 保存 UserBrief 列表到 ApiUsers
  ///
  /// v18 重构：使用 ApiUsersCompanion
  /// v25: 添加 isSystemAccount 字段
  /// v25.1: 只有当 nickname/avatar 非空时才更新，避免覆盖已有数据
  /// v25.3: 保存后发送 UserInfoUpdated 事件，通知 UI 刷新
  Future<void> _saveUserBriefs(List<UserBrief> users) async {
    if (users.isEmpty) return;

    final normalizedJids = <String>[];
    final companions = users.map((u) {
      final normalizedJid = JidHelper.normalizeBareJid(u.bareJid);
      normalizedJids.add(normalizedJid);
      // v25.1: 只有当 nickname/avatar 非空时才更新
      // 避免 API 返回 null/空时覆盖数据库中已有的数据
      final hasValidNickname = u.nickname.isNotEmpty;
      final hasValidAvatar = u.avatar != null && u.avatar!.isNotEmpty;

      // 🔍 Debug: 追踪用户信息保存
      imLog(
        '保存用户: jid=$normalizedJid, nickname=${u.nickname}, '
        'avatar=${u.avatar}, hasValidAvatar=$hasValidAvatar',
        tag: 'ImUserInfoService',
      );

      return ApiUsersCompanion(
        bareJid: Value(normalizedJid),
        uid: Value(u.uid),
        name: hasValidNickname ? Value(u.nickname) : const Value.absent(),
        avatar: hasValidAvatar ? Value(u.avatar) : const Value.absent(),
        gender: Value(u.gender?.toString()), // v18: gender 改为 String
        isSystemAccount: Value(u.isSystemAccount), // v25: 系统账号标识
        updatedAt: Value(DateTime.now()),
      );
    }).toList();

    await _userCacheDao.batchUpsert(companions);

    // v25.3: 发送 UserInfoUpdated 事件，通知 UI 刷新（如聊天页面）
    _eventBus?.emit(UserInfoUpdated(normalizedJids));
  }

  /// 保存 ClassMemberBrief 列表到 ApiUsers
  ///
  /// 班级成员 API 返回的数据结构略有不同（使用 memberBareJid）
  /// v18 重构：使用 ApiUsersCompanion
  /// v25.1: 只有当 nickname/avatar 非空时才更新，避免覆盖已有数据
  Future<void> _saveClassMembers(List<ClassMemberBrief> members) async {
    if (members.isEmpty) return;

    final companions = members.map((m) {
      final normalizedJid = JidHelper.normalizeBareJid(m.memberBareJid);
      // v25.1: 只有当 nickname/avatar 非空时才更新
      final hasValidNickname = m.nickname.isNotEmpty;
      final hasValidAvatar = m.avatar != null && m.avatar!.isNotEmpty;
      return ApiUsersCompanion(
        bareJid: Value(normalizedJid),
        uid: Value(m.uid),
        name: hasValidNickname ? Value(m.nickname) : const Value.absent(),
        avatar: hasValidAvatar ? Value(m.avatar) : const Value.absent(),
        gender: Value(m.gender?.toString()), // v18: gender 改为 String
        role: Value(m.role), // v18: 保存业务角色
        updatedAt: Value(DateTime.now()),
      );
    }).toList();

    await _userCacheDao.batchUpsert(companions);
  }

  /// 从本地缓存获取群成员信息（用于 API 失败回退）
  ///
  /// v2.7 优化：API 失败时不返回空，而是使用过期缓存兜底
  /// v18 重构：使用 ApiGroupMembers 和 ApiUsers
  ///
  /// 返回成员的 ApiUser 列表（可能为空）
  Future<List<ApiUser>> _getCachedGroupMembers(String roomBareJid) async {
    try {
      // 1. 从 ApiGroupMembers 表获取成员 uid 列表 (v18)
      final members = await _apiGroupMembersDao.getActiveMembers(roomBareJid);
      if (members.isEmpty) {
        return [];
      }

      // 2. 提取有效的 uid (v18: 直接从 ApiGroupMember 获取)
      final uids = members
          .where((m) => m.uid != null && m.uid! > 0)
          .map((m) => m.uid!)
          .toSet()
          .toList();

      if (uids.isEmpty) {
        return [];
      }

      // 3. 从 ApiUsers 批量查询
      final cachedUsersMap = await _userCacheDao.getByUids(uids);

      // 4. 返回缓存的用户信息列表
      return cachedUsersMap.values.toList();
    } catch (e) {
      imLogWarn('从本地缓存读取群成员失败: $e', tag: 'ImUserInfoService');
      return [];
    }
  }

  /// 释放资源
  void dispose() {
    _batchTimer?.cancel();
    _batchTimerByJid?.cancel(); // v2.7.1: 清理 batch-jid 定时器

    _pendingUids.clear();
    _pendingBareJids.clear(); // v2.7.1: 清理待处理 bareJids
    _expectedBareJidMap.clear();
    _groupSyncCache.clear(); // 清理群组同步缓存

    // 完成所有等待的 completer
    for (final completer in _pendingCompleters.values) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
    _pendingCompleters.clear();
  }

  // ===========================================================================
  // Debug 诊断方法
  // ===========================================================================

  /// 获取当前批量请求状态（Debug 用）
  Map<String, dynamic> getDebugStatus() {
    return {
      'pendingUids': _pendingUids.length,
      'pendingBareJids': _pendingBareJids.length, // v2.7.1: bareJid 队列
      'activeBatches': _activeBatches,
      'maxConcurrent': _maxConcurrentBatches,
      'pendingCompleters': _pendingCompleters.length,
      'expectedJids': _expectedBareJidMap.length,
      'groupSyncCache': _groupSyncCache.length, // 群组同步缓存数量
    };
  }

  /// 打印当前状态（Debug 用）
  void printStatus() {
    if (!ProgressiveDisplayConfig.enableMetrics) return;

    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    // ignore: avoid_print
    print('📊 ImUserInfoService 状态');
    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    // ignore: avoid_print
    print('⏳ 待处理 UID: ${_pendingUids.length}');
    // ignore: avoid_print
    print('🔄 执行中批次: $_activeBatches/$_maxConcurrentBatches');
    // ignore: avoid_print
    print('⏸️  等待完成: ${_pendingCompleters.length}');
    // ignore: avoid_print
    print('🏷️  期望验证: ${_expectedBareJidMap.length}');
    // ignore: avoid_print
    print('💾 群组同步缓存: ${_groupSyncCache.length}');
    // ignore: avoid_print
    print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  }
}
