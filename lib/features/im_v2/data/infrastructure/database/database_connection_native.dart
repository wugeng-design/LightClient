/// Native平台数据库连接
///
/// v21: 使用 userId 隔离，路径改为 users/{userId}/im/db/im.db

import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:arise_edx/core/logging/logger.dart';
import 'package:arise_edx/core/storage/storage_manager.dart';

/// 打开数据库连接（Native平台）
///
/// v21: 使用业务 userId 隔离数据库，路径为 users/{userId}/im/db/im.db
///
/// [userId] 业务用户 ID，用于数据隔离。每个用户有独立的数据库目录。
/// 如果 userId 为空，使用默认数据库（仅用于测试/调试）
LazyDatabase openDatabaseConnection({int? userId}) {
  return LazyDatabase(() async {
    final storageManager = StorageManager();

    // v21: 按用户 ID 隔离数据库文件
    final String dbPath;
    if (userId != null) {
      dbPath = await storageManager.getImDbPath(userId);
    } else {
      // Fallback: 测试/调试用
      final root = await storageManager.rootDirectory;
      dbPath = '${root.path}/im_database.db';
    }

    final file = File(dbPath);

    // 打印数据库文件路径（调试用）
    Logger.info('📁 [IM数据库] userId: $userId');
    Logger.info('   路径: $dbPath');
    Logger.info('   💡 sqlite3 "$dbPath" "SELECT COUNT(*) FROM messages;"');

    return NativeDatabase(file);
  });
}
