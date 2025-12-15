/// UserProfiles DAO
///
/// 用户信息缓存的数据访问对象

import 'package:drift/drift.dart';
import '../shared_database.dart';
import '../tables.dart';

part 'user_profiles_dao.g.dart';

@DriftAccessor(tables: [UserProfiles])
class UserProfilesDao extends DatabaseAccessor<SharedDatabase>
    with _$UserProfilesDaoMixin {
  UserProfilesDao(super.db);

  /// 获取单个用户信息
  Future<UserProfile?> get(int id) {
    return (select(userProfiles)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// 获取多个用户信息
  Future<List<UserProfile>> getByIds(List<int> ids) {
    return (select(userProfiles)..where((t) => t.id.isIn(ids))).get();
  }

  /// 获取所有用户信息
  Future<List<UserProfile>> getAll() {
    return select(userProfiles).get();
  }

  /// 监听单个用户信息变化
  Stream<UserProfile?> watchById(int id) {
    return (select(userProfiles)..where((t) => t.id.equals(id)))
        .watchSingleOrNull();
  }

  /// 监听所有用户信息变化
  Stream<List<UserProfile>> watchAll() {
    return select(userProfiles).watch();
  }

  /// 插入或更新单个用户信息
  Future<void> upsert(UserProfilesCompanion profile) {
    return into(userProfiles).insertOnConflictUpdate(profile);
  }

  /// 批量插入或更新用户信息
  Future<void> upsertAll(List<UserProfilesCompanion> profiles) async {
    await batch((batch) {
      for (final profile in profiles) {
        batch.insert(
          userProfiles,
          profile,
          onConflict: DoUpdate((_) => profile),
        );
      }
    });
  }

  /// 删除单个用户信息
  Future<int> deleteById(int id) {
    return (delete(userProfiles)..where((t) => t.id.equals(id))).go();
  }

  /// 删除所有用户信息
  Future<int> deleteAll() {
    return delete(userProfiles).go();
  }

  /// 查询过期的用户信息（updatedAt 早于指定时间）
  Future<List<UserProfile>> getExpiredProfiles(DateTime before) {
    return (select(userProfiles)..where((t) => t.updatedAt.isSmallerThanValue(before))).get();
  }

  /// 搜索用户（按名称模糊匹配）
  Future<List<UserProfile>> searchByName(String keyword) {
    return (select(userProfiles)
          ..where((t) => t.name.like('%$keyword%')))
        .get();
  }
}
