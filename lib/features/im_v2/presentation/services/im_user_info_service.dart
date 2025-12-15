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
/// ImUserCacheDao  API DataSource
/// (本地缓存)      (远程获取)
/// ```
///
/// 数据来源优先级：
/// 1. ImUserCache 本地缓存（最快）
/// 2. GroupMembers 表（群成员信息）
/// 3. 班级 API：/api/v1/classes/{classId}/members（班级群）
/// 4. 批量用户 API：/api/v1/users/batch（通用）
///
/// 使用场景：
/// - 进入群聊：确保群成员信息可用
/// - 收到消息：解析发送者昵称
/// - 会话列表：显示 lastMessage 发送者
library;

import 'dart:async';

import '../../core/im_config.dart';
import '../../core/im_logger.dart';
import '../../core/jid_helper.dart';
import '../../data/database/app_database.dart' show ImUserCacheCompanion, ImUserCacheData;
import '../../data/database/daos/im_user_cache_dao.dart';
import '../../data/database/daos/groups_dao.dart';
import 'package:drift/drift.dart' show Value;

/// 用户信息获取结果
class UserInfoResult {
  /// bareJid → 用户信息
  final Map<String, ImUserCacheData> users;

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
  int uid,
  String bareJid,
  String nickname,
  String? avatar,
  int? gender, // 0=未知, 1=男, 2=女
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
  final ImUserCacheDao _userCacheDao;
  final GroupsDao _groupsDao;
  final ImConfig _config;

  /// 班级成员获取器
  ///
  /// 从业务 API (/api/v1/classes/{classId}/members) 获取班级成员列表
  /// 返回 ClassMemberBrief 列表（包含 memberBareJid, uid, nickname, avatar, role）
  final Future<List<ClassMemberBrief>> Function(String classId)?
      _classMembersFetcher;

  /// 批量用户获取器
  ///
  /// 从业务 API (/api/v1/users/batch) 批量获取用户信息
  /// 输入：uid 列表
  /// 输出：UserBrief 列表
  final Future<List<UserBrief>> Function(List<int> uids)? _batchUsersFetcher;

  /// 防抖控制：批量获取用户的延迟时间（毫秒）
  static const int _batchDelayMs = 100;

  /// 批量获取的最大数量
  static const int _batchSize = 50;

  /// 待批量获取的 uid 队列
  final Set<int> _pendingUids = {};

  /// 批量获取定时器
  Timer? _batchTimer;

  /// 批量获取完成的 Completer
  final Map<int, Completer<ImUserCacheData?>> _pendingCompleters = {};

  /// 懒加载时记录的 uid → expectedBareJid 映射
  ///
  /// 用于验证 API 返回的 bareJid 是否与预期一致
  /// 只有匹配时才认为 uid-jid 关系有效并保存到缓存
  final Map<int, String> _expectedBareJidMap = {};

  ImUserInfoService({
    required ImUserCacheDao userCacheDao,
    required GroupsDao groupsDao,
    required ImConfig config,
    Future<List<ClassMemberBrief>> Function(String classId)?
        classMembersFetcher,
    Future<List<UserBrief>> Function(List<int> uids)? batchUsersFetcher,
  })  : _userCacheDao = userCacheDao,
        _groupsDao = groupsDao,
        _config = config,
        _classMembersFetcher = classMembersFetcher,
        _batchUsersFetcher = batchUsersFetcher;

  // ===========================================================================
  // 核心查询方法
  // ===========================================================================

  /// 获取用户信息（缓存优先）
  ///
  /// 查询策略：
  /// 1. 先查 ImUserCache（本地缓存）
  /// 2. 如果缓存未命中且有 uid，加入批量获取队列
  ///
  /// [bareJid] 用户的 bareJid
  /// [uid] 可选的 uid（用于批量获取）
  ///
  /// 返回用户信息，未找到返回 null
  Future<ImUserCacheData?> getUserInfo(String bareJid, {int? uid}) async {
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
  Future<({String? resolvedBareJid, ImUserCacheData? userInfo})>
      getUserInfoFromOccupantJid(String occupantFullJid) async {
    // 提取 nickname
    final nickname = JidHelper.getNickname(occupantFullJid);
    if (nickname == null || nickname.isEmpty) {
      return (resolvedBareJid: null, userInfo: null);
    }

    // 构造 bareJid
    final inferredBareJid = _config.buildJid(nickname);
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

    // 1. 批量查询缓存（返回 Map<String, ImUserCacheData>）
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
  // 群组用户信息同步
  // ===========================================================================

  /// 确保群组成员信息可用
  ///
  /// 进入群聊时调用，确保群成员的用户信息已加载
  ///
  /// 策略：
  /// 1. 检查是否是班级群（有 classId）
  /// 2. 班级群：调用班级成员 API
  /// 3. 非班级群：从 GroupMembers 收集 uid，批量获取缺失的
  ///
  /// [roomBareJid] 群组的 bareJid
  ///
  /// 返回同步的用户数量
  Future<int> ensureGroupMembersInfo(String roomBareJid) async {
    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    // 检查是否是班级群
    final group = await _groupsDao.getGroup(normalizedRoomJid);
    final classId = group?.classId;

    if (classId != null && classId.isNotEmpty) {
      // 班级群：使用班级成员 API
      return _syncClassGroupMembers(normalizedRoomJid, classId);
    } else {
      // 非班级群：从 GroupMembers 收集缺失的 uid，批量获取
      return _syncNonClassGroupMembers(normalizedRoomJid);
    }
  }

  /// 同步班级群成员信息
  ///
  /// 调用 /api/v1/classes/{classId}/members 获取完整成员列表
  Future<int> _syncClassGroupMembers(
      String roomBareJid, String classId) async {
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
      return 0;
    }
  }

  /// 同步非班级群成员信息
  ///
  /// 从 GroupMembers 收集 uid，检查缓存，批量获取缺失的
  Future<int> _syncNonClassGroupMembers(String roomBareJid) async {
    final fetcher = _batchUsersFetcher;
    if (fetcher == null) {
      imLogWarn('未配置 batchUsersFetcher，无法同步非班级群成员',
          tag: 'ImUserInfoService');
      return 0;
    }

    try {
      imLog('同步非班级群成员: $roomBareJid', tag: 'ImUserInfoService');

      // 1. 从 GroupMembers 获取成员 uid 列表
      final members = await _groupsDao.getGroupMembers(roomBareJid);
      if (members.isEmpty) {
        return 0;
      }

      // 提取有效的 uid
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
      return 0;
    }
  }

  // ===========================================================================
  // 批量获取队列（防抖）
  // ===========================================================================

  /// 将 uid 加入批量获取队列
  ///
  /// 使用防抖机制，合并短时间内的多次请求
  Future<ImUserCacheData?> _queueBatchFetch(int uid, String bareJid) async {
    // 如果已有等待中的 completer，直接返回其 future
    if (_pendingCompleters.containsKey(uid)) {
      return _pendingCompleters[uid]!.future;
    }

    // 创建新的 completer
    final completer = Completer<ImUserCacheData?>();
    _pendingCompleters[uid] = completer;
    _pendingUids.add(uid);

    // 重置定时器
    _batchTimer?.cancel();
    _batchTimer = Timer(Duration(milliseconds: _batchDelayMs), _executeBatchFetch);

    return completer.future;
  }

  /// 执行批量获取
  void _executeBatchFetch() async {
    final fetcher = _batchUsersFetcher;
    if (fetcher == null) {
      // 没有 fetcher，完成所有等待的 completer
      for (final completer in _pendingCompleters.values) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }
      _pendingUids.clear();
      _pendingCompleters.clear();
      _expectedBareJidMap.clear();
      return;
    }

    // 取出当前待处理的 uid
    final uidsToFetch = _pendingUids.take(_batchSize).toList();
    _pendingUids.removeAll(uidsToFetch);

    if (uidsToFetch.isEmpty) {
      return;
    }

    try {
      imLog('批量获取 ${uidsToFetch.length} 个用户信息', tag: 'ImUserInfoService');

      final users = await fetcher(uidsToFetch);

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
        imLog('保存 ${validatedUsers.length} 个验证通过的用户',
            tag: 'ImUserInfoService');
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
    }

    // 如果还有待处理的 uid，继续下一批
    if (_pendingUids.isNotEmpty) {
      _batchTimer = Timer(Duration(milliseconds: _batchDelayMs), _executeBatchFetch);
    }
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

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 保存 UserBrief 列表到 ImUserCache
  Future<void> _saveUserBriefs(List<UserBrief> users) async {
    if (users.isEmpty) return;

    final companions = users.map((u) {
      final normalizedJid = JidHelper.normalizeBareJid(u.bareJid);
      return ImUserCacheCompanion(
        bareJid: Value(normalizedJid),
        uid: Value(u.uid),
        nickname: Value(u.nickname),
        avatar: Value(u.avatar),
        gender: Value(u.gender),
        updatedAt: Value(DateTime.now()),
      );
    }).toList();

    await _userCacheDao.batchUpsert(companions);
  }

  /// 保存 ClassMemberBrief 列表到 ImUserCache
  ///
  /// 班级成员 API 返回的数据结构略有不同（使用 memberBareJid）
  Future<void> _saveClassMembers(List<ClassMemberBrief> members) async {
    if (members.isEmpty) return;

    final companions = members.map((m) {
      final normalizedJid = JidHelper.normalizeBareJid(m.memberBareJid);
      return ImUserCacheCompanion(
        bareJid: Value(normalizedJid),
        uid: Value(m.uid),
        nickname: Value(m.nickname),
        avatar: Value(m.avatar),
        gender: Value(m.gender),
        updatedAt: Value(DateTime.now()),
      );
    }).toList();

    await _userCacheDao.batchUpsert(companions);
  }

  /// 释放资源
  void dispose() {
    _batchTimer?.cancel();
    _pendingUids.clear();
    _expectedBareJidMap.clear();

    // 完成所有等待的 completer
    for (final completer in _pendingCompleters.values) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
    _pendingCompleters.clear();
  }
}
