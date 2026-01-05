/// Shared 业务数据库
///
/// @deprecated v18: 此数据库已废弃
///
/// 用户信息已迁移到 AppDatabase：
/// - ApiUsers: 业务 API 用户信息
/// - VCards: XMPP vCard 用户信息
///
/// ## 迁移说明
///
/// 原 UserProfiles 表数据应迁移到 AppDatabase.ApiUsers。
/// 所有使用 SharedDatabase 的代码需要更新为使用 AppDatabase。
///
/// ## 清理计划
///
/// 1. 当前版本：标记为废弃，保留向后兼容
/// 2. 下一版本：删除所有 SharedDatabase 引用
/// 3. 最终版本：删除此文件和相关文件

import 'package:drift/drift.dart';
import 'database_connection.dart';

part 'shared_database.g.dart';

/// @deprecated 使用 AppDatabase 代替
///
/// 此数据库已废弃，用户信息已迁移到 AppDatabase.ApiUsers。
@DriftDatabase(tables: [])
class SharedDatabase extends _$SharedDatabase {
  /// 当前数据库关联的用户ID
  final int userId;

  /// @deprecated 使用 AppDatabase 代替
  SharedDatabase({required this.userId})
      : super(openSharedDatabaseConnection(userId: userId));

  /// 测试用构造函数
  SharedDatabase.forTesting(super.executor, {this.userId = 0});

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          // v3: 删除 UserProfiles 表（已迁移到 AppDatabase.ApiUsers）
          if (from < 3) {
            await executor.runCustom('DROP TABLE IF EXISTS user_profiles');
            await executor.runCustom('DROP INDEX IF EXISTS idx_user_profiles_updated');
            await executor.runCustom('DROP INDEX IF EXISTS idx_user_profiles_name');
          }
        },
      );
}
