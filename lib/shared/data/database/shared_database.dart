/// Shared 业务数据库（IM 专用）
///
/// 按 UID 聚合用户信息，当前仅供 IM 模块使用。
/// - UserProfiles: IM 联系人的用户信息缓存
/// - Classes/ClassMemberships: 预留，暂未使用
///
/// 数据库路径: Documents/users/{userId}/db/shared.db
///
/// 注意: Home/Workspace/Profile 模块直接调用 API，不使用此数据库。

import 'package:drift/drift.dart';
import 'tables.dart';
import 'database_connection.dart';
import 'daos/user_profiles_dao.dart';
import 'daos/class_memberships_dao.dart';
import 'daos/classes_dao.dart';

part 'shared_database.g.dart';

/// Shared 业务数据库（IM 专用）
///
/// 存储 IM 联系人的用户信息缓存，供 ContactRepository 使用
@DriftDatabase(
  tables: [UserProfiles, ClassMemberships, Classes],
  daos: [UserProfilesDao, ClassMembershipsDao, ClassesDao],
)
class SharedDatabase extends _$SharedDatabase {
  /// 当前数据库关联的用户ID
  final int userId;

  /// 创建用户专属的数据库实例
  SharedDatabase({required this.userId})
      : super(openSharedDatabaseConnection(userId: userId));

  /// 测试用构造函数
  SharedDatabase.forTesting(super.executor, {this.userId = 0});

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        beforeOpen: (details) async {
          // 创建索引
          await executor.runCustom(
            'CREATE INDEX IF NOT EXISTS idx_user_profiles_name ON user_profiles(name)',
          );
        },
        onUpgrade: (Migrator m, int from, int to) async {
          // 未来版本升级逻辑
        },
      );
}
