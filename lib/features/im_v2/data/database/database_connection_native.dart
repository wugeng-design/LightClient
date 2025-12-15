/// Native平台数据库连接
///
/// Phase 16: 使用 StorageManager 统一目录管理
/// IM 数据库按 JID 隔离: im/{jidHash}/db/im.db

import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import '../../../../core/logging/logger.dart';
import '../../../../core/storage/storage_manager.dart';

/// 打开数据库连接（Native平台）
///
/// [userBareJid] 用户的 XMPP bareJid，用于数据隔离。每个用户有独立的数据库目录。
/// 如果 userBareJid 为空，使用默认数据库（仅用于测试/调试）
LazyDatabase openDatabaseConnection({String? userBareJid}) {
  return LazyDatabase(() async {
    final storageManager = StorageManager();

    // Phase 16: 按用户隔离数据库文件
    final String dbPath;
    if (userBareJid != null && userBareJid.isNotEmpty) {
      dbPath = await storageManager.getImDbPath(userBareJid);
    } else {
      // Fallback: 测试/调试用
      final root = await storageManager.rootDirectory;
      dbPath = '${root.path}/im_database.db';
    }

    final file = File(dbPath);

    // 打印数据库文件路径（调试用）
    Logger.info('📁 [IM数据库] userBareJid: $userBareJid');
    Logger.info('   路径: $dbPath');
    Logger.info('   💡 sqlite3 "$dbPath" "SELECT COUNT(*) FROM messages;"');

    return NativeDatabase(file);
  });
}
