/// 班级成员同步服务
///
/// 职责：
/// - 班级发现：从业务 API 获取班级列表，补全缺失的书签
/// - 班级成员同步：获取并保存班级群成员
/// - 用户缓存：保存成员信息到 ImUserCache
///
/// 从 DataSyncCoordinator._discoverAndAddClassBookmarks()/_syncGroupMembersBackground() 等提取
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/async/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart'
    show GroupsCompanion, GroupMembersCompanion, ApiGroupsCompanion, ApiGroupMembersCompanion;
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/api_groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/api_group_members_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/api_users_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/groups_dao.dart';
import 'package:arise_edx/shared/domain/repositories/class_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:whixp/whixp.dart' show BookmarksManager, ConferenceBookmark;
import '../services/sync_service.dart';
import '../../../models/sync_types.dart';
import '../../../models/class_dto.dart';

/// 班级成员同步服务
///
/// v18 重构：使用双表架构
/// - GroupsDao: XMPP 群组数据
/// - ApiGroupsDao: 业务群组数据（classId, memberVersion）
/// - ApiGroupMembersDao: 业务成员数据（uid, businessRole）
class ClassMemberSyncService implements SyncService {
  final GroupsDao _groupsDao;
  final ApiGroupsDao _apiGroupsDao;
  final ApiGroupMembersDao _apiGroupMembersDao;
  final ConversationsDao _conversationsDao;
  final ApiUsersDao _apiUsersDao;
  final ImConfig _config;

  /// 班级 JID 获取器
  final Future<List<ClassInfo>> Function()? _classJidsFetcher;

  /// 班级成员获取器
  final Future<List<ClassMemberInfo>> Function(int classId)?
      _classMembersFetcher;

  /// 班级信息仓库（用于缓存检查和刷新）
  final ClassRepository? _classRepository;

  ClassMemberSyncService({
    required GroupsDao groupsDao,
    required ApiGroupsDao apiGroupsDao,
    required ApiGroupMembersDao apiGroupMembersDao,
    required ConversationsDao conversationsDao,
    required ApiUsersDao apiUsersDao,
    required ImConfig config,
    Future<List<ClassInfo>> Function()? classJidsFetcher,
    Future<List<ClassMemberInfo>> Function(int classId)? classMembersFetcher,
    ClassRepository? classRepository,
  })  : _groupsDao = groupsDao,
        _apiGroupsDao = apiGroupsDao,
        _apiGroupMembersDao = apiGroupMembersDao,
        _conversationsDao = conversationsDao,
        _apiUsersDao = apiUsersDao,
        _config = config,
        _classJidsFetcher = classJidsFetcher,
        _classMembersFetcher = classMembersFetcher,
        _classRepository = classRepository;

  @override
  String get name => 'ClassMemberSync';

  @override
  Future<bool> sync(CancellationToken token) async {
    try {
      await discoverAndAddClassBookmarks(token);
      return true;
    } catch (e) {
      imLogWarn('班级同步失败: $e', tag: 'ClassMemberSync');
      return false;
    }
  }

  /// 班级发现：从业务 API 获取班级列表，补全缺失的书签
  Future<void> discoverAndAddClassBookmarks(CancellationToken token) async {
    final fetcher = _classJidsFetcher;
    if (fetcher == null) {
      imLog('📚 班级发现：未配置 classJidsFetcher，跳过', tag: 'ClassMemberSync');
      return;
    }

    try {
      token.throwIfCancelled();

      imLog('📚 班级发现：开始获取班级列表...', tag: 'ClassMemberSync');

      final classes = await fetcher();
      if (classes.isEmpty) {
        imLog('📚 班级发现：无班级', tag: 'ClassMemberSync');
        return;
      }
      imLog('📚 班级发现：获取到 ${classes.length} 个班级', tag: 'ClassMemberSync');

      token.throwIfCancelled();

      // 获取本地已有的群组 JID
      final existingGroups = await _groupsDao.getAllGroups();
      final existingJids =
          existingGroups.map((g) => g.roomBareJid.toLowerCase()).toSet();

      // 找出缺失的班级
      final missingClasses = classes.where((c) {
        final normalizedJid = c.classBareJid.toLowerCase();
        return !existingJids.contains(normalizedJid);
      }).toList();

      // 添加缺失的书签
      if (missingClasses.isNotEmpty) {
        imLog('📚 班级发现：${missingClasses.length} 个班级需要添加书签',
            tag: 'ClassMemberSync');

        for (final classInfo in missingClasses) {
          token.throwIfCancelled();

          try {
            final normalizedJid =
                JidHelper.normalizeBareJid(classInfo.classBareJid);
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
              name: Value(classInfo.name),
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
                tag: 'ClassMemberSync');
          } catch (e) {
            imLogWarn('📚 添加班级书签失败 (${classInfo.name}): $e',
                tag: 'ClassMemberSync');
          }
        }
      }

      token.throwIfCancelled();

      // 为所有班级群保存 classId 映射
      await _saveClassIdMappings(classes);

      // 批量检查班级信息缓存
      await _batchCheckAndRefreshClassInfoCache(
        classes.map((c) => c.classId).toList(),
      );

      imLogSuccess(
          '📚 班级发现完成：${missingClasses.length} 个新书签，${classes.length} 个映射',
          tag: 'ClassMemberSync');
    } on CancelledException {
      rethrow;
    } catch (e) {
      imLogWarn('📚 班级发现失败: $e', tag: 'ClassMemberSync');
    }
  }

  /// 保存 classId 映射到数据库
  ///
  /// v18: classId 和 title 保存到 ApiGroups 表
  Future<void> _saveClassIdMappings(List<ClassInfo> classes) async {
    imLog('📚 保存 classId 映射...', tag: 'ClassMemberSync');

    int successCount = 0;
    int failedCount = 0;

    for (final classInfo in classes) {
      try {
        final normalizedJid =
            JidHelper.normalizeBareJid(classInfo.classBareJid);

        // v18: 保存到 ApiGroups 表（业务数据）
        await _apiGroupsDao.upsertGroup(ApiGroupsCompanion(
          roomBareJid: Value(normalizedJid),
          title: Value(classInfo.name),
          classId: Value(classInfo.classId),
          syncedAt: Value(DateTime.now()),
        ));
        successCount++;
      } catch (e) {
        failedCount++;
        imLogWarn('❌ 保存 classId 异常 (${classInfo.classBareJid}): $e',
            tag: 'ClassMemberSync');
      }
    }

    imLog('🔍 classId 保存统计: 成功=$successCount, 失败=$failedCount',
        tag: 'ClassMemberSync');
  }

  /// 后台同步班级群成员
  ///
  /// v18: 使用 ApiGroupsDao 获取需要同步的班级群
  /// 同步判断基于 syncedAt 时间戳（替代旧的 memberSyncTime）
  Future<void> syncGroupMembersBackground(CancellationToken token) async {
    final membersFetcher = _classMembersFetcher;
    if (membersFetcher == null) {
      imLog('👥 成员同步：未配置 classMembersFetcher，跳过', tag: 'ClassMemberSync');
      return;
    }

    try {
      token.throwIfCancelled();

      imLog('👥 成员同步：开始后台同步班级群成员...', tag: 'ClassMemberSync');

      // v18: 从 ApiGroups 获取有 classId 的群（班级群）
      final allApiGroups = await _apiGroupsDao.getAllGroups();
      final classGroups = allApiGroups.where((g) => g.classId != null).toList();

      if (classGroups.isEmpty) {
        imLog('👥 成员同步：无班级群需要同步成员', tag: 'ClassMemberSync');
        return;
      }

      // 计算过期时间
      final now = DateTime.now();
      final expiryDuration = Duration(days: _config.memberSyncExpiryDays);
      final expiryTime = now.subtract(expiryDuration);

      // 过滤出需要同步的群（syncedAt 早于过期时间）
      final groupsNeedingSync = classGroups.where((g) {
        return g.syncedAt.isBefore(expiryTime);
      }).toList();

      if (groupsNeedingSync.isEmpty) {
        imLog('👥 成员同步：所有班级群成员已是最新', tag: 'ClassMemberSync');
        return;
      }

      imLog('👥 成员同步：${groupsNeedingSync.length} 个班级群需要同步成员',
          tag: 'ClassMemberSync');

      int successCount = 0;
      int failCount = 0;

      for (final group in groupsNeedingSync) {
        token.throwIfCancelled();

        final classId = group.classId;
        if (classId == null) continue;

        try {
          final members = await membersFetcher(classId);
          if (members.isEmpty) continue;

          await _saveGroupMembers(group.roomBareJid, members);

          // v18: 更新 ApiGroups.syncedAt 表示成员已同步
          await _apiGroupsDao.upsertGroup(ApiGroupsCompanion(
            roomBareJid: Value(group.roomBareJid),
            title: Value(group.title),
            syncedAt: Value(DateTime.now()),
          ));

          successCount++;
          imLog('👥 成员同步：${group.title} (${members.length} 个成员)',
              tag: 'ClassMemberSync');
        } catch (e) {
          failCount++;
          imLogWarn('👥 成员同步：${group.title} 失败: $e',
              tag: 'ClassMemberSync');
        }

        await Future.delayed(const Duration(milliseconds: 100));
      }

      imLogSuccess('👥 成员同步完成：成功 $successCount，失败 $failCount',
          tag: 'ClassMemberSync');
    } on CancelledException {
      rethrow;
    } catch (e) {
      imLogWarn('👥 成员同步失败: $e', tag: 'ClassMemberSync');
    }
  }

  /// 同步特定班级群的成员
  ///
  /// v18: 使用 ApiGroupsDao 更新同步时间
  Future<int> syncClassGroupMembers(
    String roomBareJid,
    int classId,
    CancellationToken token,
  ) async {
    final membersFetcher = _classMembersFetcher;
    if (membersFetcher == null) {
      imLogWarn('👥 未配置 classMembersFetcher，无法同步班级群成员',
          tag: 'ClassMemberSync');
      return 0;
    }

    token.throwIfCancelled();

    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);
    imLog('👥 同步班级群成员: $normalizedRoomJid (classId=$classId)',
        tag: 'ClassMemberSync');

    try {
      final members = await membersFetcher(classId);
      if (members.isEmpty) {
        imLog('👥 班级群成员列表为空: $normalizedRoomJid', tag: 'ClassMemberSync');
        return 0;
      }

      await _saveGroupMembers(normalizedRoomJid, members);

      // v18: 更新 ApiGroups.syncedAt 表示成员已同步
      final existingGroup = await _apiGroupsDao.getGroup(normalizedRoomJid);
      await _apiGroupsDao.upsertGroup(ApiGroupsCompanion(
        roomBareJid: Value(normalizedRoomJid),
        title: Value(existingGroup?.title ?? ''),
        classId: Value(classId),
        syncedAt: Value(DateTime.now()),
      ));

      imLogSuccess(
          '👥 班级群成员同步完成: $normalizedRoomJid (${members.length} 个成员)',
          tag: 'ClassMemberSync');
      return members.length;
    } on CancelledException {
      rethrow;
    } catch (e) {
      imLogWarn('👥 班级群成员同步失败: $normalizedRoomJid - $e',
          tag: 'ClassMemberSync');
      return 0;
    }
  }

  /// 保存群成员到数据库
  ///
  /// v18: 分别保存到 ApiGroupMembers（业务成员）和 GroupMembers（XMPP 成员）
  Future<void> _saveGroupMembers(
    String roomBareJid,
    List<ClassMemberInfo> members,
  ) async {
    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    // v18: 保存到 ApiGroupMembers 表（业务成员数据）
    final apiMembers = members.map((m) {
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

    // 检查是否需要跳过软删除：如果新获取的成员数量明显少于本地现有成员，可能是 API 返回不完整
    final currentActiveCount = await _apiGroupMembersDao.getActiveMemberCount(normalizedRoomJid);
    final skipSoftDelete = currentActiveCount > 0 && members.length < currentActiveCount * 0.5;

    if (skipSoftDelete) {
      imLogWarn(
        '👥 班级成员获取可能不完整 (获取 ${members.length}，本地 $currentActiveCount)，仅更新不删除',
        tag: 'ClassMemberSync',
      );
    }

    await _apiGroupMembersDao.syncMembers(normalizedRoomJid, apiMembers, skipSoftDelete: skipSoftDelete);

    // 同时保存到 XMPP GroupMembers 表（初始 XMPP 角色）
    for (final m in members) {
      final normalizedMemberJid = JidHelper.normalizeBareJid(m.memberBareJid);
      final initialRole = _mapBusinessRoleToXmppRole(m.role);

      await _groupsDao.upsertMemberSelective(GroupMembersCompanion(
        roomBareJid: Value(normalizedRoomJid),
        memberJid: Value(normalizedMemberJid),
        affiliation: Value(initialRole),
      ));
    }

    await _saveUserProfiles(members);
  }

  /// 保存用户信息到 ApiUsers
  ///
  /// v18: 使用 ApiUsersDao 保存业务用户数据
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
      imLog('👤 已保存 ${members.length} 个用户信息到 ApiUsers', tag: 'ClassMemberSync');
    } catch (e) {
      imLogWarn('👤 保存用户信息失败: $e', tag: 'ClassMemberSync');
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
        imLog('✅ 所有 classId 已在缓存中 (${classIds.length} 个)',
            tag: 'ClassMemberSync');
        return;
      }

      imLog('🔄 发现 ${missingIds.length} 个 classId 缺失缓存，触发刷新',
          tag: 'ClassMemberSync');

      repository.forceRefresh().then((_) {
        imLogSuccess('✅ 班级信息刷新完成', tag: 'ClassMemberSync');
      }).catchError((e) {
        imLogWarn('⚠️ 班级信息刷新失败: $e', tag: 'ClassMemberSync');
      });
    } catch (e) {
      imLogWarn('⚠️ 批量检查班级缓存失败: $e', tag: 'ClassMemberSync');
    }
  }

  @override
  void dispose() {
    // 无需清理
  }
}
