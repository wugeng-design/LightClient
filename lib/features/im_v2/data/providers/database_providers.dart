/// Database Providers - 数据库实例的依赖注入
///
/// P3/P4 重构：从 presentation 层迁移
///
/// 架构位置：Data 层
/// 职责：提供数据库实例
///
/// 生命周期由 ImModuleManager 管理
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../infrastructure/database/app_database.dart';
import '../../presentation/providers/connection/im_module_provider.dart'
    show imModuleManagerProvider;

// ===========================================================================
// Database Providers
// ===========================================================================

/// 数据库 Provider（响应式版本）
///
/// Phase R27.1: 修复状态同步问题
/// 监听 ImModuleManager.databaseStream，当数据库状态变化时实时同步
///
/// 架构改进：
/// - ImModuleManager 拥有数据库的完整生命周期
/// - 通过 databaseStream 监听数据库状态变化
/// - UI 层通过此 Provider 访问数据库，实时响应 initialize/shutdown
/// - 数据库由 ImModuleManager.shutdown() 关闭
///
/// 路径: Documents/users/{userId}/im/db/im.db
final appDatabaseProvider = StreamProvider<AppDatabase?>((ref) async* {
  final manager = ref.watch(imModuleManagerProvider);

  // 首先返回当前数据库状态
  yield manager.database as AppDatabase?;

  // 然后监听状态变化，每次数据库变化都重新获取
  await for (final db in manager.databaseStream) {
    yield db as AppDatabase?;
  }
});

/// 数据库 Provider（非空版本）
///
/// Phase R27.1: 适配 StreamProvider，处理 AsyncValue
/// 用于已连接 IM 状态下的数据库访问
/// 如果未连接 IM 会抛出异常，调用前应确保 IM 已连接
final appDatabaseRequiredProvider = Provider<AppDatabase>((ref) {
  final dbAsync = ref.watch(appDatabaseProvider);

  // StreamProvider 返回 AsyncValue，需要处理三种状态
  return dbAsync.when(
    data: (db) {
      if (db == null) {
        throw StateError('数据库未初始化：IM 未连接');
      }
      return db;
    },
    // Phase R27.1.1: Hot reload 修复 - loading 状态时尝试获取当前值
    loading: () {
      // Hot reload 时，可能还在 loading 状态，但 manager.database 可能已经有值
      // 尝试直接从 manager 获取当前数据库
      final manager = ref.read(imModuleManagerProvider);
      final db = manager.database as AppDatabase?;
      if (db == null) {
        throw StateError('数据库正在初始化');
      }
      return db;
    },
    error: (err, stack) => throw err,
  );
});
