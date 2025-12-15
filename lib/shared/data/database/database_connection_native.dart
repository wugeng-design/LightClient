/// Native平台 Shared 数据库连接
///
/// 每个用户使用独立的数据库文件: users/{userId}/db/shared.db

import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../../../core/logging/logger.dart';

/// 打开 Shared 数据库连接（Native平台）
///
/// [userId] 用户ID，用于数据隔离。每个用户有独立的数据库文件。
/// 数据库路径: Documents/users/{userId}/db/shared.db
LazyDatabase openSharedDatabaseConnection({required int userId}) {
  return LazyDatabase(() async {
    final docDir = await getApplicationDocumentsDirectory();

    // 按设计文档：users/{userId}/db/shared.db
    final dbDir = Directory(p.join(docDir.path, 'users', userId.toString(), 'db'));

    // 确保目录存在
    if (!await dbDir.exists()) {
      await dbDir.create(recursive: true);
    }

    final file = File(p.join(dbDir.path, 'shared.db'));

    Logger.info('📁 [SharedDatabase] 用户 $userId 数据库路径: ${file.path}');

    return NativeDatabase(file);
  });
}
