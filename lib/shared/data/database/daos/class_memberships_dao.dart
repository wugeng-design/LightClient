/// ClassMemberships DAO
///
/// 班级成员关系的数据访问对象

import 'package:drift/drift.dart';
import '../shared_database.dart';
import '../tables.dart';

part 'class_memberships_dao.g.dart';

@DriftAccessor(tables: [ClassMemberships])
class ClassMembershipsDao extends DatabaseAccessor<SharedDatabase>
    with _$ClassMembershipsDaoMixin {
  ClassMembershipsDao(super.db);

  /// 获取用户在指定班级的成员关系
  Future<ClassMembership?> get(int userId, int classId) {
    return (select(classMemberships)
          ..where((t) => t.userId.equals(userId) & t.classId.equals(classId)))
        .getSingleOrNull();
  }

  /// 获取指定班级的所有成员
  Future<List<ClassMembership>> getByClassId(int classId) {
    return (select(classMemberships)..where((t) => t.classId.equals(classId)))
        .get();
  }

  /// 获取用户所在的所有班级成员关系
  Future<List<ClassMembership>> getByUserId(int userId) {
    return (select(classMemberships)..where((t) => t.userId.equals(userId)))
        .get();
  }

  /// 监听指定班级的成员变化
  Stream<List<ClassMembership>> watchByClassId(int classId) {
    return (select(classMemberships)..where((t) => t.classId.equals(classId)))
        .watch();
  }

  /// 插入或更新成员关系
  Future<void> upsert(ClassMembershipsCompanion membership) {
    return into(classMemberships).insertOnConflictUpdate(membership);
  }

  /// 批量插入或更新成员关系
  Future<void> upsertAll(List<ClassMembershipsCompanion> memberships) async {
    await batch((batch) {
      for (final membership in memberships) {
        batch.insert(
          classMemberships,
          membership,
          onConflict: DoUpdate((_) => membership),
        );
      }
    });
  }

  /// 删除用户在指定班级的成员关系
  Future<int> deleteByUserAndClass(int userId, int classId) {
    return (delete(classMemberships)
          ..where((t) => t.userId.equals(userId) & t.classId.equals(classId)))
        .go();
  }

  /// 删除指定班级的所有成员关系
  Future<int> deleteByClassId(int classId) {
    return (delete(classMemberships)..where((t) => t.classId.equals(classId)))
        .go();
  }

  /// 删除用户的所有成员关系
  Future<int> deleteByUserId(int userId) {
    return (delete(classMemberships)..where((t) => t.userId.equals(userId)))
        .go();
  }
}
