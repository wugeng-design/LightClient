/// Classes DAO
///
/// 班级信息缓存的数据访问对象

import 'package:drift/drift.dart';
import '../shared_database.dart';
import '../tables.dart';

part 'classes_dao.g.dart';

@DriftAccessor(tables: [Classes])
class ClassesDao extends DatabaseAccessor<SharedDatabase>
    with _$ClassesDaoMixin {
  ClassesDao(super.db);

  /// 获取单个班级信息
  Future<ClassInfo?> get(int id) {
    return (select(classes)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// 获取多个班级信息
  Future<List<ClassInfo>> getByIds(List<int> ids) {
    return (select(classes)..where((t) => t.id.isIn(ids))).get();
  }

  /// 获取所有班级信息
  Future<List<ClassInfo>> getAll() {
    return select(classes).get();
  }

  /// 监听单个班级信息变化
  Stream<ClassInfo?> watchById(int id) {
    return (select(classes)..where((t) => t.id.equals(id))).watchSingleOrNull();
  }

  /// 监听所有班级信息变化
  Stream<List<ClassInfo>> watchAll() {
    return select(classes).watch();
  }

  /// 按状态获取班级
  Future<List<ClassInfo>> getByStatus(int status) {
    return (select(classes)..where((t) => t.status.equals(status))).get();
  }

  /// 插入或更新单个班级信息
  Future<void> upsert(ClassesCompanion classInfo) {
    return into(classes).insertOnConflictUpdate(classInfo);
  }

  /// 批量插入或更新班级信息
  Future<void> upsertAll(List<ClassesCompanion> classList) async {
    await batch((batch) {
      for (final classInfo in classList) {
        batch.insert(
          classes,
          classInfo,
          onConflict: DoUpdate((_) => classInfo),
        );
      }
    });
  }

  /// 删除单个班级信息
  Future<int> deleteById(int id) {
    return (delete(classes)..where((t) => t.id.equals(id))).go();
  }

  /// 删除所有班级信息
  Future<int> deleteAll() {
    return delete(classes).go();
  }
}
