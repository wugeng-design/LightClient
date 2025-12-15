import 'dart:convert';

import '../../core/jid_helper.dart';
import '../../core/im_config.dart';
import '../../core/im_logger.dart';
import '../../domain/entities/contact_info.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/usecases/get_contact_info_usecase.dart';
import '../database/daos/im_user_cache_dao.dart';
import '../database/daos/im_roster_dao.dart';
import '../datasources/contacts_api_datasource.dart';
import '../mappers/contact_mapper.dart';
import '../models/contacts_api_model.dart';
import '../../../../shared/data/database/daos/user_profiles_dao.dart';

/// 联系人 Repository 实现
///
/// v7 重构：使用新表结构
/// - ImUserCacheDao: 用户详情缓存（bareJid, uid, nickname, avatar, gender）
/// - UserProfilesDao (SharedDatabase): 补充信息（roles, email）
/// - ImRosterDao: XMPP 好友关系（subscription, rosterGroups）- 预留
///
/// 使用 GetContactInfoUseCase 从 Shared 的 UserRepository 获取用户数据
/// 使用 ContactsApiDatasource 从业务 API 同步联系人列表
class ContactRepositoryImpl implements ContactRepository {
  ContactRepositoryImpl({
    required ImUserCacheDao imUserCacheDao,
    required UserProfilesDao userProfilesDao,
    required GetContactInfoUseCase getContactInfoUseCase,
    required ContactsApiDatasource contactsApiDatasource,
    required ImConfig imConfig,
    // 预留给 XMPP Roster 同步使用（当前仅 API 同步用户详情）
    ImRosterDao? imRosterDao,
  })  : _imUserCacheDao = imUserCacheDao,
        _userProfilesDao = userProfilesDao,
        _getContactInfoUseCase = getContactInfoUseCase,
        _contactsApiDatasource = contactsApiDatasource,
        _imConfig = imConfig,
        _imRosterDao = imRosterDao;

  final ImUserCacheDao _imUserCacheDao;
  final UserProfilesDao _userProfilesDao;
  final GetContactInfoUseCase _getContactInfoUseCase;
  final ContactsApiDatasource _contactsApiDatasource;
  final ImConfig _imConfig;

  // 预留给 XMPP Roster 同步使用
  // ignore: unused_field
  final ImRosterDao? _imRosterDao;

  @override
  Future<List<ContactInfo>> syncContactsByJids({
    required List<String> jids,
    required int requesterUid,
    bool forceRefresh = false,
  }) async {
    if (jids.isEmpty) return [];

    // 去重
    final uniqueJids = jids.toSet().toList();

    // 从 JID 提取 UID（格式：{uid}@{domain}）
    final uids = uniqueJids
        .map(_extractUidFromJid)
        .where((uid) => uid > 0)
        .toList();

    List<String> jidsToFetch = [];

    if (forceRefresh) {
      // 强制刷新：获取所有 JID
      jidsToFetch = uniqueJids;
    } else {
      // v7: 查询本地缓存（检查 ImUserCache 和 UserProfile 都存在）
      final cachedUsers = await _imUserCacheDao.getByUids(uids);
      final cachedProfiles = await _userProfilesDao.getByIds(uids);
      final profileUids = cachedProfiles.map((p) => p.id).toSet();

      // 找出缺失的 JID（UserCache 或 Profile 任一缺失都需要获取）
      jidsToFetch = uniqueJids.where((jid) {
        final uid = _extractUidFromJid(jid);
        return uid > 0 && (!cachedUsers.containsKey(uid) || !profileUids.contains(uid));
      }).toList();
    }

    // 如果有需要获取的 JID，调用 UseCase
    if (jidsToFetch.isNotEmpty) {
      try {
        // 使用 GetContactInfoUseCase 批量获取用户信息
        final contactInfoMap = await _getContactInfoUseCase(jidsToFetch);

        // 保存到本地数据库
        if (contactInfoMap.isNotEmpty) {
          // 1. 保存 ImUserCache（用户详情）
          final userCacheCompanions = contactInfoMap.values
              .map((contactInfo) => ContactMapper.toUserCacheCompanion(contactInfo))
              .toList();
          await _imUserCacheDao.batchUpsert(userCacheCompanions);

          // 2. 保存 UserProfile（补充信息：roles, email）
          final profileCompanions = contactInfoMap.values
              .map((contactInfo) => ContactMapper.toProfileCompanion(contactInfo))
              .toList();
          await _userProfilesDao.upsertAll(profileCompanions);
        }
      } catch (e) {
        // API 调用失败：记录日志但不阻塞（使用缓存的数据）
        imLogWarn('同步联系人信息失败: $e', tag: 'ContactRepo');
      }
    }

    // v7: 从本地数据库查询最终结果
    final usersMap = await _imUserCacheDao.getByJids(uniqueJids);
    final profileUids = usersMap.values
        .where((u) => u.uid != null)
        .map((u) => u.uid!)
        .toList();
    final profiles = await _userProfilesDao.getByIds(profileUids);
    final profileMap = {for (final p in profiles) p.id: p};

    // 按原始 jids 顺序返回，缺失的使用 fromJidOnly 兜底
    return uniqueJids.map((jid) {
      final user = usersMap[jid];
      if (user == null) {
        final uid = _extractUidFromJid(jid);
        return ContactMapper.fromJidOnly(jid, uid);
      }
      final profile = user.uid != null ? profileMap[user.uid!] : null;
      return ContactMapper.fromUserCache(user, profile: profile);
    }).toList();
  }

  @override
  Future<Map<String, ContactInfo>> getContactsByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    // v7: 使用 ImUserCacheDao
    final usersMap = await _imUserCacheDao.getByJids(jids);
    if (usersMap.isEmpty) return {};

    // 获取对应的 UserProfile
    final uids = usersMap.values
        .where((u) => u.uid != null)
        .map((u) => u.uid!)
        .toList();
    final profiles = await _userProfilesDao.getByIds(uids);
    final profileMap = {for (final p in profiles) p.id: p};

    // 合并返回
    return usersMap.map((jid, user) {
      final profile = user.uid != null ? profileMap[user.uid!] : null;
      return MapEntry(jid, ContactMapper.fromUserCache(user, profile: profile));
    });
  }

  @override
  Future<ContactInfo?> getContactByJid(String contactBareJid) async {
    final contactsMap = await getContactsByJids([contactBareJid]);
    return contactsMap[contactBareJid];
  }

  @override
  Future<List<ContactInfo>> getAllContacts() async {
    // v7: 使用 ImUserCacheDao
    final users = await _imUserCacheDao.getAll();
    if (users.isEmpty) return [];

    // 获取对应的 UserProfile
    final uids = users.where((u) => u.uid != null).map((u) => u.uid!).toList();
    final profiles = await _userProfilesDao.getByIds(uids);
    final profileMap = {for (final p in profiles) p.id: p};

    return ContactMapper.fromUserCacheList(users, profileMap: profileMap);
  }

  @override
  Stream<List<ContactInfo>> watchContacts() {
    // v7: 监听 ImUserCache 表变化
    // 注意：这是一个简化实现，如果 UserProfile 更新不会触发重新查询
    return _imUserCacheDao.watchAll().asyncMap((users) async {
      if (users.isEmpty) return <ContactInfo>[];

      try {
        final uids = users.where((u) => u.uid != null).map((u) => u.uid!).toList();
        final profiles = await _userProfilesDao.getByIds(uids);
        final profileMap = {for (final p in profiles) p.id: p};

        return ContactMapper.fromUserCacheList(users, profileMap: profileMap);
      } catch (e) {
        // 数据库关闭错误：静默处理，等待 Provider 重建
        final errorStr = e.toString();
        if (errorStr.contains("re-open") || errorStr.contains("after closing")) {
          return <ContactInfo>[];
        }
        rethrow;
      }
    });
  }

  @override
  Future<List<ContactInfo>> searchContacts(String keyword) async {
    if (keyword.trim().isEmpty) {
      return getAllContacts();
    }

    // v7: 搜索 ImUserCache（暂不支持按 nickname 搜索，先获取全部再过滤）
    // TODO: 在 ImUserCacheDao 添加 searchByNickname 方法优化性能
    final allUsers = await _imUserCacheDao.getAll();

    // 1. 过滤 JID 或 nickname 包含关键词的用户
    final keywordLower = keyword.toLowerCase();
    final matchedUsers = allUsers.where((user) {
      final jidMatch = user.bareJid.toLowerCase().contains(keywordLower);
      final nicknameMatch = user.nickname?.toLowerCase().contains(keywordLower) ?? false;
      return jidMatch || nicknameMatch;
    }).toList();

    // 2. 搜索 UserProfile（按名称）补充匹配
    final profilesByName = await _userProfilesDao.searchByName(keyword);
    final profileUidSet = profilesByName.map((p) => p.id).toSet();

    // 3. 补充 UserProfile 名称匹配但 nickname 不匹配的用户
    final additionalUsers = allUsers.where((user) {
      // 已在 matchedUsers 中的跳过
      if (matchedUsers.any((m) => m.bareJid == user.bareJid)) return false;
      // Profile 名称匹配
      return user.uid != null && profileUidSet.contains(user.uid!);
    }).toList();

    // 4. 合并去重
    final allMatchedUsers = [...matchedUsers, ...additionalUsers];
    if (allMatchedUsers.isEmpty) return [];

    // 5. 获取所有 Profile
    final allUids = allMatchedUsers
        .where((u) => u.uid != null)
        .map((u) => u.uid!)
        .toList();
    final allProfiles = await _userProfilesDao.getByIds(allUids);
    final profileMap = {for (final p in allProfiles) p.id: p};

    return ContactMapper.fromUserCacheList(allMatchedUsers, profileMap: profileMap);
  }

  /// 从 JID 提取 UID
  ///
  /// 格式：{uid}@{domain} → uid
  /// 例如：123@xmpp.server.com → 123
  ///
  /// 返回: UID（失败返回 0）
  int _extractUidFromJid(String bareJid) {
    try {
      final localpart = JidHelper.getJidLocalpart(bareJid);
      if (localpart == null) return 0;
      return int.tryParse(localpart) ?? 0;
    } catch (e) {
      return 0;
    }
  }

  // ===========================================================================
  // API 同步方法（Phase 22）
  // ===========================================================================

  @override
  Future<int> syncContactsFromApi({bool forceFullSync = false}) async {
    try {
      // 获取上次同步时间（增量同步）
      DateTime? lastSyncTime;
      if (!forceFullSync) {
        lastSyncTime = await getLastSyncTime();
      }

      int totalSynced = 0;
      int page = 1;
      bool hasMore = true;

      // 分页获取所有联系人
      while (hasMore) {
        final request = ContactsSyncRequest(
          updatedAfter: lastSyncTime,
          page: page,
          pageSize: 100,
        );

        final response = await _contactsApiDatasource.getContacts(request);

        if (!response.isSuccess) {
          throw Exception('API 返回错误: ${response.message}');
        }

        if (response.data.isNotEmpty) {
          // 转换为 Domain Entity（优先使用后端下发的 bareJid）
          final contacts = response.data
              .map((model) => model.toEntity(_imConfig.xmppDomain))
              .toList();

          // v7: 保存到本地数据库
          // 1. 保存 ImUserCache（用户详情）
          final userCacheCompanions = contacts
              .map((contactInfo) => ContactMapper.toUserCacheCompanion(contactInfo))
              .toList();
          await _imUserCacheDao.batchUpsert(userCacheCompanions);

          // 2. 保存 UserProfile（补充信息：roles, email）
          final profileCompanions = contacts
              .map((contactInfo) => ContactMapper.toProfileCompanion(contactInfo))
              .toList();
          await _userProfilesDao.upsertAll(profileCompanions);

          totalSynced += contacts.length;
        }

        hasMore = response.hasMore ?? false;
        page++;
      }

      return totalSynced;
    } catch (e) {
      imLogWarn('同步联系人失败: $e', tag: 'ContactRepo');
      rethrow;
    }
  }

  @override
  Future<DateTime?> getLastSyncTime() async {
    // v7: 使用 ImUserCacheDao
    return _imUserCacheDao.getLastUpdatedAt();
  }

  @override
  Future<int> getContactCount() async {
    // v7: 使用 ImUserCacheDao
    return _imUserCacheDao.getCount();
  }

  // ===========================================================================
  // 按角色/班级查询（Phase 22 - 分组统计）
  // v12 重构：角色数据现在在 SharedDatabase.UserProfiles.roles
  // ===========================================================================

  @override
  Future<Map<String, int>> getContactCountByRole() async {
    // 从 UserProfile 统计角色
    final profiles = await _userProfilesDao.getAll();
    final roleCounts = <String, int>{};

    for (final profile in profiles) {
      final roles = _parseRolesJson(profile.roles);
      for (final role in roles) {
        roleCounts[role] = (roleCounts[role] ?? 0) + 1;
      }
    }

    return roleCounts;
  }

  @override
  Future<Map<String, int>> getContactCountByClass() async {
    // v12: 班级信息需要从 ClassMemberships 表查询
    // 暂时返回空，待 ClassMembershipsDao 集成后实现
    // TODO: 集成 ClassMembershipsDao
    return {};
  }

  @override
  Future<List<ContactInfo>> getContactsByRole(String role) async {
    // 1. 从 UserProfile 筛选角色
    final allProfiles = await _userProfilesDao.getAll();
    final matchingProfiles = allProfiles.where((p) {
      final roles = _parseRolesJson(p.roles);
      return roles.contains(role);
    }).toList();

    if (matchingProfiles.isEmpty) return [];

    // 2. v7: 获取对应的 ImUserCache
    final uids = matchingProfiles.map((p) => p.id).toList();
    final usersMap = await _imUserCacheDao.getByUids(uids);

    // 3. 合并返回
    final profileMap = {for (final p in matchingProfiles) p.id: p};
    return usersMap.values.map((user) {
      final profile = user.uid != null ? profileMap[user.uid!] : null;
      return ContactMapper.fromUserCache(user, profile: profile);
    }).toList();
  }

  @override
  Stream<List<ContactInfo>> watchContactsByRole(String role) {
    // v7: 监听 ImUserCache 表，每次变化时重新过滤
    return _imUserCacheDao.watchAll().asyncMap((users) async {
      if (users.isEmpty) return <ContactInfo>[];

      try {
        final uids = users.where((u) => u.uid != null).map((u) => u.uid!).toList();
        final profiles = await _userProfilesDao.getByIds(uids);
        final profileMap = {for (final p in profiles) p.id: p};

        // 过滤角色匹配的
        return users
            .where((user) {
              if (user.uid == null) return false;
              final profile = profileMap[user.uid!];
              if (profile == null) return false;
              final roles = _parseRolesJson(profile.roles);
              return roles.contains(role);
            })
            .map((user) {
              final profile = user.uid != null ? profileMap[user.uid!] : null;
              return ContactMapper.fromUserCache(user, profile: profile);
            })
            .toList();
      } catch (e) {
        // 数据库关闭错误：静默处理，等待 Provider 重建
        final errorStr = e.toString();
        if (errorStr.contains("re-open") || errorStr.contains("after closing")) {
          return <ContactInfo>[];
        }
        rethrow;
      }
    });
  }

  /// 解析 roles JSON 字符串
  List<String> _parseRolesJson(String rolesJson) {
    try {
      final decoded = jsonDecode(rolesJson);
      if (decoded is List) {
        return decoded.cast<String>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // ===========================================================================
  // 班级成员查询（Phase 23）
  // ===========================================================================

  @override
  Future<List<ContactInfo>> getClassContacts({
    required int classId,
    String? role,
    bool forceRefresh = false,
  }) async {
    try {
      // TODO: 未来可以实现缓存逻辑，根据 classId 查询本地已缓存的成员
      // 目前直接从 API 获取

      final request = ClassContactsRequest(
        classId: classId,
        role: role,
        pageSize: 200, // 班级成员通常不会太多，一次获取
      );

      final response = await _contactsApiDatasource.getClassContacts(request);

      if (!response.isSuccess) {
        throw Exception('API 返回错误: ${response.message}');
      }

      if (response.data.isEmpty) {
        return [];
      }

      // 转换为 Domain Entity（优先使用后端下发的 bareJid）
      final contacts = response.data
          .map((model) => model.toEntity(_imConfig.xmppDomain))
          .toList();

      // v7: 保存到本地数据库
      // 1. 保存 ImUserCache（用户详情）
      final userCacheCompanions = contacts
          .map((contactInfo) => ContactMapper.toUserCacheCompanion(contactInfo))
          .toList();
      await _imUserCacheDao.batchUpsert(userCacheCompanions);

      // 2. 保存 UserProfile（补充信息：roles, email）
      final profileCompanions = contacts
          .map((contactInfo) => ContactMapper.toProfileCompanion(contactInfo))
          .toList();
      await _userProfilesDao.upsertAll(profileCompanions);

      return contacts;
    } catch (e) {
      imLogWarn('获取班级成员失败: $e', tag: 'ContactRepo');
      rethrow;
    }
  }
}
