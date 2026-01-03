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

import 'package:arise_edx/features/im_v2/core/cancellation_token.dart';
import 'package:arise_edx/features/im_v2/core/im_config.dart';
import 'package:arise_edx/features/im_v2/core/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/database/app_database.dart'
    show GroupsCompanion, ImUserCacheCompanion;
import 'package:arise_edx/features/im_v2/data/database/daos/conversations_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/groups_dao.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/im_user_cache_dao.dart';
import 'package:arise_edx/shared/domain/repositories/class_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:whixp/whixp.dart' show BookmarksManager, ConferenceBookmark;
import 'sync_service.dart';

/// 班级成员信息
typedef ClassMemberInfo = ({
  String memberBareJid,
  int uid,
  String nickname,
  String? avatar,
  String role
});

/// 班级信息
typedef ClassInfo = ({int classId, String classBareJid, String name});

/// 班级成员同步服务
class ClassMemberSyncService implements SyncService {
  final GroupsDao _groupsDao;
  final ConversationsDao _conversationsDao;
  final ImUserCacheDao _imUserCacheDao;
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
    required ConversationsDao conversationsDao,
    required ImUserCacheDao imUserCacheDao,
    required ImConfig config,
    Future<List<ClassInfo>> Function()? classJidsFetcher,
    Future<List<ClassMemberInfo>> Function(int classId)? classMembersFetcher,
    ClassRepository? classRepository,
  })  : _groupsDao = groupsDao,
        _conversationsDao = conversationsDao,
        _imUserCacheDao = imUserCacheDao,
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

            // 同时保存到本地数据库
            await _groupsDao.upsertGroup(GroupsCompanion(
              roomBareJid: Value(normalizedJid),
              xmppName: Value(classInfo.name),
              classId: Value(classInfo.classId),
              businessName: Value(classInfo.name),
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
  Future<void> _saveClassIdMappings(List<ClassInfo> classes) async {
    imLog('📚 保存 classId 映射...', tag: 'ClassMemberSync');

    int successCount = 0;
    int failedCount = 0;

    for (final classInfo in classes) {
      try {
        final normalizedJid =
            JidHelper.normalizeBareJid(classInfo.classBareJid);
        final existingGroup = await _groupsDao.getGroup(normalizedJid);

        if (existingGroup == null) {
          failedCount++;
          continue;
        }

        await _groupsDao.updateGroup(
          normalizedJid,
          GroupsCompanion(
            classId: Value(classInfo.classId),
            businessName: Value(classInfo.name),
          ),
        );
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
  Future<void> syncGroupMembersBackground(CancellationToken token) async {
    final membersFetcher = _classMembersFetcher;
    if (membersFetcher == null) {
      imLog('👥 成员同步：未配置 classMembersFetcher，跳过', tag: 'ClassMemberSync');
      return;
    }

    try {
      token.throwIfCancelled();

      imLog('👥 成员同步：开始后台同步班级群成员...', tag: 'ClassMemberSync');

      // 计算过期时间戳
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final expirySeconds = _config.memberSyncExpiryDays * 86400;
      final expiryTimestamp = now - expirySeconds;

      final groupsNeedingSync =
          await _groupsDao.getGroupsNeedingMemberSync(expiryTimestamp);
      if (groupsNeedingSync.isEmpty) {
        imLog('👥 成员同步：无班级群需要同步成员', tag: 'ClassMemberSync');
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
          await _groupsDao.updateMemberSyncTime(group.roomBareJid, now);

          successCount++;
          imLog('👥 成员同步：${group.xmppName} (${members.length} 个成员)',
              tag: 'ClassMemberSync');
        } catch (e) {
          failCount++;
          imLogWarn('👥 成员同步：${group.xmppName} 失败: $e',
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

      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await _groupsDao.updateMemberSyncTime(normalizedRoomJid, now);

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
  Future<void> _saveGroupMembers(
    String roomBareJid,
    List<ClassMemberInfo> members,
  ) async {
    final normalizedRoomJid = JidHelper.normalizeBareJid(roomBareJid);

    final daoMembers = members.map((m) {
      final normalizedMemberJid = JidHelper.normalizeBareJid(m.memberBareJid);
      final initialRole = _mapBusinessRoleToXmppRole(m.role);

      return (
        memberJid: normalizedMemberJid,
        uid: m.uid,
        businessRole: m.role,
        initialRole: initialRole,
      );
    }).toList();

    await _groupsDao.upsertMembersFromBusinessApi(normalizedRoomJid, daoMembers);
    await _saveUserProfiles(members);
  }

  /// 保存用户信息到 ImUserCache
  Future<void> _saveUserProfiles(List<ClassMemberInfo> members) async {
    try {
      final cacheEntries = members.map((m) {
        final normalizedJid = JidHelper.normalizeBareJid(m.memberBareJid);
        return ImUserCacheCompanion(
          bareJid: Value(normalizedJid),
          uid: Value(m.uid),
          nickname: Value(m.nickname),
          avatar: Value(m.avatar),
          updatedAt: Value(DateTime.now()),
        );
      }).toList();

      await _imUserCacheDao.batchUpsert(cacheEntries);
      imLog('👤 已保存 ${cacheEntries.length} 个用户信息', tag: 'ClassMemberSync');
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
