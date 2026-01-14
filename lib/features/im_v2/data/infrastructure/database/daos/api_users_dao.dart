/// ApiUsers DAO
///
/// v18 新增：业务 API 用户信息管理
///
/// ## 设计原则
///
/// 本 DAO 处理业务 API 返回的用户信息，与 XMPP 数据完全独立。
///
/// ## 数据来源
///
/// - GET /api/users/{uid}（用户详情）
/// - GET /api/contacts（通讯录）
/// - GET /api/groups/{bareJid}/members（群成员中的用户信息）
///
/// ## 使用场景
///
/// - 显示业务侧用户名称和头像
/// - 判断用户业务角色（老师/学生/管理员）
/// - 用户资料展示
///
/// ## 与其他 DAO 的关系
///
/// - ApiUsersDao：业务用户信息（本 DAO）
/// - VCardsDao：XMPP vCard 数据
/// - RosterDao：XMPP 好友关系
/// - ApiGroupMembersDao：群内业务角色
///
/// ## 显示优先级
///
/// 业务数据（ApiUsers）> XMPP 数据（VCards）
import 'package:drift/drift.dart';

import '../../../../core/utils/jid_helper.dart';
import '../../../../core/logging/im_logger.dart';
import '../app_database.dart';
import '../tables.dart';

part 'api_users_dao.g.dart';

/// ApiUsers DAO - 业务用户信息
@DriftAccessor(tables: [ApiUsers])
class ApiUsersDao extends DatabaseAccessor<AppDatabase>
    with _$ApiUsersDaoMixin {
  ApiUsersDao(super.db);

  // ============ 单条操作 ============

  /// 插入或更新用户信息
  Future<void> upsert(ApiUsersCompanion user) async {
    final normalizedJid = user.bareJid.present
        ? JidHelper.normalizeBareJid(user.bareJid.value)
        : null;

    if (normalizedJid == null) {
      imLogWarn('upsert 用户信息失败：bareJid 为空', tag: 'ApiUsersDao');
      return;
    }

    final normalizedUser = user.copyWith(
      bareJid: Value(normalizedJid),
      updatedAt: Value(DateTime.now()),
    );

    // 判断是否有有效数据（有 name 说明是有效用户）
    // 有效数据时自动恢复 status 为 active
    final hasValidName = normalizedUser.name.present &&
        normalizedUser.name.value != null &&
        normalizedUser.name.value!.isNotEmpty;

    await into(apiUsers).insert(
      normalizedUser,
      onConflict: DoUpdate(
        (old) => ApiUsersCompanion(
          uid: normalizedUser.uid.present
              ? normalizedUser.uid
              : const Value.absent(),
          name: normalizedUser.name.present
              ? normalizedUser.name
              : const Value.absent(),
          avatar: normalizedUser.avatar.present
              ? normalizedUser.avatar
              : const Value.absent(),
          role: normalizedUser.role.present
              ? normalizedUser.role
              : const Value.absent(),
          gender: normalizedUser.gender.present
              ? normalizedUser.gender
              : const Value.absent(),
          // 有有效 name 时自动恢复为 active（说明用户数据有效）
          status: hasValidName
              ? const Value('active')
              : const Value.absent(),
          updatedAt: Value(DateTime.now()),
        ),
        target: [apiUsers.bareJid],
      ),
    );
  }

  /// 便捷方法：从业务 API 更新用户信息
  Future<void> upsertFromApi({
    required String bareJid,
    int? uid,
    String? name,
    String? avatar,
    String? role,
    String? gender,
  }) async {
    await upsert(ApiUsersCompanion(
      bareJid: Value(bareJid),
      uid: uid != null ? Value(uid) : const Value.absent(),
      name: name != null ? Value(name) : const Value.absent(),
      avatar: avatar != null ? Value(avatar) : const Value.absent(),
      role: role != null ? Value(role) : const Value.absent(),
      gender: gender != null ? Value(gender) : const Value.absent(),
    ));
  }

  /// 通过 bareJid 获取用户信息
  Future<ApiUser?> getByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(apiUsers)
      ..where((u) => u.bareJid.equals(normalizedJid));
    return query.getSingleOrNull();
  }

  /// 通过 uid 获取用户信息
  Future<ApiUser?> getByUid(int uid) async {
    final query = select(apiUsers)..where((u) => u.uid.equals(uid));
    return query.getSingleOrNull();
  }

  /// 监听用户信息变化
  Stream<ApiUser?> watchByBareJid(String bareJid) {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final query = select(apiUsers)
      ..where((u) => u.bareJid.equals(normalizedJid));
    return query.watchSingleOrNull();
  }

  /// 删除用户信息
  Future<void> deleteByBareJid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    await (delete(apiUsers)..where((u) => u.bareJid.equals(normalizedJid)))
        .go();
  }

  // ============ 批量操作 ============

  /// 批量插入或更新用户信息
  Future<void> batchUpsert(List<ApiUsersCompanion> users) async {
    if (users.isEmpty) return;

    await batch((batch) {
      for (final user in users) {
        final normalizedJid = user.bareJid.present
            ? JidHelper.normalizeBareJid(user.bareJid.value)
            : null;

        if (normalizedJid == null) continue;

        final normalizedUser = user.copyWith(
          bareJid: Value(normalizedJid),
          updatedAt: Value(DateTime.now()),
        );

        // 判断是否有有效数据（有 name 说明是有效用户）
        final hasValidName = normalizedUser.name.present &&
            normalizedUser.name.value != null &&
            normalizedUser.name.value!.isNotEmpty;

        batch.insert(
          apiUsers,
          normalizedUser,
          onConflict: DoUpdate(
            (old) => ApiUsersCompanion(
              uid: normalizedUser.uid.present
                  ? normalizedUser.uid
                  : const Value.absent(),
              name: normalizedUser.name.present
                  ? normalizedUser.name
                  : const Value.absent(),
              avatar: normalizedUser.avatar.present
                  ? normalizedUser.avatar
                  : const Value.absent(),
              role: normalizedUser.role.present
                  ? normalizedUser.role
                  : const Value.absent(),
              gender: normalizedUser.gender.present
                  ? normalizedUser.gender
                  : const Value.absent(),
              // 有有效 name 时自动恢复为 active
              status: hasValidName
                  ? const Value('active')
                  : const Value.absent(),
              updatedAt: Value(DateTime.now()),
            ),
            target: [apiUsers.bareJid],
          ),
        );
      }
    });

    imLog('批量保存 ${users.length} 个用户信息', tag: 'ApiUsersDao');
  }

  /// 批量查询用户（按 JID）
  Future<Map<String, ApiUser>> getByJids(List<String> jids) async {
    if (jids.isEmpty) return {};

    final normalizedBareJids =
        jids.map((j) => JidHelper.normalizeBareJid(j)).toList();
    final query = select(apiUsers)
      ..where((u) => u.bareJid.isIn(normalizedBareJids));
    final results = await query.get();

    return {for (final user in results) user.bareJid: user};
  }

  /// 批量查询用户（按 UID）
  Future<Map<int, ApiUser>> getByUids(List<int> uids) async {
    if (uids.isEmpty) return {};

    final query = select(apiUsers)..where((u) => u.uid.isIn(uids));
    final results = await query.get();

    return {for (final user in results) if (user.uid != null) user.uid!: user};
  }

  // ============ 角色查询 ============

  /// 按角色查询用户
  Future<List<ApiUser>> getByRole(String role) async {
    final query = select(apiUsers)
      ..where((u) => u.role.equals(role))
      ..orderBy([(u) => OrderingTerm.asc(u.name)]);
    return query.get();
  }

  /// 监听指定角色的用户
  Stream<List<ApiUser>> watchByRole(String role) {
    final query = select(apiUsers)
      ..where((u) => u.role.equals(role))
      ..orderBy([(u) => OrderingTerm.asc(u.name)]);
    return query.watch();
  }

  /// 按角色统计用户数量
  Future<Map<String, int>> getCountByRole() async {
    final all = await getAll();
    final roleCounts = <String, int>{};

    for (final user in all) {
      final role = user.role ?? 'unknown';
      roleCounts[role] = (roleCounts[role] ?? 0) + 1;
    }

    return roleCounts;
  }

  // ============ 查询所有 ============

  /// 获取所有用户
  Future<List<ApiUser>> getAll() async {
    final query = select(apiUsers)
      ..orderBy([(u) => OrderingTerm.asc(u.name)]);
    return query.get();
  }

  /// 监听所有用户变化
  Stream<List<ApiUser>> watchAll() {
    final query = select(apiUsers)
      ..orderBy([(u) => OrderingTerm.asc(u.name)]);
    return query.watch();
  }

  // ============ 统计查询 ============

  /// 获取用户总数
  Future<int> getCount() async {
    final query = selectOnly(apiUsers)
      ..addColumns([apiUsers.bareJid.count()]);
    final result = await query.getSingle();
    return result.read(apiUsers.bareJid.count()) ?? 0;
  }

  /// 获取最后更新时间（用于增量同步）
  Future<DateTime?> getLastUpdatedAt() async {
    final query = selectOnly(apiUsers)
      ..addColumns([apiUsers.updatedAt])
      ..orderBy([OrderingTerm.desc(apiUsers.updatedAt)])
      ..limit(1);

    final result = await query.getSingleOrNull();
    return result?.read(apiUsers.updatedAt);
  }

  /// 清空所有用户信息
  Future<void> deleteAll() async {
    await delete(apiUsers).go();
    imLog('已清空所有业务用户信息', tag: 'ApiUsersDao');
  }

  // ============ 用户状态管理 ============

  /// 检查用户是否被标记为无效
  ///
  /// 无效用户：API 查询不到 uid 的用户（可能已被删除）
  /// 用于避免对无效用户重复触发同步请求
  Future<bool> isUserInvalid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    final user = await getByBareJid(normalizedJid);
    return user?.status == 'invalid';
  }

  /// 标记用户为无效
  ///
  /// 当同步群成员后仍查不到该用户的 uid 时调用
  /// 无效用户不会再触发同步请求
  Future<void> markAsInvalid(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);

    // 如果用户不存在，先创建一条记录
    final existing = await getByBareJid(normalizedJid);
    if (existing == null) {
      await into(apiUsers).insert(ApiUsersCompanion(
        bareJid: Value(normalizedJid),
        status: const Value('invalid'),
        updatedAt: Value(DateTime.now()),
      ));
      imLog('创建无效用户记录: $normalizedJid', tag: 'ApiUsersDao');
    } else {
      await (update(apiUsers)
            ..where((u) => u.bareJid.equals(normalizedJid)))
          .write(ApiUsersCompanion(
        status: const Value('invalid'),
        updatedAt: Value(DateTime.now()),
      ));
      imLog('标记用户为无效: $normalizedJid', tag: 'ApiUsersDao');
    }
  }

  /// 恢复用户为有效状态
  ///
  /// 当通过任何途径成功获取到用户信息时调用
  Future<void> markAsActive(String bareJid) async {
    final normalizedJid = JidHelper.normalizeBareJid(bareJid);
    await (update(apiUsers)
          ..where((u) => u.bareJid.equals(normalizedJid)))
        .write(ApiUsersCompanion(
      status: const Value('active'),
      updatedAt: Value(DateTime.now()),
    ));
  }

  /// 获取所有无效用户
  ///
  /// 用于调试和统计
  Future<List<ApiUser>> getInvalidUsers() async {
    final query = select(apiUsers)
      ..where((u) => u.status.equals('invalid'))
      ..orderBy([(u) => OrderingTerm.desc(u.updatedAt)]);
    return query.get();
  }

  /// 获取无效用户数量
  Future<int> getInvalidUserCount() async {
    final query = selectOnly(apiUsers)
      ..where(apiUsers.status.equals('invalid'))
      ..addColumns([apiUsers.bareJid.count()]);
    final result = await query.getSingle();
    return result.read(apiUsers.bareJid.count()) ?? 0;
  }
}
