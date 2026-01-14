import '../../core/utils/jid_helper.dart';
import '../../core/logging/im_logger.dart';
import '../../domain/entities/contact_info.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/usecases/contact/get_contact_info_usecase.dart';
import '../infrastructure/database/app_database.dart' as im_db;
import '../infrastructure/database/daos/api_users_dao.dart';
import '../infrastructure/database/daos/vcards_dao.dart';
import '../infrastructure/database/daos/roster_dao.dart';
import '../features/contacts/datasources/contacts_api_datasource.dart';
import '../mappers/contact_mapper.dart';
import '../models/contacts_api_model.dart';

/// 联系人 Repository 实现
///
/// v18 重构：分离 XMPP 和业务数据
///
/// - ApiUsersDao: 业务用户信息（bareJid, uid, name, avatar, role, gender）
/// - VCardsDao: XMPP vCard 数据（bareJid, nickname, fullName, avatar）
/// - RosterDao: XMPP 好友关系（subscription, rosterGroups）- 预留
///
/// 数据优先级：业务数据（ApiUsers）> XMPP 数据（VCards）
class ContactRepositoryImpl implements ContactRepository {
  ContactRepositoryImpl({
    required ApiUsersDao apiUsersDao,
    required GetContactInfoUseCase getContactInfoUseCase,
    required ContactsApiDatasource contactsApiDatasource,
    required String xmppDomain,
    // 可选：用于补充 XMPP vCard 数据
    VCardsDao? vCardsDao,
    // 预留给 XMPP Roster 同步使用
    RosterDao? rosterDao,
  })  : _apiUsersDao = apiUsersDao,
        _vCardsDao = vCardsDao,
        _getContactInfoUseCase = getContactInfoUseCase,
        _contactsApiDatasource = contactsApiDatasource,
        _xmppDomain = xmppDomain,
        _rosterDao = rosterDao;

  final ApiUsersDao _apiUsersDao;
  final VCardsDao? _vCardsDao;
  final GetContactInfoUseCase _getContactInfoUseCase;
  final ContactsApiDatasource _contactsApiDatasource;
  final String _xmppDomain;

  // 预留给 XMPP Roster 同步使用
  // ignore: unused_field
  final RosterDao? _rosterDao;

  @override
  Future<List<ContactInfo>> syncContactsByJids({
    required List<String> jids,
    required int requesterUid,
    bool forceRefresh = false,
  }) async {
    if (jids.isEmpty) return [];

    // 去重并规范化
    final uniqueJids = jids.map((jid) => JidHelper.normalizeBareJid(jid)).toSet().toList();

    List<String> jidsToFetch = [];

    if (forceRefresh) {
      // 强制刷新：获取所有 JID
      jidsToFetch = uniqueJids;
    } else {
      // v18: 从 ApiUsers 检查缓存
      final cachedUsersMap = await _apiUsersDao.getByJids(uniqueJids);

      // 找出缺失的 JID
      jidsToFetch = uniqueJids.where((jid) {
        final apiUser = cachedUsersMap[jid];
        if (apiUser == null) return true; // ApiUser 缺失
        if (apiUser.uid == null) return true; // uid 缺失，需要重新获取
        return false;
      }).toList();
    }

    // 如果有需要获取的 JID，调用 UseCase
    if (jidsToFetch.isNotEmpty) {
      try {
        // 使用 GetContactInfoUseCase 批量获取用户信息
        final contactInfoMap = await _getContactInfoUseCase(jidsToFetch);

        // v18: 保存到 ApiUsers 表（业务数据）
        if (contactInfoMap.isNotEmpty) {
          final apiUserCompanions = contactInfoMap.values
              .map((contactInfo) => ContactMapper.toApiUserCompanion(contactInfo))
              .toList();
          await _apiUsersDao.batchUpsert(apiUserCompanions);
        }
      } catch (e) {
        // API 调用失败：记录日志但不阻塞（使用缓存的数据）
        imLogWarn('同步联系人信息失败: $e', tag: 'ContactRepo');
      }
    }

    // v18: 从 ApiUsers 查询最终结果
    final usersMap = await _apiUsersDao.getByJids(uniqueJids);

    // 可选：获取 VCard 数据作为补充
    Map<String, im_db.VCard>? vCardMap;
    if (_vCardsDao != null) {
      vCardMap = await _vCardsDao!.getByJids(uniqueJids);
    }

    // 按原始 jids 顺序返回，缺失的使用 fromJidOnly 兜底（uid = 0）
    return uniqueJids.map((jid) {
      final apiUser = usersMap[jid];
      if (apiUser == null) {
        // 缓存未命中，返回 uid = 0 的兜底 ContactInfo
        return ContactMapper.fromJidOnly(jid, 0);
      }
      return ContactMapper.fromApiUser(apiUser, vCard: vCardMap?[jid]);
    }).toList();
  }

  @override
  Future<Map<String, ContactInfo>> getContactsByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    // v18: 从 ApiUsers 获取业务数据
    final usersMap = await _apiUsersDao.getByJids(jids);
    if (usersMap.isEmpty) return {};

    // 可选：获取 VCard 数据作为补充
    Map<String, im_db.VCard>? vCardMap;
    if (_vCardsDao != null) {
      vCardMap = await _vCardsDao!.getByJids(jids);
    }

    return usersMap.map((jid, apiUser) {
      return MapEntry(jid, ContactMapper.fromApiUser(apiUser, vCard: vCardMap?[jid]));
    });
  }

  @override
  Future<ContactInfo?> getContactByJid(String contactBareJid) async {
    final contactsMap = await getContactsByJids([contactBareJid]);
    return contactsMap[contactBareJid];
  }

  @override
  Future<List<ContactInfo>> getAllContacts() async {
    // v18: 从 ApiUsers 获取所有联系人
    final users = await _apiUsersDao.getAll();
    if (users.isEmpty) return [];

    return ContactMapper.fromApiUserList(users);
  }

  @override
  Stream<List<ContactInfo>> watchContacts() {
    // v18: 监听 ApiUsers 表变化
    return _apiUsersDao.watchAll().map((users) {
      if (users.isEmpty) return <ContactInfo>[];
      return ContactMapper.fromApiUserList(users);
    });
  }

  @override
  Future<List<ContactInfo>> searchContacts(String keyword) async {
    if (keyword.trim().isEmpty) {
      return getAllContacts();
    }

    // v18: 搜索 ApiUsers
    final allUsers = await _apiUsersDao.getAll();

    // 过滤 JID 或 name 包含关键词的用户
    final keywordLower = keyword.toLowerCase();
    final matchedUsers = allUsers.where((user) {
      final jidMatch = user.bareJid.toLowerCase().contains(keywordLower);
      final nameMatch = user.name?.toLowerCase().contains(keywordLower) ?? false;
      return jidMatch || nameMatch;
    }).toList();

    if (matchedUsers.isEmpty) return [];

    return ContactMapper.fromApiUserList(matchedUsers);
  }


  // ===========================================================================
  // API 同步方法（Phase 22）
  // ===========================================================================

  @override
  Future<int> syncContactsFromApi({bool forceFullSync = false}) async {
    try {
      // API: GET /api/v1/contacts
      // 使用 cursor 分页，不支持增量同步
      // forceFullSync 参数保留用于未来扩展

      int totalSynced = 0;
      int? cursor;
      bool hasMore = true;
      const int pageSize = 100;

      // 使用 cursor 分页获取所有联系人
      while (hasMore) {
        final request = ContactsListRequest(
          cursor: cursor,
          limit: pageSize,
        );

        final response = await _contactsApiDatasource.getContacts(request);

        if (!response.isSuccess) {
          throw Exception('API 返回错误: ${response.message}');
        }

        if (response.data.isNotEmpty) {
          // 转换为 Domain Entity
          final contacts = response.data
              .map((model) => model.toEntity(_xmppDomain))
              .toList();

          // v18: 保存到 ApiUsers 表（业务数据）
          final apiUserCompanions = contacts
              .map((contactInfo) => ContactMapper.toApiUserCompanion(contactInfo))
              .toList();
          await _apiUsersDao.batchUpsert(apiUserCompanions);

          totalSynced += contacts.length;

          // 更新 cursor 为最后一个用户的 ID
          cursor = contacts.last.uid;
        }

        hasMore = response.hasMore ?? false;
      }

      return totalSynced;
    } catch (e) {
      imLogWarn('同步联系人失败: $e', tag: 'ContactRepo');
      rethrow;
    }
  }

  @override
  Future<DateTime?> getLastSyncTime() async {
    // v18: 使用 ApiUsersDao
    return _apiUsersDao.getLastUpdatedAt();
  }

  @override
  Future<int> getContactCount() async {
    // v18: 使用 ApiUsersDao
    return _apiUsersDao.getCount();
  }

  // ===========================================================================
  // 按角色/班级查询（Phase 22 - 分组统计）
  // v18: 角色数据在 ApiUsers.role
  // ===========================================================================

  @override
  Future<Map<String, int>> getContactCountByRole() async {
    // v18: 从 ApiUsers 统计角色
    return await _apiUsersDao.getCountByRole();
  }

  @override
  Future<Map<String, int>> getContactCountByClass() async {
    // v2: ClassMemberships 表已删除，班级成员统计可通过 ApiGroupMembers 实现
    // 当前返回空，如需按班级统计请使用 ApiGroupMembersDao
    return {};
  }

  @override
  Future<List<ContactInfo>> getContactsByRole(String role) async {
    // v18: 从 ApiUsers 按角色查询
    final users = await _apiUsersDao.getByRole(role);
    if (users.isEmpty) return [];

    return ContactMapper.fromApiUserList(users);
  }

  @override
  Stream<List<ContactInfo>> watchContactsByRole(String role) {
    // v18: 监听 ApiUsers 按角色
    return _apiUsersDao.watchByRole(role).map((users) {
      if (users.isEmpty) return <ContactInfo>[];
      return ContactMapper.fromApiUserList(users);
    });
  }

  // ===========================================================================
  // API 直接调用（不使用本地缓存）
  // ===========================================================================

  @override
  Future<ContactsPageResult> getContactsFromApi({
    int? cursor,
    int limit = 50,
  }) async {
    try {
      final request = ContactsListRequest(
        cursor: cursor,
        limit: limit,
      );

      final response = await _contactsApiDatasource.getContacts(request);

      if (!response.isSuccess) {
        throw Exception('API 返回错误: ${response.message}');
      }

      // 转换为 Domain Entity
      final contacts = response.data
          .map((model) => model.toEntity(_xmppDomain))
          .toList();

      // 计算下一页游标
      final nextCursor = contacts.isNotEmpty ? contacts.last.uid : null;

      return ContactsPageResult(
        contacts: contacts,
        hasMore: response.hasMore ?? false,
        nextCursor: nextCursor,
      );
    } catch (e) {
      imLogWarn('获取联系人列表失败: $e', tag: 'ContactRepo');
      rethrow;
    }
  }

  @override
  Future<List<ContactInfo>> searchContactsFromApi(
    String keyword, {
    int limit = 50,
  }) async {
    if (keyword.trim().isEmpty) {
      return [];
    }

    try {
      final request = ContactsSearchRequest(
        keyword: keyword.trim(),
        limit: limit,
      );

      final response = await _contactsApiDatasource.searchContacts(request);

      if (!response.isSuccess) {
        throw Exception('API 返回错误: ${response.message}');
      }

      // 转换为 Domain Entity
      final contacts = response.data
          .map((model) => model.toEntity(_xmppDomain))
          .toList();

      imLog('API 搜索 "$keyword" 返回 ${contacts.length} 条结果', tag: 'ContactRepo');

      return contacts;
    } catch (e) {
      imLogWarn('API 搜索联系人失败: $e', tag: 'ContactRepo');
      rethrow;
    }
  }

  @override
  Future<ContactsPageResult> searchContactsFromApiPaginated(
    String keyword, {
    int? cursor,
    int limit = 30,
  }) async {
    if (keyword.trim().isEmpty) {
      return const ContactsPageResult(
        contacts: [],
        hasMore: false,
        nextCursor: null,
      );
    }

    try {
      final request = ContactsSearchRequest(
        keyword: keyword.trim(),
        cursor: cursor,
        limit: limit,
      );

      final response = await _contactsApiDatasource.searchContacts(request);

      if (!response.isSuccess) {
        throw Exception('API 返回错误: ${response.message}');
      }

      // 转换为 Domain Entity
      final contacts = response.data
          .map((model) => model.toEntity(_xmppDomain))
          .toList();

      // 保存到 ApiUsers 表
      if (contacts.isNotEmpty) {
        final apiUserCompanions = contacts
            .map((contactInfo) => ContactMapper.toApiUserCompanion(contactInfo))
            .toList();
        await _apiUsersDao.batchUpsert(apiUserCompanions);
        imLog('API 搜索 "$keyword" 返回 ${contacts.length} 条结果，已入库', tag: 'ContactRepo');
      }

      // 计算下一页游标
      final nextCursor = contacts.isNotEmpty ? contacts.last.uid : null;

      return ContactsPageResult(
        contacts: contacts,
        hasMore: response.hasMore ?? false,
        nextCursor: nextCursor,
      );
    } catch (e) {
      imLogWarn('API 搜索联系人失败: $e', tag: 'ContactRepo');
      rethrow;
    }
  }
}
