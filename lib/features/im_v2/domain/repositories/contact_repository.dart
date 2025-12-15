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
  // 班级成员查询（Phase 23）
  // ===========================================================================

  /// 获取班级成员列表
  ///
  /// 从 API 获取指定班级的成员列表并缓存到本地
  ///
  /// 参数:
  /// - classId: 班级 ID
  /// - role: 可选，按角色筛选（student, teacher, admin）
  /// - forceRefresh: 是否强制刷新（忽略缓存）
  ///
  /// 返回:
  /// - `List<ContactInfo>`: 班级成员列表
  Future<List<ContactInfo>> getClassContacts({
    required int classId,
    String? role,
    bool forceRefresh = false,
  });
}
