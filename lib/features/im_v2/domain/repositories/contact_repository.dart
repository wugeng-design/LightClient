import '../entities/contact_info.dart';

/// 联系人 Repository 接口
///
/// 负责管理本地联系人信息缓存和远程同步
///
/// 数据来源: 通过 GetContactInfoUseCase 调用 Shared 的 UserRepository
abstract class ContactRepository {
  /// 按需同步联系人信息（优先使用缓存）
  ///
  /// 数据流程:
  /// 1. 从 JID 列表提取 UID
  /// 2. 查询本地数据库（Contacts 表）
  /// 3. 对于缺失的 UID，调用 GetContactInfoUseCase 获取
  /// 4. 保存新数据到本地数据库
  /// 5. 返回完整的联系人信息列表
  ///
  /// 参数:
  /// - jids: JID 列表（格式：{uid}@{domain}）
  /// - requesterUid: 请求者 UID（用于 API 权限控制）
  /// - forceRefresh: 是否强制刷新（忽略缓存）
  ///
  /// 返回:
  /// - `List<ContactInfo>`: 联系人信息列表（与 jids 顺序一致）
  ///
  /// 缓存策略:
  /// - 默认优先使用本地缓存
  /// - 缺失的联系人自动从 API 获取并缓存
  /// - forceRefresh=true 时，强制从 API 刷新所有数据
  ///
  /// 使用示例:
  /// ```dart
  /// final jids = ['123@xmpp.server.com', '456@xmpp.server.com'];
  /// final contacts = await repository.syncContactsByJids(
  ///   jids: jids,
  ///   requesterUid: 1,
  /// );
  /// ```
  Future<List<ContactInfo>> syncContactsByJids({
    required List<String> jids,
    required int requesterUid,
    bool forceRefresh = false,
  });

  /// 批量查询联系人（仅本地缓存）
  ///
  /// 不会触发 API 调用，只查询本地数据库
  ///
  /// 参数:
  /// - jids: JID 列表
  ///
  /// 返回:
  /// - `Map<String, ContactInfo>`: JID → ContactInfo 映射
  ///
  /// 注意: 缺失的 JID 不会包含在返回值中
  Future<Map<String, ContactInfo>> getContactsByJids(List<String> jids);

  /// 单个查询联系人（仅本地缓存）
  ///
  /// 便捷方法，内部调用 getContactsByJids
  Future<ContactInfo?> getContactByJid(String contactBareJid);

  /// 获取所有本地联系人
  ///
  /// 用于联系人列表页面
  Future<List<ContactInfo>> getAllContacts();

  /// 监听所有联系人（响应式）
  ///
  /// 用于联系人列表页面的实时更新
  Stream<List<ContactInfo>> watchContacts();

  /// 搜索联系人（按名称或 JID）
  ///
  /// 仅搜索本地缓存
  Future<List<ContactInfo>> searchContacts(String keyword);

  // ===========================================================================
  // API 同步方法（Phase 22）
  // ===========================================================================

  /// 从 API 同步所有联系人
  ///
  /// 支持增量同步：
  /// - 首次同步：获取所有联系人
  /// - 增量同步：只获取 updatedAfter 之后更新的联系人
  ///
  /// 参数:
  /// - forceFullSync: 强制全量同步（忽略上次同步时间）
  ///
  /// 返回:
  /// - 同步的联系人数量
  Future<int> syncContactsFromApi({bool forceFullSync = false});

  /// 获取上次同步时间
  ///
  /// 用于增量同步
  Future<DateTime?> getLastSyncTime();

  /// 获取联系人总数
  Future<int> getContactCount();

  // ===========================================================================
  // 按角色/班级查询（Phase 22 - 分组统计）
  // ===========================================================================

  /// 获取按角色分组的联系人数量
  ///
  /// 返回: `Map<String, int>`（role -> count）
  Future<Map<String, int>> getContactCountByRole();

  /// 获取按班级分组的联系人数量
  ///
  /// 返回: `Map<String, int>`（className -> count）
  Future<Map<String, int>> getContactCountByClass();

  /// 按角色获取联系人
  ///
  /// 参数:
  /// - role: 角色值（如 'student', 'teacher', 'admin'）
  Future<List<ContactInfo>> getContactsByRole(String role);

  /// 监听指定角色的联系人（响应式）
  Stream<List<ContactInfo>> watchContactsByRole(String role);

  // ===========================================================================
  // API 直接调用（不使用本地缓存）
  // ===========================================================================

  /// 从 API 获取联系人列表（分页）
  ///
  /// 直接调用 API，不使用本地缓存。
  /// 适用于通讯录列表页面，确保数据最新。
  ///
  /// 参数:
  /// - cursor: 分页游标（上一页最后一个用户的 uid）
  /// - limit: 每页数量（默认 50）
  ///
  /// 返回:
  /// - ContactsPageResult: 包含联系人列表、是否有更多、下一页游标
  Future<ContactsPageResult> getContactsFromApi({
    int? cursor,
    int limit = 50,
  });

  /// 从 API 搜索联系人
  ///
  /// 直接调用 API 搜索，不使用本地缓存。
  /// 适用于通讯录搜索功能。
  ///
  /// 参数:
  /// - keyword: 搜索关键词
  /// - limit: 最大结果数量（默认 50，防止常见字符返回过多）
  ///
  /// 返回:
  /// - 匹配的联系人列表
  @Deprecated('Use searchContactsFromApiPaginated instead for pagination support')
  Future<List<ContactInfo>> searchContactsFromApi(
    String keyword, {
    int limit = 50,
  });

  /// 从 API 搜索联系人（分页）
  ///
  /// 直接调用 API 搜索，支持分页加载。
  /// 搜索结果会自动保存到本地 ApiUsers 表。
  ///
  /// 参数:
  /// - keyword: 搜索关键词
  /// - cursor: 分页游标（上一页最后一个用户的 uid）
  /// - limit: 每页数量（默认 30）
  ///
  /// 返回:
  /// - ContactsPageResult: 包含联系人列表、是否有更多、下一页游标
  Future<ContactsPageResult> searchContactsFromApiPaginated(
    String keyword, {
    int? cursor,
    int limit = 30,
  });
}

/// API 联系人分页结果
class ContactsPageResult {
  const ContactsPageResult({
    required this.contacts,
    required this.hasMore,
    this.nextCursor,
  });

  /// 联系人列表
  final List<ContactInfo> contacts;

  /// 是否有更多数据
  final bool hasMore;

  /// 下一页游标（最后一个用户的 uid）
  final int? nextCursor;
}
