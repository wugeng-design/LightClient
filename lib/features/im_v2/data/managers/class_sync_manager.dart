//TODO: 后面就不用这个接口了，因为后面所有的群都由业务发现，走群同步(包括班级班)
/// 班级同步管理器
///
/// 职责：
/// - 班级发现：从业务 API 获取班级列表
/// - 班级书签补全：自动添加缺失的 XMPP 书签
/// - classId 映射管理：维护 JID ↔ classId 关系
/// - 班级成员同步：获取并保存班级群成员
/// - 用户缓存：保存成员信息到 ImUserCache
///
/// 架构位置：
/// ```
/// DataSyncOrchestrator / SyncRepository
///          ↓
/// ClassSyncManager.discoverAndSyncClasses()
///          ↓
/// GroupsDao + ConversationsDao + ImContactsDao + BookmarksManager
/// ```
///
/// 与 ClassMemberSyncService 的关系：
/// - ClassSyncManager: Manager 层抽象，提供接口契约
/// - ClassMemberSyncService: 可作为内部实现细节，或被合并
///
/// 设计决策：
/// - 抽象接口支持 mock 测试
/// - 业务 API 通过回调注入，解耦 IM 模块与业务层
/// - 支持增量同步（通过过期时间戳判断）
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/database/app_database.dart'
    show ApiGroupMembersCompanion, ApiGroupsCompanion, GroupsCompanion;
import 'package:arise_edx/features/im_v2/data/database/daos/api_group_members_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/api_groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/api_users_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/groups_dao.dart';
import 'package:arise_edx/shared/domain/repositories/class_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:whixp/whixp.dart' show BookmarksManager, ConferenceBookmark;

// ============================================================================
// 类型定义
// ============================================================================

/// 班级成员信息
typedef ClassMemberInfo = ({
  String memberBareJid,
  int uid,
  String nickname,
  String? avatar,
  String role,
});

/// 班级信息
typedef ClassInfo = ({
  int classId,
  String classBareJid,
  String name,
});

// ============================================================================
// 抽象接口
// ============================================================================

/// 班级同步管理器接口
///
/// 定义班级发现和成员同步的契约
abstract class ClassSyncManager {
  /// 发现并同步班级
  ///
  /// 从业务 API 获取班级列表，补全缺失的书签，保存 classId 映射
  ///
  /// [token] 取消令牌
  /// 返回同步结果
  Future<ClassDiscoveryResult> discoverAndSyncClasses(CancellationToken token);

  /// 后台同步班级群成员
  ///
  /// 遍历所有需要同步成员的班级群，批量获取成员信息
  ///
  /// [token] 取消令牌
  /// 返回同步结果
  Future<MemberSyncResult> syncGroupMembersBackground(CancellationToken token);

  /// 同步特定班级群的成员
  ///
  /// [roomBareJid] 群 JID
  /// [classId] 班级 ID
  /// [token] 取消令牌
  /// 返回成员数量
  Future<int> syncClassGroupMembers(
    String roomBareJid,
    int classId,
    CancellationToken token,
  );

  /// 获取班级群的 classId
  ///
  /// [roomBareJid] 群 JID
  /// 返回 classId，不存在则返回 null
  Future<int?> getClassId(String roomBareJid);

  /// 释放资源
  void dispose();
}

// ============================================================================
// 数据类
// ============================================================================

/// 班级发现结果
class ClassDiscoveryResult {
  /// 是否成功
  final bool success;

  /// 发现的班级总数
  final int totalCount;

  /// 新添加的书签数
  final int newBookmarkCount;

  /// 更新的映射数
  final int mappingCount;

  /// 耗时
  final Duration duration;

  /// 错误信息（失败时）
  final String? error;

  const ClassDiscoveryResult._({
    required this.success,
    required this.totalCount,
    required this.newBookmarkCount,
    required this.mappingCount,
    required this.duration,
    this.error,
  });

  factory ClassDiscoveryResult.success({
    required int totalCount,
    required int newBookmarkCount,
    required int mappingCount,
    required Duration duration,
  }) {
    return ClassDiscoveryResult._(
      success: true,
      totalCount: totalCount,
      newBookmarkCount: newBookmarkCount,
      mappingCount: mappingCount,
      duration: duration,
    );
  }

  factory ClassDiscoveryResult.failure({
    required String error,
    required Duration duration,
  }) {
    return ClassDiscoveryResult._(
      success: false,
      totalCount: 0,
      newBookmarkCount: 0,
      mappingCount: 0,
      duration: duration,
      error: error,
    );
  }

  factory ClassDiscoveryResult.skipped() {
    return const ClassDiscoveryResult._(
      success: true,
      totalCount: 0,
      newBookmarkCount: 0,
      mappingCount: 0,
      duration: Duration.zero,
    );
  }

  @override
  String toString() =>
      'ClassDiscoveryResult(total: $totalCount, new: $newBookmarkCount, mapped: $mappingCount)';
}

/// 成员同步结果
class MemberSyncResult {
  /// 是否成功
  final bool success;

  /// 同步的群数量
  final int groupCount;

  /// 成功的群数量
  final int successCount;

  /// 失败的群数量
  final int failCount;

  /// 同步的成员总数
  final int totalMemberCount;

  /// 耗时
  final Duration duration;

  /// 错误信息（失败时）
  final String? error;

  const MemberSyncResult._({
    required this.success,
    required this.groupCount,
    required this.successCount,
    required this.failCount,
    required this.totalMemberCount,
    required this.duration,
    this.error,
  });

  factory MemberSyncResult.success({
    required int groupCount,
    required int successCount,
    required int failCount,
    required int totalMemberCount,
    required Duration duration,
  }) {
    return MemberSyncResult._(
      success: true,
      groupCount: groupCount,
      successCount: successCount,
      failCount: failCount,
      totalMemberCount: totalMemberCount,
      duration: duration,
    );
  }

  factory MemberSyncResult.failure({
    required String error,
    required Duration duration,
  }) {
    return MemberSyncResult._(
      success: false,
      groupCount: 0,
      successCount: 0,
      failCount: 0,
      totalMemberCount: 0,
      duration: duration,
      error: error,
    );
  }

  factory MemberSyncResult.skipped() {
    return const MemberSyncResult._(
      success: true,
      groupCount: 0,
      successCount: 0,
      failCount: 0,
      totalMemberCount: 0,
      duration: Duration.zero,
    );
  }

  @override
  String toString() =>
      'MemberSyncResult(groups: $groupCount, success: $successCount, fail: $failCount, members: $totalMemberCount)';
}

// ============================================================================
// 实现类
// ============================================================================

/// 班级同步管理器实现
///
/// v18 重构：使用 ApiUsersDao 保存业务用户信息
/// v18 重构：使用 ApiGroupsDao/ApiGroupMembersDao 保存业务群组/成员数据
class ClassSyncManagerImpl implements ClassSyncManager {
  final GroupsDao _groupsDao;
  final ApiGroupsDao _apiGroupsDao;
  final ApiGroupMembersDao _apiGroupMembersDao;
  final ConversationsDao _conversationsDao;
  final ApiUsersDao _apiUsersDao;
  final ImConfig _config;

  /// 班级列表获取器（从业务 API）
  final Future<List<ClassInfo>> Function()? _classListFetcher;

  /// 班级成员获取器（从业务 API）
  final Future<List<ClassMemberInfo>> Function(int classId)? _membersFetcher;

  /// 班级信息仓库（用于缓存检查和刷新）
  final ClassRepository? _classRepository;

  /// 数据库刷新回调
  final Future<void> Function()? _flushCallback;

  /// 日志标签
  static const String _tag = 'ClassSyncManager';

  /// 成员同步间隔（避免请求过于密集）
  static const Duration _memberSyncDelay = Duration(milliseconds: 100);

  ClassSyncManagerImpl({
    required GroupsDao groupsDao,
    required ApiGroupsDao apiGroupsDao,
    required ApiGroupMembersDao apiGroupMembersDao,
    required ConversationsDao conversationsDao,
    required ApiUsersDao apiUsersDao,
    required ImConfig config,
    Future<List<ClassInfo>> Function()? classListFetcher,
    Future<List<ClassMemberInfo>> Function(int classId)? membersFetcher,
    ClassRepository? classRepository,
    Future<void> Function()? flushCallback,
  })  : _groupsDao = groupsDao,
        _apiGroupsDao = apiGroupsDao,
        _apiGroupMembersDao = apiGroupMembersDao,
        _conversationsDao = conversationsDao,
        _apiUsersDao = apiUsersDao,
        _config = config,
        _classListFetcher = classListFetcher,
        _membersFetcher = membersFetcher,
        _classRepository = classRepository,
        _flushCallback = flushCallback;

  @override
  Future<ClassDiscoveryResult> discoverAndSyncClasses(
    CancellationToken token,
  ) async {
    final fetcher = _classListFetcher;
    if (fetcher == null) {
      imLog('📚 班级发现：未配置 classListFetcher，跳过', tag: _tag);
      return ClassDiscoveryResult.skipped();
    }

    final stopwatch = Stopwatch()..start();

    try {
      token.throwIfCancelled();

      imLog('📚 班级发现：开始获取班级列表...', tag: _tag);

      // 1. 从业务 API 获取班级列表
      final classes = await fetcher();
      if (classes.isEmpty) {
        stopwatch.stop();
        imLog('📚 班级发现：无班级', tag: _tag);
        return ClassDiscoveryResult.success(
          totalCount: 0,
          newBookmarkCount: 0,
          mappingCount: 0,
          duration: stopwatch.elapsed,
        );
      }

      imLog('📚 班级发现：获取到 ${classes.length} 个班级', tag: _tag);
      token.throwIfCancelled();

      // 2. 获取本地已有的群组 JID
      final existingGroups = await _groupsDao.getAllGroups();
      final existingJids =
          existingGroups.map((g) => g.roomBareJid.toLowerCase()).toSet();

      // 3. 找出缺失的班级
      final missingClasses = classes.where((c) {
        final normalizedJid = c.classBareJid.toLowerCase();
        return !existingJids.contains(normalizedJid);
      }).toList();

      // 4. 添加缺失的书签
      int newBookmarkCount = 0;
      if (missingClasses.isNotEmpty) {
        imLog('📚 班级发现：${missingClasses.length} 个班级需要添加书签', tag: _tag);

        for (final classInfo in missingClasses) {
          token.throwIfCancelled();

          try {
            await _addClassBookmark(classInfo);
            newBookmarkCount++;
          } catch (e) {
            imLogWarn('📚 添加班级书签失败 (${classInfo.name}): $e', tag: _tag);
          }
        }
      }

      token.throwIfCancelled();

      // 5. 为所有班级群保存 classId 映射
      final mappingCount = await _saveClassIdMappings(classes);

      // 6. 批量检查班级信息缓存
      await _batchCheckAndRefreshClassInfoCache(
        classes.map((c) => c.classId).toList(),
      );

      // 7. 等待数据库写入完成
      await _flushCallback?.call();

      stopwatch.stop();

      final result = ClassDiscoveryResult.success(
        totalCount: classes.length,
        newBookmarkCount: newBookmarkCount,
        mappingCount: mappingCount,
        duration: stopwatch.elapsed,
      );

      imLogSuccess(
        '📚 班级发现完成: $result (${stopwatch.elapsedMilliseconds}ms)',
        tag: _tag,
      );

      return result;
    } on CancelledException {
      stopwatch.stop();
      imLog('📚 班级发现被取消', tag: _tag);
      return ClassDiscoveryResult.failure(
        error: 'Cancelled',
        duration: stopwatch.elapsed,
      );
    } catch (e, stack) {
      stopwatch.stop();
      imLogError('📚 班级发现失败', tag: _tag, error: e, stackTrace: stack);
      return ClassDiscoveryResult.failure(
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    }
  }

  @override
  Future<MemberSyncResult> syncGroupMembersBackground(
    CancellationToken token,
  ) async {
    final membersFetcher = _membersFetcher;
    if (membersFetcher == null) {
      imLog('👥 成员同步：未配置 membersFetcher，跳过', tag: _tag);
      return MemberSyncResult.skipped();
    }

    final stopwatch = Stopwatch()..start();

    try {
      token.throwIfCancelled();

      imLog('👥 成员同步：开始后台同步班级群成员...', tag: _tag);

      // 1. 计算过期时间戳
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final expirySeconds = _config.memberSyncExpiryDays * 86400;
      final expiryTimestamp = now - expirySeconds;

      // v18: 从 ApiGroups 获取需要同步成员的群组（业务数据）
      final groupsNeedingSync =
          await _apiGroupsDao.getGroupsNeedingMemberSync(expiryTimestamp);

      if (groupsNeedingSync.isEmpty) {
        stopwatch.stop();
        imLog('👥 成员同步：无班级群需要同步成员', tag: _tag);
        return MemberSyncResult.success(
          groupCount: 0,
          successCount: 0,
          failCount: 0,
          totalMemberCount: 0,
          duration: stopwatch.elapsed,
        );
      }

      imLog('👥 成员同步：${groupsNeedingSync.length} 个班级群需要同步成员', tag: _tag);

      int successCount = 0;
      int failCount = 0;
      int totalMemberCount = 0;

      // 3. 逐个同步群成员
      for (final apiGroup in groupsNeedingSync) {
        token.throwIfCancelled();

        // v18: classId 在 ApiGroups 表
        final classId = apiGroup.classId;
        if (classId == null) continue;

        try {
          final members = await membersFetcher(classId);
          if (members.isEmpty) continue;

          await _saveGroupMembers(apiGroup.roomBareJid, members);
          // v18: 更新 ApiGroups 的成员同步时间
          await _apiGroupsDao.updateMemberSyncTime(apiGroup.roomBareJid, now);

          successCount++;
          totalMemberCount += members.length;
          imLog('👥 成员同步：${apiGroup.title ?? apiGroup.roomBareJid} (${members.length} 个成员)', tag: _tag);
        } catch (e) {
          failCount++;
          imLogWarn('👥 成员同步：${apiGroup.title ?? apiGroup.roomBareJid} 失败: $e', tag: _tag);
        }

        // 间隔延迟
        await Future.delayed(_memberSyncDelay);
      }

      // 4. 等待数据库写入完成
      await _flushCallback?.call();

      stopwatch.stop();

      final result = MemberSyncResult.success(
        groupCount: groupsNeedingSync.length,
        successCount: successCount,
        failCount: failCount,
        totalMemberCount: totalMemberCount,
        duration: stopwatch.elapsed,
      );

      imLogSuccess('👥 成员同步完成: $result (${stopwatch.elapsedMilliseconds}ms)',
          tag: _tag);

      return result;
    } on CancelledException {
      stopwatch.stop();
      imLog('👥 成员同步被取消', tag: _tag);
      return MemberSyncResult.failure(
        error: 'Cancelled',
        duration: stopwatch.elapsed,
      );
    } catch (e, stack) {
      stopwatch.stop();
      imLogError('👥 成员同步失败', tag: _tag, error: e, stackTrace: stack);
      return MemberSyncResult.failure(
        error: e.toString(),
        duration: stopwatch.elapsed,
      );
    }
  }

  @override
  Future<int> syncClassGroupMembers(
    String roomBareJid,
    int classId,
    CancellationToken token,
  ) async {
    final membersFetcher = _membersFetcher;
    if (membersFetcher == null) {
      imLogWarn('👥 未配置 membersFetcher，无法同步班级群成员', tag: _tag);
      return 0;
    }

    token.throwIfCancelled();

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    imLog('👥 同步班级群成员: $normalizedRoomJid (classId=$classId)', tag: _tag);

    try {
      final members = await membersFetcher(classId);
      if (members.isEmpty) {
        imLog('👥 班级群成员列表为空: $normalizedRoomJid', tag: _tag);
        return 0;
      }

      await _saveGroupMembers(normalizedRoomJid, members);

      // v18: 更新 ApiGroups 的成员同步时间
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await _apiGroupsDao.updateMemberSyncTime(normalizedRoomJid, now);

      await _flushCallback?.call();

      imLogSuccess(
        '👥 班级群成员同步完成: $normalizedRoomJid (${members.length} 个成员)',
        tag: _tag,
      );
      return members.length;
    } on CancelledException {
      rethrow;
    } catch (e, stack) {
      imLogError('👥 班级群成员同步失败: $normalizedRoomJid',
          tag: _tag, error: e, stackTrace: stack);
      return 0;
    }
  }

  @override
  Future<int?> getClassId(String roomBareJid) async {
    try {
      // v18: classId 在 ApiGroups 表
      final normalizedJid = JidHelper.normalizeBareJid(roomBareJid);
      final apiGroup = await _apiGroupsDao.getGroup(normalizedJid);
      return apiGroup?.classId;
    } catch (e) {
      imLogWarn('获取 classId 失败 ($roomBareJid): $e', tag: _tag);
      return null;
    }
  }

  // ==========================================================================
  // 私有方法
  // ==========================================================================

  /// 添加班级书签
  Future<void> _addClassBookmark(ClassInfo classInfo) async {
    final normalizedJid = JidHelper.normalizeBareJid(classInfo.classBareJid);

    // 添加 XMPP 书签
    final bookmark = ConferenceBookmark(
      jid: normalizedJid,
      name: classInfo.name,
      autojoin: true,
    );
    await BookmarksManager.addBookmarkSafe(bookmark);

    // v18: 分别保存到 XMPP 表和业务表
    // 1. XMPP Groups 表（群基本信息）
    await _groupsDao.upsertGroup(GroupsCompanion(
      roomBareJid: Value(normalizedJid),
      xmppName: Value(classInfo.name),
      syncedAt: Value(DateTime.now()),
    ));
    // 2. ApiGroups 表（业务数据：classId, title）
    await _apiGroupsDao.upsertGroup(ApiGroupsCompanion(
      roomBareJid: Value(normalizedJid),
      title: Value(classInfo.name),
      classId: Value(classInfo.classId),
      syncedAt: Value(DateTime.now()),
    ));
    await _conversationsDao.ensureExists(normalizedJid);

    imLog(
      '📚 已添加班级书签: ${classInfo.name} (classId=${classInfo.classId})',
      tag: _tag,
    );
  }

  /// 保存 classId 映射到数据库
  Future<int> _saveClassIdMappings(List<ClassInfo> classes) async {
    imLog('📚 保存 classId 映射...', tag: _tag);

    int successCount = 0;

    for (final classInfo in classes) {
      try {
        final normalizedJid =
            JidHelper.normalizeBareJid(classInfo.classBareJid);
        // v18: 检查 XMPP Groups 表是否存在该群组
        final existingGroup = await _groupsDao.getGroup(normalizedJid);

        if (existingGroup == null) continue;

        // v18: classId 和 title 保存到 ApiGroups 表
        await _apiGroupsDao.upsertGroup(ApiGroupsCompanion(
          roomBareJid: Value(normalizedJid),
          classId: Value(classInfo.classId),
          title: Value(classInfo.name),
          syncedAt: Value(DateTime.now()),
        ));
        successCount++;
      } catch (e) {
        imLogWarn('❌ 保存 classId 异常 (${classInfo.classBareJid}): $e', tag: _tag);
      }
    }

    imLog('🔍 classId 保存统计: 成功=$successCount/${classes.length}', tag: _tag);
    return successCount;
  }

  /// 保存群成员到数据库
  ///
  /// v18: 使用 ApiGroupMembersDao.syncMembers() 保存成员
  Future<void> _saveGroupMembers(
    String roomBareJid,
    List<ClassMemberInfo> members,
  ) async {
    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    // v18: 转换为 ApiGroupMembersCompanion
    final companions = members.map((m) {
      final normalizedMemberJid = JidHelper.normalizeBareJid(m.memberBareJid);
      return ApiGroupMembersCompanion(
        roomBareJid: Value(normalizedRoomJid),
        memberJid: Value(normalizedMemberJid),
        uid: Value(m.uid),
        businessRole: Value(m.role),
        isActive: const Value(true),
        syncedAt: Value(DateTime.now()),
      );
    }).toList();

    // v18: 使用 ApiGroupMembersDao 同步成员
    await _apiGroupMembersDao.syncMembers(normalizedRoomJid, companions);
    await _saveUserProfiles(members);
  }

  /// 保存用户信息到 ApiUsers 表
  ///
  /// v18 重构：业务用户信息保存到 ApiUsers 表
  Future<void> _saveUserProfiles(List<ClassMemberInfo> members) async {
    try {
      for (final m in members) {
        final normalizedJid = JidHelper.normalizeBareJid(m.memberBareJid);
        await _apiUsersDao.upsertFromApi(
          bareJid: normalizedJid,
          uid: m.uid,
          name: m.nickname,
          avatar: m.avatar,
          role: m.role,
        );
      }

      imLog('👤 已保存 ${members.length} 个用户信息到 ApiUsers', tag: _tag);
    } catch (e) {
      imLogWarn('👤 保存用户信息失败: $e', tag: _tag);
    }
  }

  /// 业务角色映射到 XMPP 角色
  String _mapBusinessRoleToXmppRole(String businessRole) {
    switch (businessRole.toLowerCase()) {
      case 'seniorteacher':
        return 'owner';
      case 'teacher':
        return 'admin';
      case 'classmonitor':
      case 'student':
      default:
        return 'member';
    }
  }

  /// 批量检查班级信息缓存
  Future<void> _batchCheckAndRefreshClassInfoCache(List<int> classIds) async {
    final repository = _classRepository;
    if (repository == null) return;
    if (classIds.isEmpty) return;

    try {
      final missingIds = <int>[];
      for (final classId in classIds) {
        final hasCache = await repository.hasClassId(classId);
        if (!hasCache) {
          missingIds.add(classId);
        }
      }

      if (missingIds.isEmpty) {
        imLog('✅ 所有 classId 已在缓存中 (${classIds.length} 个)', tag: _tag);
        return;
      }

      imLog('🔄 发现 ${missingIds.length} 个 classId 缺失缓存，触发刷新', tag: _tag);

      // 异步刷新，不阻塞主流程
      repository.forceRefresh().then((_) {
        imLogSuccess('✅ 班级信息刷新完成', tag: _tag);
      }).catchError((e) {
        imLogWarn('⚠️ 班级信息刷新失败: $e', tag: _tag);
      });
    } catch (e) {
      imLogWarn('⚠️ 批量检查班级缓存失败: $e', tag: _tag);
    }
  }

  @override
  void dispose() {
    imLog('ClassSyncManager disposed', tag: _tag);
  }
}
